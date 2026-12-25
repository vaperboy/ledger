CREATE OR REPLACE FUNCTION public.grant_purchase(p_user uuid, p_original_transaction_id text, p_product_id text, p_tx jsonb)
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
  if token is not null and token <> p_user::text
     and not private.purchase_from_gone_account(token, p_original_transaction_id, p_product_id, p_tx, p_user) then
    raise exception 'wrong_account' using errcode = 'P0001';
  end if;
  if nullif(p_tx ->> 'revocationDate', '') is not null then
    return private.take_back(p_original_transaction_id, p_tx) || jsonb_build_object('granted', false, 'state', private.store_state_for(p_user));
  end if;
  if coalesce(p_tx ->> 'environment', '') <> 'Production' and not private.sandbox_allowed(p_user) and not private.review_open() then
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

  if coalesce(p_tx ->> 'environment', '') <> 'Production' and private.review_open() then
    insert into private.test_grants (user_id, original_transaction_id) values (p_user, p_original_transaction_id) on conflict do nothing;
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
  if pr.kind = 'gold' and p_product_id = 'com.ledger.starter' then
    if exists (select 1 from public.store_transactions where user_id = p_user and product_id = p_product_id and revoked_at is null) then
      return jsonb_build_object('granted', false, 'reason', 'once', 'gold', 0, 'state', private.store_state_for(p_user));
    end if;
    total := pr.gold;
  elsif pr.kind = 'gold' then
    insert into private.store_first_buys (user_id, product_id) values (p_user, p_product_id) on conflict do nothing;
    get diagnostics got = row_count;
    total := pr.gold * (1 + got);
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

CREATE OR REPLACE FUNCTION private.grant_perk_looks(uid uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare due text[] := '{}';
begin
  if exists (select 1 from public.store_perks where user_id = uid and perk = 'pro') then due := due || 'gold.flair.plus'::text; end if;
  if exists (select 1 from public.store_perks where user_id = uid and perk = 'founder') then
    due := due || array['gold.flair.founder', 'gold.flair.plus', 'gold.style.founder', 'card.founder'];
  end if;
  if exists (select 1 from public.store_transactions where user_id = uid and product_id = 'com.ledger.starter' and revoked_at is null) then
    due := due || 'gold.flair.starter'::text;
  end if;
  delete from public.cosmetic_grants where user_id = uid and source = 'perk' and not (cosmetic_id = any (due));
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) select uid, d, 'perk' from unnest(due) d on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION private.store_state_for(uid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.grant_perk_looks(uid);
  return private.store_state_before_plans(uid) || jsonb_build_object(
    'doubledPacks', coalesce((select jsonb_agg(b.product_id order by b.product_id) from private.store_first_buys b where b.user_id = uid), '[]'::jsonb),
    'starterPackBought', exists (select 1 from public.store_transactions t where t.user_id = uid and t.product_id = 'com.ledger.starter' and t.revoked_at is null),
    'paid', exists (select 1 from public.store_transactions t where t.user_id = uid)
            or exists (select 1 from public.store_plans p where p.user_id = uid),
    'seasonStart', private.season_first()::text);
end $function$;
