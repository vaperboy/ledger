alter table public.agencies
  add column nerve text check (nerve in ('safe', 'mixed', 'risky')),
  add column price numeric(14, 2) check (price > 0),
  add column jobs int check (jobs between 1 and 100),
  add column currency text,
  add column turn numeric not null default 0;

alter table public.agency_orders add column currency text;

create function private.agency_week_used(uid uuid, k text) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.agency_orders o where o.agency_id = uid and o.agency_key = k and o.accepted_at > now() - interval '7 days';
$$;

create or replace function private.agency_stars(uid uuid, k text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('rating', round(avg(o.stars), 1), 'ratings', count(o.stars), 'jobs', count(*) filter (where o.status <> 'offered'))
    from public.agency_orders o where o.agency_id = uid and o.agency_key = k;
$$;

create or replace function private.agency_fee(o public.agency_orders) returns void language plpgsql security definer set search_path = '' as $$
declare share numeric := round(o.price * private.pm_num('agency.fee_share'), 2); cur text := private.wallet_currency(o.agency_id);
begin
  if o.currency is not null then share := round(private.fx_convert(share, o.currency, cur), 2); end if;
  perform private.settle(o.agency_id, share, cur, 'agency_fee', o.id::text, 'Fee for the campaign for ' || o.buyer_name,
    jsonb_build_object('orderID', o.id, 'amount', share, 'companyKey', o.agency_key, 'name', o.buyer_name));
end $$;

create or replace function public.agency_publish(p_agencies jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_agencies is null or jsonb_typeof(p_agencies) <> 'array' or jsonb_array_length(p_agencies) > 10 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  delete from public.agencies a where a.owner_id = uid and a.company_key not in (select e ->> 'key' from jsonb_array_elements(p_agencies) e where e ->> 'key' is not null);
  insert into public.agencies (owner_id, company_key, name, quality, nerve, price, jobs, currency, turn)
    select distinct on (e ->> 'key') uid, e ->> 'key', left(btrim(e ->> 'name'), 60), least(100, greatest(0, coalesce((e ->> 'quality')::numeric, 0))),
           case when o.ok then e ->> 'nerve' end,
           case when o.ok then round(least((e ->> 'price')::numeric, private.pm_num('agency.max_budget')), 2) end,
           case when o.ok then least(100, (e ->> 'jobs')::int) end,
           private.wallet_currency(uid),
           coalesce((select min(a.turn) from public.agencies a where a.nerve is not null), 0)
      from jsonb_array_elements(p_agencies) e,
           lateral (select coalesce((e ->> 'nerve') in ('safe', 'mixed', 'risky') and (e ->> 'price')::numeric >= 1 and (e ->> 'jobs')::int >= 1, false) as ok) o
     where e ->> 'key' ~ '^own\.[0-9]{1,12}$' and char_length(btrim(coalesce(e ->> 'name', ''))) > 0
    on conflict (owner_id, company_key) do update set name = excluded.name, quality = excluded.quality, nerve = excluded.nerve, price = excluded.price,
      jobs = excluded.jobs, currency = excluded.currency, updated_at = now(),
      turn = case when public.agencies.nerve is null and excluded.nerve is not null then greatest(public.agencies.turn, excluded.turn) else public.agencies.turn end;
end $$;

create or replace function public.agency_brief_post(p_request uuid, p_company_key text, p_company_name text, p_goal text, p_crowd text, p_budget numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); b public.agency_briefs; budget numeric; cur text; r record;
begin
  perform private.require_free(uid, 'trade');
  if p_request is null or p_company_key is null or p_company_key !~ '^own\.[0-9]{1,12}$' or char_length(btrim(coalesce(p_company_name, ''))) = 0
     or p_budget is null or not p_budget between 1 and 1000000000000 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  budget := round(least(p_budget, private.pm_num('agency.max_budget')), 2);
  perform pg_advisory_xact_lock(hashtextextended('agency:' || uid::text, 0));
  select * into b from public.agency_briefs where buyer_id = uid and request_id = p_request;
  if found then return jsonb_build_object('briefID', b.id, 'bids', private.agency_bids(b.id), 'repeated', true); end if;
  if (select count(*) from public.agency_briefs where buyer_id = uid and created_at > now() - interval '1 hour') >= private.pm_num('agency.briefs_hour') then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  perform private.agency_pay_due();
  perform private.company_seen(uid);
  insert into public.agency_briefs (buyer_id, request_id, company_key, company_name, goal, crowd, budget)
    values (uid, p_request, p_company_key, left(btrim(p_company_name), 60), p_goal, p_crowd, budget) returning * into b;
  cur := private.wallet_currency(uid);
  perform pg_advisory_xact_lock(hashtextextended('agency:turns', 0));
  for r in
    select c.* from (
      select distinct on (a.owner_id) a.owner_id, a.company_key, a.name, a.nerve, a.quality, a.turn,
             round(private.fx_convert(a.price, a.currency, cur), 2) as asked
        from public.agencies a
       where a.nerve is not null
         and a.updated_at > now() - make_interval(days => private.pm_num('agency.listed_days')::int)
         and private.agency_may_trade(uid, a.owner_id)
         and private.agency_week_used(a.owner_id, a.company_key) < a.jobs
         and round(private.fx_convert(a.price, a.currency, cur), 2) <= budget
       order by a.owner_id, a.turn, md5(b.id::text || a.company_key)) c
     order by c.turn, md5(b.id::text || c.owner_id::text)
     limit 3
  loop
    insert into public.agency_orders (brief_id, buyer_id, agency_id, buyer_key, buyer_name, agency_key, agency_name, nerve, price, quality, currency)
      values (b.id, uid, r.owner_id, b.company_key, b.company_name, r.company_key, r.name, r.nerve, r.asked, r.quality, cur);
    update public.agencies a
       set turn = a.turn + 1 / (1 + coalesce(((private.agency_stars(a.owner_id, a.company_key) ->> 'rating')::numeric - 3) * 0.15, 0))
     where a.owner_id = r.owner_id and a.company_key = r.company_key;
  end loop;
  return jsonb_build_object('briefID', b.id, 'bids', private.agency_bids(b.id), 'repeated', false);
end $$;

do $$
declare def text := pg_get_functiondef('public.agency_accept(uuid, uuid)'::regprocedure);
        marker text := $a$  update public.agency_orders set status = 'accepted', accepted_at = now() where id = o.id;$a$;
        added text := $a$  perform pg_advisory_xact_lock(hashtextextended('agency:jobs:' || o.agency_id::text, 0));
  if not exists (select 1 from public.agencies a where a.owner_id = o.agency_id and a.company_key = o.agency_key
                   and a.nerve is not null and private.agency_week_used(a.owner_id, a.company_key) < a.jobs) then
    raise exception 'listing_closed' using errcode = 'P0001';
  end if;
$a$;
begin
  if position(marker in def) = 0 then raise exception 'agency_accept has changed'; end if;
  execute replace(def, marker, added || marker);
end $$;

revoke all on function private.agency_week_used(uuid, text) from public, anon, authenticated;
