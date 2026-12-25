alter table public.friend_race_scores add column start_week int, add column end_week int;
alter table public.friend_goal_units add column start_week int, add column end_week int;

create function private.friend_weeks_stamp() returns trigger language plpgsql security definer set search_path = '' as $$
declare played int;
begin
  if new.week < private.friend_week() then return new; end if;
  select game_week into played from public.player_accounts where owner_id = new.user_id;
  if played is null then return new; end if;
  if tg_op = 'UPDATE' then new.start_week := old.start_week; end if;
  new.start_week := coalesce(new.start_week, played);
  new.end_week := played;
  return new;
end $$;
create trigger friend_race_weeks before insert or update on public.friend_race_scores for each row execute function private.friend_weeks_stamp();
create trigger friend_goal_weeks before insert or update on public.friend_goal_units for each row execute function private.friend_weeks_stamp();

create function private.race_average(growth numeric, start_week int, end_week int) returns numeric language sql immutable set search_path = '' as $$
  select round(growth / greatest(1, coalesce(end_week - start_week, 1)), 4);
$$;
create function private.units_average(units numeric, start_week int, end_week int) returns numeric language sql immutable set search_path = '' as $$
  select round(units / greatest(1, coalesce(end_week - start_week + 1, 1)));
$$;
revoke all on function private.friend_weeks_stamp(), private.race_average(numeric, int, int), private.units_average(numeric, int, int) from public, anon, authenticated;

create function private.rewrite(fn text, pairs text[]) returns void language plpgsql set search_path = '' as $$
declare def text; i int := 1;
begin
  select pg_get_functiondef(p.oid) into strict def from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname || '.' || p.proname = fn;
  while i < array_length(pairs, 1) loop
    if position(pairs[i] in def) = 0 then raise exception '% has changed: %', fn, pairs[i]; end if;
    def := replace(def, pairs[i], pairs[i + 1]);
    i := i + 2;
  end loop;
  execute def;
end $$;

select private.rewrite('public.read_race', array[
  '''growth'', s.growth) order by s.growth desc', '''growth'', private.race_average(s.growth, s.start_week, s.end_week)) order by private.race_average(s.growth, s.start_week, s.end_week) desc']);
select private.rewrite('public.read_goal_units', array['coalesce(u.units, 0)', 'coalesce(private.units_average(u.units, u.start_week, u.end_week), 0)']);
select private.rewrite('public.claim_friend_goal', array[
  'select coalesce(units, 0) into mine', 'select coalesce(private.units_average(units, start_week, end_week), 0) into mine',
  'coalesce(sum(u.units), 0), count(*)', 'coalesce(sum(private.units_average(u.units, u.start_week, u.end_week)), 0), count(*)']);
select private.rewrite('public.claim_race_gold', array[
  'select growth into mine', 'select private.race_average(growth, start_week, end_week) into mine',
  'select s.user_id, s.growth,', 'select s.user_id, private.race_average(s.growth, s.start_week, s.end_week) as growth,']);
select private.rewrite('private.challenge_score', array[
  'select s.growth from', 'select private.race_average(s.growth, s.start_week, s.end_week) from',
  'select u.units from', 'select private.units_average(u.units, u.start_week, u.end_week) from']);

drop function private.rewrite(text, text[]);
