\ir fixtures/market.sql
\ir fixtures/town.sql

do $$
declare n int; bad int;
begin
  if private.town_seed() <> 0 then raise exception 'townsfolk without a seeded world'; end if;
  perform private.cp_seed_world();
  n := private.town_seed();
  if n <> 23 * 22 then raise exception 'expected 506 townsfolk, got %', n; end if;
  if private.town_seed() <> 0 then raise exception 'seeding twice must add nothing'; end if;
  if (select count(distinct display_name) from public.profiles p join private.computer_players c on c.user_id = p.id) <> 552 then raise exception 'names repeat'; end if;
  select count(*) into bad from private.computer_players c join public.profiles p on p.id = c.user_id
   where c.resident and (p.avatar_look is null or p.is_bot or p.last_seen_at is not null or p.display_name ~* 'cp-|bot|computer|town');
  if bad <> 0 then raise exception '% townsfolk do not look like players', bad; end if;
  if (select count(*) from private.computer_players c join public.leaderboard_entries e on e.user_id = c.user_id where c.resident) <> 506 then raise exception 'townsfolk must be ranked'; end if;
  update public.player_market_rules set value = 1 where key = 'holdings.enforce';
  if private.cp_run_all(true) <> 46 then raise exception 'only the traders run the goods market'; end if;
end $$;

do $$
declare owners int;
begin
  perform private.city_is_open('NO', 'oslo');
  perform private.city_fill_one('NO', 'oslo');
  select count(distinct h.owner_id) into owners from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id where p.country_code = 'NO';
  if owners < 5 then raise exception 'the city is held by too few: %', owners; end if;
  if exists (select 1 from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id where p.starter) then raise exception 'a starter place was taken'; end if;
  perform private.city_jobs();
end $$;
