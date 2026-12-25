insert into public.city_rules (key, value) values ('surveyDays', 7) on conflict (key) do nothing;

create table if not exists public.city_surveys (
  place_id text primary key references public.city_places (id) on delete cascade,
  country_code text not null,
  city_id text not null,
  ready_at timestamptz not null,
  created_at timestamptz not null default now(),
  foreign key (country_code, city_id) references public.city_cities (country_code, city_id)
);
create index if not exists city_surveys_city on public.city_surveys (country_code, city_id);
alter table public.city_surveys enable row level security;
revoke all on public.city_surveys from anon, authenticated;

create or replace function public.city_survey(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; ready timestamptz;
begin
  perform private.city_user_lock(uid);
  select q.* into p from public.city_places q join public.city_areas a on a.country_code = q.country_code and a.city_id = q.city_id and a.area = q.area
   where q.id = p_place and q.area = 5 and q.block < a.blocks;
  if not found then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  insert into public.city_surveys (place_id, country_code, city_id, ready_at)
    values (p.id, p.country_code, p.city_id, now() + private.game_days(private.city_num('surveyDays')::int))
    on conflict (place_id) do nothing;
  select s.ready_at into ready from public.city_surveys s where s.place_id = p.id;
  return jsonb_build_object('placeID', p.id, 'readyAt', floor(extract(epoch from ready)));
end $$;

create or replace function public.city_surveys_read(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_player();
  return jsonb_build_object('places', coalesce((select jsonb_agg(s.place_id order by s.place_id)
    from public.city_surveys s where s.country_code = p_country and s.city_id = p_city and s.ready_at <= now()), '[]'::jsonb));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('city_survey', 10, 60, false, false), ('city_surveys_read', 60, 3000, false, false)
on conflict (rpc) do nothing;

revoke execute on function public.city_survey(text), public.city_surveys_read(text, text) from public, anon, authenticated;
grant execute on function public.city_survey(text), public.city_surveys_read(text, text) to authenticated;
