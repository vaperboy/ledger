alter table public.save_blobs add column week int not null default 0;
alter table public.save_blobs drop constraint save_blobs_slot_check;
alter table public.save_blobs add constraint save_blobs_slot_check check (slot between 0 and 2);

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('save.max_chars', 4000000, 100000, 8000000),
  ('save.account_chars', 40000000, 1000000, 200000000),
  ('save.writes_day', 1500, 100, 100000),
  ('save.restores_day', 10, 1, 1000),
  ('save.resets_day', 3, 1, 100)
on conflict (key) do nothing;

create function private.save_week(payload text) returns int language plpgsql immutable set search_path = '' as $$
declare lines text[]; info jsonb;
begin
  lines := string_to_array(payload, E'\n');
  if cardinality(lines) <> 3 or lines[1] <> 'ledger-save-1' or lines[3] !~ '^[A-Za-z0-9+/]+={0,2}$' or char_length(lines[3]) < 16 then return null; end if;
  begin
    info := lines[2]::jsonb;
  exception when others then
    return null;
  end;
  if jsonb_typeof(info) <> 'object' or coalesce(info ->> 'week', '') !~ '^[0-9]{1,6}$' then return null; end if;
  return (info ->> 'week')::int;
end $$;

create function private.save_chars(uid uuid) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce((select sum(char_length(payload)) from public.save_blobs where user_id = uid), 0)
       + coalesce((select sum(char_length(payload)) from private.save_history where user_id = uid), 0);
$$;

create or replace function public.save_game(p_slot integer, p_payload text, p_expect bigint default null, p_force boolean default false, p_device text default null)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur public.save_blobs; w int;
begin
  if p_slot is null or p_slot not between 0 and 2 or p_payload is null or char_length(p_payload) > private.pm_num('save.max_chars') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  w := private.save_week(p_payload);
  if w is null then raise exception 'invalid_save' using errcode = 'P0001'; end if;
  perform private.require_lease(uid, p_device);
  perform private.supply_limit(uid, 'save_game', private.pm_num('save.writes_day')::int);
  perform pg_advisory_xact_lock(hashtextextended('save:' || uid::text, 0));
  select * into cur from public.save_blobs where user_id = uid and slot = p_slot for update;
  if not found then
    if private.save_chars(uid) + char_length(p_payload) > private.pm_num('save.account_chars') then raise exception 'storage_full' using errcode = 'P0001'; end if;
    insert into public.save_blobs (user_id, slot, payload, version, updated_at, rev, week) values (uid, p_slot, p_payload, 1, now(), 1, w);
    return jsonb_build_object('rev', 1);
  end if;
  if not p_force and coalesce(p_expect, 0) <> cur.rev then raise exception 'save_conflict' using errcode = 'P0001'; end if;
  if w < cur.week then raise exception 'save_older' using errcode = 'P0001'; end if;
  insert into private.save_history (user_id, slot, rev, payload, saved_at) values (uid, p_slot, cur.rev, cur.payload, cur.updated_at)
    on conflict do nothing;
  delete from private.save_history h where h.user_id = uid and h.slot = p_slot
     and h.rev not in (select x.rev from private.save_history x where x.user_id = uid and x.slot = p_slot order by x.rev desc limit 3);
  if private.save_chars(uid) - char_length(cur.payload) + char_length(p_payload) > private.pm_num('save.account_chars') then raise exception 'storage_full' using errcode = 'P0001'; end if;
  update public.save_blobs set payload = p_payload, updated_at = now(), rev = cur.rev + 1, week = w where user_id = uid and slot = p_slot;
  return jsonb_build_object('rev', cur.rev + 1);
end $$;

