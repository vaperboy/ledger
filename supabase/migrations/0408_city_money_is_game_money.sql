CREATE OR REPLACE FUNCTION private.city_service_close(p_offer uuid, p_by text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o public.city_service_offers; j public.city_service_jobs; payer uuid; provider uuid; company text; paid bigint; charged bigint;
begin
  select * into o from public.city_service_offers where id = p_offer for update;
  if o.job_id is not null then
    select * into j from public.city_service_jobs where id = o.job_id for update;
    if j.stage not in ('waiting', 'called', 'advertised', 'left') then raise exception 'job_gone' using errcode = 'P0001'; end if;
  end if;
  if o.sort = 'call' then payer := o.from_id; provider := o.to_id; company := o.to_company;
  elsif o.job_id is not null and j.owner_id is null then payer := null; provider := o.from_id; company := o.from_company;
  else payer := o.to_id; provider := o.from_id; company := o.from_company;
  end if;
  perform private.city_service_pair(payer, provider);
  paid := o.price;
  if payer is not null then
    charged := o.price;
    if not private.city_can_pay(payer, charged) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
    perform private.city_note(payer, -charged, 'city_service_paid', 'Service paid', 'Paid for work done on your request.', o.id::text,
      jsonb_build_object('tone', 'n', 'companyKey', case when o.sort = 'call' then o.from_company else o.to_company end));
  end if;
  perform private.city_note(provider, paid, 'city_job', 'Job done', 'Payment for a job your company carried out.', o.id::text,
    jsonb_build_object('tone', 'good', 'companyKey', company));
  insert into public.city_service_done (payer_id, provider_id, provider_company, price) values (payer, provider, company, o.price);
  update public.city_service_offers set status = 'accepted', accepted_by = p_by, answered_at = now() where id = o.id;
  if o.job_id is not null then
    update public.city_service_jobs set stage = 'taken' where id = o.job_id;
    update public.city_service_offers set status = 'declined', answered_at = now() where job_id = o.job_id and status in ('open', 'approved') and id <> o.id;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.city_service_advertise(p_job uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); j public.city_service_jobs; fee bigint;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  j := private.city_service_my_job(uid, p_job);
  if j.stage = 'advertised' then return 0; end if;
  fee := greatest(1, round(private.city_service_market(j.kind) * private.city_num('serviceAdvertPercent') / 100));
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_note(uid, -fee, 'city_service_advert', 'Job advertised', 'Fee for putting the job on the map.', j.id::text, jsonb_build_object('tone', 'n'));
  update public.city_service_jobs set stage = 'advertised' where id = j.id;
  return fee;
end $function$;

CREATE OR REPLACE FUNCTION public.city_service_approach(p_company text, p_to uuid, p_to_company text, p_kind text, p_price bigint, p_listing uuid DEFAULT NULL::uuid, p_quantity integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); t text; theirs text; made uuid; fee bigint; l public.player_market_listings; unit bigint;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  t := private.city_service_company(uid, p_company);
  if p_to = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  theirs := private.city_service_company(p_to, p_to_company);
  if private.is_blocked_between(uid, p_to) or exists (select 1 from public.city_service_mutes m where m.owner_id = p_to and m.muted_id = uid and m.muted_company = p_company) then
    raise exception 'muted' using errcode = 'P0001';
  end if;
  if private.linked(uid, p_to) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_service_offers where from_id = uid and from_company = p_company and sort in ('service', 'order')
        and created_at > now() - interval '1 day') >= private.city_service_daily(uid, p_company) then
    raise exception 'offer_limit' using errcode = 'P0001';
  end if;
  perform private.city_service_capacity(uid, p_company);
  if exists (select 1 from public.city_service_offers where from_id = uid and to_id = p_to and to_company = p_to_company and status in ('open', 'approved') and sort in ('service', 'order')) then
    raise exception 'already_offered' using errcode = 'P0001';
  end if;
  if p_listing is null then
    if private.city_service_market(p_kind, t) is null or t = theirs then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
    perform private.city_service_check_price(p_price, private.city_service_market(p_kind, t), private.city_num('servicePriceCeilingPercent')::int);
    perform private.city_service_pair(p_to, uid);
  else
    select * into l from public.player_market_listings where id = p_listing and seller_id = uid and status = 'live' and kind = 'goods';
    if not found or p_quantity is null or p_quantity < 1 or p_quantity > l.quantity then raise exception 'not_found' using errcode = 'P0001'; end if;
    if not exists (select 1 from public.city_trade_uses u where u.trade = theirs and u.good = l.good) then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
    unit := greatest(1, round(l.unit_price));
  end if;
  fee := greatest(1, round(private.city_num('serviceOfferFee')));
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.city_service_offers (sort, from_id, from_company, to_id, to_company, kind, listing_id, quantity, price, expires_at)
    values (case when p_listing is null then 'service' else 'order' end, uid, p_company, p_to, p_to_company,
      case when p_listing is null then p_kind end, p_listing, case when p_listing is not null then p_quantity end, coalesce(unit, p_price),
      now() + make_interval(days => private.city_num('serviceWaitDays')::int)) returning id into made;
  perform private.city_note(uid, -fee, 'city_service_fee', 'Offer sent', 'Cost of sending an offer to another business.', made::text, jsonb_build_object('tone', 'n', 'companyKey', p_company));
  perform private.city_service_tell(p_to, 'city_service_offer', 'Offer received', 'A business has sent your company an offer.', made::text, 'bid');
  perform private.city_service_manager(made);
  return made;
