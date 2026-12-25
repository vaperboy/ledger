alter table private.computer_players drop constraint computer_players_cp_key_check, drop constraint computer_players_slot_check;
alter table private.computer_players add constraint computer_players_cp_key_check check (cp_key ~ '^cp-[A-Z]{2}-([1-9]|[12][0-9])$'),
  add constraint computer_players_slot_check check (slot between 0 and 28);
alter table private.computer_players add column resident boolean not null default false;

insert into public.city_rules (key, value) values
  ('townPerCountry', 24),
  ('townWeeklyAllowance', 20000),
  ('townCashCeiling', 200000),
  ('townPlayerWeekCap', 30000),
  ('townJobWaitHours', 12),
  ('townRentWaitHours', 24)
on conflict (key) do nothing;

create function private.town_region(cc text) returns text language sql immutable set search_path = '' as $$
  select case
    when cc in ('NO', 'SE', 'DK', 'FI', 'IS') then 'north'
    when cc in ('UK', 'GB', 'IE', 'US', 'CA', 'AU', 'NZ', 'ZA') then 'english'
    when cc in ('DE', 'AT', 'CH', 'NL', 'BE') then 'central'
    when cc in ('FR', 'ES', 'IT', 'PT', 'BR', 'MX') then 'south'
    else cc end;
$$;

create function private.town_name(p_key text, p_cc text) returns text language plpgsql stable security definer set search_path = '' as $$
declare firsts text[]; lasts text[]; nm text; k int := 0;
begin
  select array_agg(distinct first_name order by first_name), array_agg(distinct last_name order by last_name) into firsts, lasts
    from private.computer_player_seed where private.town_region(country_code) = private.town_region(p_cc);
  if firsts is null then
    select array_agg(distinct first_name order by first_name), array_agg(distinct last_name order by last_name) into firsts, lasts from private.computer_player_seed;
  end if;
  loop
    nm := private.bot_handle(firsts[1 + private.city_hash(p_key || ':f' || k) % cardinality(firsts)], lasts[1 + private.city_hash(p_key || ':l' || k) % cardinality(lasts)], p_key || ':' || k);
    exit when private.bot_name_free(nm) or k > 60;
    k := k + 1;
  end loop;
  if not private.bot_name_free(nm) then nm := 'Player ' || upper(substr(md5(p_key), 1, 4)); end if;
  return nm;
end $$;

create function private.town_create(p_cc text, p_slot int) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := gen_random_uuid(); k text := 'cp-' || p_cc || '-' || (p_slot + 1); nm text; h bigint; days int;
        outfits text[] := array['shirt', 'blazer', 'denim', 'flannel', 'bomber', 'cableknit', 'charcoal', 'camel', 'clerk', 'courier', 'aviator', 'chalkstripe', 'evening'];
begin
  h := private.city_hash(k);
  nm := private.town_name(k, p_cc);
  days := 30 + h % 150;
  insert into auth.users (id, aud, role, banned_until, created_at, updated_at) values (uid, 'authenticated', 'authenticated', 'infinity', now(), now());
  insert into public.profiles (id, display_name, avatar_colour, country_code, level, privacy, game_week, trades_completed, created_at, adult_confirmed)
    values (uid, nm, h % 8, p_cc, 1 + days * 3 / 14, 'public', days * 3, 0, now() - make_interval(days => days), true);
  perform private.bot_dress(uid, nm);
  update public.profiles set avatar_look = (h % 16)::text || ',' || ((h / 16) % 8)::text || ',' || ((h / 128) % 8)::text || ',' || outfits[1 + (h / 1024) % cardinality(outfits)]
   where id = uid and avatar_look is null;
  insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash, resident) values (uid, k, p_cc, p_slot, (h % 1000) / 1000.0, 0, true);
  perform private.town_grant(uid);
  return uid;
end $$;

create function private.town_seed() returns int language plpgsql security definer set search_path = '' as $$
declare c record; s int; n int := 0;
begin
  perform pg_advisory_xact_lock(hashtextextended('town_seed', 0));
  for c in select distinct country_code from private.computer_players where not resident order by country_code loop
    for s in 2 .. private.city_num('townPerCountry')::int - 1 loop
      if not exists (select 1 from private.computer_players where country_code = c.country_code and slot = s) then
        perform private.town_create(c.country_code, s);
        n := n + 1;
      end if;
    end loop;
  end loop;
  return n;