create function public.reset_save_slot(p_slot integer, p_device text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_slot is null or p_slot not between 0 and 2 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_lease(uid, p_device);
  perform private.supply_limit(uid, 'save_reset', private.pm_num('save.resets_day')::int);
  delete from public.save_blobs where user_id = uid and slot = p_slot;
  delete from private.save_history where user_id = uid and slot = p_slot;
  return jsonb_build_object('reset', true);
end $$;

create or replace function public.restore_save_backup(p_slot integer, p_rev bigint, p_device text default null)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h private.save_history;
begin
  perform private.require_lease(uid, p_device);
  perform private.supply_limit(uid, 'save_restore', private.pm_num('save.restores_day')::int);
  select * into h from private.save_history where user_id = uid and slot = p_slot and rev = p_rev;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('rev', h.rev, 'savedAt', h.saved_at, 'payload', h.payload);
end $$;

revoke all on function public.reset_save_slot(integer, text) from public, anon;
grant execute on function public.reset_save_slot(integer, text) to authenticated;
revoke all on function private.save_week(text), private.save_chars(uuid) from public, anon, authenticated;

create or replace function private.sandbox_allowed(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_admin(uid) or exists (select 1 from private.store_testers t where t.user_id = uid);
$$;
update private.store_flags set enabled = false where key = 'sandbox_open';

insert into private.store_flags (key, enabled) values ('import_open', false) on conflict (key) do nothing;

CREATE OR REPLACE FUNCTION public.import_local_store(p_device text, p_store jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); dh text; full_import boolean; v_gold int := 0; n int; k text; v jsonb; e jsonb; d text; s int;
        org text; items int := 0; cos int := 0; v_season int := private.current_season(); v_today int := private.era_day(); rw private.store_pass_rewards;
begin
  if p_device is null or char_length(p_device) not between 8 and 100 or p_store is null or jsonb_typeof(p_store) <> 'object' then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  if not coalesce((select f.enabled from private.store_flags f where f.key = 'import_open'), false) then
    return jsonb_build_object('imported', false, 'reason', 'closed', 'state', private.store_state_for(uid));
  end if;
  dh := encode(extensions.digest(p_device, 'sha256'), 'hex');
  if exists (select 1 from public.store_imports where user_id = uid) then
    return jsonb_build_object('imported', false, 'reason', 'already', 'state', private.store_state_for(uid));
  end if;
  if exists (select 1 from public.store_imports where device_hash = dh) then
    return jsonb_build_object('imported', false, 'reason', 'device', 'state', private.store_state_for(uid));
  end if;
  full_import := private.made_before_cutoff(uid);
  perform private.wallet(uid);

  if full_import then
    v_gold := private.json_int(p_store -> 'gold', 0, 2000);
    perform private.store_credit(uid, v_gold, 'import', '');
    for k, v in select key, value from jsonb_each(coalesce(p_store -> 'boxes', '{}'::jsonb)) loop
      continue when not exists (select 1 from private.store_box_kinds b where b.kind = k);
      n := private.json_int(v, 0, 20);
      if n > 0 then perform private.add_boxes(uid, k, n); end if;
    end loop;
    update public.gold_wallets set pity = private.json_int(p_store -> 'pity', 0, 9),
      first_purchase_done = first_purchase_done or coalesce((p_store ->> 'firstPurchaseDone')::boolean, false),
      streak_count = private.json_int(p_store -> 'streak', 0, 400),
      streak_best = greatest(private.json_int(p_store -> 'streak', 0, 400), private.json_int(p_store -> 'streakBest', 0, 400)),
      streak_day = case when private.json_int(p_store -> 'streak', 0, 400) > 0
                        then v_today - case when coalesce((p_store ->> 'streakOpenedToday')::boolean, false) then 0 else 1 end else 0 end
     where user_id = uid;
    if private.json_int(p_store -> 'premiumSeason', 0, 1000) = v_season then
      insert into public.pass_owners (user_id, season, source) values (uid, v_season, 'import') on conflict do nothing;
    end if;
    for d in select value from jsonb_array_elements_text(case when jsonb_typeof(p_store -> 'cosmetics') = 'array' then p_store -> 'cosmetics' else '[]'::jsonb end) limit 400 loop
      if exists (select 1 from private.store_cosmetics c where c.id = d and c.source in ('box', 'store', 'collection', 'season', 'retired', 'avatar')) then
        insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, d, 'import') on conflict do nothing;
        cos := cos + 1;
      end if;
    end loop;
  end if;

  for e in select value from jsonb_array_elements(case when jsonb_typeof(p_store -> 'items') = 'array' then p_store -> 'items' else '[]'::jsonb end)
            limit case when full_import then 200 else 30 end loop
    d := e ->> 'defID';
    s := private.json_int(e -> 'serial', 0, 100000);
    org := coalesce(e ->> 'origin', 'found');
    continue when d is null or org not in ('found', 'acquired', 'bought')
      or not exists (select 1 from private.store_items i where i.id = d and s between 1 and private.rarity_edition(i.rarity));
    perform private.cabinet_add(uid, d, s, org, case when full_import then 'import' else 'import_late' end);
    items := items + 1;
  end loop;

  for k in select value from jsonb_array_elements_text(case when jsonb_typeof(p_store -> 'passClaims') = 'array' then p_store -> 'passClaims' else '[]'::jsonb end) limit 120 loop
    continue when k !~ '^[fp][0-9]{1,2}$';
    select * into rw from private.store_pass_rewards where season = private.pass_season_def(v_season) and track = left(k, 1) and tier = substr(k, 2)::int;
    if found then
      insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, v_season, rw.track, rw.tier, rw.reward_id) on conflict do nothing;
    end if;
  end loop;
  update public.gold_wallets set level_gold_paid = greatest(level_gold_paid, private.json_int(p_store -> 'levelGoldPaid', 0, 1000)) where user_id = uid;
  insert into public.level_card_grants (user_id, card_id)
    select uid, c.card_id from private.store_level_cards c
     where c.card_id in (select value from jsonb_array_elements_text(case when jsonb_typeof(p_store -> 'levelCards') = 'array' then p_store -> 'levelCards' else '[]'::jsonb end))
    on conflict do nothing;
  insert into public.store_refunds (user_id, item_id, gold)
    select uid, r.id, 0 from private.store_retired r
     where r.id in (select value from jsonb_array_elements_text(case when jsonb_typeof(p_store -> 'refunded') = 'array' then p_store -> 'refunded' else '[]'::jsonb end))
    on conflict do nothing;

  insert into public.store_imports (user_id, device_hash, gold, items, cosmetics) values (uid, dh, v_gold, items, cos);
  return jsonb_build_object('imported', true, 'full', full_import, 'gold', v_gold, 'items', items, 'cosmetics', cos, 'state', private.store_state_for(uid));
end $function$;

revoke all on public.grant_notices from anon, authenticated;

CREATE OR REPLACE FUNCTION public.startup_offers_for(p_startup uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player();
begin
  perform private.supply_limit(uid, 'startup_read', 3000);
  return coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'startupID', o.startup_id, 'sellerID', o.seller_id, 'sellerName', private.display_name(o.seller_id),
            'sellerLinkKey', o.seller_id::text, 'percent', o.percent, 'price', o.price, 'paid', h.paid * o.percent / h.percent,
            'lockDaysLeft', round(greatest(0, extract(epoch from h.bought_at + private.weeks(private.cs_const('lock_days')::int) - now()) / 86400.0), 3))
            order by o.price / o.percent)
     from public.startup_offers o join public.startup_holdings h on h.startup_id = o.startup_id and h.owner_id = o.seller_id
    where o.startup_id = p_startup and o.status = 'open' and o.seller_id <> uid and not private.is_blocked_between(uid, o.seller_id)), '[]'::jsonb);
end $function$;
