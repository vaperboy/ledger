\ir fixtures/market.sql
\ir fixtures/town.sql

do $$
declare ann uuid := pg_temp.mk('Ann Viewer'); bea uuid := pg_temp.mk('Bea Baker'); res uuid; got jsonb; first jsonb; place text;
begin
  perform pg_temp.world();
  res := pg_temp.resident(0);
  perform pg_temp.hold(res, 'Bakery');
  place := pg_temp.hold(bea, 'Bakery');
  update public.companies_public set price_level = -1 where owner_id = bea;
  update public.profiles set privacy = 'public' where id in (bea, res);
  perform pg_temp.as_user(ann);
  got := public.city_companies('NO');
  select e into first from jsonb_array_elements(got) e where (e ->> 'rank')::int = 1;
  if first ->> 'owner' <> 'Bea Baker' or (first ->> 'priceLevel')::int <> -1 or first ->> 'placeID' <> place then raise exception 'a real rival is not first: %', first; end if;
  if (select count(*) from jsonb_array_elements(got) e) < 2 or first ? 'computer' then raise exception 'the list is wrong: %', got; end if;
  got := public.market_competitors('Bakery', 'Oslo', 'NO');
  if got -> 0 -> 'owner' ->> 'displayName' <> 'Bea Baker' or jsonb_array_length(got) < 2 then raise exception 'the page does not start with the real rival: %', got; end if;
end $$;

do $$
declare spared record; n int; before int; after int; top_before int; top_after int; gone private.city_closures;
begin
  perform private.city_is_open('NO', 'oslo');
  perform private.city_fill_one('NO', 'oslo');
  delete from private.city_closures;
  update public.city_holds set since = now() - interval '2 days';
  select count(*) into before from private.city_fake f join public.city_places p on p.id = f.place_id where p.country_code = 'NO' and p.city_id = 'oslo';
  if before < 4 then raise exception 'the city was not filled: %', before; end if;
  select max(x.n) into top_before from (select c.trade, count(*) n from public.city_holds h join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
    join public.city_places p on p.id = h.place_id where p.country_code = 'NO' and p.city_id = 'oslo' group by 1) x;

  update public.city_rules set value = 0 where key = 'rivalLossMille';
  perform private.city_close_losers();
  if exists (select 1 from private.city_closures) then raise exception 'closed a company that loses nothing'; end if;
  update public.city_rules set value = 1000000 where key = 'rivalLossMille';

  select h.place_id, h.owner_id, f.company_key into spared from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id
   where p.country_code = 'NO' and p.city_id = 'oslo' and not private.city_company_busy(h.owner_id, f.company_key, h.place_id)
     and exists (select 1 from public.city_trades t join public.companies_public c on c.owner_id = h.owner_id and c.company_key = f.company_key
       where t.use = any (p.uses) and t.name <> c.trade and private.city_place_refusal(p, t.category) is null)
   order by h.place_id limit 1;
  if not found then raise exception 'no company with room for a replacement'; end if;
  insert into public.city_service_offers (sort, from_id, from_company, to_id, to_company, kind, price, expires_at)
    select 'service', pg_temp.resident(2), 'busy', h.owner_id, f.company_key, 'burstPipe', 100, now() + interval '1 day'
      from private.city_fake f join public.city_holds h on h.place_id = f.place_id where h.place_id <> spared.place_id;

  insert into public.city_service_offers (sort, from_id, from_company, to_id, to_company, kind, price, expires_at)
    select 'service', pg_temp.resident(2), 'last', spared.owner_id, spared.company_key, 'burstPipe', 100, now() + interval '1 day';
  perform private.city_close_losers();
  if exists (select 1 from private.city_closures where country_code = 'NO' and city_id = 'oslo') then raise exception 'closed one with an open offer'; end if;
  update public.city_service_offers set status = 'declined' where from_company = 'last';

  insert into public.city_service_deals (offer_id, payer_id, payer_company, provider_id, provider_company, kind, price, next_due)
    values (gen_random_uuid(), pg_temp.resident(2), 'x', spared.owner_id, spared.company_key, 'burstPipe', 100, now() + interval '7 days');
  perform private.city_close_losers();
  if exists (select 1 from private.city_closures where country_code = 'NO' and city_id = 'oslo') then raise exception 'closed one with an open deal'; end if;
  update public.city_service_deals set ended_at = now(), ended_reason = 'payer';

  perform private.city_close_losers();
  perform private.city_close_losers();
  select count(*) into n from private.city_closures where country_code = 'NO' and city_id = 'oslo';
  if n <> 1 then raise exception 'closed % in one day', n; end if;
  select * into gone from private.city_closures where country_code = 'NO' and city_id = 'oslo';
  if gone.place_id <> spared.place_id then raise exception 'closed the wrong one'; end if;
  if exists (select 1 from public.city_holds where place_id = gone.place_id) then raise exception 'the company is still there'; end if;
  select count(*) into after from private.city_fake f join public.city_places p on p.id = f.place_id where p.country_code = 'NO' and p.city_id = 'oslo';
  if after <> before - 1 then raise exception 'more than one company went: % %', before, after; end if;

  perform private.city_fill_one('NO', 'oslo');
  select count(*) into after from private.city_fake f join public.city_places p on p.id = f.place_id where p.country_code = 'NO' and p.city_id = 'oslo';
  if after <> before then raise exception 'no replacement: % %', before, after; end if;
  if exists (select 1 from public.city_holds h join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
       where h.place_id = gone.place_id and c.trade = gone.trade) then raise exception 'the same trade opened again in the same place'; end if;
  select max(x.n) into top_after from (select c.trade, count(*) n from public.city_holds h join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
    join public.city_places p on p.id = h.place_id where p.country_code = 'NO' and p.city_id = 'oslo' group by 1) x;
  if top_after > top_before then raise exception 'a trade grew past the city limit: % %', top_before, top_after; end if;

  update private.city_closures set day = day - 1;
  update public.city_service_offers set status = 'declined';
  update public.city_holds set since = now() - interval '2 days';
  perform private.city_close_losers();
  if (select count(*) from private.city_closures where country_code = 'NO' and city_id = 'oslo') <> 2 then raise exception 'the next day closed nothing'; end if;
