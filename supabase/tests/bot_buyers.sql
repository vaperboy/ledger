create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create or replace function private.bot_awake(uid uuid) returns boolean language sql stable as $$ select true $$;

create function pg_temp.mk_player(nm text, tr text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, last_seen_at, country_code) values (u, nm, true, now() - interval '40 days', now(), 'NO');
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Works', tr, 'Oslo', 'NO');
  return u;
end $$;

create function pg_temp.mk_bot(slot int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid(); cid uuid;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, last_seen_at, is_bot, country_code) values (u, 'Bot ' || slot, true, now() - interval '90 days', now(), true, 'NO');
  insert into public.bots (user_id, slot) values (u, slot);
  insert into public.bot_companies (owner_id, company_key, trade_id, trade, name, city, country, currency, staff, opened_at)
    values (u, 'bot-' || slot || '-0', 'bakery', 'Bakery and pastry', 'Bot Bakehouse', 'Oslo', 'NO', 'NOK', 4, now() - interval '90 days') returning id into cid;
  perform private.bot_post(cid, 'cash', 'equity', 1000000);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'bot-' || slot || '-0', 'Bot Bakehouse', 'Bakery and pastry', 'Oslo', 'NO');
  return u;
end $$;

create temp table bb_cast (k text primary key, id uuid);
grant select on bb_cast to authenticated;
insert into bb_cast select 's', pg_temp.mk_player('Sela Seller', private.supply_trade_name('factory'));
insert into bb_cast select 'p', pg_temp.mk_player('Pia Partner', private.supply_trade_name('factory'));
insert into bb_cast select 'b', pg_temp.mk_bot(910);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from bb_cast where k = $1 $$;
update public.bots set active = false where user_id <> pg_temp.id('b');
create function pg_temp.bot() returns public.bot_companies language sql as $$ select c from public.bot_companies c where c.owner_id = pg_temp.id('b') $$;
create function pg_temp.listing(k text) returns uuid language sql as $$ select id from public.supply_listings where owner_id = pg_temp.id(k) and not stopped $$;
create function pg_temp.offer() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('companyKey', 'own.1', 'companyName', 'Works', 'tradeID', 'factory', 'lineID', 'machines',
                                              'capacity', 100, 'currency', 'NOK', 'city', 'Oslo'));
$$;
create function pg_temp.pending() returns public.desk_requests language sql as $$
  select q from public.desk_requests q where q.buyer_id = pg_temp.id('b') and q.kind = 'supply' and q.status = 'pending' order by q.created_at desc limit 1;
$$;

do $$
declare b uuid := pg_temp.id('b'); c public.bot_companies := pg_temp.bot(); r public.desk_requests; price numeric := private.supply_market_price('NOK'); need numeric;
begin
  perform pg_temp.as_user(pg_temp.id('s'));
  perform public.sync_supply_offers(pg_temp.offer());
  perform pg_temp.as_user(pg_temp.id('p'));
  perform public.sync_supply_offers(pg_temp.offer());

  perform private.bot_act(pg_temp.id('b'));
  perform private.bot_supply_offer(c, 'machines', pg_temp.listing('s'));
  if exists (select 1 from public.desk_requests where buyer_id = b and kind = 'supply') then raise exception 'a bot with no sales sent a supply offer'; end if;

  perform private.bot_post(c.id, 'cash', 'revenue', 50 * price);
  c := pg_temp.bot();
  need := private.bot_weekly_need(c.id, 'machines');
  if need is distinct from 10.00 then raise exception 'weekly need from sales is %', need; end if;
  if private.bot_weekly_need(c.id, 'bread') is not null then raise exception 'a bot needs a product its trade does not use'; end if;

  perform private.bot_act(pg_temp.id('b'));
  perform private.bot_supply_offer(c, 'machines', pg_temp.listing('s'));
  r := pg_temp.pending();
  if r.id is null then raise exception 'a bot with sales and no supplier sent no offer'; end if;
  if r.product <> 'machines' or r.quantity <> 10 or r.seller_id <> pg_temp.id('s') then raise exception 'offer was % x % to %', r.quantity, r.product, r.seller_id; end if;
  if r.price <> round(price, 2) then raise exception 'a bot with nothing contracted offers the list price, not %', r.price; end if;

  perform private.bot_act(pg_temp.id('b'));
  perform private.bot_supply_offer(c, 'machines', pg_temp.listing('p'));
  if (select count(*) from public.desk_requests where buyer_id = b and kind = 'supply') <> 1 then raise exception 'a bot sent a second offer while one was open'; end if;

  perform pg_temp.as_user(pg_temp.id('s'));
  if public.answer_desk_request(r.id, 'accept') ->> 'status' <> 'accepted' then raise exception 'the player could not accept the bot offer'; end if;
  if private.bot_contracted(c.id, 'machines') <> 10 then raise exception 'the contract does not cover the need: %', private.bot_contracted(c.id, 'machines'); end if;
  if private.bot_urgency(c.id, 'machines') <> 0 then raise exception 'a covered need is still urgent'; end if;
  perform private.bot_act(pg_temp.id('b'));
  perform private.bot_supply_offer(c, 'machines', pg_temp.listing('p'));
  if exists (select 1 from public.desk_requests where buyer_id = b and kind = 'supply' and status = 'pending') then raise exception 'a bot with its need covered sent another offer'; end if;

  update public.supply_contracts set units_per_week = 5 where buyer_id = b and ended_at is null;
  perform private.bot_act(pg_temp.id('b'));
  perform private.bot_supply_offer(c, 'machines', pg_temp.listing('p'));
  r := pg_temp.pending();
  if r.id is null or r.quantity <> 5 then raise exception 'a bot with half its need covered offers what it lacks: %', r.quantity; end if;
  if r.price >= price or r.price < price * 0.88 then raise exception 'a bot with some cover offers between the floor and list: %', r.price; end if;
