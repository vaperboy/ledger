create function private.agency_fee(o public.agency_orders) returns void language plpgsql security definer set search_path = '' as $$
declare share numeric := round(o.price * private.pm_num('agency.fee_share'), 2);
begin
  perform private.settle(o.agency_id, share, private.wallet_currency(o.agency_id), 'agency_fee', o.id::text, 'Fee for the campaign for ' || o.buyer_name,
    jsonb_build_object('orderID', o.id, 'amount', share, 'companyKey', o.agency_key, 'name', o.buyer_name));
end $$;

create function private.agency_pay(p_order uuid) returns void language plpgsql security definer set search_path = '' as $$
declare o public.agency_orders;
begin
  update public.agency_orders set status = 'paid', paid_at = now() where id = p_order and status = 'accepted' returning * into o;
  if found then perform private.agency_fee(o); end if;
end $$;

create function private.agency_pay_due() returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.agency_orders where status = 'accepted' and accepted_at <= now() - make_interval(hours => private.pm_num('agency.pay_hours')::int)
            order by id for update skip locked loop
    perform private.agency_pay(r.id);
  end loop;
end $$;

create function private.agency_order_removed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.status <> 'accepted' or pg_trigger_depth() >= 8 then return old; end if;
  begin
    if not exists (select 1 from public.profiles where id = old.buyer_id) then
      if exists (select 1 from public.profiles where id = old.agency_id) then perform private.agency_fee(old); end if;
    elsif not exists (select 1 from public.profiles where id = old.agency_id) then
      perform private.settle(old.buyer_id, old.price, private.wallet_currency(old.buyer_id), 'agency_release', old.id::text, 'Your campaign money is back',
        jsonb_build_object('orderID', old.id, 'amount', old.price, 'companyKey', old.buyer_key, 'name', old.agency_name));
    end if;
  exception when foreign_key_violation then null;
  end;
  return old;
end $$;
create trigger agency_order_removed before delete on public.agency_orders for each row execute function private.agency_order_removed();

create function private.agency_stars(uid uuid, k text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('rating', round(avg(o.stars), 1), 'ratings', count(o.stars)) from public.agency_orders o where o.agency_id = uid and o.agency_key = k;
$$;

create function private.agency_bids(p_brief uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'agency', o.agency_name, 'nerve', o.nerve, 'price', o.price, 'quality', o.quality)
                              || private.agency_stars(o.agency_id, o.agency_key) order by array_position(array['safe', 'mixed', 'risky'], o.nerve)), '[]'::jsonb)
    from public.agency_orders o where o.brief_id = p_brief;
$$;

