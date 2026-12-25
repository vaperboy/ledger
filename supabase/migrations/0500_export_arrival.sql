insert into public.player_market_rules (key, value, minimum, maximum) values
  ('trade.seconds_per_day', 86400, 1, 604800)
on conflict (key) do nothing;

create table if not exists private.trade_shipments (
  user_id uuid not null references public.profiles (id) on delete cascade,
  ref text not null,
  from_country text not null,
  to_country text not null,
  good text not null,
  units numeric(20, 4) not null check (units > 0),
  amount numeric(20, 2) not null check (amount > 0),
  currency text not null,
  days int not null,
  sent_at timestamptz not null default now(),
  arrives_at timestamptz not null,
  paid_at timestamptz,
  primary key (user_id, ref)
);
create index if not exists trade_shipments_due on private.trade_shipments (arrives_at) where paid_at is null;
alter table private.trade_shipments enable row level security;
revoke all on private.trade_shipments from public, anon, authenticated;

create or replace function private.trade_arrivals() returns integer language plpgsql security definer set search_path = '' as $$
declare t private.trade_shipments; n int := 0;
begin
  for t in select * from private.trade_shipments where paid_at is null and arrives_at <= now() order by arrives_at, ref for update skip locked loop
    update private.trade_shipments set paid_at = now() where user_id = t.user_id and ref = t.ref;
    perform private.settle(t.user_id, t.amount, t.currency, 'export_sale', t.ref, 'Payment for goods sold abroad',
      jsonb_build_object('shipment', t.ref, 'good', t.good, 'from', t.from_country, 'to', t.to_country, 'units', t.units));
    n := n + 1;
  end loop;
  delete from private.trade_shipments where paid_at < now() - interval '30 days';
  return n;
end $$;

create or replace function public.sell_exports(p_request uuid, p_lines jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := private.require_player();
  cur text;
  old jsonb;
  line jsonb;
  place bigint;
  g text;
  a text;
  b text;
  n bigint;
  q record;
  money numeric;
  total numeric := 0;
  done jsonb := '[]'::jsonb;
  answer jsonb;
  lands timestamptz;
  shipment text;
begin
  perform private.require_free(me, 'trade');
  if p_request is null or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) > 200 then raise exception 'Bad export request'; end if;
  perform pg_advisory_xact_lock(hashtextextended('trade:' || me::text, 0));
  select r.answer into old from private.trade_requests r where r.user_id = me and r.request = p_request;
  if found then return old; end if;
  cur := private.wallet_currency(me);
  for line, place in select value, ordinality from jsonb_array_elements(p_lines) with ordinality loop
    g := line ->> 'good';
    a := line ->> 'from';
    b := line ->> 'to';
    if jsonb_typeof(line -> 'units') is distinct from 'number' then continue; end if;
    select * into q from private.trade_quote(a, b, g);
    if not found or private.trade_returns(me, a, b, g) then continue; end if;
    n := floor(least((line ->> 'units')::numeric, coalesce(private.trade_room(me, b, g), 0), private.trade_free(me, g)));
    if n is null or n <= 0 then continue; end if;
    money := round(n * (q.price - q.freight - q.duty), 2);
    if money <= 0 then continue; end if;
    perform private.holding_take_stock(me, g, n);
    insert into private.trade_exports (user_id, from_country, to_country, good, units) values (me, a, b, g, n);
    lands := now() + make_interval(secs => q.days * private.pm_num('trade.seconds_per_day'));
    shipment := p_request::text || ':' || place;
    insert into private.trade_shipments (user_id, ref, from_country, to_country, good, units, amount, currency, days, arrives_at)
      values (me, shipment, a, b, g, n, money, cur, q.days, lands);
    total := total + money;
    done := done || jsonb_build_object('good', g, 'from', a, 'to', b, 'units', n, 'amount', money, 'price', q.price, 'freight', q.freight, 'duty', q.duty,
      'shipment', shipment, 'days', q.days, 'arrivesAt', extract(epoch from lands)::bigint);
  end loop;
  answer := jsonb_build_object('request', p_request, 'currency', cur, 'amount', total, 'lines', done);
  insert into private.trade_requests (user_id, request, answer) values (me, p_request, answer);
  delete from private.trade_exports where user_id = me and created_at < now() - interval '30 days';
  delete from private.trade_requests where user_id = me and created_at < now() - interval '30 days';
  return answer;
end $$;

revoke all on function private.trade_arrivals() from public, anon, authenticated;

insert into public.job_runs (name, every) values ('trade', interval '5 minutes') on conflict do nothing;
do $$
declare def text := pg_get_functiondef('private.run_due_jobs()'::regprocedure); marker text := $a$elsif j.name = 'news' then$a$;
begin
  if position('private.trade_arrivals()' in def) > 0 then return; end if;
  if position(marker in def) = 0 then raise exception 'run_due_jobs has changed'; end if;
  execute replace(def, marker, $a$elsif j.name = 'trade' then perform private.trade_arrivals();
      elsif j.name = 'news' then$a$);
end $$;
