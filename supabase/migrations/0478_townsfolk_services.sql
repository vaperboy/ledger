create or replace function private.city_service_close(p_offer uuid, p_by text) returns void language plpgsql security definer set search_path = '' as $$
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
  paid := round(o.price / private.market_fx(private.wallet_currency(provider)));
  if payer is not null then
    if private.is_computer(payer) then
      if not private.town_pay(payer, o.price, 'paid', provider) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
    else
      charged := round(o.price / private.market_fx(private.wallet_currency(payer)));
      if not private.city_can_pay(payer, charged) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
      perform private.city_note(payer, -charged, 'city_service_paid', 'Service paid', 'Paid for work done on your request.', o.id::text,
        jsonb_build_object('tone', 'n', 'companyKey', case when o.sort = 'call' then o.from_company else o.to_company end));
    end if;
  end if;
  perform private.city_note(provider, paid, 'city_job', 'Job done', 'Payment for a job your company carried out.', o.id::text,
    jsonb_build_object('tone', 'good', 'companyKey', company));
  perform private.town_earn(provider, o.price, payer);
  insert into public.city_service_done (payer_id, provider_id, provider_company, price) values (payer, provider, company, o.price);
  update public.city_service_offers set status = 'accepted', accepted_by = p_by, answered_at = now() where id = o.id;
  if o.job_id is not null then
    update public.city_service_jobs set stage = 'taken' where id = o.job_id;
    update public.city_service_offers set status = 'declined', answered_at = now() where job_id = o.job_id and status in ('open', 'approved') and id <> o.id;
  end if;
end $$;

create or replace function public.city_service_providers(p_job uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs;
begin
  select * into j from public.city_service_jobs where id = p_job and owner_id = uid and expires_at > now();
  if not found then raise exception 'job_gone' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(row) from (
    select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name, 'trade', k.trade, 'market', k.market,
      'done', (select count(*)::int from public.city_service_done d where d.payer_id = uid and d.provider_id = c.owner_id and d.provider_company = c.company_key),
      'total', (select count(*)::int from public.city_service_done d where d.provider_id = c.owner_id and d.provider_company = c.company_key
                  and d.done_at > now() - interval '30 days')) as row
    from public.companies_public c
    join public.profiles f on f.id = c.owner_id
    join public.city_service_kinds k on k.kind = j.kind and k.trade = private.city_trade_id(c.trade)
    where c.owner_id <> uid and c.country = (select country_code from public.city_places where id = j.place_id)
      and not f.is_bot and f.deleted_at is null
      and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
    order by (select count(*) from public.city_service_done d where d.payer_id = uid and d.provider_id = c.owner_id and d.provider_company = c.company_key) desc,
      f.last_seen_at desc nulls last, c.name, c.company_key
    limit 30) q), '[]'::jsonb);
end $$;

create function private.town_post_jobs() returns int language plpgsql security definer set search_path = '' as $$
declare h record; p public.city_places; kinds text[]; pick text; made uuid; n int := 0; day text := (now() at time zone 'utc')::date::text; roll bigint;
begin
  for h in select ho.place_id, ho.owner_id from public.city_holds ho join private.computer_players c on c.user_id = ho.owner_id where c.resident and not c.paused order by ho.place_id loop
    select * into p from public.city_places where id = h.place_id;
    continue when p.floors < 1 or exists (select 1 from public.city_service_jobs where place_id = p.id and opened_at > now() - make_interval(days => private.city_num('serviceCooldownDays')::int));
    roll := private.city_hash(p.id || ':town:' || day);
    continue when roll % 1000 >= private.city_num('serviceChanceMille') + p.floors;
    select array_agg(distinct kind order by kind) into kinds from public.city_service_kinds where min_floors <= p.floors;
    pick := kinds[1 + (private.city_stir(roll, 1) % array_length(kinds, 1))::int];
    continue when private.town_cash(h.owner_id) < private.city_service_market(pick);
    made := null;
    insert into public.city_service_jobs (place_id, owner_id, kind, stage, expires_at)
      values (p.id, h.owner_id, pick, 'advertised', now() + make_interval(days => private.city_num('serviceWaitDays')::int))
      on conflict do nothing returning id into made;
    if made is not null then n := n + 1; end if;
  end loop;
  return n;
end $$;