create function private.agency_may_trade(buyer uuid, agency uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select buyer <> agency and not private.linked(buyer, agency) and not private.same_device(buyer, agency) and not private.is_blocked_between(buyer, agency);
$$;

create function public.agency_publish(p_agencies jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_agencies is null or jsonb_typeof(p_agencies) <> 'array' or jsonb_array_length(p_agencies) > 10 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  delete from public.agencies a where a.owner_id = uid and a.company_key not in (select e ->> 'key' from jsonb_array_elements(p_agencies) e where e ->> 'key' is not null);
  insert into public.agencies (owner_id, company_key, name, quality)
    select distinct on (e ->> 'key') uid, e ->> 'key', left(btrim(e ->> 'name'), 60), least(100, greatest(0, coalesce((e ->> 'quality')::numeric, 0)))
      from jsonb_array_elements(p_agencies) e
     where e ->> 'key' ~ '^own\.[0-9]{1,12}$' and char_length(btrim(coalesce(e ->> 'name', ''))) > 0
    on conflict (owner_id, company_key) do update set name = excluded.name, quality = excluded.quality, updated_at = now();
end $$;

create function public.agency_brief_post(p_request uuid, p_company_key text, p_company_name text, p_goal text, p_crowd text, p_budget numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); b public.agency_briefs; budget numeric;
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
  insert into public.agency_orders (brief_id, buyer_id, agency_id, buyer_key, buyer_name, agency_key, agency_name, nerve, price, quality)
    select b.id, uid, t.owner_id, b.company_key, b.company_name, t.company_key, t.name, (array['safe', 'mixed', 'risky'])[t.turn],
           greatest(round(budget * private.pm_num('agency.min_share')),
                    round(budget * least(1, (array[0.65, 0.85, 1])[t.turn] * (0.9 + t.quality / 500)))),
           t.quality
      from (select s.*, ((s.slot - 1 + ('x' || substr(md5(b.id::text), 1, 6))::bit(24)::int) % 3) + 1 as turn
              from (select a.*, row_number() over (order by md5(b.id::text || a.owner_id::text || a.company_key))::int as slot
                      from (select distinct on (x.owner_id) x.* from public.agencies x
                             where x.updated_at > now() - make_interval(days => private.pm_num('agency.listed_days')::int)
                               and private.agency_may_trade(uid, x.owner_id)
                             order by x.owner_id, md5(b.id::text || x.company_key)) a) s) t
     where t.slot <= 3;
  return jsonb_build_object('briefID', b.id, 'bids', private.agency_bids(b.id), 'repeated', false);
end $$;

create function public.agency_accept(p_order uuid, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.agency_orders; b public.agency_briefs;
begin
  perform private.require_free(uid, 'trade');
  if p_order is null or p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  select * into o from public.agency_orders where id = p_order and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status <> 'offered' then return jsonb_build_object('id', o.id, 'status', o.status, 'price', o.price, 'repeated', true); end if;
  select * into b from public.agency_briefs where id = o.brief_id;
  if b.created_at < now() - make_interval(hours => private.pm_num('agency.offer_hours')::int)
     or exists (select 1 from public.agency_orders x where x.brief_id = o.brief_id and x.status <> 'offered') then
    raise exception 'listing_closed' using errcode = 'P0001';
  end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < private.pm_num('agency.min_age_days') then raise exception 'new_account' using errcode = 'P0001'; end if;
  if not private.agency_may_trade(uid, o.agency_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if (select coalesce(sum(price), 0) from public.agency_orders where buyer_id = uid and accepted_at > now() - interval '7 days') + o.price > private.pm_num('agency.week_cap') then
    raise exception 'sales_limit' using errcode = 'P0001';
  end if;
  if (select coalesce(sum(price), 0) from public.agency_orders
       where accepted_at > now() - interval '30 days' and ((buyer_id = uid and agency_id = o.agency_id) or (buyer_id = o.agency_id and agency_id = uid)))
     + o.price > private.pm_num('agency.pair_cap') then
    raise exception 'pair_limit' using errcode = 'P0001';
  end if;
  if not private.wallet_can_pay(uid, o.price, 'NOK') then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  update public.agency_orders set status = 'accepted', accepted_at = now() where id = o.id;
  perform private.settle(uid, -o.price, private.wallet_currency(uid), 'agency_hold', o.id::text, 'Campaign by ' || o.agency_name,
    jsonb_build_object('orderID', o.id, 'amount', o.price, 'companyKey', o.buyer_key, 'name', o.agency_name));
  perform private.agency_pay_due();
  return jsonb_build_object('id', o.id, 'status', 'accepted', 'price', o.price, 'repeated', false);
end $$;

create function public.agency_rate(p_order uuid, p_stars int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.agency_orders;
begin
  if p_order is null or p_stars is null or p_stars not between 1 and 5 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into o from public.agency_orders where id = p_order and buyer_id = uid for update;
  if not found or o.status = 'offered' then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.stars is not null then return jsonb_build_object('stars', o.stars, 'repeated', true); end if;
  update public.agency_orders set stars = p_stars where id = o.id;
  perform private.agency_pay(o.id);
  return jsonb_build_object('stars', p_stars, 'repeated', false);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('agency_publish', 12, 500, false, false), ('agency_brief_post', 10, 200, true, true), ('agency_accept', 10, 100, true, true), ('agency_rate', 10, 100, true, true)
on conflict (rpc) do nothing;

revoke all on function private.agency_fee(public.agency_orders), private.agency_pay(uuid), private.agency_pay_due(), private.agency_order_removed(),
  private.agency_stars(uuid, text), private.agency_bids(uuid), private.agency_may_trade(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.agency_publish(jsonb), public.agency_brief_post(uuid, text, text, text, text, numeric), public.agency_accept(uuid, uuid), public.agency_rate(uuid, int) from public, anon;
grant execute on function public.agency_publish(jsonb), public.agency_brief_post(uuid, text, text, text, text, numeric), public.agency_accept(uuid, uuid), public.agency_rate(uuid, int) to authenticated;

insert into public.job_runs (name, every) values ('agency', interval '1 hour') on conflict do nothing;
do $$
declare def text := pg_get_functiondef('private.run_due_jobs()'::regprocedure); marker text := $a$elsif j.name = 'news' then$a$;
begin
  if position(marker in def) = 0 then raise exception 'run_due_jobs has changed'; end if;
  execute replace(def, marker, $a$elsif j.name = 'agency' then perform private.agency_pay_due();
      elsif j.name = 'news' then$a$);
end $$;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'wallet_deposit', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'agency_accept' then r := public.agency_accept((a ->> 'order')::uuid, md5(p_request)::uuid);
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'agency_accept', 'wallet_deposit', $a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'agencies', private.acct_rows('select * from public.agencies where owner_id = $1', uid),
    'agencyBriefs', private.acct_rows('select * from public.agency_briefs where buyer_id = $1', uid),
    'agencyOrders', private.acct_rows('select * from public.agency_orders where buyer_id = $1 or agency_id = $1', uid),
    $a$ || marker);
end $$;
