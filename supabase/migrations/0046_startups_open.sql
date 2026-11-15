-- Startups funded by players open to the app. A player opens a startup for one of their own companies, other players back it
-- in three stages held in escrow, the money reaches the founder only when a milestone is reached, and shares can be resold
-- near their value. Where few players found or back startups, computer-run players that read like any player do it, at a
-- pace a person would. Money moves only through settlements, every call is counted per day, and a repeated call changes nothing.

-- The share price grows with each stage by the same rule the game uses.
create or replace function private.cs_multiple(stage int) returns numeric language sql immutable as $$
  select (array[1.25, 1.4, 1.6])[least(2, greatest(0, stage)) + 1]::numeric;
$$;

create or replace function private.cs_const(k text) returns numeric language sql immutable as $$
  select case k when 'min_open' then 8 when 'max_open' then 14 when 'bot_stage_share' then 0.6 when 'investor_share' then 0.20
                when 'entry_ref' then 150000 when 'entry_plan_share' then 0.4 when 'plan_min' then 100000 when 'plan_max' then 2500000000
                when 'lock_days' then 12 when 'band_low' then 0.8 when 'band_high' then 1.25 when 'min_ticket' then 0.02 end::numeric;
$$;

alter table public.bots add column if not exists startup boolean not null default false;
alter table public.startup_investments add column if not exists ref text check (ref is null or char_length(ref) between 8 and 64);
create unique index if not exists startup_investments_ref on public.startup_investments (investor_id, ref) where ref is not null;
alter table public.startup_offers add column if not exists ref text check (ref is null or char_length(ref) between 8 and 64);
alter table public.startup_offers add column if not exists buyer_id uuid references public.profiles (id) on delete set null;
create unique index if not exists startup_offers_ref on public.startup_offers (seller_id, ref) where ref is not null;

create or replace function private.cs_is_bot(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.is_bot from public.profiles p where p.id = uid), false);
$$;

-- Days since a time, as the game counts them on the device: one real day is one game week.
create or replace function private.cs_days(t timestamptz) returns numeric language sql stable as $$
  select greatest(0, extract(epoch from now() - t) / 86400.0);
$$;