create function private.town_delay(p_id uuid) returns interval language sql immutable set search_path = '' as $$
  select make_interval(mins => (120 + abs(hashtextextended(p_id::text, 0)) % 1200)::int);
$$;

create function private.town_answer() returns int language plpgsql security definer set search_path = '' as $$
declare o public.city_service_offers; l public.player_market_listings; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_role text := current_setting('request.jwt.claim.role', true);
begin
  for o in select f.* from public.city_service_offers f join private.computer_players c on c.user_id = f.to_id
            where not c.paused and f.status = 'open' and f.expires_at > now() and f.created_at + private.town_delay(f.id) <= now()
              and not private.is_computer(f.from_id) order by f.price, f.created_at, f.id loop
    continue when not exists (select 1 from public.city_service_offers where id = o.id and status = 'open');
    begin
      if o.sort = 'order' then
        select * into l from public.player_market_listings where id = o.listing_id;
        if not private.town_pay(o.to_id, round(l.unit_price * o.quantity * private.market_fx(l.currency), 2), 'paid', o.from_id) then
          raise exception 'insufficient_funds' using errcode = 'P0001';
        end if;
        perform set_config('request.jwt.claim.sub', o.to_id::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
        perform public.player_market_buy(o.listing_id, o.id, o.quantity, false);
        update public.city_service_offers set status = 'accepted', accepted_by = 'owner', answered_at = now() where id = o.id;
      else
        perform private.city_service_close(o.id, 'owner');
      end if;
      perform private.city_service_tell(o.from_id, 'city_service_answer', 'Offer accepted', 'Your offer or request was accepted.', o.id::text || ':yes', 'bid');
    exception when sqlstate 'P0001' then
      update public.city_service_offers set status = 'declined', answered_at = now() where id = o.id;
      if o.sort = 'call' then update public.city_service_jobs set stage = 'waiting' where id = o.job_id and stage = 'called'; end if;
      perform private.city_service_tell(o.from_id, 'city_service_answer', 'Offer declined', 'Your offer or request was declined.', o.id::text || ':no', 'bid');
    end;
    n := n + 1;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claim.role', coalesce(was_role, ''), true);
  return n;
end $$;

create function private.town_bid() returns int language plpgsql security definer set search_path = '' as $$
declare j record; w record; price bigint; made uuid; n int := 0;
begin
  for j in select s.*, q.country_code from public.city_service_jobs s join public.city_places q on q.id = s.place_id
            where s.stage = 'advertised' and s.owner_id is not null and not private.is_computer(s.owner_id) and s.expires_at > now()
              and s.opened_at <= now() - make_interval(hours => private.city_num('townJobWaitHours')::int)
              and not exists (select 1 from public.city_service_offers f where f.job_id = s.id and f.status in ('open', 'approved'))
            order by s.opened_at, s.id loop
    select c.owner_id, c.company_key into w from public.companies_public c join private.computer_players r on r.user_id = c.owner_id
      join public.city_service_kinds k on k.kind = j.kind and k.trade = private.city_trade_id(c.trade)
     where r.resident and not r.paused and c.country = j.country_code
       and not exists (select 1 from public.city_service_offers f where f.from_id = c.owner_id and f.status in ('open', 'approved'))
       and not exists (select 1 from public.city_service_offers f where f.job_id = j.id and f.from_id = c.owner_id)
       and not private.is_blocked_between(c.owner_id, j.owner_id)
     order by private.city_hash(j.id::text || c.owner_id::text), c.owner_id limit 1;
    continue when not found;
    price := private.city_service_market(j.kind, private.city_service_company(w.owner_id, w.company_key));
    begin
      perform private.city_service_pair(j.owner_id, w.owner_id);
    exception when sqlstate 'P0001' then
      continue;
    end;
    insert into public.city_service_offers (sort, job_id, from_id, from_company, to_id, kind, price, expires_at)
      values ('bid', j.id, w.owner_id, w.company_key, j.owner_id, j.kind, price, j.expires_at) returning id into made;
    perform private.city_service_tell(j.owner_id, 'city_service_offer', 'Offer received', 'A company offers to do the job on your building.', made::text, 'bid');
    n := n + 1;
  end loop;
  return n;
end $$;

revoke all on function private.town_post_jobs(), private.town_delay(uuid), private.town_answer(), private.town_bid() from public, anon, authenticated;
