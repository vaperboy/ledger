create table private.store_testers (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  added_at timestamptz not null default now()
);
create table private.store_flags (
  key text primary key,
  enabled boolean not null default false
);
insert into private.store_flags (key, enabled) values ('sandbox_open', false);

create or replace function private.sandbox_allowed(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_admin(uid)
      or exists (select 1 from private.store_testers t where t.user_id = uid)
      or coalesce((select f.enabled from private.store_flags f where f.key = 'sandbox_open'), false);
$$;

create or replace function public.admin_set_store_tester(p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  if p_user is null or p_on is null or not exists (select 1 from public.profiles where id = p_user) then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if p_on then insert into private.store_testers (user_id) values (p_user) on conflict do nothing;
  else delete from private.store_testers where user_id = p_user; end if;
end $$;

create or replace function public.admin_set_sandbox_open(p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  if p_on is null then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  update private.store_flags set enabled = p_on where key = 'sandbox_open';
end $$;
revoke all on function private.sandbox_allowed(uuid), public.admin_set_store_tester(uuid, boolean), public.admin_set_sandbox_open(boolean) from public, anon, authenticated;
grant execute on function public.admin_set_store_tester(uuid, boolean), public.admin_set_sandbox_open(boolean) to authenticated;

CREATE OR REPLACE FUNCTION public.grant_purchase(p_user uuid, p_original_transaction_id text, p_product_id text, p_tx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare pr private.store_gold_products; w public.gold_wallets; owner uuid; total int := 0; v_season int := private.current_season();
        v_perk text; tiers int := 0; got int; token text;
begin
  perform private.check_transaction(p_original_transaction_id, p_product_id, p_tx);
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  token := nullif(lower(coalesce(p_tx ->> 'appAccountToken', '')), '');
  if token is not null and token <> p_user::text then raise exception 'wrong_account' using errcode = 'P0001'; end if;
  if nullif(p_tx ->> 'revocationDate', '') is not null then
    return private.revoke_transaction(p_original_transaction_id) || jsonb_build_object('granted', false, 'state', private.store_state_for(p_user));
  end if;
  if coalesce(p_tx ->> 'environment', '') <> 'Production' and not private.sandbox_allowed(p_user) then
    raise exception 'sandbox_purchase' using errcode = 'P0001';
  end if;
  select * into pr from private.store_gold_products where product_id = p_product_id;
  if not found then raise exception 'unknown_product' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || p_user::text));

  if pr.kind = 'plan' then
    insert into public.store_plans (original_transaction_id, user_id, product_id, expires_at)
      values (p_original_transaction_id, p_user, p_product_id, to_timestamp(nullif(p_tx ->> 'expiresDate', '')::numeric / 1000))
      on conflict (original_transaction_id, user_id) do update
        set expires_at = greatest(public.store_plans.expires_at, excluded.expires_at), product_id = excluded.product_id, updated_at = now();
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
    if pr.box_kind is not null and pr.box_count > 0 then perform private.add_boxes(p_user, pr.box_kind, pr.box_count); end if;
    tiers := case when p_product_id = 'com.ledger.season.levels' then private.store_setting('levelsTiers') else 0 end;
    insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, v_season, p_product_id, tiers)
      on conflict (user_id, season) do update set bonus_tiers = greatest(public.pass_owners.bonus_tiers, excluded.bonus_tiers);
  elsif pr.kind = 'perk' then
    v_perk := case when p_product_id = 'com.ledger.founder' then 'founder' else 'pro' end;
    if not exists (select 1 from public.store_perks k where k.user_id = p_user and k.perk = v_perk) then
      total := pr.gold;
      insert into public.store_perks (user_id, perk, original_transaction_id, gold) values (p_user, v_perk, p_original_transaction_id, total);
    end if;
    if v_perk = 'founder' and v_season = 1 then
      insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, 1, 'founder', private.store_setting('founderPassTiers'))
        on conflict do nothing;
      get diagnostics got = row_count;
      if got > 0 then tiers := private.store_setting('founderPassTiers'); end if;
    end if;
  end if;
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id, environment, gold, box_kind, box_count, season)
    values (p_original_transaction_id, p_user, p_product_id, left(coalesce(p_tx ->> 'transactionId', p_original_transaction_id), 64),
            left(coalesce(p_tx ->> 'environment', ''), 20), total, pr.box_kind, pr.box_count, v_season);
  perform private.store_credit(p_user, total, 'purchase', p_original_transaction_id);
  return jsonb_build_object('granted', true, 'kind', pr.kind, 'gold', total, 'boxKind', pr.box_kind, 'boxes', pr.box_count,
                            'passTiers', tiers, 'season', v_season, 'state', private.store_state_for(p_user));
end $function$;

CREATE OR REPLACE FUNCTION private.board_const(k text)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case k when 'weeks_per_day' then 40 when 'week_slack' then 10 when 'start_nok' then 5000000 when 'curve' then 1.04
                when 'max_nok' then 200000000000 when 'step' then 1.08 when 'step_nok' then 2000000 when 'review_nok' then 10000000000 end::numeric;
$function$;

CREATE OR REPLACE FUNCTION public.read_leaderboards(p_scope text DEFAULT 'global'::text, p_limit integer DEFAULT 300)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[]; my_fx numeric;
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  my_fx := private.market_fx(private.country_currency(my_country));
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week,
             round(e.net_worth * private.market_fx(private.country_currency(p.country_code)) / my_fx, 2) as net_worth,
             round(e.trading_result * private.market_fx(private.country_currency(p.country_code)) / my_fx, 2) as trading_result
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and e.net_worth * private.market_fx(private.country_currency(p.country_code)) <= private.board_const('review_nok')
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result))
      from (select * from a union select * from b) x), '[]'::jsonb);
