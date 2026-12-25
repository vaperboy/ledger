update public.city_rules set value = 24 where key = 'townJobWaitHours';

create or replace function private.town_bid() returns int language plpgsql security definer set search_path = '' as $$
declare j record; w record; price bigint; made uuid; n int := 0;
begin
  for j in select s.*, q.country_code from public.city_service_jobs s join public.city_places q on q.id = s.place_id
            where s.stage = 'advertised' and s.owner_id is not null and not private.is_computer(s.owner_id) and s.expires_at > now()
              and s.opened_at <= now() - make_interval(hours => private.city_num('townJobWaitHours')::int)
              and not exists (select 1 from public.city_service_offers f where f.job_id = s.id and f.status in ('open', 'approved'))
              and not exists (select 1 from public.city_service_offers f where f.job_id = s.id and not private.is_computer(f.from_id) and f.from_id <> s.owner_id
                               and f.created_at > now() - make_interval(hours => private.city_num('townJobWaitHours')::int))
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

create or replace function private.city_service_served() returns trigger language plpgsql security definer set search_path = '' as $$
declare provider uuid; company text; t text; place text;
begin
  if new.status <> 'accepted' or old.status = 'accepted' or new.job_id is null then return new; end if;
  if new.sort = 'call' then provider := new.to_id; company := new.to_company;
  else provider := new.from_id; company := new.from_company;
  end if;
  if private.is_computer(provider) then return new; end if;
  select private.city_trade_id(trade) into t from public.companies_public where owner_id = provider and company_key = company;
  select place_id into place from public.city_service_jobs where id = new.job_id;
  if t is not null and place is not null then
    insert into public.city_service_customers (provider_id, provider_company, trade, place_id) values (provider, company, t, place);
  end if;
  return new;
end $$;

create or replace function public.city_service_providers(p_job uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); j public.city_service_jobs;
begin
  select * into j from public.city_service_jobs where id = p_job and owner_id = uid and expires_at > now();
  if not found then raise exception 'job_gone' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(row) from (
    select jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name, 'trade', k.trade, 'market', k.market,
      'done', (select count(*)::int from public.city_service_done d where d.payer_id = uid and d.provider_id = c.owner_id and d.provider_company = c.company_key),
      'total', case when private.is_computer(c.owner_id) then 0 else (select count(*)::int from public.city_service_done d where d.provider_id = c.owner_id and d.provider_company = c.company_key
                  and d.done_at > now() - interval '30 days') end) as row
    from public.companies_public c
    join public.profiles f on f.id = c.owner_id
    join public.city_service_kinds k on k.kind = j.kind and k.trade = private.city_trade_id(c.trade)
    where c.owner_id <> uid and c.country = (select country_code from public.city_places where id = j.place_id)
      and not f.is_bot and f.deleted_at is null
      and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
    order by (select count(*) from public.city_service_done d where d.payer_id = uid and d.provider_id = c.owner_id and d.provider_company = c.company_key) desc,
      private.is_computer(c.owner_id), f.last_seen_at desc nulls last, c.name, c.company_key
    limit 30) q), '[]'::jsonb);
end $$;
