create table private.mythic_wallpapers (
  id text primary key,
  position int not null unique
);
insert into private.mythic_wallpapers (id, position) values
  ('screen.mythic.oslo', 1),
  ('screen.mythic.tokyo', 2),
  ('screen.mythic.manhattan', 3),
  ('screen.mythic.dubai', 4),
  ('screen.mythic.monaco', 5),
  ('screen.mythic.swiss', 6);

create table private.mythic_settings (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  weight int not null default 50 check (weight between 0 and 10000),
  kinds text[] not null default array['elite']
);
insert into private.mythic_settings default values;

revoke all on private.mythic_wallpapers, private.mythic_settings from public, anon, authenticated;

alter function private.box_pick(uuid, text, boolean) rename to box_pick_base;

create or replace function private.mythic_pick(uid uuid, p_kind text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare s private.mythic_settings; total int; chosen text;
begin
  select * into s from private.mythic_settings;
  if not s.enabled or not (p_kind = any (s.kinds)) then return null; end if;
  select coalesce(sum(weight), 0) into total from private.store_box_rows where kind = p_kind;
  if total = 0 or random() * total >= s.weight then return null; end if;
  select w.id into chosen from private.mythic_wallpapers w
   where not exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = w.id)
   order by random() limit 1;
  if chosen is null then return null; end if;
  return jsonb_build_object('rarity', 'legendary', 'content', jsonb_build_object('type', 'cosmetic', 'id', chosen));
end $$;

create or replace function private.box_pick(uid uuid, p_kind text, p_guaranteed boolean) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
begin
  return coalesce(private.mythic_pick(uid, p_kind), private.box_pick_base(uid, p_kind, p_guaranteed));
end $$;

revoke execute on function private.box_pick_base(uuid, text, boolean), private.mythic_pick(uuid, text), private.box_pick(uuid, text, boolean)
  from public, anon, authenticated;