-- What a startup looks like to one player: the plan, the money in each stage summed (the viewer's own lines apart, other
-- investors never named), and for the founder the company it belongs to.
create or replace function private.cs_json(s public.startups, viewer uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare open_stage int := case when s.status in ('raising', 'live') and s.milestones < 3 then s.milestones else null end; rec jsonb := private.cs_founder_record(s.founder_id);
        viral boolean; lines jsonb;
begin
  select count(distinct investor_id) >= 5 into viral from public.startup_investments
   where startup_id = s.id and not refunded and created_at > now() - interval '7 days' and link_key <> private.link_key(s.founder_id) and investor_id <> s.founder_id;
  select coalesce(jsonb_agg(jsonb_build_object('stage', g.stage, 'mine', g.mine, 'released', g.released, 'refunded', g.refunded,
           'amount', g.amount, 'percent', g.percent, 'investors', g.investors, 'days', round(g.days, 3)) order by g.stage, g.mine), '[]'::jsonb) into lines
    from (select i.stage, i.investor_id = viewer as mine, i.released, i.refunded, sum(i.amount) as amount, sum(i.percent) as percent,
                 count(distinct i.investor_id) as investors, private.cs_days(max(i.created_at)) as days
            from public.startup_investments i where i.startup_id = s.id group by 1, 2, 3, 4) g;
  return jsonb_build_object(
    'id', s.id, 'name', s.name, 'trade', s.trade, 'pitch', s.pitch, 'founderID', s.founder_id, 'founderName', private.display_name(s.founder_id),
    'founderLinkKey', md5(private.link_key(s.founder_id)), 'founderExits', (rec->>'exits')::int, 'founderFails', (rec->>'fails')::int,
    'currency', s.currency, 'planCost', s.plan_cost, 'founderPutIn', s.founder_put_in, 'milestones', s.milestones, 'status', s.status,
    'openStage', open_stage, 'stageOpenedAt', s.stage_opened_at, 'createdAt', s.created_at, 'assets', s.assets, 'weeklyProfit', s.weekly_profit,
    'realValue', private.cs_real_value(s), 'soldPercent', private.cs_sold_percent(s.id), 'escrowHeld',
      (select coalesce(sum(amount), 0) from public.startup_investments where startup_id = s.id and not released and not refunded),
    'raisedByStage', jsonb_build_array(private.cs_raised(s.id, 0), private.cs_raised(s.id, 1), private.cs_raised(s.id, 2)),
    'stageTarget', case when open_stage is null then null else private.cs_stage_target(s, open_stage) end,
    'pricePerPercent', case when open_stage is null then null else private.cs_price_per_percent(s, open_stage) end,
    'perInvestorCap', private.cs_investor_target(s) * private.cs_const('investor_share'), 'myInvested', private.cs_invested_by(s.id, viewer),
    'viral', coalesce(viral, false), 'mine', s.founder_id = viewer, 'companyKey', case when s.founder_id = viewer then s.company_key end,
    'stageDays', round(private.cs_days(s.stage_opened_at), 3), 'createdDays', round(private.cs_days(s.created_at), 3), 'lines', lines);
end $$;

-- Releases the escrow of the open stage to the founder and opens the next stage.
create or replace function private.cs_release(s public.startups) returns numeric language plpgsql security definer set search_path = '' as $$
declare rel numeric := 0; pct numeric := 0;
begin
  select coalesce(sum(amount), 0), coalesce(sum(percent), 0) into rel, pct from public.startup_investments
   where startup_id = s.id and stage = s.milestones and not released and not refunded;
  update public.startup_investments set released = true where startup_id = s.id and stage = s.milestones and not released and not refunded;
  if rel > 0 then
    perform private.settle(s.founder_id, rel, s.currency, 'startup_release', s.id::text || ':' || s.milestones, 'Investors'' money released: ' || s.name,
      jsonb_build_object('startupID', s.id, 'stage', s.milestones, 'companyKey', s.company_key, 'percent', pct));
  end if;
  update public.startups set milestones = s.milestones + 1, stage_opened_at = now(), status = 'live', assets = least(assets + rel, plan_cost * 3) where id = s.id;
  return rel;
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Computer-run founders and investors. They are ordinary profiles of the world's players; nothing in what players read marks them.

create or replace function private.cs_bot_new(cc text) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.supply_bot_new(cc);
begin
  if uid is not null then update public.bots set supplier = false, startup = true, active = false where user_id = uid; end if;
  return uid;
end $$;

-- A computer-run player of a country who does not hold or run the startup given, made when there are too few.
create or replace function private.cs_bot_for(cc text, avoid uuid, salt text) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid; n int;
begin
  select count(*) into n from public.bots b join public.profiles p on p.id = b.user_id where b.startup and p.country_code = cc and p.deleted_at is null;
  if n < 12 then return private.cs_bot_new(cc); end if;
  select b.user_id into uid from public.bots b join public.profiles p on p.id = b.user_id
   where b.startup and p.country_code = cc and p.deleted_at is null
     and (avoid is null or (b.user_id <> (select founder_id from public.startups where id = avoid)
          and not exists (select 1 from public.startup_holdings h where h.startup_id = avoid and h.owner_id = b.user_id)))
   order by hashtext(b.user_id::text || salt) limit 1;
  return coalesce(uid, private.cs_bot_new(cc));
end $$;

create or replace function private.cs_names(k text) returns text[] language sql immutable as $$
  select case k
    when 'words' then array['Nova','Mint','Harbor','Lumen','Pixel','Orchard','Kite','Ember','Atlas','Fable','Quill','Tidal','Oak','Spark','Fjord','Cobalt','Juniper','Beacon','Meadow','Vela']
    when 'ends' then array['ly',' Labs','io',' Tech','works',' Studio','ify',' Group']
    when 'trades' then array['SaaS / Software','FinTech','E-commerce','AI / Machine Learning','EdTech','Marketplace / Platform','Consumer Apps','HealthTech']
    when 'pitches' then array['Sells to small shops that have no online presence.','Wants to open its first three sites in one city.','Builds a tool people pay for every month.',
                              'Serves a trade that still works on paper.','Has a first customer waiting.','Takes a proven idea to a new region.',
                              'Two founders who built an app before.','Started as a side project with paying users.'] end;
$$;

-- A computer-run founder opens a startup in a currency, already partly backed so it reads like one that has been open a while.
create or replace function private.cs_open_bot_startup(cur text, salt int) returns uuid language plpgsql security definer set search_path = '' as $$
declare cc text; founder uuid; nm text; cost numeric; put numeric; s public.startups; w text[] := private.cs_names('words'); e text[] := private.cs_names('ends');
        tr text[] := private.cs_names('trades'); pt text[] := private.cs_names('pitches'); k int; inv uuid; amt numeric; room numeric; key text; city text;
begin
  select sp.country, sp.cities[1 + salt % cardinality(sp.cities)] into cc, city from private.supply_places() sp where sp.currency = cur order by hashtext(sp.country || salt::text) limit 1;
  if cc is null then return null; end if;
  founder := private.cs_bot_for(cc, null, 'f' || salt);
  if founder is null then return null; end if;
  nm := left(w[1 + abs(hashtext('n' || salt)) % cardinality(w)] || e[1 + abs(hashtext('e' || salt)) % cardinality(e)], 40);
  cost := round((3000000 + (abs(hashtext('c' || salt)) % 5700) * 10000) * private.currency_scale(cur), -3);
  put := round(cost * (1.0 / 3 + (abs(hashtext('p' || salt)) % 15) / 100.0) / 1000 + 0.5) * 1000;
  key := 'su-' || substr(md5(founder::text || salt), 1, 10);
  insert into public.startups (founder_id, company_key, name, trade, pitch, currency, plan_cost, founder_put_in, assets, created_at, stage_opened_at)
    values (founder, key, nm, tr[1 + abs(hashtext('t' || salt)) % cardinality(tr)], pt[1 + abs(hashtext('q' || salt)) % cardinality(pt)], cur, cost, least(put, cost), least(put, cost),
            now() - make_interval(days => abs(hashtext('a' || salt)) % 9), now() - make_interval(days => abs(hashtext('a' || salt)) % 9))
    returning * into s;
  insert into public.companies_public (owner_id, company_key, name, trade, city, country, health)
    values (founder, key, nm, 'Startup', coalesce(city, ''), cc, 'new') on conflict (owner_id, company_key) do nothing;
  -- A few backers already: up to about half of the first stage.
  for k in 1..(abs(hashtext('b' || salt)) % 4) loop
    inv := private.cs_bot_for(cc, s.id, 'i' || salt || ':' || k);
    exit when inv is null;
    room := private.cs_stage_target(s, 0) * 0.5 - private.cs_raised(s.id, 0);
    amt := round(least(room, private.cs_stage_target(s, 0) * (0.06 + (abs(hashtext('v' || salt || k)) % 10) / 100.0)), -2);
    exit when amt < private.cs_stage_target(s, 0) * private.cs_const('min_ticket');
    insert into public.startup_investments (startup_id, investor_id, link_key, stage, amount, percent, created_at)
      values (s.id, inv, private.link_key(inv), 0, amt, amt / private.cs_price_per_percent(s, 0), now() - make_interval(hours => k * 7));
    insert into public.startup_holdings (startup_id, owner_id, link_key, percent, paid) values (s.id, inv, private.link_key(inv), amt / private.cs_price_per_percent(s, 0), amt)
      on conflict (startup_id, owner_id) do update set percent = public.startup_holdings.percent + excluded.percent, paid = public.startup_holdings.paid + excluded.paid;
  end loop;
  return s.id;
end $$;

-- One computer-run backer puts money into the open stage, never past the share of the stage the world may fund.
create or replace function private.cs_bot_invest(s public.startups, salt text) returns numeric language plpgsql security definer set search_path = '' as $$
declare stg int := s.milestones; target numeric; bots numeric; room numeric; amt numeric; inv uuid; cc text; cap numeric;
begin
  if s.status not in ('raising', 'live') or s.milestones >= 3 then return 0; end if;
  target := private.cs_stage_target(s, stg);
  select coalesce(sum(i.amount), 0) into bots from public.startup_investments i
   where i.startup_id = s.id and i.stage = stg and not i.refunded and private.cs_is_bot(i.investor_id);
  room := least(target * private.cs_const('bot_stage_share') - bots, target - private.cs_raised(s.id, stg));
  amt := round(least(room, target * (0.04 + (abs(hashtext('amt' || salt)) % 9) / 100.0)), -2);
  if amt < target * private.cs_const('min_ticket') or amt <= 0 then return 0; end if;
  select coalesce((select sp.country from private.supply_places() sp join public.profiles p on p.country_code = sp.country where p.id = s.founder_id and sp.currency = s.currency),
                  (select sp.country from private.supply_places() sp where sp.currency = s.currency order by sp.country limit 1)) into cc;
  inv := private.cs_bot_for(cc, s.id, salt);
  if inv is null then return 0; end if;
  cap := private.cs_investor_target(s) * private.cs_const('investor_share') - private.cs_invested_by(s.id, inv);
  amt := least(amt, round(cap, -2));
  if amt < target * private.cs_const('min_ticket') then return 0; end if;
  insert into public.startup_investments (startup_id, investor_id, link_key, stage, amount, percent) values (s.id, inv, private.link_key(inv), stg, amt, amt / private.cs_price_per_percent(s, stg));
  insert into public.startup_holdings (startup_id, owner_id, link_key, percent, paid) values (s.id, inv, private.link_key(inv), amt / private.cs_price_per_percent(s, stg), amt)
    on conflict (startup_id, owner_id) do update set percent = public.startup_holdings.percent + excluded.percent, paid = public.startup_holdings.paid + excluded.paid;
  return amt;
end $$;

-- The currencies startups are wanted in: where real players have been seen lately, and where real founders raise.
create or replace function private.cs_currencies() returns setof text language sql stable security definer set search_path = '' as $$
  select distinct sp.currency from public.profiles p join private.supply_places() sp on sp.country = p.country_code
   where not p.is_bot and p.deleted_at is null and p.adult_confirmed and p.last_seen_at > now() - interval '14 days'
  union
  select distinct s.currency from public.startups s where s.status in ('raising', 'live') and not private.cs_is_bot(s.founder_id);
$$;

-- Keeps between eight and fourteen startups raising in a currency.
create or replace function private.cs_fill_open(cur text) returns int language plpgsql security definer set search_path = '' as $$
declare open int; want int := private.cs_const('min_open')::int + abs(hashtext('want' || cur)) % (private.cs_const('max_open')::int - private.cs_const('min_open')::int + 1);
        made int := 0; salt int;
begin
  if private.fakes_removed() then return 0; end if;
  select count(*) into open from public.startups where currency = cur and status in ('raising', 'live') and milestones < 3;
  while open < want and made < 20 loop
    salt := abs(hashtext(cur || ':' || (select count(*) from public.startups where currency = cur) || ':' || made));
    exit when private.cs_open_bot_startup(cur, salt) is null;
    open := open + 1;
    made := made + 1;
  end loop;
  return made;
end $$;

-- One step of the world's startups, run once a day (a game week): computer-run startups grow, reach milestones or fail,
-- computer-run backers put money into real players' startups at a believable pace, and buy shares real players offer near their value.
create or replace function private.cs_tick() returns int language plpgsql security definer set search_path = '' as $$
declare s public.startups; o public.startup_offers; h public.startup_holdings; day_key text := to_char(now(), 'YYYY-MM-DD'); roll int; n int := 0;
        target numeric; fair numeric; basis numeric; gain numeric; gtax numeric; scc text; buyer uuid; swing numeric; cur text;
begin
  if private.fakes_removed() then
    for s in select st.* from public.startups st where st.status in ('raising', 'live') and private.cs_is_bot(st.founder_id) loop
      perform private.cs_fail(s.id, 'closed');
    end loop;
    return 0;
  end if;
  update public.profiles p set last_seen_at = now()
   where p.deleted_at is null and private.bot_awake(p.id) and exists (select 1 from public.bots b where b.user_id = p.id and b.startup);

  for s in select st.* from public.startups st where st.status in ('raising', 'live') order by st.created_at, st.id loop
    roll := abs(hashtext(s.id::text || day_key)) % 1000;
    if private.cs_is_bot(s.founder_id) then
      if s.milestones < 3 and roll < 8 then
        perform private.cs_fail(s.id, 'failed');
        continue;
      end if;
      if s.milestones < 3 then
        target := private.cs_stage_target(s, s.milestones);
        if roll % 3 <> 0 then perform private.cs_bot_invest(s, s.id::text || day_key || 'a'); end if;
        select * into s from public.startups where id = s.id;
        if private.cs_raised(s.id, s.milestones) >= target * 0.5 and now() - s.stage_opened_at > interval '3 days' and roll % 10 < 3 then
          perform private.cs_release(s);
          select * into s from public.startups where id = s.id;
        end if;
      end if;
      if s.milestones >= 2 then
        swing := round(s.plan_cost * (case when s.milestones = 3 then 0.004 else -0.002 end) * (0.6 + (roll % 80) / 100.0), 2);
        update public.startups set assets = greatest(0, least(plan_cost * 3, assets + swing)),
               weekly_profit = (weekly_profit || greatest(-plan_cost, least(plan_cost, swing)))[greatest(1, cardinality(weekly_profit) + 1 - 12):]
         where id = s.id;
      end if;
    elsif s.milestones < 3 and exists (select 1 from public.profiles p where p.id = s.founder_id and p.last_seen_at > now() - interval '14 days')
          and roll % 2 = 0 then
      perform private.cs_bot_invest(s, s.id::text || day_key || 'r');
    end if;
    n := n + 1;
  end loop;

  -- Shares real players offer: a computer-run buyer takes an offer priced near the value after a day, about one in three each run.
  for o in select x.* from public.startup_offers x where x.status = 'open' and x.created_at < now() - interval '1 day'
              and not private.cs_is_bot(x.seller_id) order by x.created_at, x.id for update loop
    select * into s from public.startups where id = o.startup_id;
    continue when s.status not in ('raising', 'live');
    fair := private.cs_real_value(s) * o.percent / 100;
    continue when o.price > fair * 1.1 or abs(hashtext(o.id::text || day_key)) % 3 <> 0;
    select * into h from public.startup_holdings where startup_id = o.startup_id and owner_id = o.seller_id for update;
    continue when h.owner_id is null or h.percent + 1e-9 < o.percent;
    select country_code into scc from public.profiles where id = o.seller_id;
    buyer := private.cs_bot_for(scc, s.id, 'buy' || o.id::text);
    continue when buyer is null;
    basis := h.paid * o.percent / h.percent;
    gain := o.price - basis;
    gtax := round(greatest(0, gain) * private.gains_tax_rate(scc), 2);
    if h.percent - o.percent <= 1e-9 then delete from public.startup_holdings where startup_id = s.id and owner_id = o.seller_id;
    else update public.startup_holdings set percent = percent - o.percent, paid = paid - basis where startup_id = s.id and owner_id = o.seller_id; end if;
    insert into public.startup_holdings (startup_id, owner_id, link_key, percent, paid) values (s.id, buyer, private.link_key(buyer), o.percent, o.price)
      on conflict (startup_id, owner_id) do update set percent = public.startup_holdings.percent + excluded.percent, paid = public.startup_holdings.paid + excluded.paid, bought_at = now();
    update public.startup_offers set status = 'sold', buyer_id = buyer where id = o.id;
    perform private.settle(o.seller_id, o.price - gtax, s.currency, 'startup_share_sale', o.id::text, 'Sold shares in ' || s.name,
      jsonb_build_object('startupID', s.id, 'percent', o.percent, 'price', o.price, 'gainsTax', gtax, 'gain', gain));
    perform private.treasury_post(scc, gtax, 'startup_gains_tax', s.id::text);
  end loop;

  for cur in select * from private.cs_currencies() loop
    perform private.cs_fill_open(cur);
  end loop;
  return n;
end $$;

-- The daily startups job: stages that ran out of time close and give the escrow back, then the world takes its step.
create or replace function private.run_startup_expiry() returns int language plpgsql security definer set search_path = '' as $$
declare s record; n int := 0;
begin
  for s in select id from public.startups where status in ('raising', 'live') and milestones < 3 and stage_opened_at < now() - private.weeks(30) loop
    perform private.cs_fail(s.id, 'closed');
    n := n + 1;
  end loop;
  begin
    perform private.cs_tick();
  exception when others then
    raise warning 'startup tick failed: %', sqlerrm;
  end;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Calls the app uses.

-- The startups a player can see in a currency, the ones they founded or hold anywhere, their holdings and open offers, and
-- the account's real age. A currency asked for with too few startups raising gets them at once.
create or replace function public.startup_market(p_currency text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur text := p_currency;
begin
  perform private.supply_limit(uid, 'startup_read', 3000);
  if cur is null or cur !~ '^[A-Z]{3}$' or not private.fx_known(cur) then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select count(*) from public.startups where currency = cur and status in ('raising', 'live') and milestones < 3) < private.cs_const('min_open')
     and exists (select 1 from private.supply_places() sp where sp.currency = cur) then
    begin
      perform private.cs_fill_open(cur);
    exception when others then
      raise warning 'startup fill failed: %', sqlerrm;
    end;
  end if;
  return jsonb_build_object(
    'startups', coalesce((select jsonb_agg(private.cs_json(s, uid) order by s.created_at desc, s.id) from (
        select st.* from public.startups st
         where not private.is_blocked_between(uid, st.founder_id)
           and ((st.currency = cur and st.status in ('raising', 'live'))
                or st.founder_id = uid
                or exists (select 1 from public.startup_holdings h where h.startup_id = st.id and h.owner_id = uid)
                or exists (select 1 from public.startup_investments i where i.startup_id = st.id and i.investor_id = uid and not i.released and not i.refunded))
         order by (st.founder_id = uid) desc, st.created_at desc limit 80) s), '[]'::jsonb),
    'holdings', coalesce((select jsonb_agg(jsonb_build_object('startupID', h.startup_id, 'percent', h.percent, 'paid', h.paid,
           'lockDaysLeft', round(greatest(0, extract(epoch from h.bought_at + private.weeks(private.cs_const('lock_days')::int) - now()) / 86400.0), 3),
           'offered', (select coalesce(sum(o.percent), 0) from public.startup_offers o where o.startup_id = h.startup_id and o.seller_id = uid and o.status = 'open')))
         from public.startup_holdings h where h.owner_id = uid), '[]'::jsonb),
    'myOffers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'startupID', o.startup_id, 'percent', o.percent, 'price', o.price))
         from public.startup_offers o where o.seller_id = uid and o.status = 'open'), '[]'::jsonb),
    'accountWeeks', floor(private.cs_days((select created_at from public.profiles where id = uid)))::int,
    'myLinkKey', md5(private.link_key(uid)));
