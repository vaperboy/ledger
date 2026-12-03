create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create or replace function private.bot_awake(uid uuid) returns boolean language sql stable as $$ select true $$;

create function pg_temp.mk_player(nm text, tr text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, last_seen_at) values (u, nm, true, now() - interval '40 days', now());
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
insert into bb_cast select 's', pg_temp.mk_player('Sela Seller', 'Manufacturing factory');
insert into bb_cast select 'p', pg_temp.mk_player('Pia Partner', 'Manufacturing factory');
insert into bb_cast select 'b', pg_temp.mk_bot(910);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from bb_cast where k = $1 $$;

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); cid uuid; made int; r public.desk_requests; price numeric := private.supply_market_price('NOK');
        need numeric;
begin
  perform pg_temp.as_user(s);
  perform public.set_desk_price('own.1', 'machines', 'NOK', price, 100);
  perform pg_temp.as_user(pg_temp.id('p'));
  perform public.set_desk_price('own.1', 'machines', 'NOK', price, 100);
  select id into cid from public.bot_companies where owner_id = b;

  made := private.bot_desk(1);
  if exists (select 1 from public.desk_requests where buyer_id = b and kind = 'goods') then raise exception 'a bot with no sales ordered goods'; end if;

  perform private.bot_post(cid, 'cash', 'revenue', 50 * price);
  need := private.bot_weekly_need(cid, 'machines');
  if need is distinct from 10.00 then raise exception 'weekly need from sales is %', need; end if;
  if private.bot_weekly_need(cid, 'bread') is not null then raise exception 'a bot needs a product its trade does not use'; end if;

  made := private.bot_desk(2);
  select * into r from public.desk_requests where buyer_id = b and kind = 'goods' and status = 'pending';
  if not found then raise exception 'a bot with sales and no stock did not order'; end if;
  if r.product <> 'machines' or r.quantity <> 30 then raise exception 'order was % x %', r.quantity, r.product; end if;
  if r.price < price * 0.88 - 0.005 or r.price > price + 0.005 then raise exception 'price % is outside the need-based range', r.price; end if;
  if r.price <> round(price, 2) then raise exception 'a bot with no stock pays list price, not %', r.price; end if;

  perform private.bot_desk(3);
  if (select count(*) from public.desk_requests where buyer_id = b and kind = 'goods') <> 1 then raise exception 'a bot repeated an open order'; end if;

  perform pg_temp.as_user(s);
  if public.answer_desk_request(r.id, 'accept') ->> 'status' <> 'accepted' then raise exception 'the player could not accept the bot order'; end if;
  if public.deliver_desk_request(r.id, 30) ->> 'status' <> 'delivered' then raise exception 'delivery to a bot failed'; end if;
  if private.bot_stock_held(cid, 'machines') <> 30 then raise exception 'delivered stock did not reach the bot: %', private.bot_stock_held(cid, 'machines'); end if;
  if (select cash from public.bot_companies where id = cid) >= 1000000 + 50 * price then raise exception 'the bot did not pay'; end if;

  perform private.bot_desk(4);
  if (select count(*) from public.desk_requests where buyer_id = b and kind = 'goods') <> 1 then raise exception 'a bot with stock for three weeks ordered again'; end if;

  perform private.bot_use_stock();
  if private.bot_stock_held(cid, 'machines') >= 30 then raise exception 'stock was not used up'; end if;
  update public.bot_stock set units = 5 where company_id = cid and product = 'machines';
  perform private.bot_desk(5);
  select * into r from public.desk_requests where buyer_id = b and kind = 'goods' and status = 'pending';
  if not found or r.quantity not between 25 and 26 then raise exception 'a bot with half a week of stock orders what it lacks: %', r.quantity; end if;
  if r.price >= price or r.price < price * 0.88 then raise exception 'a bot with some stock pays between the floor and list: %', r.price; end if;
