create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, last_seen_at) values (u, nm, true, now() - interval '40 days', now());
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Works', 'Factory', 'Oslo', 'NO');
  return u;
end $$;

create temp table desk_cast (k text primary key, id uuid);
grant select on desk_cast to authenticated;
insert into desk_cast select 's', pg_temp.mk_player('Sela Seller');
insert into desk_cast select 'b', pg_temp.mk_player('Bram Buyer');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from desk_cast where k = $1 $$;
\ir fixtures/market.sql
\ir fixtures/fund.sql
select pg_temp.fund_all();

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); r jsonb; vid uuid;
begin
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 5, 90, 0, 0, 0, 0, 0.8, 0, %L)', 'goods', s, 'own.1', 'own.1', 'parts', ''), 'invalid_request');
  perform pg_temp.as_user(b);
  vid := public.send_desk_request('volume', s, 'own.1', 'own.1', '', 0, null, 6, 0.05, 8, 0, 0.9, 0, '');
  perform pg_temp.as_user(s);
  r := public.desk_inbox();
  if not exists (select 1 from jsonb_array_elements(r) e where e ->> 'id' = vid::text and e ->> 'kind' = 'volume' and (e ->> 'units')::numeric = 6) then raise exception 'volume request missing: %', r; end if;
  perform pg_temp.expect_error(format('select public.answer_desk_request(%L, %L, 50)', vid, 'counter'), 'invalid_request');
  r := public.answer_desk_request(vid, 'accept');
  if r ->> 'status' <> 'accepted' then raise exception 'volume accept gave %', r; end if;
  perform pg_temp.as_user(b);
  if not exists (select 1 from jsonb_array_elements(public.desk_inbox()) e where e ->> 'id' = vid::text and e ->> 'status' = 'accepted' and e ->> 'role' = 'buyer') then
    raise exception 'the buyer did not hear the answer';
  end if;
end $$;

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); oid uuid; r jsonb; lid uuid;
begin
  perform pg_temp.as_user(s);
  perform public.publish_company_listing('own.1', 'Sela Seller Works', 'Factory', 'NO', 'NOK', 100000, 100000, 14, '{"name":"Sela Seller Works"}'::jsonb, 0.25, 0.5);
  select id into lid from public.company_listings where owner_id = s;
  perform pg_temp.as_user(b);
  r := public.company_market();
  if not exists (select 1 from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text and (e ->> 'share')::numeric = 0.25) then raise exception 'stake listing missing: %', r; end if;
  oid := (public.buy_company_listing(lid, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.as_user(s);
  r := public.confirm_company_release(oid);
  if r ->> 'status' <> 'accepted' then raise exception 'stake sale gave %', r; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_stake_sale' and (meta ->> 'share')::numeric = 0.25) then raise exception 'seller stake sale not settled'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_stake_purchase' and meta ->> 'offerID' = oid::text) then raise exception 'buyer stake not settled'; end if;
  update public.settlements set claimed_at = now() where recipient_id = s and kind = 'company_release';
  if exists (select 1 from jsonb_array_elements(public.company_market() -> 'mine') e where e ->> 'key' = 'own.1') then raise exception 'a sold stake would still show as for sale'; end if;
  perform public.publish_company_listing('own.1', 'Sela Seller Works', 'Factory', 'NO', 'NOK', 100000, 100000, 14, '{"name":"Sela Seller Works"}'::jsonb, 0.2, 0.25);
  if (select status from public.company_listings where id = lid) <> 'open' then raise exception 'a company with a sold stake cannot list another'; end if;
end $$;
