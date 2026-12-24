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
        sale jsonb := pg_temp.sale(7, 'Sela Cafe');
begin
  perform pg_temp.company(s, 7, 16000, 20000, 0);
  perform pg_temp.company(s, 9, 16000, 20000, 0);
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
  update public.company_offers set answered_at = now() - interval '31 days' where status = 'accepted';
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
  lst := (public.publish_company_listing('seed1.C9', 9, 'Nord Bar', 'cafe', 'NO', 'NOK', 60000, 1, (sale -> 'snapshot') || '{"name":"Nord Bar"}', 1, 1, pg_temp.pack(9)) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  off := (public.make_private_offer('business', s, lst::text, 58000) ->> 'id')::uuid;
  perform pg_temp.eq(bb - private.money_balance(b), round(58000 * (1 + tax), 2), 'an offer on a listing holds game money');
  perform pg_temp.answer(s, off, 'accept');
  perform pg_temp.answer(s, off, 'accept');
  perform pg_temp.eq(bb - private.money_balance(b), round(58000 * (1 + private.transfer_tax_rate('NO')), 2), 'the listing is paid once');
  perform pg_temp.eq(private.money_balance(s), sb + 58000 - private.pm_fee(58000), 'the listing seller is paid once');
  perform pg_temp.eq(pg_temp.total(), all0 - private.pm_fee(58000) - round(58000 * tax, 2), 'only fee and tax leave on a listing');
end $$;
