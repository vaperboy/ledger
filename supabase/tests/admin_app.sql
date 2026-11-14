-- The Admin app (0044): every call is refused for other players, every change lands in the audit log, gift codes are
-- kept only as salted hashes, and a forced event set shows only on the administrator's own account.
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.boxes(u uuid, k text) returns int language sql as $$ select coalesce((select count from public.gold_box_stock where user_id = u and kind = k), 0) $$;
create function pg_temp.owns(u uuid, c text) returns boolean language sql as $$ select exists (select 1 from public.cosmetic_grants where user_id = u and cosmetic_id = c) $$;
create function pg_temp.audits(act text) returns int language sql as $$ select count(*)::int from public.admin_audit where action = act $$;

create function pg_temp.expect_error(q text, code text) returns void language plpgsql as $$
begin
  execute q;
  raise exception 'expected % but the call worked: %', code, q;
exception when others then
  if sqlerrm not like code || '%' then raise; end if;
end $$;

create function pg_temp.price(c jsonb, k text, i text) returns jsonb language sql as $$
  select e from jsonb_array_elements(c -> 'prices') e where e ->> 'kind' = k and e ->> 'id' = i
$$;
create function pg_temp.offer(c jsonb, k text, i text) returns jsonb language sql as $$
  select e from jsonb_array_elements(c) e where e ->> 'kind' = k and e ->> 'id' = i
$$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'admin', pg_temp.mk_player('Ada Ames');
insert into cast_ids select 'p', pg_temp.mk_player('Pia Player');
insert into cast_ids select 'q', pg_temp.mk_player('Quin Quick');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.admins (user_id) values (pg_temp.id('admin'));

-- A player who is not an administrator is refused every call, and nothing is written.
do $$
declare before int := (select count(*) from public.admin_audit); q uuid := pg_temp.id('q');
begin
  perform pg_temp.as_user(pg_temp.id('p'));
  perform pg_temp.expect_error($q$select public.admin_console()$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_set_price('box', 'cabinet', 5)$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_set_limit('money', 'handful', 9, 'day')$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_create_gift(100, '{}', '{}', 1, null, 'x')$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_find_players('Quin')$q$, 'not_admin');
  perform pg_temp.expect_error(format($q$select public.admin_grant(%L, 100, null, null, 0, 'because')$q$, q), 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_force_event(null)$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_self('gold', 100)$q$, 'not_admin');
  perform pg_temp.expect_error($q$select public.admin_audit_page(null, 10)$q$, 'not_admin');
  if (select count(*) from public.admin_audit) <> before then raise exception 'a refused call was logged as a change'; end if;
  if exists (select 1 from private.store_offer_limits where kind = 'money' and id = 'handful' and cap = 9) then raise exception 'a refused limit was saved'; end if;
  if pg_temp.gold(pg_temp.id('p')) <> 0 or pg_temp.gold(q) <> 0 then raise exception 'a refused call paid gold'; end if;
end $$;

-- Signed-out callers cannot run them at all.
do $$
begin
  if has_function_privilege('anon', 'public.admin_console()', 'execute')
     or has_function_privilege('anon', 'public.admin_self(text, int)', 'execute')
     or has_function_privilege('anon', 'public.admin_grant(uuid, int, text, text, int, text)', 'execute') then
    raise exception 'anon may call an admin function';
  end if;
  if has_function_privilege('authenticated', 'private.admin_prices()', 'execute') then raise exception 'a private helper is callable'; end if;
end $$;

