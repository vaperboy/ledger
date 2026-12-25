insert into public.city_rules (key, value) values ('rivalLossMille', 850), ('rivalQuietDays', 7) on conflict (key) do nothing;

create table private.city_closures (
  country_code text not null,
  city_id text not null,
  day date not null default (now() at time zone 'utc')::date,
  place_id text not null,
  trade text not null,
  at timestamptz not null default now(),
  primary key (country_code, city_id, day)
);
alter table private.city_closures enable row level security;
revoke all on private.city_closures from public, anon, authenticated;

create function private.city_company_busy(uid uuid, p_key text, p_place text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.city_service_offers o where o.status in ('open', 'approved')
                  and ((o.from_id = uid and o.from_company = p_key) or (o.to_id = uid and o.to_company = p_key)))
    or exists (select 1 from public.city_service_jobs j where j.place_id = p_place and j.stage in ('waiting', 'called', 'advertised', 'left') and j.expires_at > now())
    or exists (select 1 from public.city_service_deals d where d.ended_at is null
                  and ((d.payer_id = uid and d.payer_company = p_key) or (d.provider_id = uid and d.provider_company = p_key)))
    or exists (select 1 from public.supply_contracts s where s.ended_at is null and s.buyer_id = uid and s.buyer_company_key = p_key)
    or exists (select 1 from public.supply_contracts s join public.supply_listings l on l.id = s.listing_id
                  where s.ended_at is null and l.owner_id = uid and l.company_key = p_key)
    or exists (select 1 from public.supply_wants w where w.status = 'open' and w.buyer_id = uid and w.buyer_key = p_key)
    or exists (select 1 from public.goods_deals g where g.status in ('offered', 'live')
                  and ((g.seller_id = uid and g.seller_company = p_key) or (g.buyer_id = uid and g.buyer_company = p_key)))
    or exists (select 1 from public.desk_requests q where q.status in ('pending', 'countered', 'accepted')
                  and ((q.seller_id = uid and q.seller_key = p_key) or (q.buyer_id = uid and q.buyer_key = p_key)))
    or exists (select 1 from public.company_listings l where l.status = 'open' and l.owner_id = uid and l.company_key = p_key)
    or exists (select 1 from public.exchange_listings e where e.delisted_at is null and e.owner_id = uid and e.company_key = p_key)
    or exists (select 1 from public.franchise_listings f where f.active and f.owner_id = uid and f.company_key = p_key)
    or exists (select 1 from public.ventures v where v.dissolved_at is null and v.chair_id = uid and v.company_key = p_key)
    or exists (select 1 from public.city_agent_mandates m where m.status in ('asked', 'accepted') and m.agent_id = uid and m.agent_company = p_key)
    or exists (select 1 from public.accountant_hires a where a.ended_at is null and a.client_id = uid and a.company_key = p_key)
    or exists (select 1 from public.agency_orders a where a.status in ('offered', 'accepted')
                  and ((a.buyer_id = uid and a.buyer_key = p_key) or (a.agency_id = uid and a.agency_key = p_key)))
    or exists (select 1 from public.player_market_listings l where l.status in ('live', 'agreed') and l.seller_id = uid and l.bargain_company = p_key)
    or exists (select 1 from public.city_holds h where h.place_id = p_place and h.ask_price is not null)
    or exists (select 1 from private.city_popups x where x.place_id = p_place and not x.done)
    or exists (select 1 from private.city_centre_units u where u.place_id = p_place or (u.tenant_id = uid and u.company_key = p_key))
    or exists (select 1 from private.city_centres c where c.place_id = p_place)
    or exists (select 1 from private.building_floors b where (b.place_id = p_place and b.tenant_id is not null) or (b.tenant_id = uid and b.company_key = p_key))
    or exists (select 1 from private.city_ventures v where v.place_id = p_place and v.status in ('open', 'building'))
    or exists (select 1 from public.warehouse_spaces w where w.place_id = p_place and w.status = 'open')
    or exists (select 1 from private.sealed_lots s where s.place_id = p_place and s.done_at is null);
$$;

create function private.city_rival_margin(cc text, p_city text, p_place text, p_trade text) returns int language sql stable security definer set search_path = '' as $$
  with town as (
    select c.trade, count(*) as n from public.city_holds h join public.city_places q on q.id = h.place_id
      join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
     where q.country_code = cc and q.city_id = p_city group by c.trade)
  select ((700 + private.city_hash(p_place || ':' || to_char(now() at time zone 'utc', 'IYYY-IW')) % 600)
          * coalesce((select avg(n) from town), 1) / greatest(1, coalesce((select n from town where trade = p_trade), 1)))::int;
$$;