end $$;

do $$
declare ann uuid := pg_temp.mk('Cara Owner'); pip uuid := pg_temp.mk('Pip Plumber'); w uuid := pg_temp.resident(3); place text; job uuid; offer uuid; rows jsonb;
begin
  update public.city_service_offers set status = 'declined';
  delete from public.city_service_jobs;
  place := pg_temp.hold(ann, 'Bakery');
  perform pg_temp.hold(w, (select name from public.city_trades where trade = 'plumber'));
  insert into public.city_service_jobs (place_id, owner_id, kind, stage, opened_at, expires_at)
    values (place, ann, 'burstPipe', 'advertised', now() - interval '23 hours', now() + interval '2 days') returning id into job;
  if private.town_bid() <> 0 then raise exception 'came before a day had passed'; end if;
  update public.city_service_jobs set opened_at = now() - interval '25 hours' where id = job;
  insert into public.city_service_offers (sort, job_id, from_id, from_company, to_id, kind, price, status, expires_at, created_at)
    values ('bid', job, pip, 'pip.fix', ann, 'burstPipe', 2100, 'declined', now() + interval '2 days', now() - interval '2 hours');
  if private.town_bid() <> 0 then raise exception 'did not let the real player come first'; end if;
  update public.city_service_offers set created_at = now() - interval '26 hours' where job_id = job;
  if private.town_bid() <> 1 then raise exception 'the job stayed a dead end'; end if;
  select f.id into offer from public.city_service_offers f join private.computer_players c on c.user_id = f.from_id where f.job_id = job and f.status = 'open';
  if (select price from public.city_service_offers where id = offer) <> private.city_service_market('burstPipe', 'plumber') then raise exception 'not the going price'; end if;
  perform pg_temp.as_user(ann);
  if public.city_service_answer(offer, true) <> 'accepted' then raise exception 'the player cannot accept'; end if;
  if exists (select 1 from public.city_service_customers where provider_id in (select user_id from private.computer_players)) then raise exception 'a computer-run company gained standing'; end if;
  insert into public.city_service_jobs (place_id, owner_id, kind, stage, expires_at)
    values (pg_temp.hold(ann, 'Bakery'), ann, 'burstPipe', 'advertised', now() + interval '2 days') returning id into job;
  rows := public.city_service_providers(job);
  if exists (select 1 from jsonb_array_elements(rows) e join private.computer_players c on c.user_id = (e ->> 'ownerID')::uuid where (e ->> 'total')::int <> 0) then
    raise exception 'computer-run companies earned a rating bonus'; end if;
end $$;
