create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

do $$
declare p uuid := pg_temp.mk_player('Mia Mythic'); r jsonb; i int; hits int := 0; seen text[] := '{}'; wid text;
begin
  if (select count(*) from private.mythic_wallpapers) <> 6 then raise exception 'six wallpapers expected'; end if;
  if exists (select 1 from private.mythic_wallpapers where id !~ '^screen\.mythic\.[a-z]+$') then raise exception 'bad wallpaper id'; end if;
  if (select weight from private.mythic_settings) <> 50 or (select enabled from private.mythic_settings) then raise exception 'defaults must be 0.5 percent and off'; end if;

  update private.mythic_settings set weight = 10000;
  for i in 1..200 loop
    if private.mythic_pick(p, 'elite') is not null then raise exception 'dropped while disabled'; end if;
  end loop;

  update private.mythic_settings set enabled = true;
  r := private.box_pick(p, 'elite', false);
  if r -> 'content' ->> 'id' not like 'screen.mythic.%' or r ->> 'rarity' <> 'legendary' then raise exception 'elite did not give a wallpaper: %', r; end if;
  for i in 1..60 loop
    if private.box_pick(p, 'elite', true) -> 'content' ->> 'id' not like 'screen.mythic.%' then raise exception 'guaranteed elite skipped the wallpaper'; end if;
  end loop;
  foreach wid in array array['cabinet', 'grand', 'free', 'cardElite', 'eventElite', 'eventBasic', 'eventPremium'] loop
    for i in 1..30 loop
      r := private.box_pick(p, wid, false);
      if r -> 'content' ->> 'id' like 'screen.mythic.%' then raise exception 'wallpaper from %', wid; end if;
    end loop;
  end loop;

  for i in 1..6 loop
    r := private.mythic_pick(p, 'elite');
    if r is null then raise exception 'ran out too early at %', i; end if;
    wid := r -> 'content' ->> 'id';
    if wid = any (seen) then raise exception 'owned wallpaper dropped again: %', wid; end if;
    seen := seen || wid;
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (p, wid, 'box');
  end loop;
  if private.mythic_pick(p, 'elite') is not null then raise exception 'dropped with all six owned'; end if;
  r := private.box_pick(p, 'elite', false);
  if r -> 'content' ->> 'id' like 'screen.mythic.%' then raise exception 'fell back to an owned wallpaper'; end if;

  update private.mythic_settings set weight = 50;
  delete from public.cosmetic_grants where user_id = p;
  for i in 1..20000 loop
    if private.mythic_pick(p, 'elite') is not null then hits := hits + 1; end if;
  end loop;
  if hits < 50 or hits > 160 then raise exception 'rate off: % of 20000 (expected about 100)', hits; end if;
  if (select sum(weight) from private.store_box_rows where kind = 'elite') <> 10000 then raise exception 'elite table changed'; end if;
end $$;