-- Prices: every priced box, bundle, rarity and service is listed with its catalogue price; a change shows as current
-- and overridden, Reset (a null price) goes back, and both are logged.
do $$
declare c jsonb; r jsonb; cat int; slot text;
begin
  perform pg_temp.as_user(pg_temp.id('admin'));
  c := public.admin_console();
  if (select count(*) from jsonb_array_elements(c -> 'prices') e where e ->> 'kind' = 'box') <> (select count(*) from private.store_box_kinds where price > 0) then
    raise exception 'boxes missing from the price list';
  end if;
  if (select count(*) from jsonb_array_elements(c -> 'prices') e where e ->> 'kind' = 'bundle') <> (select count(*) from private.store_box_bundles) then raise exception 'bundles missing'; end if;
  if (select count(*) from jsonb_array_elements(c -> 'prices') e where e ->> 'kind' = 'rarity') <> (select count(*) from private.store_rarity_prices) then raise exception 'rarities missing'; end if;
  if (select count(*) from jsonb_array_elements(c -> 'prices') e where e ->> 'kind' = 'service') <> (select count(*) from private.store_services) then raise exception 'services missing'; end if;
  if pg_temp.price(c, 'box', 'eventElite') is null then raise exception 'event boxes missing'; end if;
  select id into slot from private.store_cosmetics where kind = 'saveSlot' and source = 'store' and price is not null limit 1;
  if slot is not null and pg_temp.price(c, 'item', slot) is null then raise exception 'save slot % missing', slot; end if;
  if exists (select 1 from jsonb_array_elements(c -> 'prices') e where (e ->> 'catalogue') is distinct from (e ->> 'current') or (e ->> 'overridden')::boolean) then
    raise exception 'a fresh catalogue shows a changed price';
  end if;
  if (select count(*) from jsonb_array_elements(c -> 'prices') e where e ->> 'kind' = 'item' and e ->> 'id' in (select id from private.store_shelf(private.era_day())))
     <> (select count(*) from private.store_shelf(private.era_day())) then
    raise exception 'today''s shelf is not in the price list';
  end if;

  cat := (pg_temp.price(c, 'box', 'cabinet') ->> 'catalogue')::int;
  r := public.admin_set_price('box', 'cabinet', cat + 7);
  c := public.admin_console();
  if (pg_temp.price(c, 'box', 'cabinet') ->> 'current')::int <> cat + 7 or not (pg_temp.price(c, 'box', 'cabinet') ->> 'overridden')::boolean
     or (pg_temp.price(c, 'box', 'cabinet') ->> 'catalogue')::int <> cat then
    raise exception 'changed price not shown: %', pg_temp.price(c, 'box', 'cabinet');
  end if;
  perform public.admin_set_price('box', 'cabinet', null);
  c := public.admin_console();
  if (pg_temp.price(c, 'box', 'cabinet') ->> 'current')::int <> cat or (pg_temp.price(c, 'box', 'cabinet') ->> 'overridden')::boolean then raise exception 'reset did not go back'; end if;
  if pg_temp.audits('store_price') < 2 then raise exception 'price changes not logged'; end if;
  if jsonb_array_length(c -> 'audit') < 2 then raise exception 'the console shows no audit log'; end if;
end $$;

-- Purchase limits: a money pack without a limit gets one and players see it; the cap is enforced; it can be removed; the
-- featured bundle keeps its limit; bad values are refused; every change is logged.
do $$
declare r jsonb; s jsonb; feat text; before int := pg_temp.audits('offer_limit'); p uuid := pg_temp.id('p');
begin
  delete from private.store_offer_limits where kind = 'money' and id = 'handful';
  perform pg_temp.as_user(pg_temp.id('admin'));
  if (pg_temp.offer(public.admin_console() -> 'offers', 'money', 'handful') ->> 'cap') is not null then raise exception 'the pack still has a limit'; end if;
  r := public.admin_set_limit('money', 'handful', 1, 'day');
  if (pg_temp.offer(r -> 'offers', 'money', 'handful') ->> 'cap')::int <> 1 then raise exception 'limit not saved: %', r -> 'offers'; end if;
  perform pg_temp.as_user(p);
  perform private.store_credit(p, 5000, 'test', '');
  s := public.store_state();
  if not exists (select 1 from jsonb_array_elements(s -> 'limits') e where e ->> 'id' = 'handful' and (e ->> 'cap')::int = 1) then raise exception 'players do not see the limit'; end if;
  perform public.store_buy('money', 'handful', 'adm-lim-1');
  perform pg_temp.expect_error($q$select public.store_buy('money', 'handful', 'adm-lim-2')$q$, 'offer_limit:day');
  perform pg_temp.as_user(pg_temp.id('admin'));
  r := public.admin_set_limit('money', 'handful', 4, 'week');
  if (select period from private.store_offer_limits where kind = 'money' and id = 'handful') <> 'week' then raise exception 'period not changed'; end if;
  r := public.admin_set_limit('money', 'handful', null, null);
  if exists (select 1 from private.store_offer_limits where kind = 'money' and id = 'handful') then raise exception 'limit not removed'; end if;
  feat := (select id from private.store_offer_limits where featured);
  perform pg_temp.expect_error(format($q$select public.admin_set_limit('bundle', %L, null, null)$q$, feat), 'featured_offer');
  perform pg_temp.expect_error($q$select public.admin_set_limit('bundle', 'cabinetx5', 0, 'day')$q$, 'invalid_value');
  perform pg_temp.expect_error($q$select public.admin_set_limit('bundle', 'cabinetx5', 3, 'month')$q$, 'invalid_value');
  perform pg_temp.expect_error($q$select public.admin_set_limit('money', 'free', 3, 'day')$q$, 'unknown_item');
  perform pg_temp.expect_error($q$select public.admin_set_limit('box', 'cabinet', 3, 'day')$q$, 'unknown_item');
  if pg_temp.audits('offer_limit') <> before + 3 then raise exception 'limit changes not logged: %', pg_temp.audits('offer_limit') - before; end if;