end $$;

do $$
declare b uuid := pg_temp.id('b'); c public.bot_companies := pg_temp.bot(); r public.desk_requests;
begin
  r := pg_temp.pending();
  perform pg_temp.as_user(pg_temp.id('p'));
  perform public.answer_desk_request(r.id, 'counter', round(r.price * 1.5, 2));
  update public.desk_requests set answered_at = now() - interval '2 hours' where id = r.id;
  perform private.bot_desk(6);
  if (select status from public.desk_requests where id = r.id) <> 'declined' then raise exception 'a bot took a counter far above its need-based price'; end if;

  perform private.bot_act(pg_temp.id('b'));
  perform private.bot_supply_offer(c, 'machines', pg_temp.listing('p'));
  r := pg_temp.pending();
  if r.id is null then raise exception 'the bot did not offer again after declining'; end if;
  perform pg_temp.as_user(pg_temp.id('p'));
  perform public.answer_desk_request(r.id, 'counter', round(r.price * 1.02, 2));
  update public.desk_requests set answered_at = now() - interval '2 hours' where id = r.id;
  perform private.bot_desk(8);
  if (select status from public.desk_requests where id = r.id) <> 'accepted' then raise exception 'a bot short of supply refused a counter within its tolerance'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); c public.bot_companies := pg_temp.bot(); v public.desk_requests; price numeric := private.supply_market_price('NOK');
begin
  update public.supply_contracts set ended_at = now(), end_reason = 'expired' where buyer_id = b and ended_at is null;
  perform private.bot_post(c.id, 'cash', 'revenue', 150 * price);
  perform private.bot_desk(9);
  if exists (select 1 from public.desk_requests where buyer_id = b and kind in ('volume', 'account') and seller_id = s) then
    raise exception 'a bot sent a contract request to a seller that offers the product';
  end if;

  perform pg_temp.as_user(s);
  perform public.sync_supply_offers('[]'::jsonb);
  perform private.bot_desk(10);
  select * into v from public.desk_requests where buyer_id = b and kind in ('volume', 'account') and seller_id = s;
  if not found then raise exception 'a bot with a real need sent no contract request to a supplier'; end if;
  if v.kind <> 'volume' then raise exception 'a large weekly need asks for a volume contract, got %', v.kind; end if;
  if v.units <> ceil(private.bot_weekly_need(c.id, 'machines')) and v.units <> ceil(private.bot_weekly_need(c.id, 'produce')) then raise exception 'contract units are % and do not follow the need', v.units; end if;
  if v.discount < 0.01 or v.discount > 0.11 then raise exception 'discount % does not follow the volume', v.discount; end if;
end $$;

do $$
declare p uuid := pg_temp.id('p'); b uuid := pg_temp.id('b'); bkey text := (pg_temp.bot()).company_key; q uuid;
begin
  perform pg_temp.as_user(p);
  q := public.send_desk_request('volume', b, bkey, 'own.1', '', 0, null, 6, 0.05, 8, 0, 0.9, 0, '');
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(11);
  if (select status from public.desk_requests where id = q) <> 'accepted' then raise exception 'a bot with room and margin refused a fair volume request'; end if;

  perform pg_temp.as_user(p);
  q := public.send_desk_request('volume', b, bkey, 'own.1', '', 0, null, 6, 0.4, 8, 0, 0.9, 0, '');
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(12);
  if (select status from public.desk_requests where id = q) <> 'declined' then raise exception 'a bot accepted a discount beyond its margin'; end if;

  perform pg_temp.as_user(p);
  q := public.send_desk_request('volume', b, bkey, 'own.1', '', 0, null, 500, 0.05, 8, 0, 0.9, 0, '');
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(13);
  if (select status from public.desk_requests where id = q) <> 'declined' then raise exception 'a bot accepted more units than it can make'; end if;

  perform pg_temp.as_user(p);
  q := public.send_desk_request('account', b, bkey, 'own.1', '', 0, null, 0, 0, 0, 0, 0.8, 0.2, 'factory');
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(14);
  if (select status from public.desk_requests where id = q) <> 'accepted' then raise exception 'a bot with margin refused a key account'; end if;
end $$;
