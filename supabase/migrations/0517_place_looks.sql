create table private.place_looks (
  place_id text primary key references public.city_holds (place_id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  look jsonb not null check (jsonb_typeof(look) = 'object'),
  updated_at timestamptz not null default now()
);
create index place_looks_owner on private.place_looks (owner_id);
alter table private.place_looks enable row level security;
revoke all on private.place_looks from public, anon, authenticated;

create function public.city_look(p_place text, p_look jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.city_holds h where h.place_id = p_place and h.owner_id = uid) then raise exception 'not_owned' using errcode = 'P0001'; end if;
  if p_look is null or p_look = '{}'::jsonb then
    delete from private.place_looks where place_id = p_place;
    return;
  end if;
  if jsonb_typeof(p_look) <> 'object' or (select count(*) from jsonb_object_keys(p_look)) > 20
     or exists (select 1 from jsonb_each(p_look) e where e.key !~ '^[A-Za-z]{1,32}$' or jsonb_typeof(e.value) <> 'string' or (e.value #>> '{}') !~ '^[A-Za-z0-9._-]{1,64}$') then
    raise exception 'invalid_look' using errcode = 'P0001';
  end if;
  insert into private.place_looks (place_id, owner_id, look) values (p_place, uid, p_look)
    on conflict (place_id) do update set owner_id = excluded.owner_id, look = excluded.look, updated_at = now();
end $$;
revoke execute on function public.city_look(text, jsonb) from public, anon, authenticated;
grant execute on function public.city_look(text, jsonb) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('city_look', 30, 600, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.city_browse(text, text, int)'::regprocedure); a text := $a$'style', h.style_id)$a$;
begin
  if position(a in def) = 0 then raise exception 'city_browse changed'; end if;
  execute replace(def, a, $a$'style', h.style_id, 'floors', p.floors, 'floorM2', p.floor_m2,
        'joined', (select l.joined from private.building_layouts l where l.place_id = h.place_id),
        'look', (select k.look from private.place_looks k where k.place_id = h.place_id and k.owner_id = h.owner_id))$a$);

  def := pg_get_functiondef('public.export_my_data()'::regprocedure);
  a := $a$'pushPlanned', $a$;
  if position(a in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, a, $a$'cityLooks', private.acct_rows('select * from private.place_looks where owner_id = $1', uid), $a$ || a);
end $$;
