\ir fixtures/market.sql
\ir fixtures/town.sql

do $$
declare t uuid; w uuid; ann uuid := pg_temp.mk('Ann Plumber'); place text; job uuid; offer uuid; cash numeric; before numeric; n int; mine text;
begin
  perform pg_temp.world();
  t := pg_temp.resident(0); w := pg_temp.resident(1);
  place := pg_temp.hold(t, 'Bakery');
  update public.city_rules set value = 1000 where key = 'serviceChanceMille';
  if private.town_post_jobs() < 1 then raise exception 'no job posted'; end if;
  select id into job from public.city_service_jobs where place_id = place and owner_id = t and stage = 'advertised';
  if job is null then raise exception 'the job is not on the map'; end if;
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    select ann, 'ann.fix', 'Ann Fix', tr.name, 'Oslo', 'NO' from public.city_service_jobs j
      join public.city_service_kinds k on k.kind = j.kind join public.city_trades tr on tr.trade = k.trade where j.id = job order by tr.trade limit 1;
  insert into public.city_service_offers (sort, job_id, from_id, from_company, to_id, kind, price, expires_at)
    select 'bid', j.id, ann, 'ann.fix', t, j.kind, private.city_service_market(j.kind, private.city_service_company(ann, 'ann.fix')), now() + interval '3 days'
      from public.city_service_jobs j where j.id = job returning id into offer;
  if private.town_answer() <> 0 then raise exception 'answered at once'; end if;
  update public.city_service_offers set created_at = now() - interval '23 hours' where id = offer;
  cash := private.town_cash(t);
  before := private.money_balance(ann);
  if private.town_answer() <> 1 then raise exception 'not answered'; end if;
  if (select status from public.city_service_offers where id = offer) <> 'accepted' then raise exception 'not accepted'; end if;
  if private.money_balance(ann) <= before or private.town_cash(t) >= cash then raise exception 'money did not move'; end if;
  if cash - private.town_cash(t) <> (select price from public.city_service_offers where id = offer) then raise exception 'paid the wrong sum'; end if;

  perform pg_temp.as_user(ann);
  mine := pg_temp.hold(ann, 'Bakery');
  insert into public.city_service_jobs (place_id, owner_id, kind, stage, opened_at, expires_at) values (mine, ann, 'burstPipe', 'advertised', now(), now() + interval '3 days') returning id into job;
  perform pg_temp.hold(w, (select name from public.city_trades where trade = 'plumber'));
  if private.town_bid() <> 0 then raise exception 'a player gets no first chance'; end if;
  update public.city_service_jobs set opened_at = now() - interval '13 hours' where id = job;
  if private.town_bid() <> 1 or private.town_bid() <> 0 then raise exception 'one offer for one job'; end if;
  select id into offer from public.city_service_offers where job_id = job and from_id = w;
  update private.computer_players set cash = 0 where user_id = w;
  if public.city_service_answer(offer, true) <> 'accepted' then raise exception 'the player cannot accept'; end if;
  if private.town_cash(w) <> (select price from public.city_service_offers where id = offer) then raise exception 'the provider was not paid'; end if;

  insert into public.city_service_offers (sort, from_id, from_company, to_id, to_company, kind, price, expires_at, created_at)
    select 'service', ann, 'ann.fix', t, c.company_key, 'burstPipe', 2100, now() + interval '3 days', now() - interval '23 hours' from public.companies_public c where c.owner_id = t limit 1
    returning id into offer;
  update private.computer_players set cash = 0 where user_id = t;
  perform private.town_answer();
  if (select status from public.city_service_offers where id = offer) <> 'declined' or private.town_cash(t) <> 0 then raise exception 'spent money it does not have'; end if;
end $$;
