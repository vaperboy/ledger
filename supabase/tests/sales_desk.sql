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

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); r jsonb; rid uuid; vid uuid;
begin
  perform pg_temp.as_user(s);
  perform public.set_desk_price('own.1', 'parts', 'NOK', 100, 40);
  perform pg_temp.as_user(b);
  r := public.desk_price_lists(s, 'own.1');
  if jsonb_array_length(r) <> 1 or (r -> 0 ->> 'price')::numeric <> 100 or r -> 0 ->> 'companyName' <> 'Sela Seller Works' then raise exception 'price list shows %', r; end if;
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 5, 20, 7, 0, 0, 0, 0, 0.8, 0, %L, 10000)', 'goods', s, 'own.1', 'own.1', 'parts', ''), 'outside_band');
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 5, 90, 7, 0, 0, 0, 0, 0.8, 0, %L, 10)', 'goods', s, 'own.1', 'own.1', 'parts', ''), 'buyer_short');
  rid := public.send_desk_request('goods', s, 'own.1', 'own.1', 'parts', 5, 90, 7, 0, 0, 0, 0, 0.8, 0, '', 10000);
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 5, 90, 7, 0, 0, 0, 0, 0.8, 0, %L, 10000)', 'goods', s, 'own.1', 'own.1', 'parts', ''), 'already_requested');
  if jsonb_array_length(public.desk_inbox()) <> 0 then raise exception 'the buyer sees its own new request'; end if;

  perform pg_temp.as_user(s);
  r := public.desk_inbox();
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'role' <> 'seller' or r -> 0 ->> 'id' <> rid::text or r -> 0 ->> 'companyKey' <> 'own.1' then raise exception 'seller inbox shows %', r; end if;
  perform public.ack_desk_inbox(array[rid]);
  if jsonb_array_length(public.desk_inbox()) <> 0 then raise exception 'an acknowledged request came back'; end if;
  r := public.answer_desk_request(rid, 'counter', 110);
  if r ->> 'status' <> 'countered' then raise exception 'counter gave %', r; end if;
  if jsonb_array_length(public.desk_inbox()) <> 0 then raise exception 'the seller sees its own counter'; end if;

  perform pg_temp.as_user(b);
  r := public.desk_inbox();
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'status' <> 'countered' or (r -> 0 ->> 'counter')::numeric <> 110 then raise exception 'buyer inbox shows %', r; end if;
  perform public.ack_desk_inbox(array[rid]);
  r := public.accept_desk_counter(rid, true);
  if r ->> 'status' <> 'accepted' then raise exception 'taking the counter gave %', r; end if;

  perform pg_temp.as_user(s);
  r := public.desk_inbox();
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'status' <> 'accepted' then raise exception 'seller did not hear the counter was taken: %', r; end if;
  perform public.ack_desk_inbox(array[rid]);
  r := public.deliver_desk_request(rid, 5);
  if r ->> 'status' <> 'delivered' or (r ->> 'total')::numeric <> 550 then raise exception 'delivery gave %', r; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'desk_sale' and amount = 550 and meta ->> 'companyKey' = 'own.1') then raise exception 'seller was not paid'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'desk_purchase' and amount = -550 and meta ->> 'companyKey' = 'own.1') then raise exception 'buyer was not charged'; end if;
  if (select stock from public.desk_prices where owner_id = s) <> 35 then raise exception 'stock did not fall'; end if;
  r := public.deliver_desk_request(rid, 5);
  if r ->> 'repeated' <> 'true' then raise exception 'a second delivery was booked'; end if;

  perform pg_temp.as_user(b);
  vid := public.send_desk_request('volume', s, 'own.1', 'own.1', '', 0, null, 7, 6, 0.05, 8, 0, 0.9, 0, '', 0);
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
  perform public.publish_company_listing('own.1', 'Sela Seller Works', 'Factory', 'NO', 'NOK', 100000, 100000, 14, '{"name":"Sela Seller Works"}'::jsonb, 0.25);
  select id into lid from public.company_listings where owner_id = s;
  perform pg_temp.as_user(b);
  r := public.company_market();
  if not exists (select 1 from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text and (e ->> 'share')::numeric = 0.25) then raise exception 'stake listing missing: %', r; end if;
  oid := (public.make_company_offer(lid, 100000, 1000000) ->> 'id')::uuid;
  perform pg_temp.as_user(s);
  r := public.answer_company_offer(oid, true);
  if r ->> 'status' <> 'accepted' then raise exception 'stake sale gave %', r; end if;
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_stake_sale' and (meta ->> 'share')::numeric = 0.25) then raise exception 'seller stake sale not settled'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_stake_purchase' and meta ->> 'offerID' = oid::text) then raise exception 'buyer stake not settled'; end if;
  if exists (select 1 from jsonb_array_elements(public.company_market() -> 'sold') e where e #>> '{}' = 'own.1') then raise exception 'a sold stake would remove the whole company'; end if;
  perform public.publish_company_listing('own.1', 'Sela Seller Works', 'Factory', 'NO', 'NOK', 100000, 100000, 14, '{"name":"Sela Seller Works"}'::jsonb, 0.2);
  if (select status from public.company_listings where id = lid) <> 'open' then raise exception 'a company with a sold stake cannot list another'; end if;
end $$;