end $$;

-- Gift codes: the plain code comes back once and is nowhere in the database; a player redeems it; the list counts it.
create temp table made (code text, id uuid);
do $$
declare r jsonb; item text; code text; g jsonb; v_id uuid;
begin
  select id into item from private.store_cosmetics where source = 'store' and kind <> 'saveSlot' order by id limit 1;
  perform pg_temp.as_user(pg_temp.id('admin'));
  r := public.admin_create_gift(250, array[item], '{"cabinet": 2}'::jsonb, 3, private.utc_today() + 10, 'Launch thanks');
  code := r ->> 'code';
  v_id := (r ->> 'id')::uuid;
  if code !~ '^LEDGER-[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}$' then raise exception 'odd code %', code; end if;
  insert into made values (code, v_id);
  if exists (select 1 from private.redeem_codes x where row_to_json(x)::text like '%' || replace(replace(code, 'LEDGER-', ''), '-', '') || '%')
     or exists (select 1 from private.gift_codes x where row_to_json(x)::text like '%' || replace(replace(code, 'LEDGER-', ''), '-', '') || '%') then
    raise exception 'the plain code is stored';
  end if;
  if exists (select 1 from public.admin_audit a where a.after_value::text like '%' || code || '%' or a.after_value::text like '%' || replace(code, '-', '') || '%') then
    raise exception 'the plain code is in the audit log';
  end if;
  if (select code_hash from private.redeem_codes where id = v_id)
     <> encode(extensions.digest((select salt from private.redeem_codes where id = v_id) || ':' || upper(replace(code, '-', '')), 'sha256'), 'hex') then
    raise exception 'the stored hash is not the salted hash of the code';
  end if;
  g := (select e from jsonb_array_elements(r -> 'gifts') e where (e ->> 'id')::uuid = v_id);
  if g ->> 'note' <> 'Launch thanks' or g ->> 'hint' <> right(code, 4) or (g ->> 'uses')::int <> 3 or (g ->> 'used')::int <> 0 or (g ->> 'gold')::int <> 250 then
    raise exception 'gift listed wrong: %', g;
  end if;
  if pg_temp.audits('gift_created') <> 1 then raise exception 'gift not logged'; end if;
  perform pg_temp.expect_error($q$select public.admin_create_gift(0, '{}', '{}', 1, null, '')$q$, 'empty_gift');
  perform pg_temp.expect_error($q$select public.admin_create_gift(10, '{}', '{}', 1, private.utc_today() - 1, '')$q$, 'invalid_expiry');
  perform pg_temp.expect_error($q$select public.admin_create_gift(10, array[(select reward_id from private.store_pass_rewards r join private.store_cosmetics c on c.id = r.reward_id limit 1)], '{}', 1, null, '')$q$, 'invalid_gift_item');
  perform pg_temp.expect_error($q$select public.admin_create_gift(10, '{}', '{"nobox": 1}', 1, null, '')$q$, 'invalid_gift_box');
end $$;

