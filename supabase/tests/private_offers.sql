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

create function pg_temp.mk_player(nm text, age_days int default 40) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - make_interval(days => age_days), 'NO', now());
  perform private.money_post(private.money_wallet(u), 1000000 - private.money_balance(u), 'test_fund', gen_random_uuid()::text);
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Sela Seller')), ('buyer', pg_temp.mk_player('Bram Buyer')), ('other', pg_temp.mk_player('Ola Other')),
  ('fresh', pg_temp.mk_player('Fay Fresh', 1));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other'); f uuid := pg_temp.id('fresh');
        lid uuid; r jsonb; off uuid; off2 uuid; bb numeric; sb numeric; fee numeric; tax numeric := 0.02;
        snap jsonb := '{"name":"Sela Bakery","trade":"bakery","city":"Oslo","country":"NO","size":1.2,"rev":300000,"profit":40000,"staff":4,"rep":55,"weeks":120}';
begin
  insert into public.companies_public (owner_id, company_key, name, trade, city, country, health) values
    (s, 'own.7', 'Sela Cafe', 'cafe', 'Oslo', 'NO', 'new'), (s, 'own.8', 'Sela Kiosk', 'kiosk', 'Oslo', 'NO', 'new');
  perform pg_temp.as_user(s);
  lid := (public.publish_company_listing('seed1.C1', 'Sela Bakery', 'bakery', 'NO', 'NOK', 100000, 120000, 14, snap, 1, 1) ->> 'id')::uuid;

  perform pg_temp.as_user(b);
  r := public.offer_targets(s);
  if jsonb_array_length(r -> 'targets') <> 1 or r #>> '{targets,0,id}' <> lid::text then raise exception 'a stranger should see the listing only: %', r; end if;
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 50000)', 'company', s, 'own.7'), 'not_found');
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 5000000)', 'business', s, lid), 'outside_band');
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 0)', 'business', s, lid), 'invalid_amount');
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 100000)', 'business', b, lid), 'own_listing');
  perform pg_temp.as_user(f);
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 100000)', 'business', s, lid), 'new_account');

  insert into public.friendships (requester_id, addressee_id, status) values (b, s, 'accepted');
  perform pg_temp.as_user(b);
  if jsonb_array_length(public.offer_targets(s) -> 'targets') <> 3 then raise exception 'a friend should see the companies too'; end if;
  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  off := (public.make_private_offer('business', s, lid::text, 100000) ->> 'id')::uuid;
  if private.money_balance(b) <> bb - 100000 * (1 + tax) then raise exception 'money not held: %', bb - private.money_balance(b); end if;
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 90000)', 'business', s, lid), 'already_offered');
  if not exists (select 1 from public.settlements where recipient_id = s and kind = 'offer_note') then raise exception 'seller not told'; end if;
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L)', off, 'accept'), 'not_found');
  perform pg_temp.as_user(o);
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L)', off, 'accept'), 'not_found');
  if public.read_private_offers() <> '[]'::jsonb then raise exception 'an outsider sees the offer'; end if;

  perform pg_temp.as_user(s);
  r := public.read_private_offers();
  if r #>> '{0,selling}' <> 'true' or (r #>> '{0,amount}')::numeric <> 100000 then raise exception 'seller read: %', r; end if;
  r := public.answer_private_offer(off, 'counter', 110000);
  if r ->> 'status' <> 'countered' then raise exception 'counter: %', r; end if;
  if public.answer_private_offer(off, 'counter', 115000) ->> 'repeated' <> 'true' then raise exception 'countered twice'; end if;
  perform pg_temp.as_user(b);
  sb := private.money_balance(s);
  r := public.answer_private_offer(off, 'accept_counter');
  if r ->> 'status' <> 'accepted' then raise exception 'accept counter: %', r; end if;
  fee := private.pm_fee(110000);
  if private.money_balance(b) <> bb - 110000 * (1 + tax) then raise exception 'buyer paid % of %', bb - private.money_balance(b), 110000 * (1 + tax); end if;
  if private.money_balance(s) <> sb + 110000 - fee then raise exception 'seller got %', private.money_balance(s) - sb; end if;
  if public.answer_private_offer(off, 'accept_counter') ->> 'repeated' <> 'true' then raise exception 'accepted twice'; end if;
  if private.money_balance(b) <> bb - 110000 * (1 + tax) then raise exception 'paid twice'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_purchase' and meta ->> 'paidFromAccount' = 'true')
     or not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_sale' and meta ->> 'paidToAccount' = 'true') then
    raise exception 'sale settlements not marked';
  end if;

  bb := private.money_balance(b);
  off := (public.make_private_offer('company', s, 'own.7', 50000) ->> 'id')::uuid;
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L)', off, 'accept'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept',
    jsonb_build_object('key', 'seed1.C7', 'name', 'Something Else', 'trade', 'cafe', 'country', 'NO', 'currency', 'NOK', 'value', 60000, 'ownership', 1, 'snapshot', snap)), 'changed_meanwhile');
  if private.money_balance(b) <> bb - 50000 * (1 + tax) then raise exception 'a failed accept moved the hold'; end if;
  sb := private.money_balance(s);
  r := public.answer_private_offer(off, 'accept', null,
    jsonb_build_object('key', 'seed1.C7', 'name', 'Sela Cafe', 'trade', 'cafe', 'country', 'NO', 'currency', 'NOK', 'value', 60000, 'ownership', 1,
                       'snapshot', snap || '{"name":"Sela Cafe","trade":"cafe"}'::jsonb));
  if r ->> 'status' <> 'accepted' then raise exception 'company accept: %', r; end if;
  if private.money_balance(b) <> bb - 50000 * (1 + tax) or private.money_balance(s) <> sb + 50000 - private.pm_fee(50000) then raise exception 'company money wrong'; end if;

  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  off := (public.make_private_offer('company', s, 'own.8', 40000) ->> 'id')::uuid;
  perform pg_temp.as_user(s);
  perform public.answer_private_offer(off, 'counter', 45000);
  perform pg_temp.as_user(b);
  if public.answer_private_offer(off, 'accept_counter') ->> 'status' <> 'agreed' then raise exception 'not agreed'; end if;
  if private.money_balance(b) <> bb - 45000 * (1 + tax) then raise exception 'agreed hold wrong: %', bb - private.money_balance(b); end if;
  perform public.answer_private_offer(off, 'withdraw');
  if private.money_balance(b) <> bb then raise exception 'withdraw did not refund'; end if;
  perform public.answer_private_offer(off, 'withdraw');
  if private.money_balance(b) <> bb then raise exception 'refunded twice'; end if;

  off := (public.make_private_offer('company', s, 'own.8', 40000) ->> 'id')::uuid;
  update public.private_offers set expires_at = now() - interval '1 minute' where id = off;
  perform private.offer_expire();
  perform private.offer_expire();
  if private.money_balance(b) <> bb or (select status from public.private_offers where id = off) <> 'expired' then raise exception 'expiry'; end if;

  off := (public.make_private_offer('company', s, 'own.8', 40000) ->> 'id')::uuid;
  perform pg_temp.as_user(s);
  perform public.answer_private_offer(off, 'decline');
  if private.money_balance(b) <> bb then raise exception 'decline did not refund'; end if;

  perform pg_temp.as_user(b);
  off := (public.make_private_offer('company', s, 'own.8', 40000) ->> 'id')::uuid;
  insert into public.blocks (blocker_id, blocked_id) values (s, b);
  if private.money_balance(b) <> bb then raise exception 'a block did not refund'; end if;
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 40000)', 'company', s, 'own.8'), 'blocked');

  if not ('make_private_offer' = any (private.money_ops())) then raise exception 'not a money op'; end if;
  perform pg_temp.as_user(o);
  if public.export_my_data() -> 'privateOffers' is null then raise exception 'export'; end if;
end $$;

set local role authenticated;
do $$
begin
  if exists (select 1 from public.private_offers) then raise exception 'row security: an outsider reads offers'; end if;
  begin
    update public.private_offers set amount = 1;
    raise exception 'players can write offers';
  exception when insufficient_privilege then null;
  end;
end $$;
