create table public.city_street_votes (
  voter_id uuid not null references public.profiles (id) on delete cascade,
  country_code text not null,
  city_id text not null,
  month date not null,
  street text not null check (char_length(street) between 1 and 80),
  at timestamptz not null default now(),
  primary key (voter_id, country_code, city_id, month)
);
create index city_street_votes_count on public.city_street_votes (country_code, city_id, month, street);
alter table public.city_street_votes enable row level security;

create function private.city_street_of(p_address text) returns text language sql immutable set search_path = '' as $$
  select btrim(btrim(regexp_replace(regexp_replace(p_address, '[^ ]*[0-9][^ ]*', '', 'g'), ' +', ' ', 'g')), ' .,;:-');
$$;

create function public.city_street(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); this_month date := date_trunc('month', now() at time zone 'utc')::date;
  last_month date := (date_trunc('month', now() at time zone 'utc') - interval '1 month')::date;
begin
  return jsonb_build_object(
    'mine', (select v.street from public.city_street_votes v where v.voter_id = uid and v.country_code = p_country and v.city_id = p_city and v.month = this_month),
    'canVote', exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id where h.owner_id = uid and p.country_code = p_country and p.city_id = p_city),
    'tally', (select coalesce(jsonb_agg(jsonb_build_object('street', t.street, 'votes', t.n) order by t.n desc, t.street), '[]'::jsonb)
                from (select v.street, count(*) as n from public.city_street_votes v where v.country_code = p_country and v.city_id = p_city and v.month = this_month
                       group by v.street order by count(*) desc, v.street limit 5) t),
    'podium', (select coalesce(jsonb_agg(jsonb_build_object('street', t.street, 'votes', t.n) order by t.n desc, t.street), '[]'::jsonb)
                from (select v.street, count(*) as n from public.city_street_votes v where v.country_code = p_country and v.city_id = p_city and v.month = last_month
                       group by v.street order by count(*) desc, v.street limit 3) t),
    'winner', (select jsonb_build_object('street', t.street, 'votes', t.n, 'month', to_char(last_month, 'YYYY-MM'))
                 from (select v.street, count(*) as n from public.city_street_votes v where v.country_code = p_country and v.city_id = p_city and v.month = last_month
                        group by v.street having count(*) >= 3 order by count(*) desc, v.street limit 1) t));
end $$;

create function public.city_street_vote(p_country text, p_city text, p_street text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); this_month date := date_trunc('month', now() at time zone 'utc')::date;
begin
  if not exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id
                  where h.owner_id = uid and p.country_code = p_country and p.city_id = p_city) then
    raise exception 'no_place_here' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.city_places p where p.country_code = p_country and p.city_id = p_city and private.city_street_of(p.address) = p_street) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  insert into public.city_street_votes (voter_id, country_code, city_id, month, street) values (uid, p_country, p_city, this_month, p_street)
    on conflict (voter_id, country_code, city_id, month) do update set street = excluded.street, at = now();
  return public.city_street(p_country, p_city);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('city_street', 30, 2000, false, false), ('city_street_vote', 10, 50, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'streetVotes', private.acct_rows('select * from public.city_street_votes where voter_id = $1', uid), $a$ || marker);
end $$;

revoke all on function private.city_street_of(text) from public, anon, authenticated;
revoke execute on function public.city_street(text, text), public.city_street_vote(text, text, text) from public, anon, authenticated;
grant execute on function public.city_street(text, text), public.city_street_vote(text, text, text) to authenticated;
