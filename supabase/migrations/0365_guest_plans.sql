create table private.purchase_claims (
  original_transaction_id text primary key check (char_length(original_transaction_id) between 1 and 64),
  user_id uuid references public.profiles (id) on delete set null,
  claimed_at timestamptz,
  revoked_at timestamptz
);
create index purchase_claims_user on private.purchase_claims (user_id);
revoke all on private.purchase_claims from public, anon, authenticated;

insert into private.purchase_claims (original_transaction_id, user_id, claimed_at, revoked_at)
  select original_transaction_id, user_id, granted_at, revoked_at from public.store_transactions;
insert into private.purchase_claims (original_transaction_id, user_id, claimed_at, revoked_at)
  select distinct on (original_transaction_id) original_transaction_id, user_id, updated_at, revoked_at from public.store_plans
   order by original_transaction_id, updated_at
  on conflict do nothing;

create function private.take_back(p_original text, p_tx jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare res jsonb := private.revoke_transaction(p_original);
        at timestamptz := coalesce(to_timestamp(nullif(p_tx ->> 'revocationDate', '')::numeric / 1000), now());
begin
  insert into private.purchase_claims (original_transaction_id, revoked_at) values (p_original, at)
    on conflict (original_transaction_id) do update set revoked_at = greatest(private.purchase_claims.revoked_at, excluded.revoked_at);
  return res;
end $$;
revoke execute on function private.take_back(text, jsonb) from public, anon, authenticated;

create or replace function public.revoke_purchase(p_original_transaction_id text, p_product_id text, p_tx jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform private.check_transaction(p_original_transaction_id, p_product_id, p_tx);
  return private.take_back(p_original_transaction_id, p_tx);
end $$;

create or replace function public.grant_purchase(p_user uuid, p_original_transaction_id text, p_product_id text, p_tx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare pr private.store_gold_products; w public.gold_wallets; owner uuid; total int := 0; v_season int := private.current_season();
        v_perk text; tiers int := 0; got int; token text; storefront text; v_box_kind text; v_box_count int := 0;
        claim private.purchase_claims; bought timestamptz := to_timestamp(nullif(p_tx ->> 'purchaseDate', '')::numeric / 1000); moved boolean;
begin
  perform private.check_transaction(p_original_transaction_id, p_product_id, p_tx);
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  token := nullif(lower(coalesce(p_tx ->> 'appAccountToken', '')), '');
  if token is not null and token <> p_user::text then raise exception 'wrong_account' using errcode = 'P0001'; end if;
  if nullif(p_tx ->> 'revocationDate', '') is not null then
    return private.take_back(p_original_transaction_id, p_tx) || jsonb_build_object('granted', false, 'state', private.store_state_for(p_user));
  end if;
  if coalesce(p_tx ->> 'environment', '') <> 'Production' and not private.sandbox_allowed(p_user) then
    raise exception 'sandbox_purchase' using errcode = 'P0001';
  end if;
  select * into pr from private.store_gold_products where product_id = p_product_id;
  if not found then raise exception 'unknown_product' using errcode = 'P0001'; end if;
  if token is null and (pr.kind not in ('plan', 'perk') or coalesce(p_tx ->> 'inAppOwnershipType', '') = 'FAMILY_SHARED') then
    raise exception 'wrong_account' using errcode = 'P0001';
  end if;
  storefront := upper(nullif(left(coalesce(p_tx ->> 'storefront', ''), 8), ''));
  if storefront is not null and char_length(storefront) >= 2 then
    insert into private.store_regions (user_id, storefront) values (p_user, storefront)
      on conflict (user_id) do update set storefront = excluded.storefront, seen_at = now();
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || p_user::text));

  insert into private.purchase_claims (original_transaction_id) values (p_original_transaction_id) on conflict do nothing;
  select * into claim from private.purchase_claims where original_transaction_id = p_original_transaction_id for update;
  if claim.revoked_at is not null and (bought is null or bought <= claim.revoked_at)
     and not exists (select 1 from public.store_transactions where original_transaction_id = p_original_transaction_id) then
    return jsonb_build_object('granted', false, 'reason', 'refunded', 'gold', 0, 'state', private.store_state_for(p_user));
  end if;
  if token is null and claim.user_id <> p_user then
    return jsonb_build_object('granted', false, 'reason', 'other_account', 'gold', 0, 'state', private.store_state_for(p_user));
  end if;
  moved := claim.claimed_at is not null and claim.user_id is null;
  if claim.user_id is null then
    update private.purchase_claims set user_id = p_user, claimed_at = now() where original_transaction_id = p_original_transaction_id;
  end if;

  if pr.kind = 'plan' then
    insert into public.store_plans (original_transaction_id, user_id, product_id, expires_at)
      values (p_original_transaction_id, p_user, p_product_id, to_timestamp(nullif(p_tx ->> 'expiresDate', '')::numeric / 1000))
      on conflict (original_transaction_id, user_id) do update
        set expires_at = greatest(public.store_plans.expires_at, excluded.expires_at), product_id = excluded.product_id, updated_at = now(),
            revoked_at = case when bought > public.store_plans.revoked_at then null else public.store_plans.revoked_at end;
    if (select count(*) from public.store_plans where original_transaction_id = p_original_transaction_id) > 3 then
      raise exception 'too_many_accounts' using errcode = 'P0001';
    end if;
    return jsonb_build_object('granted', true, 'kind', 'plan', 'gold', 0, 'state', private.store_state_for(p_user));
  end if;

  select user_id into owner from public.store_transactions where original_transaction_id = p_original_transaction_id;
  if owner is not null then
    return jsonb_build_object('granted', false, 'reason', case when owner = p_user then 'already' else 'other_account' end, 'gold', 0,
                              'state', private.store_state_for(p_user));
  end if;
  w := private.wallet(p_user);
  if pr.kind = 'gold' then
    total := pr.gold + case when w.first_purchase_done then 0 else pr.gold / 2 end;
    update public.gold_wallets set first_purchase_done = true where user_id = p_user;
  elsif pr.kind = 'pass' then
    total := pr.gold;
    if pr.box_kind is not null and pr.box_count > 0 then
      if private.paid_boxes_barred(p_user) then
        total := total + pr.box_count * private.box_gold(pr.box_kind);
      else
        v_box_kind := pr.box_kind;
        v_box_count := pr.box_count;
        perform private.add_boxes(p_user, pr.box_kind, pr.box_count);
      end if;
    end if;
    tiers := case when p_product_id = 'com.ledger.season.levels' then private.store_setting('levelsTiers') else 0 end;
    insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, v_season, p_product_id, tiers)
      on conflict (user_id, season) do update set bonus_tiers = greatest(public.pass_owners.bonus_tiers, excluded.bonus_tiers);
  elsif pr.kind = 'perk' then
    v_perk := case when p_product_id = 'com.ledger.founder' then 'founder' else 'pro' end;
    if not exists (select 1 from public.store_perks k where k.user_id = p_user and k.perk = v_perk) then
      total := case when moved then 0 else pr.gold end;
      insert into public.store_perks (user_id, perk, original_transaction_id, gold) values (p_user, v_perk, p_original_transaction_id, total);
    end if;
    if v_perk = 'founder' and v_season = 1 then
      insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, 1, 'founder', case when moved then 0 else private.store_setting('founderPassTiers') end)
        on conflict do nothing;
      get diagnostics got = row_count;
      if got > 0 and not moved then tiers := private.store_setting('founderPassTiers'); end if;
    end if;
  end if;
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id, environment, gold, box_kind, box_count, season)
    values (p_original_transaction_id, p_user, p_product_id, left(coalesce(p_tx ->> 'transactionId', p_original_transaction_id), 64),
            left(coalesce(p_tx ->> 'environment', ''), 20), total, v_box_kind, v_box_count, v_season);
  perform private.store_credit(p_user, total, 'purchase', p_original_transaction_id);
  return jsonb_build_object('granted', true, 'kind', pr.kind, 'gold', total, 'boxKind', v_box_kind, 'boxes', v_box_count,
                            'passTiers', tiers, 'season', v_season, 'state', private.store_state_for(p_user));
end $function$;