create function private.city_close_losers() returns int language plpgsql security definer set search_path = '' as $$
declare c record; gone record; n int := 0; today date := (now() at time zone 'utc')::date;
begin
  for c in select country_code, city_id from public.city_opened order by 1, 2 loop
    perform pg_advisory_xact_lock(hashtextextended('city-close:' || c.country_code || ':' || c.city_id, 0));
    continue when exists (select 1 from private.city_closures x where x.country_code = c.country_code and x.city_id = c.city_id and x.day = today);
    select h.place_id, h.owner_id, f.company_key, k.trade into gone
      from private.city_fake f join public.city_holds h on h.place_id = f.place_id
      join public.city_places q on q.id = h.place_id
      join public.companies_public k on k.owner_id = h.owner_id and k.company_key = f.company_key
     where q.country_code = c.country_code and q.city_id = c.city_id and h.since < now() - interval '1 day'
       and private.city_rival_margin(c.country_code, c.city_id, h.place_id, k.trade) < private.city_num('rivalLossMille')
       and not private.city_company_busy(h.owner_id, f.company_key, h.place_id)
     order by private.city_rival_margin(c.country_code, c.city_id, h.place_id, k.trade), h.place_id collate "C" limit 1;
    continue when not found;
    insert into private.city_closures (country_code, city_id, day, place_id, trade) values (c.country_code, c.city_id, today, gone.place_id, gone.trade);
    delete from public.city_holds where place_id = gone.place_id;
    delete from public.companies_public where owner_id = gone.owner_id and company_key = gone.company_key;
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function private.city_fill_one(cc text, p_city text) returns int language plpgsql security definer set search_path = '' as $$
declare a int; open_places int; real_count int; fake_count int; target int; bots uuid[]; spot public.city_places; bot uuid; trade_row public.city_trades; company text; gone record; n int := 0; state_count int; counts jsonb;
        quiet_places text[]; quiet_trades text[];
begin
  select array_agg(user_id order by user_id) into bots from private.computer_players c where exists (select 1 from public.profiles p where p.id = c.user_id and p.deleted_at is null);
  if bots is null then return 0; end if;
  select coalesce(array_agg(x.place_id), '{}'), coalesce(array_agg(x.trade), '{}') into quiet_places, quiet_trades
    from private.city_closures x where x.country_code = cc and x.city_id = p_city and x.at > now() - make_interval(days => private.city_num('rivalQuietDays')::int);
  select coalesce(jsonb_object_agg(x.trade, x.n), '{}'::jsonb) into counts from (
    select c.trade, count(*) as n from public.city_holds h join public.city_places q on q.id = h.place_id
      join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
     where q.country_code = cc and q.city_id = p_city group by c.trade) x;
  for a in select area from public.city_area_kinds order by area loop
    perform private.city_open(cc, p_city, a);
    open_places := private.city_open_places(cc, p_city, a);
    select count(*) filter (where f.place_id is null), count(f.place_id) into real_count, fake_count
      from public.city_holds h join public.city_places p on p.id = h.place_id left join private.city_fake f on f.place_id = h.place_id
     where p.country_code = cc and p.city_id = p_city and p.area = a;
    state_count := private.city_state_places(cc, p_city, a);
    target := greatest(0, open_places * private.city_num('botFillPercent')::int / 100 - state_count - real_count);
    if fake_count > target then
      for gone in select h.place_id, h.owner_id, f.company_key from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id
                   where p.country_code = cc and p.city_id = p_city and p.area = a and not private.city_company_busy(h.owner_id, f.company_key, h.place_id)
                   order by private.city_hash(h.place_id), h.place_id limit fake_count - target loop
        delete from public.city_holds where place_id = gone.place_id;
        delete from public.companies_public where owner_id = gone.owner_id and company_key = gone.company_key;
      end loop;
    elsif fake_count < target then
      for spot in select p.* from public.city_places p where p.country_code = cc and p.city_id = p_city and p.area = a and p.role = 'firm' and p.block < open_places / private.city_num('lotsPerBlock')::int
                     and exists (select 1 from public.city_trades t where t.use = any (p.uses) and private.city_place_refusal(p, t.category) is null)
                     and not exists (select 1 from public.city_holds h where h.place_id = p.id)
                     and (not p.id = any (quiet_places) or exists (select 1 from public.city_trades t where t.use = any (p.uses) and private.city_place_refusal(p, t.category) is null and not t.name = any (quiet_trades)))
                     order by p.id = any (quiet_places), private.city_hash(p.id), p.id collate "C" limit target - fake_count loop
        bot := bots[1 + private.city_hash(spot.id) % cardinality(bots)];
        select t.* into trade_row from public.city_trades t where t.use = any (spot.uses) and private.city_place_refusal(spot, t.category) is null
         order by t.name = any (quiet_trades), not private.city_fits(t, spot), coalesce((counts ->> t.name)::int, 0), private.city_hash(spot.id || t.trade), t.trade collate "C" limit 1;
        company := 'city.' || private.city_hash(spot.id);
        insert into public.companies_public (owner_id, company_key, name, trade, city, country, price_level)
          values (bot, company, left(split_part(private.display_name(bot), ' ', 1) || ' ' || trade_row.name, 40), trade_row.name,
            (select name from public.city_cities where country_code = cc and city_id = p_city), cc, private.city_hash(spot.id || ':price') % 3 - 1)
          on conflict (owner_id, company_key) do nothing;
        perform private.city_take_lease(bot, spot, company);
        insert into private.city_fake (place_id, company_key) values (spot.id, company);
        counts := jsonb_set(counts, array[trade_row.name], to_jsonb(coalesce((counts ->> trade_row.name)::int, 0) + 1));
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end $$;

create or replace function private.city_jobs() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_expire();
  perform private.city_bill();
  perform private.city_grow_due();
  perform private.town_jobs();
  perform private.city_close_losers();
  perform private.city_fill();
end $$;

revoke all on function private.city_company_busy(uuid, text, text), private.city_rival_margin(text, text, text, text), private.city_close_losers() from public, anon, authenticated;