end $function$;

CREATE OR REPLACE FUNCTION private.city_service_deal_tick()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d public.city_service_deals; paid bigint; charged bigint; ref text;
begin
  for d in select * from public.city_service_deals where ended_at is null and next_due <= now() order by next_due for update skip locked loop
    if private.city_service_name(d.provider_id, d.provider_company) is null or private.city_service_name(d.payer_id, d.payer_company) is null
       or private.linked(d.payer_id, d.provider_id) or private.is_blocked_between(d.payer_id, d.provider_id) then
      perform private.city_service_end_deal(d.id, 'gone');
      continue;
    end if;
    charged := d.price;
    paid := d.price;
    if not private.city_can_pay(d.payer_id, charged) then
      perform private.city_service_end_deal(d.id, 'funds');
      continue;
    end if;
    ref := d.id::text || ':' || (d.runs + 1);
    perform private.city_note(d.payer_id, -charged, 'city_service_paid', 'Service paid', 'Weekly service.', ref,
      jsonb_build_object('tone', 'n', 'companyKey', d.payer_company));
    perform private.city_note(d.provider_id, paid, 'city_job', 'Job done', 'Weekly service for a customer.', ref,
      jsonb_build_object('tone', 'good', 'companyKey', d.provider_company));
    insert into public.city_service_done (payer_id, provider_id, provider_company, price) values (d.payer_id, d.provider_id, d.provider_company, d.price);
    update public.city_service_deals set runs = d.runs + 1, next_due = now() + make_interval(days => private.city_num('serviceDealDays')::int) where id = d.id;
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.city_service_desk(p_company text, p_country text, p_city text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); t text; sent int;
begin
  t := private.city_service_company(uid, p_company);
  select count(*) into sent from public.city_service_offers where from_id = uid and from_company = p_company and sort in ('service', 'order')
    and created_at > now() - interval '1 day';
  return jsonb_build_object(
    'fee', private.city_num('serviceOfferFee'),
    'left', greatest(0, private.city_service_daily(uid, p_company) - sent),
    'daily', private.city_service_daily(uid, p_company),
    'services', coalesce((select jsonb_agg(jsonb_build_object('kind', k.kind, 'name', k.name, 'market', k.market) order by k.name)
      from public.city_service_kinds k where k.trade = t), '[]'::jsonb),
    'goods', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'good', l.good, 'quantity', l.quantity,
        'price', greatest(1, round(l.unit_price))) order by l.good, l.id)
      from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.kind = 'goods' and l.quantity > 0), '[]'::jsonb),
    'businesses', coalesce((select jsonb_agg(row) from (
      select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name, 'trade', private.city_trade_id(c.trade),
        'address', h.address, 'area', h.area,
        'uses', coalesce((select jsonb_agg(u.good order by u.good) from public.city_trade_uses u where u.trade = private.city_trade_id(c.trade)), '[]'::jsonb)) as row
      from public.companies_public c
      join public.profiles f on f.id = c.owner_id
      left join lateral (select p.address, p.area from public.city_holds x join public.city_places p on p.id = x.place_id
        where x.owner_id = c.owner_id and x.company_key = c.company_key and p.country_code = p_country and p.city_id = p_city
        order by p.id limit 1) h on true
      where c.owner_id <> uid and c.country = p_country and not f.is_bot and f.deleted_at is null and not private.is_computer(c.owner_id)
        and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
        and not exists (select 1 from public.city_service_mutes m where m.owner_id = c.owner_id and m.muted_id = uid and m.muted_company = p_company)
      order by (h.address is null), f.last_seen_at desc nulls last, c.name, c.company_key
      limit 60) q), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION private.city_agent_sold()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m public.city_agent_mandates; l public.home_listings; base numeric; charged bigint; paid bigint;
begin
  select * into l from public.home_listings where id = new.id;
  if l.status <> 'sold' then return null; end if;
  select * into m from public.city_agent_mandates where listing_id = l.id and status in ('asked', 'accepted') for update;
  if not found then return null; end if;
  if m.status = 'asked' or l.buyer_id is not distinct from m.agent_id or private.linked(l.buyer_id, m.agent_id) or private.linked(l.seller_id, m.agent_id) then
    update public.city_agent_mandates set status = 'ended' where id = m.id;
    return null;
  end if;
  base := l.price * m.fee_mille / 1000;
  charged := floor(base);
  paid := charged;
  if charged < 1 or not private.city_can_pay(l.seller_id, charged) then
    update public.city_agent_mandates set status = 'ended' where id = m.id;
    return null;
  end if;
  perform private.city_note(l.seller_id, -charged, 'city_service_paid', 'Estate agent paid', 'The fee for selling your home.', m.id::text, jsonb_build_object('tone', 'n'));
  perform private.city_note(m.agent_id, paid, 'city_job', 'Home sold', 'Your agency sold a home.', m.id::text,
    jsonb_build_object('tone', 'good', 'companyKey', m.agent_company));
  update public.city_agent_mandates set status = 'sold', sold_at = now(), fee = paid where id = m.id;
  return null;
end $function$;