end $$;

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); cid uuid; r public.desk_requests; price numeric := private.supply_market_price('NOK');
begin
  select id into cid from public.bot_companies where owner_id = b;
  select * into r from public.desk_requests where buyer_id = b and kind = 'goods' and status = 'pending';
  perform pg_temp.as_user(s);
  perform public.answer_desk_request(r.id, 'counter', round(r.price * 1.5, 2));
  update public.desk_requests set answered_at = now() - interval '2 hours' where id = r.id;
  perform private.bot_desk(6);
  if (select status from public.desk_requests where id = r.id) <> 'declined' then raise exception 'a bot took a counter far above its need-based price'; end if;

  perform private.bot_desk(7);
  select * into r from public.desk_requests where buyer_id = b and kind = 'goods' and status = 'pending';
  if not found then raise exception 'the bot did not order again after declining'; end if;
  perform pg_temp.as_user(s);
  perform public.answer_desk_request(r.id, 'counter', round(r.price * 1.02, 2));
  update public.desk_requests set answered_at = now() - interval '2 hours' where id = r.id;
  perform private.bot_desk(8);
  if (select status from public.desk_requests where id = r.id) <> 'accepted' then raise exception 'a bot with little stock refused a counter within its tolerance'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('s'); p uuid := pg_temp.id('p'); b uuid := pg_temp.id('b'); cid uuid; v public.desk_requests; price numeric := private.supply_market_price('NOK');
begin
  select id into cid from public.bot_companies where owner_id = b;
  update public.desk_requests set status = 'delivered' where buyer_id = b and kind = 'goods';
  update public.bot_stock set units = 0 where company_id = cid;
  perform private.bot_post(cid, 'cash', 'revenue', 150 * price);
  perform private.bot_desk(9);
  select * into v from public.desk_requests where buyer_id = b and kind = 'volume';
  if found then raise exception 'a bot sent a contract request to a seller that already lists the product'; end if;

  delete from public.desk_prices where owner_id = s;
  perform private.bot_desk(10);
  select * into v from public.desk_requests where buyer_id = b and kind in ('volume', 'account') and seller_id = s;
  if not found then raise exception 'a bot with a real need sent no contract request to a supplier'; end if;
  if v.kind <> 'volume' then raise exception 'a large weekly need asks for a volume contract, got %', v.kind; end if;
  if v.units <> ceil(private.bot_weekly_need(cid, 'machines')) and v.units <> ceil(private.bot_weekly_need(cid, 'produce')) then raise exception 'contract units are % and do not follow the need', v.units; end if;
  if v.discount < 0.01 or v.discount > 0.11 then raise exception 'discount % does not follow the volume', v.discount; end if;
end $$;

do $$
declare p uuid := pg_temp.id('p'); b uuid := pg_temp.id('b'); cid uuid; bkey text; q uuid; r jsonb; price numeric := private.supply_market_price('NOK');
begin
  select id, company_key into cid, bkey from public.bot_companies where owner_id = b;
  perform pg_temp.as_user(p);
  q := public.send_desk_request('volume', b, bkey, 'own.1', '', 0, null, 7, 6, 0.05, 8, 0, 0.9, 0, '', 0);
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(11);
  if (select status from public.desk_requests where id = q) <> 'accepted' then raise exception 'a bot with room and margin refused a fair volume request'; end if;

  perform pg_temp.as_user(p);
  q := public.send_desk_request('volume', b, bkey, 'own.1', '', 0, null, 7, 6, 0.4, 8, 0, 0.9, 0, '', 0);
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(12);
  if (select status from public.desk_requests where id = q) <> 'declined' then raise exception 'a bot accepted a discount beyond its margin'; end if;

  perform pg_temp.as_user(p);
  q := public.send_desk_request('volume', b, bkey, 'own.1', '', 0, null, 7, 500, 0.05, 8, 0, 0.9, 0, '', 0);
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(13);
  if (select status from public.desk_requests where id = q) <> 'declined' then raise exception 'a bot accepted more units than it can make'; end if;

  perform pg_temp.as_user(p);
  q := public.send_desk_request('account', b, bkey, 'own.1', '', 0, null, 7, 0, 0, 0, 0, 0.8, 0.2, 'factory', 0);
  update public.desk_requests set created_at = now() - interval '3 hours' where id = q;
  perform private.bot_desk(14);
  if (select status from public.desk_requests where id = q) <> 'accepted' then raise exception 'a bot with margin refused a key account'; end if;
end $$;