end $$;

create or replace function private.cp_run_all(p_force boolean default false) returns int language plpgsql security definer set search_path = '' as $$
declare c record; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_role text := current_setting('request.jwt.claim.role', true);
begin
  for c in select user_id from private.computer_players
            where not resident and not paused and (p_force or last_run_at is null or last_run_at < now() - interval '6 days 12 hours') order by cp_key loop
    begin
      perform private.cp_run(c.user_id);
      n := n + 1;
    exception when others then
      raise warning 'computer player % failed: %', c.user_id, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claim.role', coalesce(was_role, ''), true);
  return n;
end $$;

revoke all on function private.town_region(text), private.town_name(text, text), private.town_create(text, int), private.town_seed(), private.cp_run_all(boolean) from public, anon, authenticated;

create or replace function private.city_fill_one(cc text, p_city text) returns int language plpgsql security definer set search_path = '' as $$
declare a int; open_places int; real_count int; fake_count int; target int; bots uuid[]; spot public.city_places; bot uuid; trade_row public.city_trades; company text; gone record; n int := 0; state_count int; counts jsonb;
begin
  select array_agg(user_id order by user_id) into bots from private.computer_players c where exists (select 1 from public.profiles p where p.id = c.user_id and p.deleted_at is null);
  if bots is null then return 0; end if;
  select coalesce(jsonb_object_agg(x.trade, x.n), '{}'::jsonb) into counts from (
    select c.trade, count(*) as n from private.city_fake k join public.city_places q on q.id = k.place_id join public.city_holds h on h.place_id = k.place_id
      join public.companies_public c on c.owner_id = h.owner_id and c.company_key = k.company_key
     where q.country_code = cc and q.city_id = p_city group by c.trade) x;
  for a in select area from public.city_area_kinds order by area loop
    perform private.city_open(cc, p_city, a);
    open_places := private.city_open_places(cc, p_city, a);
    select count(*) filter (where f.place_id is null), count(f.place_id) into real_count, fake_count
      from public.city_holds h join public.city_places p on p.id = h.place_id left join private.city_fake f on f.place_id = h.place_id
     where p.country_code = cc and p.city_id = p_city and p.area = a;
    state_count := private.city_state_places(cc, p_city, a);
    target := greatest(0, open_places * private.city_num('botFillPercent')::int / 100 - state_count - real_count);
    if fake_count > target then
      for gone in select h.place_id, h.owner_id, f.company_key from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id
                   where p.country_code = cc and p.city_id = p_city and p.area = a order by private.city_hash(h.place_id), h.place_id limit fake_count - target loop
        delete from public.city_holds where place_id = gone.place_id;
        delete from public.companies_public where owner_id = gone.owner_id and company_key = gone.company_key;
      end loop;
    elsif fake_count < target then
      for spot in select p.* from public.city_places p where p.country_code = cc and p.city_id = p_city and p.area = a and p.role = 'firm' and p.block < open_places / private.city_num('lotsPerBlock')::int
                     and exists (select 1 from public.city_trades t where t.use = any (p.uses) and private.city_place_refusal(p, t.category) is null)
                     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by private.city_hash(p.id), p.id collate "C" limit target - fake_count loop
        bot := bots[1 + private.city_hash(spot.id) % cardinality(bots)];
        select t.* into trade_row from public.city_trades t where t.use = any (spot.uses) and private.city_place_refusal(spot, t.category) is null
         order by not private.city_fits(t, spot), coalesce((counts ->> t.name)::int, 0), private.city_hash(spot.id || t.trade), t.trade collate "C" limit 1;
        company := 'city.' || private.city_hash(spot.id);
        insert into public.companies_public (owner_id, company_key, name, trade, city, country)
          values (bot, company, left(split_part(private.display_name(bot), ' ', 1) || ' ' || trade_row.name, 40), trade_row.name,
            (select name from public.city_cities where country_code = cc and city_id = p_city), cc)
          on conflict (owner_id, company_key) do nothing;
        perform private.city_take_lease(bot, spot, company);
        insert into private.city_fake (place_id, company_key) values (spot.id, company);
        counts := jsonb_set(counts, array[trade_row.name], to_jsonb(coalesce((counts ->> trade_row.name)::int, 0) + 1));
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end $$;
