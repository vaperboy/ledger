create table public.help_ranks (
  day date not null,
  player_id uuid not null references public.profiles (id) on delete cascade,
  place int not null check (place > 0),
  primary key (day, player_id)
);
create index help_ranks_player on public.help_ranks (player_id, day);
alter table public.help_ranks enable row level security;
revoke all on public.help_ranks from anon, authenticated;

create function private.help_places() returns table (player_id uuid, place int) language sql stable security definer set search_path = '' as $$
  select t.helper_id, (rank() over (order by t.points desc))::int
    from private.help_totals() t join public.profiles p on p.id = t.helper_id and p.deleted_at is null;
$$;

create function private.help_snapshot() returns void language plpgsql security definer set search_path = '' as $$
declare today date := (now() at time zone 'utc')::date;
begin
  if exists (select 1 from public.help_ranks where day = today) then return; end if;
  insert into public.help_ranks (day, player_id, place) select today, h.player_id, h.place from private.help_places() h on conflict do nothing;
  delete from public.help_ranks where day < today - 40;
end $$;

create function private.help_was(p_player uuid) returns int language sql stable security definer set search_path = '' as $$
  select place from public.help_ranks where player_id = p_player and day >= (now() at time zone 'utc')::date - 30 and day < (now() at time zone 'utc')::date
   order by day limit 1;
$$;

create or replace function public.helpful_ranking(p_limit int default 50) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); res jsonb;
begin
  perform private.help_snapshot();
  with ranked as (
    select t.helper_id, p.display_name, t.points, t.helped, rank() over (order by t.points desc) as place
      from private.help_totals() t join public.profiles p on p.id = t.helper_id and p.deleted_at is null
     where not private.is_blocked_between(uid, t.helper_id))
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object('player', helper_id, 'name', display_name, 'points', points, 'helped', helped, 'place', place, 'was', private.help_was(helper_id), 'mine', helper_id = uid) order by place, display_name)
      from (select * from ranked order by place, display_name limit least(100, greatest(1, coalesce(p_limit, 50)))) top), '[]'::jsonb),
    'mine', (select jsonb_build_object('points', points, 'helped', helped, 'place', place, 'was', private.help_was(uid)) from ranked where helper_id = uid)) into res;
  return res;
end $$;

revoke all on function private.help_places(), private.help_snapshot(), private.help_was(uuid) from public, anon, authenticated;
