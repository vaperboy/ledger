create table private.start_holds (
  player_id uuid primary key references public.profiles (id) on delete cascade,
  country text not null check (country ~ '^[A-Z]{2}$'),
  city text not null check (char_length(city) between 1 and 60),
  trades text[] not null check (cardinality(trades) between 1 and 4),
  held_until timestamptz not null
);
create index start_holds_place on private.start_holds (country, city, held_until);
revoke all on private.start_holds from public, anon, authenticated;

create function public.start_city_supply(p_country text, p_city text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user();
begin
  if coalesce(p_country, '') !~ '^[A-Z]{2}$' or coalesce(char_length(p_city), 0) not between 1 and 60 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('trade', x.trade, 'open', x.open, 'held', x.held) order by x.trade)
      from (
        select t.trade, sum(t.open)::int as open, sum(t.held)::int as held
          from (
            select lower(c.trade) as trade, 1 as open, 0 as held
              from public.companies_public c join public.profiles p on p.id = c.owner_id and p.deleted_at is null
             where c.country = p_country and lower(c.city) = lower(p_city) and c.trade <> ''
            union all
            select lower(h.trade), 0, 1
              from private.start_holds s cross join lateral unnest(s.trades) as h(trade)
             where s.country = p_country and lower(s.city) = lower(p_city) and s.held_until > now() and s.player_id <> uid
          ) t
         group by t.trade
      ) x), '[]'::jsonb);
end $$;

create function public.hold_start_choices(p_country text, p_city text, p_trades text[]) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user();
begin
  if coalesce(p_country, '') !~ '^[A-Z]{2}$' or coalesce(char_length(p_city), 0) not between 1 and 60
     or p_trades is null or cardinality(p_trades) not between 1 and 4
     or exists (select 1 from unnest(p_trades) as t(trade) where t.trade is null or char_length(t.trade) not between 1 and 40) then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  insert into private.start_holds (player_id, country, city, trades, held_until)
    values (uid, p_country, p_city, array(select lower(t.trade) from unnest(p_trades) as t(trade)), now() + interval '10 minutes')
    on conflict (player_id) do update set country = excluded.country, city = excluded.city, trades = excluded.trades, held_until = excluded.held_until
      where private.start_holds.held_until <= now() or private.start_holds.city = excluded.city;
end $$;

revoke execute on function public.start_city_supply(text, text), public.hold_start_choices(text, text, text[]) from public, anon;
grant execute on function public.start_city_supply(text, text), public.hold_start_choices(text, text, text[]) to authenticated;