do $$
declare r jsonb; code text := (select code from made); v_id uuid := (select id from made); p uuid := pg_temp.id('p'); before int; g jsonb;
begin
  perform pg_temp.as_user(p);
  before := pg_temp.gold(p);
  r := public.redeem_code(lower(code));
  if r ->> 'reason' <> 'granted' or pg_temp.gold(p) <> before + 250 or pg_temp.boxes(p, 'cabinet') < 2 then raise exception 'gift not paid: %', r - 'state'; end if;
  perform pg_temp.as_user(pg_temp.id('admin'));
  g := (select e from jsonb_array_elements(public.admin_console() -> 'gifts') e where (e ->> 'id')::uuid = v_id);
  if (g ->> 'used')::int <> 1 or (g ->> 'redeemed')::int <> 1 then raise exception 'redemptions not counted: %', g; end if;
end $$;

-- Grants: a player is found by code or name and gets gold, an item and boxes, with a reason; everything is logged.
do $$
declare q uuid := pg_temp.id('q'); qc text := (select code from public.profiles where id = pg_temp.id('q')); f jsonb; r jsonb; item text; pass_item text;
begin
  select id into item from private.store_cosmetics where source = 'box' order by id limit 1;
  select reward_id into pass_item from private.store_pass_rewards r join private.store_cosmetics c on c.id = r.reward_id order by r.season, r.tier limit 1;
  perform pg_temp.as_user(pg_temp.id('admin'));
  f := public.admin_find_players(qc);
  if (f -> 0 ->> 'id')::uuid <> q then raise exception 'not found by code: %', f; end if;
  f := public.admin_find_players(replace(lower(qc), '-', ''));
  if (f -> 0 ->> 'id')::uuid <> q then raise exception 'not found by a loose code: %', f; end if;
  f := public.admin_find_players('quin');
  if not exists (select 1 from jsonb_array_elements(f) e where (e ->> 'id')::uuid = q) then raise exception 'not found by name: %', f; end if;
  if jsonb_array_length(public.admin_find_players('%')) <> 0 then raise exception 'a one-letter search lists players'; end if;

  r := public.admin_grant(q, 120, item, 'grand', 2, 'Lost boxes after a bug');
  if pg_temp.gold(q) <> 120 or not pg_temp.owns(q, item) or pg_temp.boxes(q, 'grand') <> 2 or not (r ->> 'itemNew')::boolean then
    raise exception 'grant not paid: %', r;
  end if;
  if pg_temp.audits('player_grant') <> 1 or (select reason from public.admin_audit where action = 'player_grant') <> 'Lost boxes after a bug'
     or (select target from public.admin_audit where action = 'player_grant') <> qc then
    raise exception 'grant not logged';
  end if;
  perform pg_temp.expect_error(format($q$select public.admin_grant(%L, 10, null, null, 0, '')$q$, q), 'reason_required');
  perform pg_temp.expect_error(format($q$select public.admin_grant(%L, 0, null, null, 0, 'nothing')$q$, q), 'empty_gift');
  perform pg_temp.expect_error(format($q$select public.admin_grant(%L, 0, %L, null, 0, 'pass item')$q$, q, pass_item), 'invalid_gift_item');
  perform pg_temp.expect_error(format($q$select public.admin_grant(%L, 0, null, 'cabinet', 500, 'too many')$q$, q), 'invalid_value');
  perform pg_temp.expect_error(format($q$select public.admin_grant(%L, 10, null, null, 0, 'nobody')$q$, gen_random_uuid()), 'unknown_player');
  if pg_temp.gold(q) <> 120 then raise exception 'a refused grant paid'; end if;
end $$;

