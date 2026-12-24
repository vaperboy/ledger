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

create function pg_temp.company(owner uuid, cid int, profit numeric, assets numeric, debts numeric) returns void language sql as $$
  insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok, assets, debts) values (owner, cid, 0, profit, assets, debts)
    on conflict (owner_id, company_id) do update set yearly_profit_nok = excluded.yearly_profit_nok, assets = excluded.assets, debts = excluded.debts;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (owner, 'equipment', cid * 100 + 1, 1, 100)
    on conflict (owner_id, kind, item_id) do nothing;
$$;
create function pg_temp.pack(cid int) returns jsonb language sql as $$
  select jsonb_build_object('company', jsonb_build_object('id', cid, 'inv', 500),
    'records', jsonb_build_array(jsonb_build_object('k', 'equipment', 'id', cid * 100 + 1, 'own', true, 'd', '{}'::jsonb)),
    'loans', '[]'::jsonb, 'bills', '[]'::jsonb, 'recv', '[]'::jsonb, 'contracts', '[]'::jsonb, 'leases', '[]'::jsonb, 'debts', 0);
$$;
create function pg_temp.sale(cid int, name text) returns jsonb language sql as $$
  select jsonb_build_object('key', 'seed1.C' || cid, 'company_id', cid, 'name', name, 'trade', 'cafe', 'country', 'NO', 'currency', 'NOK', 'ownership', 1,
    'snapshot', jsonb_build_object('name', name, 'trade', 'cafe', 'city', 'Oslo', 'country', 'NO'), 'package', pg_temp.pack(cid));
$$;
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
  perform pg_temp.company(s, 1, 32000, 20000, 0);
  perform pg_temp.company(s, 7, 24000, 20000, 0);
  perform pg_temp.company(s, 8, 24000, 20000, 0);
  perform pg_temp.as_user(s);
  lid := (public.publish_company_listing('seed1.C1', 1, 'Sela Bakery', 'bakery', 'NO', 'NOK', 120000, 14, snap, 1, 1, pg_temp.pack(1)) ->> 'id')::uuid;

  perform pg_temp.as_user(b);
  r := public.offer_targets(s);
  if jsonb_array_length(r -> 'targets') <> 1 or r #>> '{targets,0,id}' <> lid::text then raise exception 'a stranger should see the listing only: %', r; end if;
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 50000)', 'company', s, 'own.7'), 'not_found');
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 5000000)', 'business', s, lid), 'company_band');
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
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_purchase' and meta ? 'package')
     or not exists (select 1 from public.settlements where recipient_id = s and kind = 'company_sale' and meta ->> 'package' = 'true') then
    raise exception 'sale settlements missing';
  end if;
  if to_regprocedure('private.company_buy_as(uuid, uuid, uuid)') is not null then raise exception 'the old way round the rules is still there'; end if;
  if exists (select 1 from public.player_holdings where owner_id = s and item_id = 101) or exists (select 1 from public.company_profit_records where owner_id = s and company_id = 1) then
    raise exception 'the sold company stayed with the seller';
  end if;

  bb := private.money_balance(b);
  off := (public.make_private_offer('company', s, 'own.7', 50000) ->> 'id')::uuid;
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L)', off, 'accept'), 'invalid_listing');
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(7, 'Something Else')), 'changed_meanwhile');
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(8, 'Sela Cafe')), 'changed_meanwhile');
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(7, 'Sela Cafe')), 'pair_limit');
  update public.company_offers set answered_at = now() - interval '31 days' where status = 'accepted';
  delete from public.player_holdings where owner_id = s and item_id = 701;
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(7, 'Sela Cafe')), 'not_held');
  perform pg_temp.company(s, 7, 240000, 20000, 0);
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(7, 'Sela Cafe')), 'company_band');
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(7, 'Sela Cafe') || '{"value":50000}'), 'company_band');
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, 60000)', off, 'counter'), 'company_band');
  perform pg_temp.company(s, 7, 24000, 20000, 0);
  perform public.publish_company_listing('seed1.C7', 7, 'Sela Cafe', 'cafe', 'NO', 'NOK', 80000, 14, snap, 1, 1, pg_temp.pack(7));
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L, null, %L)', off, 'accept', pg_temp.sale(7, 'Sela Cafe')), 'company_listed');
  perform public.withdraw_company_listing('seed1.C7');
  if private.money_balance(b) <> bb - 50000 * (1 + tax) then raise exception 'a failed accept moved the hold'; end if;
  sb := private.money_balance(s);
  r := public.answer_private_offer(off, 'accept', null, pg_temp.sale(7, 'Sela Cafe'));
  if r ->> 'status' <> 'accepted' then raise exception 'company accept: %', r; end if;
  if public.answer_private_offer(off, 'accept', null, pg_temp.sale(7, 'Sela Cafe')) ->> 'repeated' <> 'true' then raise exception 'company accepted twice'; end if;
  if private.money_balance(b) <> bb - 50000 * (1 + tax) or private.money_balance(s) <> sb + 50000 - private.pm_fee(50000) then raise exception 'company money wrong'; end if;
  if (select count(*) from public.settlements where recipient_id = b and kind = 'company_purchase') <> 2
     or exists (select 1 from public.player_holdings where owner_id = s and item_id = 701) then raise exception 'company not moved once'; end if;
  off := (public.publish_company_listing('seed1.C8', 8, 'Sela Kiosk', 'kiosk', 'NO', 'NOK', 80000, 14, snap, 1, 1, pg_temp.pack(8)) ->> 'id')::uuid;
  perform public.withdraw_company_listing('seed1.C8');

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
  perform pg_temp.as_user(s);
  lid := (public.publish_company_listing('seed1.C8', 8, 'Sela Kiosk', 'kiosk', 'NO', 'NOK', 80000, 14, snap, 1, 1, pg_temp.pack(8)) ->> 'id')::uuid;
  perform pg_temp.as_user(o);
  r := public.place_company_bid(lid, 80000, gen_random_uuid());
  perform pg_temp.as_user(s);
  perform public.answer_company_bid((r ->> 'offerID')::uuid, true);
  if private.money_balance(b) <> bb or (select status from public.private_offers where id = off) <> 'declined' then
    raise exception 'an offer for a company sold elsewhere stayed open';
  end if;

  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.make_private_offer(%L, %L, %L, 5000000)', 'company', s, 'own.8'), 'insufficient_funds');
  off := (public.make_private_offer('company', s, 'own.8', 40000) ->> 'id')::uuid;
  perform pg_temp.as_user(s);
  perform public.answer_private_offer(off, 'counter', 900000000);
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.answer_private_offer(%L, %L)', off, 'accept_counter'), 'insufficient_funds');
  if private.money_balance(b) <> bb - 40000 * (1 + tax) then raise exception 'a refused counter accept moved money'; end if;
  perform public.answer_private_offer(off, 'withdraw');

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