end $function$;

create table private.save_history (
  user_id uuid not null references public.profiles (id) on delete cascade,
  slot int not null,
  rev bigint not null,
  payload text not null,
  saved_at timestamptz not null,
  primary key (user_id, slot, rev)
);

CREATE OR REPLACE FUNCTION public.save_game(p_slot integer, p_payload text, p_expect bigint DEFAULT NULL::bigint, p_force boolean DEFAULT false, p_device text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); cur public.save_blobs;
begin
  if p_slot is null or p_slot not between 0 and 9 or p_payload is null or char_length(p_payload) > 8000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_lease(uid, p_device);
  select * into cur from public.save_blobs where user_id = uid and slot = p_slot for update;
  if not found then
    insert into public.save_blobs (user_id, slot, payload, version, updated_at, rev) values (uid, p_slot, p_payload, 1, now(), 1);
    return jsonb_build_object('rev', 1);
  end if;
  if not p_force and coalesce(p_expect, 0) <> cur.rev then raise exception 'save_conflict' using errcode = 'P0001'; end if;
  insert into private.save_history (user_id, slot, rev, payload, saved_at) values (uid, p_slot, cur.rev, cur.payload, cur.updated_at)
    on conflict do nothing;
  delete from private.save_history h where h.user_id = uid and h.slot = p_slot
     and h.rev not in (select x.rev from private.save_history x where x.user_id = uid and x.slot = p_slot order by x.rev desc limit 3);
  update public.save_blobs set payload = p_payload, updated_at = now(), rev = cur.rev + 1 where user_id = uid and slot = p_slot;
  return jsonb_build_object('rev', cur.rev + 1);
end $function$;

create or replace function public.save_backups(p_slot int) returns jsonb
language sql security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('rev', h.rev, 'savedAt', h.saved_at, 'bytes', octet_length(h.payload)) order by h.rev desc), '[]'::jsonb)
    from private.save_history h where h.user_id = private.require_player() and h.slot = p_slot;
$$;

create or replace function public.restore_save_backup(p_slot int, p_rev bigint, p_device text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h private.save_history;
begin
  perform private.require_lease(uid, p_device);
  select * into h from private.save_history where user_id = uid and slot = p_slot and rev = p_rev;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('rev', h.rev, 'savedAt', h.saved_at, 'payload', h.payload);
end $$;
revoke all on function public.save_backups(int), public.restore_save_backup(int, bigint, text) from public, anon;
grant execute on function public.save_backups(int), public.restore_save_backup(int, bigint, text) to authenticated;

CREATE OR REPLACE FUNCTION public.send_friend_gift(p_to uuid, p_def_id text, p_serial integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); gid uuid; got int;
begin
  if p_to is null or p_to = uid then raise exception 'cannot_target_self' using errcode = 'P0001'; end if;
  if p_def_id is null or char_length(p_def_id) not between 1 and 80 or p_serial is null or p_serial < 1 then raise exception 'invalid_gift' using errcode = 'P0001'; end if;
  if coalesce((select u.is_anonymous from auth.users u where u.id = uid), false) then raise exception 'link_account' using errcode = 'P0001'; end if;
  if not exists (select 1 from private.friend_ids(uid) f where f = p_to) then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  delete from public.store_cabinet k
   where k.user_id = uid and k.def_id = p_def_id and k.serial = p_serial and k.origin <> 'bought' and k.source <> 'import_late'
     and not coalesce((select i.bound from private.store_items i where i.id = p_def_id), true);
  get diagnostics got = row_count;
  if got = 0 then raise exception 'not_yours' using errcode = 'P0001'; end if;
  begin
    insert into public.friend_gifts (sender_id, recipient_id, sender_name, def_id, serial)
      values (uid, p_to, private.display_name(uid), p_def_id, p_serial) returning id into gid;
  exception when unique_violation then
    raise exception 'gift_limit' using errcode = 'P0001';
  end;
  return gid;
end $function$;

CREATE OR REPLACE FUNCTION private.run_due_jobs()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare j public.job_runs; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_claims text := current_setting('request.jwt.claims', true);
begin
  for j in select * from public.job_runs where last_run is null or last_run + every <= now() order by name for update skip locked loop
    update public.job_runs set last_run = now() where name = j.name;
    begin
      if j.name = 'auctions' then perform private.settle_due_auctions();
      elsif j.name = 'bots' then perform private.bot_tick();
      elsif j.name = 'orders' then perform private.expire_orders();
      elsif j.name = 'supply' then perform private.run_supply_week(date_trunc('week', now())::date - 7);
      elsif j.name = 'startups' then perform private.run_startup_expiry();
      elsif j.name = 'ventures' then perform private.run_venture_housekeeping();
      elsif j.name = 'news' then perform private.run_news_cleanup();
      elsif j.name = 'elections' then perform private.run_election_cycle();
      elsif j.name = 'market' then perform private.market_tick();
      elsif j.name = 'exchange' then perform private.exchange_tick();
      end if;
      n := n + 1;
    exception when others then
      raise warning 'job % failed: %', j.name, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claims', coalesce(was_claims, ''), true);
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.register_push_token(p_token text, p_environment text, p_categories text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if p_token is null or p_token !~ '^[0-9a-f]{64,200}$' or p_environment not in ('sandbox', 'production') then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  insert into public.device_tokens (token, user_id, environment, categories)
    values (p_token, uid, p_environment, coalesce(p_categories, '{}'::text[]))
    on conflict (token) do update set user_id = uid, environment = excluded.environment, categories = excluded.categories, updated_at = now();
end;
$function$;