-- Events: forcing a set shows it on the administrator's own account only; the console shows now, next and forced; going
-- back to the rotation is one call; both are logged.
do $$
declare cur text; other text; n int; s jsonb; e jsonb; v_pos int;
begin
  n := (select count(*) from private.store_event_sets);
  perform pg_temp.as_user(pg_temp.id('admin'));
  e := public.admin_console() -> 'events';
  cur := e ->> 'current';
  if cur is null or e ->> 'next' is null or (e ->> 'nextAt')::double precision <= extract(epoch from now()) or jsonb_array_length(e -> 'sets') <> n then
    raise exception 'events wrong: %', e;
  end if;
  if (e ->> 'forced') is not null then raise exception 'something is forced already'; end if;
  select x.id, x.pos into other, v_pos from private.store_event_sets x where x.id <> cur order by x.pos limit 1;
  e := public.admin_force_event(other);
  if e -> 'events' ->> 'forced' <> other or e -> 'events' ->> 'current' <> cur then raise exception 'force not shown: %', e -> 'events'; end if;
  s := public.store_state() -> 'events';
  if s ->> 'set' <> other or not (s ->> 'forced')::boolean or ((((s ->> 'rotation')::int % n) + n) % n) <> v_pos then raise exception 'admin state not forced: %', s; end if;
  if private.event_box('eventElite') not in (select id from private.store_event_boxes where set_id = other) then raise exception 'forced boxes not rolled from the set'; end if;

  perform pg_temp.as_user(pg_temp.id('p'));
  s := public.store_state() -> 'events';
  if s ->> 'set' <> cur or (s ->> 'forced')::boolean then raise exception 'a player sees the forced set: %', s; end if;

  perform pg_temp.as_user(pg_temp.id('admin'));
  perform pg_temp.expect_error($q$select public.admin_force_event('no-such-set')$q$, 'unknown_item');
  e := public.admin_force_event(null);
  if (e -> 'events' ->> 'forced') is not null or public.store_state() -> 'events' ->> 'set' <> cur then raise exception 'not back to the rotation'; end if;
  if pg_temp.audits('event_force') <> 2 then raise exception 'event changes not logged'; end if;
end $$;

-- Own-account tools: gold, unlock everything, reset the day, reset the shelf, set the level; each logged.
do $$
declare a uuid := pg_temp.id('admin'); before int; r jsonb; shelf_item text; v_day int := private.era_day(); total int;
begin
  perform pg_temp.as_user(a);
  before := pg_temp.gold(a);
  r := public.admin_self('gold', 500);
  if pg_temp.gold(a) <> before + 500 or r -> 'state' is null then raise exception 'gold not added'; end if;
  perform pg_temp.expect_error($q$select public.admin_self('gold', 0)$q$, 'invalid_value');

  r := public.admin_self('unlock_all', null);
  total := (select count(*) from private.store_cosmetics where source <> 'retired');
  if (select count(*) from public.cosmetic_grants where user_id = a) < total then raise exception 'not every cosmetic granted'; end if;

  insert into public.mission_gold (user_id, period_key, mission_id, day, week, gold) values (a, 'd1', 'm1', v_day, v_day / 7, 4);
  insert into public.ad_claims (user_id, claim_id, day, gold) values (a, 'claim-test-1', v_day, 1);
  update public.gold_wallets set streak_day = v_day where user_id = a;
  r := public.admin_self('reset_daily', null);
  if exists (select 1 from public.mission_gold where user_id = a and day = private.era_day()) or exists (select 1 from public.ad_claims where user_id = a and day = private.era_day())
     or (select streak_day from public.gold_wallets where user_id = a) = private.era_day() then
    raise exception 'the day was not reset';
  end if;

  shelf_item := (select s.id from private.store_shelf(v_day) s limit 1);
  r := public.admin_self('reset_shelf', null);
  if shelf_item is not null and pg_temp.owns(a, shelf_item) then raise exception 'shelf item still owned'; end if;
  if shelf_item is not null then
    perform public.store_buy('cosmetic', shelf_item, 'adm-shelf-buy');
    if not pg_temp.owns(a, shelf_item) then raise exception 'shelf item cannot be bought again'; end if;
  end if;

  update public.gold_wallets set level_gold_paid = 40 where user_id = a;
  r := public.admin_self('level', 5);
  if (select level_gold_paid from public.gold_wallets where user_id = a) <> 5 then raise exception 'level not set'; end if;
  perform pg_temp.expect_error($q$select public.admin_self('level', 101)$q$, 'invalid_value');
  perform pg_temp.expect_error($q$select public.admin_self('explode', 1)$q$, 'unknown_action');
  if pg_temp.audits('admin_self') <> 5 then raise exception 'own-account tools not logged: %', pg_temp.audits('admin_self'); end if;

  -- The log page the app reads shows the newest change first.
  if public.admin_audit_page(null, 5) -> 0 ->> 'action' <> 'admin_self' then raise exception 'audit page order wrong'; end if;
end $$;

-- The audit log stays append-only.
do $$
begin
  perform pg_temp.expect_error($q$delete from public.admin_audit$q$, 'audit_is_append_only');
end $$;
