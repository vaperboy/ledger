do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.road_places(text, text, text, text)'::regprocedure);
  a := 'and not exists (select 1 from private.city_centres c where c.place_id = p.id)';
  if position(a in def) = 0 then raise exception 'road_places changed'; end if;
  execute replace(def, a, a || '
     and not exists (select 1 from private.city_ventures v where v.place_id = p.id and v.status in (''open'', ''building'', ''built''))');
end $$;

create function private.venture_road_guard() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from private.road_takings t where t.place_id = new.place_id and t.status in ('offered', 'accepted', 'sued')) then
    raise exception 'road_taking' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function private.venture_road_guard() from public, anon, authenticated;
create trigger venture_road_guard before insert on private.city_ventures for each row execute function private.venture_road_guard();