end $$;

-- Opens a startup for one of the player's companies. The plan is checked against fixed limits; the entry cost leaves as a
-- settlement once. Asking again for the same company returns the startup already open and charges nothing.
create or replace function public.list_startup(p_company_key text, p_name text, p_trade text, p_pitch text, p_plan_cost numeric, p_founder_put_in numeric, p_currency text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.startups; fee numeric; cc text; nm text := trim(coalesce(p_name, ''));
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or p_company_key !~ '^own\.[0-9]{1,12}$' then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  select * into s from public.startups where founder_id = uid and company_key = p_company_key and status in ('raising', 'live');
  if found then return private.cs_json(s, uid); end if;
  perform private.supply_limit(uid, 'startup_list', 3);
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if p_currency is null or not private.fx_known(p_currency) then raise exception 'currency_mismatch' using errcode = 'P0001'; end if;
  if char_length(nm) not between 1 and 40 or private.name_problem(nm) is not null or char_length(coalesce(p_trade, '')) not between 1 and 40
     or char_length(coalesce(p_pitch, '')) > 300 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  if p_plan_cost is null or p_founder_put_in is null or p_plan_cost < private.cs_const('plan_min') * private.currency_scale(p_currency)
     or p_plan_cost > private.cs_const('plan_max') * private.currency_scale(p_currency)
     or p_founder_put_in < p_plan_cost / 3 - 0.005 or p_founder_put_in > p_plan_cost then
    raise exception 'invalid_plan' using errcode = 'P0001';
  end if;
  if (select count(*) from public.startups where founder_id = uid and status in ('raising', 'live')) >= 3 then raise exception 'too_many_startups' using errcode = 'P0001'; end if;
  insert into public.startups (founder_id, company_key, name, trade, pitch, currency, plan_cost, founder_put_in, assets)
    values (uid, p_company_key, nm, p_trade, coalesce(p_pitch, ''), p_currency, round(p_plan_cost, 2), round(p_founder_put_in, 2), round(p_founder_put_in, 2)) returning * into s;
  fee := round(greatest(private.cs_const('entry_ref') * private.currency_scale(p_currency), s.plan_cost * private.cs_const('entry_plan_share')), 2);
  perform private.settle(uid, -fee, p_currency, 'startup_entry_fee', s.id::text, 'Startup entry cost: ' || s.name, jsonb_build_object('startupID', s.id, 'companyKey', s.company_key));
  select country_code into cc from public.profiles where id = uid;
  perform private.treasury_post(cc, fee, 'startup_entry_fee', s.id::text);
  return private.cs_json(s, uid);
end $$;

-- The founder reports where the company stands. A milestone moves one step at a time, at most once in two days, and
-- releases what waits in escrow for that stage; the value figures are bounded by the plan.
create or replace function public.report_startup_progress(p_startup uuid, p_milestones int, p_assets numeric, p_weekly_profit numeric default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.startups;
begin
  perform private.supply_limit(uid, 'startup_progress', 300);
  select * into s from public.startups where id = p_startup and founder_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if s.status not in ('raising', 'live') then raise exception 'not_open' using errcode = 'P0001'; end if;
  if p_milestones is null or p_milestones < 0 or p_milestones > 3 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_assets is null or p_assets < 0 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_milestones > s.milestones and now() - s.stage_opened_at >= private.weeks(2) then
    perform private.cs_release(s);
    select * into s from public.startups where id = s.id;
  end if;
  update public.startups set assets = least(p_assets, plan_cost * 3),
      weekly_profit = case when p_weekly_profit is null then weekly_profit
                           else (weekly_profit || greatest(-plan_cost, least(plan_cost, p_weekly_profit)))[greatest(1, cardinality(weekly_profit) + 1 - 12):] end
    where id = s.id returning * into s;
  return private.cs_json(s, uid);
end $$;

create or replace function public.report_startup_closed(p_startup uuid) returns numeric language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.supply_limit(uid, 'startup_progress', 300);
  if not exists (select 1 from public.startups where id = p_startup and founder_id = uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.cs_fail(p_startup, 'failed');
end $$;

-- Backing a startup: the amount is checked against the stage, the per-investor cap and the smallest ticket, and leaves as a
-- settlement held in escrow. The app sends its own reference; the same reference never charges twice.
drop function if exists public.invest_in_startup(uuid, numeric, text);
create or replace function public.invest_in_startup(p_startup uuid, p_amount numeric, p_currency text, p_ref text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.startups; stage int; room numeric; mine numeric; minimum numeric; pct numeric; amt numeric := round(p_amount, 2);
        inv public.startup_investments;
begin
  perform private.require_free(uid, 'trade');
  if p_ref is null or char_length(p_ref) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into inv from public.startup_investments where investor_id = uid and ref = p_ref;
  if found then
    select * into s from public.startups where id = inv.startup_id;
    return jsonb_build_object('stage', inv.stage, 'amount', inv.amount, 'percent', inv.percent, 'pricePerPercent', private.cs_price_per_percent(s, inv.stage), 'repeated', true);
  end if;
  perform private.supply_limit(uid, 'startup_invest', 60);
  select * into s from public.startups where id = p_startup for update;
  if not found or private.is_blocked_between(uid, s.founder_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if amt is null or amt <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  if p_currency is distinct from s.currency then raise exception 'currency_mismatch' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if uid = s.founder_id or private.linked(uid, s.founder_id) then raise exception 'linked_to_founder' using errcode = 'P0001'; end if;
  if s.status not in ('raising', 'live') or s.milestones >= 3 then raise exception 'not_open' using errcode = 'P0001'; end if;
  stage := s.milestones;
  room := private.cs_stage_target(s, stage) - private.cs_raised(s.id, stage);
  if amt > room + 0.005 then raise exception 'stage_full' using errcode = 'P0001'; end if;
  mine := private.cs_investor_target(s) * private.cs_const('investor_share') - private.cs_invested_by(s.id, uid);
  if amt > mine + 0.005 then raise exception 'investor_cap' using errcode = 'P0001'; end if;
  minimum := least(private.cs_stage_target(s, stage) * private.cs_const('min_ticket'), greatest(room, 0));
  if amt < minimum - 0.005 then raise exception 'ticket_too_small' using errcode = 'P0001'; end if;
  pct := amt / private.cs_price_per_percent(s, stage);
  insert into public.startup_investments (startup_id, investor_id, link_key, stage, amount, percent, ref) values (s.id, uid, private.link_key(uid), stage, amt, pct, p_ref) returning * into inv;
  insert into public.startup_holdings (startup_id, owner_id, link_key, percent, paid) values (s.id, uid, private.link_key(uid), pct, amt)
    on conflict (startup_id, owner_id) do update set percent = public.startup_holdings.percent + excluded.percent, paid = public.startup_holdings.paid + excluded.paid, bought_at = now();
  perform private.settle(uid, -amt, s.currency, 'startup_investment', inv.id::text, 'Invested in ' || s.name, jsonb_build_object('startupID', s.id, 'stage', stage, 'percent', pct));
  return jsonb_build_object('stage', stage, 'amount', inv.amount, 'percent', pct, 'pricePerPercent', private.cs_price_per_percent(s, stage), 'repeated', false);
end $$;

-- Offering shares for resale: only after the lock-up, never more than is held, and only near what the shares are worth.
drop function if exists public.offer_startup_shares(uuid, numeric, numeric);
create or replace function public.offer_startup_shares(p_startup uuid, p_percent numeric, p_price numeric, p_ref text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.startups; h public.startup_holdings; fair numeric; already numeric; oid uuid;
begin
  perform private.require_free(uid, 'trade');
  if p_ref is null or char_length(p_ref) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select id into oid from public.startup_offers where seller_id = uid and ref = p_ref;
  if found then return oid; end if;
  perform private.supply_limit(uid, 'startup_offer', 30);
  select * into s from public.startups where id = p_startup;
  select * into h from public.startup_holdings where startup_id = p_startup and owner_id = uid;
  if s.id is null or h.owner_id is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  if s.status not in ('raising', 'live') then raise exception 'startup_closed' using errcode = 'P0001'; end if;
  select coalesce(sum(percent), 0) into already from public.startup_offers where startup_id = p_startup and seller_id = uid and status = 'open';
  if p_percent is null or p_percent <= 0 or p_percent + already > h.percent + 1e-9 then raise exception 'too_many' using errcode = 'P0001'; end if;
  if now() < h.bought_at + private.weeks(private.cs_const('lock_days')::int) then raise exception 'locked' using errcode = 'P0001'; end if;
  fair := private.cs_real_value(s) * p_percent / 100;
  if fair <= 0 or p_price is null or p_price < fair * private.cs_const('band_low') - 0.005 or p_price > fair * private.cs_const('band_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  insert into public.startup_offers (startup_id, seller_id, percent, price, ref) values (p_startup, uid, p_percent, round(p_price, 2), p_ref) returning id into oid;
  return oid;
end $$;

create or replace function public.cancel_startup_offer(p_offer uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.supply_limit(uid, 'startup_offer', 30);
  update public.startup_offers set status = 'cancelled' where id = p_offer and seller_id = uid and status = 'open';
end $$;

create or replace function public.startup_offers_for(p_startup uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.supply_limit(uid, 'startup_read', 3000);
  return coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'startupID', o.startup_id, 'sellerID', o.seller_id, 'sellerName', private.display_name(o.seller_id),
            'sellerLinkKey', md5(private.link_key(o.seller_id)), 'percent', o.percent, 'price', o.price, 'paid', h.paid * o.percent / h.percent,
            'lockDaysLeft', round(greatest(0, extract(epoch from h.bought_at + private.weeks(private.cs_const('lock_days')::int) - now()) / 86400.0), 3))
            order by o.price / o.percent)
     from public.startup_offers o join public.startup_holdings h on h.startup_id = o.startup_id and h.owner_id = o.seller_id
    where o.startup_id = p_startup and o.status = 'open' and o.seller_id <> uid and not private.is_blocked_between(uid, o.seller_id)), '[]'::jsonb);
end $$;

-- Buying offered shares: the price must still sit near the value, the buyer pays the transfer tax on top, the seller pays tax
-- on the gain, and the same offer bought again by the same player returns what was bought without charging again.
create or replace function public.buy_startup_offer(p_offer uuid, p_currency text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.startup_offers; s public.startups; h public.startup_holdings; fair numeric; basis numeric; gain numeric;
        tax numeric; gtax numeric; bcc text; scc text;
begin
  perform private.require_free(uid, 'trade');
  select * into o from public.startup_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status = 'sold' and o.buyer_id = uid then
    return jsonb_build_object('startupID', o.startup_id, 'percent', o.percent, 'price', o.price, 'repeated', true);
  end if;
  if o.status <> 'open' then raise exception 'offer_expired' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'startup_buy', 30);
  select * into s from public.startups where id = o.startup_id for update;
  select * into h from public.startup_holdings where startup_id = o.startup_id and owner_id = o.seller_id for update;
  if s.status not in ('raising', 'live') then raise exception 'startup_closed' using errcode = 'P0001'; end if;
  if p_currency is distinct from s.currency then raise exception 'currency_mismatch' using errcode = 'P0001'; end if;
  if h.owner_id is null or h.percent + 1e-9 < o.percent then raise exception 'too_many' using errcode = 'P0001'; end if;
  if uid = o.seller_id or private.linked(uid, o.seller_id) then raise exception 'linked_parties' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, o.seller_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if uid = s.founder_id or private.linked(uid, s.founder_id) then raise exception 'linked_to_founder' using errcode = 'P0001'; end if;
  if now() < h.bought_at + private.weeks(private.cs_const('lock_days')::int) then raise exception 'locked' using errcode = 'P0001'; end if;
  fair := private.cs_real_value(s) * o.percent / 100;
  if o.price < fair * private.cs_const('band_low') - 0.005 or o.price > fair * private.cs_const('band_high') + 0.005 then raise exception 'outside_band' using errcode = 'P0001'; end if;
  select country_code into bcc from public.profiles where id = uid;
  select country_code into scc from public.profiles where id = o.seller_id;
  basis := h.paid * o.percent / h.percent;
  gain := o.price - basis;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  gtax := round(greatest(0, gain) * private.gains_tax_rate(scc), 2);
  if h.percent - o.percent <= 1e-9 then delete from public.startup_holdings where startup_id = s.id and owner_id = o.seller_id;
  else update public.startup_holdings set percent = percent - o.percent, paid = paid - basis where startup_id = s.id and owner_id = o.seller_id; end if;
  insert into public.startup_holdings (startup_id, owner_id, link_key, percent, paid) values (s.id, uid, private.link_key(uid), o.percent, o.price)
    on conflict (startup_id, owner_id) do update set percent = public.startup_holdings.percent + excluded.percent, paid = public.startup_holdings.paid + excluded.paid, bought_at = now();
  update public.startup_offers set status = 'sold', buyer_id = uid where id = o.id;
  perform private.settle(uid, -(o.price + tax), s.currency, 'startup_share_purchase', o.id::text, 'Bought shares in ' || s.name,
    jsonb_build_object('startupID', s.id, 'percent', o.percent, 'price', o.price, 'transferTax', tax));
  perform private.settle(o.seller_id, o.price - gtax, s.currency, 'startup_share_sale', o.id::text, 'Sold shares in ' || s.name,
    jsonb_build_object('startupID', s.id, 'percent', o.percent, 'price', o.price, 'gainsTax', gtax, 'gain', gain));
  perform private.treasury_post(bcc, tax, 'startup_transfer_tax', s.id::text);
  perform private.treasury_post(scc, gtax, 'startup_gains_tax', s.id::text);
  return jsonb_build_object('startupID', s.id, 'percent', o.percent, 'price', o.price, 'transferTax', tax, 'gainsTax', gtax, 'repeated', false);
end $$;

revoke all on function private.cs_tick(), private.cs_fill_open(text), private.cs_open_bot_startup(text, int), private.cs_bot_invest(public.startups, text),
  private.cs_release(public.startups), private.cs_bot_new(text), private.cs_bot_for(text, uuid, text) from public, anon, authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on function public.startup_market(text), public.list_startup(text, text, text, text, numeric, numeric, text),
  public.report_startup_progress(uuid, int, numeric, numeric), public.report_startup_closed(uuid), public.invest_in_startup(uuid, numeric, text, text),
  public.offer_startup_shares(uuid, numeric, numeric, text), public.cancel_startup_offer(uuid), public.startup_offers_for(uuid),
  public.buy_startup_offer(uuid, text) to authenticated;
