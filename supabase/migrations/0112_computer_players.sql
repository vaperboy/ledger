create table private.computer_players (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  cp_key text not null unique check (cp_key ~ '^cp-[A-Z]{2}-[12]$'),
  country_code text not null references public.player_market_countries (code),
  slot int not null check (slot in (0, 1)),
  boldness numeric(4, 3) not null check (boldness between 0 and 1),
  cash numeric(20, 2) not null,
  last_run_at timestamptz,
  runs int not null default 0,
  unique (country_code, slot)
);
create table private.computer_player_assets (
  user_id uuid not null references private.computer_players (user_id) on delete cascade,
  kind text not null check (kind in ('equipment', 'vehicle', 'building')),
  item_id bigint not null,
  model text not null,
  age_years numeric(5, 2) not null default 0,
  title text not null default '',
  city text not null default '',
  value numeric(18, 2) not null,
  primary key (user_id, kind, item_id)
);
revoke all on private.computer_players, private.computer_player_assets from public, anon, authenticated;

create function private.cp_good_id(g text) returns bigint language sql stable security definer set search_path = '' as $$
  select 1000000 + count(*) from (select distinct d.good from private.computer_player_demand d) x where x.good < g;
$$;

create function private.cp_cover_weeks(b numeric) returns int language sql immutable set search_path = '' as $$ select 2 + round(b * 4)::int; $$;
create function private.cp_nudge(b numeric) returns numeric language sql immutable set search_path = '' as $$ select 0.03 - 0.06 * b; $$;
create function private.cp_undercut_share(b numeric) returns numeric language sql immutable set search_path = '' as $$ select 0.02 + 0.06 * b; $$;
create function private.cp_restock_ceiling(b numeric) returns numeric language sql immutable set search_path = '' as $$ select 0.9 + 0.09 * b; $$;
create function private.cp_reserve_share(b numeric) returns numeric language sql immutable set search_path = '' as $$ select 0.3 - 0.2 * b; $$;
create function private.cp_jitter(seed text) returns numeric language sql immutable set search_path = '' as $$
  select ((abs(hashtextextended(seed, 0)) % 2001) / 1000.0 - 1) * 0.01;
$$;

