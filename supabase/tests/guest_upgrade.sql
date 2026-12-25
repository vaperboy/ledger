create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now(), 'NO', now());
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  return u;
end $$;
create function pg_temp.sync(wk int, cash numeric) returns jsonb language sql as $$
  select public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0));
$$;
create function pg_temp.pack(wk int, body text) returns text language sql as $$
  select E'ledger-save-1\n' || jsonb_build_object('updatedAt', '2026-12-24T10:00:00Z', 'week', wk, 'title', 'Harbour Cafe', 'day', 3, 'netWorth', 900000000, 'countryCode', 'NO', 'company', 'Harbour Cafe', 'player', 'Alex')::text
    || E'\n' || translate(encode(convert_to(rpad(body, 40, '.'), 'UTF8'), 'base64'), E'\n', '');
$$;
create function pg_temp.worth(u uuid) returns numeric language sql as $$ select private.money_balance(u) $$;
create function pg_temp.fails(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute stmt; exception when others then msg := sqlerrm; end;
  if msg is null or msg not like code || '%' then raise exception 'expected % but got %: %', code, coalesce(msg, 'nothing'), stmt; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Gus Guest'); r jsonb; cash numeric; again numeric; week numeric := 20000 + 0.015 * 190000;
begin
  perform public.save_game(0, pg_temp.pack(4, 'guest'), null, true);
  if coalesce(pg_temp.worth(u), 0) <> 0 then raise exception 'uploading the saved game must not pay money: %', pg_temp.worth(u); end if;
  r := pg_temp.sync(4, 9000000000000);
  cash := (r ->> 'cash')::numeric;
  if not (r ->> 'limited')::boolean then raise exception 'invented cash must be cut: %', r; end if;
  if cash < 190000 or cash > 190000 + 4 * week + 1 then raise exception 'a guest of four weeks brings the start cash and at most four weeks: %', cash; end if;
  if cash <> pg_temp.worth(u) then raise exception 'the answer must be the server balance'; end if;
  week := 20000 + 0.015 * cash;
  again := (pg_temp.sync(4, 9000000000000) ->> 'cash')::numeric;
  if exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'player_accounts' and c.column_name = 'week_room') then week := -1; end if;
  if again > cash + week + 1 then raise exception 'the same upload paid again: % then %', cash, again; end if;
  cash := pg_temp.worth(u);
  for i in 1..5 loop perform public.save_game(0, pg_temp.pack(4, 'guest'), null, true); end loop;
  if pg_temp.worth(u) <> cash then raise exception 'sending the saved game again must not pay'; end if;
end $$;

do $$
declare u uuid; r jsonb; before numeric; weeks int; most numeric; started int;
begin
  if not exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'player_accounts' and c.column_name = 'week_room') then return; end if;
  weeks := private.pm_num('week.per_day')::int;
  most := 190000 + weeks * (20000 + 0.015 * 190000);
  foreach started in array array[2000, 100000] loop
    u := pg_temp.mk('Ada ' || started);
    perform public.save_game(0, pg_temp.pack(started, 'long guest game'), null, true);
    if coalesce(pg_temp.worth(u), 0) <> 0 then raise exception 'uploading a long game must not pay money'; end if;
    r := pg_temp.sync(started, 9000000000000);
    if not (r ->> 'accepted')::boolean or not (r ->> 'limited')::boolean then raise exception 'a first upgrade at week % must be accepted and capped: %', started, r; end if;
    before := pg_temp.worth(u);
    if before <= 190000 or before > most + 1 then raise exception 'week % brings at most one real day of weeks: % of %', started, before, most; end if;
    if (select a.game_week from public.player_accounts a where a.owner_id = u) <> started then raise exception 'the account must stand at the week of the game'; end if;
    perform pg_temp.sync(started, 9000000000000);
    if started < 100000 then perform pg_temp.sync(started + 1, 9000000000000); end if;
    if pg_temp.worth(u) <> before then raise exception 'the same real day paid again: % then %', before, pg_temp.worth(u); end if;
    if (select count(*) from public.money_entries e join public.money_accounts m on m.id = e.account_id where m.owner_id = u and e.kind = 'start_cash') <> 1 then raise exception 'the start cash is paid once'; end if;
  end loop;
  u := pg_temp.mk('Jo Jump');
  perform pg_temp.sync(2000, 9000000000000);
  before := pg_temp.worth(u);
  perform pg_temp.fails('select pg_temp.sync(3041, 9000000000000)', 'implausible_week');
  if pg_temp.worth(u) <> before or (select a.game_week from public.player_accounts a where a.owner_id = u) <> 2000 then raise exception 'a refused later jump must change nothing'; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Tia Twice'); r jsonb; cash numeric;
begin
  perform public.save_game(0, pg_temp.pack(30, 'account'), null, true);
  perform pg_temp.sync(30, 500000);
  cash := pg_temp.worth(u);
  perform pg_temp.fails(format('select public.save_game(0, %L, null)', pg_temp.pack(31, 'second guest')), 'save_conflict');
  perform pg_temp.fails(format('select public.save_game(0, %L, null, true)', pg_temp.pack(6, 'second guest')), 'save_older');
  perform public.reset_save_slot(0);
  perform public.save_game(0, pg_temp.pack(6, 'second guest'), null, true);
  r := pg_temp.sync(6, 9000000000000);
  if not coalesce((r ->> 'stale')::boolean, false) or pg_temp.worth(u) <> cash then raise exception 'a second guest game on the same account paid again: % %', r, pg_temp.worth(u) - cash; end if;
  if (select count(*) from public.money_entries e join public.money_accounts m on m.id = e.account_id where m.owner_id = u and e.kind = 'start_cash') <> 1 then raise exception 'the start cash is paid once'; end if;
end $$;

do $$
declare u uuid := pg_temp.mk('Nia Nolink');
begin
  update private.store_flags set enabled = true where key = 'gate_apple';
  perform pg_temp.fails(format('select private.online_gate_check(%L, ''sync_player_account'')', u), 'apple_required');
  perform pg_temp.fails(format('select private.online_gate_check(%L, ''run_once'')', u), 'apple_required');
end $$;
