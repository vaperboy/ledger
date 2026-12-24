create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', cc, now(), 40);
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric, cur text, wk int, held text default '[]', extra jsonb default '{}') returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.sync_player_account(jsonb_build_object('currency', cur, 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0) || extra, held::jsonb);
end $$;
create temp table mb (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mb where k = $1 $$;
create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;
create function pg_temp.total() returns numeric language sql as $$
  select (select coalesce(sum(balance), 0) from public.money_accounts) + (select coalesce(sum(held), 0) from public.private_offers);
$$;
create function pg_temp.offer(b uuid, s uuid, amount numeric) returns uuid language plpgsql as $$
begin
  perform pg_temp.as_user(b);
  return (public.make_private_offer('company', s, 'own.7', amount) ->> 'id')::uuid;
end $$;
create function pg_temp.answer(u uuid, off uuid, act text, counter numeric default null, sale jsonb default null) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.answer_private_offer(off, act, counter, sale);
end $$;
insert into mb values ('b', pg_temp.mk_player('Bea Buy', 'UK')), ('s', pg_temp.mk_player('Sia Sell', 'NO'));
select pg_temp.sync(pg_temp.id('b'), 148987.34, 'GBP', 1);
select pg_temp.sync(pg_temp.id('s'), 190000, 'NOK', 1);
insert into public.companies_public (owner_id, company_key, name, trade, city, country, health) values (pg_temp.id('s'), 'own.7', 'Sela Cafe', 'cafe', 'Oslo', 'NO', 'new');
insert into public.friendships (requester_id, addressee_id, status) select pg_temp.id('b'), pg_temp.id('s'), 'accepted';
update public.profiles set level = 40;

do $$
declare b uuid := pg_temp.id('b'); s uuid := pg_temp.id('s'); off uuid; bb numeric := private.money_balance(pg_temp.id('b')); sb numeric := private.money_balance(pg_temp.id('s'));
        all0 numeric := pg_temp.total(); tax numeric := private.transfer_tax_rate('NO'); fee numeric := private.pm_fee(45000); label text; lst uuid;
        sale jsonb := '{"key":"seed1.C7","name":"Sela Cafe","trade":"cafe","country":"NO","currency":"NOK","value":60000,"ownership":1,"snapshot":{"name":"Sela Cafe","trade":"cafe","city":"Oslo","country":"NO","size":1.2,"rev":300000,"profit":40000,"staff":4,"rep":55,"weeks":120}}';
begin
  off := pg_temp.offer(b, s, 40000);
  perform pg_temp.eq(private.money_balance(b), bb - round(40000 * (1 + tax), 2), 'the offer holds that much game money');
  perform pg_temp.eq(pg_temp.total(), all0, 'held money is not gone');
  select x.label into label from public.settlements x where x.recipient_id = s and x.kind = 'offer_note' and x.ref = off::text || ':new';
  if label not like '%40,000 NOK%' and label not like '%40 000 NOK%' and label not like '%40.000 NOK%' then raise exception 'the seller reads the offer in kroner: %', label; end if;
  begin
    perform pg_temp.offer(b, s, 40000);
    raise exception 'a second open offer was made';
  exception when others then
    if sqlerrm not like 'already_offered%' then raise; end if;
  end;
  perform pg_temp.answer(s, off, 'counter', 45000);
  perform pg_temp.answer(s, off, 'counter', 47000);
  select x.label into label from public.settlements x where x.recipient_id = b and x.kind = 'offer_note' and x.ref = off::text || ':countered';
  if position(private.market_money(45000 / private.market_fx('GBP'), 'GBP') in label) = 0 then raise exception 'the buyer reads the counter in pounds: %', label; end if;
  if (select counter from public.private_offers where id = off) <> 45000 then raise exception 'the counter was replaced'; end if;
  perform pg_temp.answer(b, off, 'accept_counter');
  perform pg_temp.answer(b, off, 'accept_counter');
  perform pg_temp.eq(private.money_balance(b), bb - round(45000 * (1 + tax), 2), 'the agreed price is held once');
  perform pg_temp.answer(s, off, 'accept', null, sale);
  perform pg_temp.answer(s, off, 'accept', null, sale);
  perform pg_temp.eq(private.money_balance(b), bb - round(45000 * (1 + tax), 2), 'the buyer pays price and tax once');
  perform pg_temp.eq(private.money_balance(s), sb + 45000 - fee, 'the seller gets price less fee once');
  perform pg_temp.eq(pg_temp.total(), all0 - fee - round(45000 * tax, 2), 'only fee and tax leave the players');
  if (select count(*) from public.settlements where recipient_id in (b, s) and kind in ('company_purchase', 'company_sale')) <> 2 then raise exception 'one row each side'; end if;
  perform pg_temp.eq((select sum((meta ->> 'price')::numeric) from public.settlements where recipient_id = b and kind = 'company_purchase'), 45000, 'the game books the same price');
  perform pg_temp.eq((pg_temp.sync(b, bb, 'GBP', 2) ->> 'cash')::numeric, bb - round(45000 * (1 + tax), 2), 'an account report does not charge again');

  all0 := pg_temp.total();
  bb := private.money_balance(b);
  off := pg_temp.offer(b, s, 30000);
  perform pg_temp.answer(s, off, 'decline');
  perform pg_temp.answer(s, off, 'decline');
  perform pg_temp.eq(private.money_balance(b), bb, 'a refused offer is returned once');
  off := pg_temp.offer(b, s, 30000);
  update public.private_offers set expires_at = now() - interval '1 minute' where id = off;
  perform private.offer_expire();
  perform private.offer_expire();
  perform pg_temp.answer(b, off, 'withdraw');
  perform pg_temp.eq(private.money_balance(b), bb, 'an expired offer is returned once');
  off := pg_temp.offer(b, s, 30000);
  perform pg_temp.answer(s, off, 'counter', 35000);
  perform pg_temp.answer(b, off, 'decline_counter');
  perform pg_temp.answer(b, off, 'decline_counter');
  perform pg_temp.eq(private.money_balance(b), bb, 'a refused counter is returned once');
  perform pg_temp.eq(pg_temp.total(), all0, 'nothing is made or lost');

  all0 := pg_temp.total();
  bb := private.money_balance(b);
  sb := private.money_balance(s);
  tax := private.transfer_tax_rate('NO');
  perform pg_temp.as_user(s);
  lst := (public.publish_company_listing('seed1.C8', 'Nord Bar', 'cafe', 'NO', 'NOK', 60000, 60000, 1, (sale -> 'snapshot') || '{"name":"Nord Bar"}', 1, 1) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  off := (public.make_private_offer('business', s, lst::text, 58000) ->> 'id')::uuid;
  perform pg_temp.eq(bb - private.money_balance(b), round(58000 * (1 + tax), 2), 'an offer on a listing holds game money');
  perform pg_temp.answer(s, off, 'accept');
  perform pg_temp.answer(s, off, 'accept');
  perform pg_temp.eq(bb - private.money_balance(b), round(58000 * (1 + private.transfer_tax_rate('NO')), 2), 'the listing is paid once');
  perform pg_temp.eq(private.money_balance(s), sb + 58000 - private.pm_fee(58000), 'the listing seller is paid once');
  perform pg_temp.eq(pg_temp.total(), all0 - private.pm_fee(58000) - round(58000 * tax, 2), 'only fee and tax leave on a listing');
end $$;