create function private.cp_clamp(price numeric, ref numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select round(least(ref * private.pm_num('band.high') * 0.99, greatest(ref * private.pm_num('band.low') * 1.01, price)), 2);
$$;
create function private.cp_fair(ref numeric, b numeric, jit numeric default 0) returns numeric language sql stable security definer set search_path = '' as $$
  select private.cp_clamp(ref * (1 + private.cp_nudge(b) + jit), ref);
$$;
create function private.cp_undercut(ref numeric, rival numeric, b numeric, jit numeric default 0) returns numeric language sql stable security definer set search_path = '' as $$
  select private.cp_clamp(least(private.cp_fair(ref, b, jit), coalesce(rival, ref) * (1 - private.cp_undercut_share(b))), ref);
$$;
create function private.cp_nudged(value numeric, ref numeric, b numeric, jit numeric default 0) returns numeric language sql stable security definer set search_path = '' as $$
  select private.cp_clamp(value * (1 + private.cp_nudge(b) + jit), ref);
$$;

create function private.cp_used_value(model text, cc text, age numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select private.pm_reference_server(cc, 'model:' || model, age);
$$;

create function private.cp_sync_holdings(p_cp uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c private.computer_players; stock_value numeric; asset_value numeric; cur text; gw int;
begin
  select * into c from private.computer_players where user_id = p_cp;
  select currency into cur from public.player_market_countries where code = c.country_code;
  delete from public.player_holdings where owner_id = p_cp and kind <> 'stockLot';
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value)
    select p_cp, a.kind, a.item_id, 1, a.value from private.computer_player_assets a where a.user_id = p_cp;
  select coalesce(sum(h.quantity * private.pm_reference_server(c.country_code, 'good:' || h.good)), 0) into stock_value from public.player_holdings h where h.owner_id = p_cp and h.kind = 'stockLot';
  select coalesce(sum(a.value), 0) into asset_value from private.computer_player_assets a where a.user_id = p_cp;
  gw := least(100000, (extract(epoch from now() - (select created_at from public.profiles where id = p_cp)) / 604800)::int);
  insert into public.player_accounts (owner_id, currency, cash, net_worth, game_week, updated_at)
    values (p_cp, cur, round(least(c.cash, 10000000000000), 2), round(least(c.cash + stock_value + asset_value, 10000000000000), 2), gw, clock_timestamp())
    on conflict (owner_id) do update set cash = excluded.cash, net_worth = excluded.net_worth, game_week = excluded.game_week, updated_at = excluded.updated_at;
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week)
    values (p_cp, round(least(c.cash + stock_value + asset_value, 10000000000000), 2), 0, gw)
    on conflict (user_id) do update set net_worth = excluded.net_worth, game_week = excluded.game_week, updated_at = now();
end $$;

create function private.cp_seed_holdings(p_cp uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c private.computer_players; s private.computer_player_seed_assets; d record; target int; stock_value numeric := 0; ref numeric; v numeric; ci numeric;
begin
  select * into c from private.computer_players where user_id = p_cp;
  select cost_index into ci from private.computer_player_countries where country_code = c.country_code;
  delete from public.player_holdings where owner_id = p_cp;
  delete from private.computer_player_assets where user_id = p_cp;
  for d in select * from private.computer_player_demand where country_code = c.country_code order by good loop
    target := d.weekly_demand * private.cp_cover_weeks(c.boldness);
    ref := private.pm_reference_server(c.country_code, 'good:' || d.good);
    insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (p_cp, 'stockLot', private.cp_good_id(d.good), d.good, target, round(target * ref * 0.8, 2));
    stock_value := stock_value + target * round(ref * 0.8, 2);
  end loop;
  for s in select * from private.computer_player_seed_assets where cp_key = c.cp_key order by kind, item_id loop
    if s.kind = 'building' then v := s.value_base;
    else v := private.cp_used_value(s.model, c.country_code, s.age_years); end if;
    insert into private.computer_player_assets (user_id, kind, item_id, model, age_years, title, city, value) values (p_cp, s.kind, s.item_id, s.model, s.age_years, s.title, s.city, v);
  end loop;
  update private.computer_players set cash = round(4000000 * ci + stock_value * 0.5, 2), last_run_at = null, runs = 0 where user_id = p_cp;
  perform private.cp_sync_holdings(p_cp);
end $$;

create function private.cp_create(p_key text) returns uuid language plpgsql security definer set search_path = '' as $$
declare s private.computer_player_seed; uid uuid := gen_random_uuid(); nm text; k int := 0; days int; level int;
begin
  select * into s from private.computer_player_seed where cp_key = p_key;
  if not found then raise exception 'unknown_computer_player'; end if;
  loop
    nm := private.bot_handle(s.first_name, s.last_name, p_key || ':' || k);
    exit when private.bot_name_free(nm) or k > 60;
    k := k + 1;
  end loop;
  if not private.bot_name_free(nm) then nm := 'Player ' || upper(substr(md5(p_key), 1, 4)); end if;
  days := 20 + abs(hashtext(p_key)) % 160;
  level := 1 + days * 3 / 14;
  insert into auth.users (id, aud, role, banned_until, created_at, updated_at) values (uid, 'authenticated', 'authenticated', 'infinity', now(), now());
  insert into public.profiles (id, display_name, avatar_colour, country_code, level, privacy, game_week, trades_completed, created_at, adult_confirmed, last_seen_at)
    values (uid, nm, abs(hashtext(p_key || 'c')) % 8, s.country_code, level, 'public', days * 3, days * 2, now() - make_interval(days => days), true, now());
  perform private.bot_dress(uid, nm);
  insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash) values (uid, p_key, s.country_code, s.slot, s.boldness, 0);
  perform private.cp_seed_holdings(uid);
  return uid;
end $$;

create function private.cp_seed_world() returns int language plpgsql security definer set search_path = '' as $$
declare s record; n int := 0;
begin
  for s in select cp_key from private.computer_player_seed order by cp_key loop
    if not exists (select 1 from private.computer_players where cp_key = s.cp_key) then
      perform private.cp_create(s.cp_key);
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

revoke all on function private.cp_good_id(text), private.cp_cover_weeks(numeric), private.cp_nudge(numeric), private.cp_undercut_share(numeric), private.cp_restock_ceiling(numeric),
  private.cp_reserve_share(numeric), private.cp_jitter(text), private.cp_clamp(numeric, numeric), private.cp_fair(numeric, numeric, numeric), private.cp_undercut(numeric, numeric, numeric, numeric),
  private.cp_nudged(numeric, numeric, numeric, numeric), private.cp_used_value(text, text, numeric), private.cp_sync_holdings(uuid), private.cp_seed_holdings(uuid),
  private.cp_create(text), private.cp_seed_world() from public, anon, authenticated;
