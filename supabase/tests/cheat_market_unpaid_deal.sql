create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text, cash numeric) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  if cash > 0 then perform private.money_post(private.money_wallet(u), cash, 'start_cash', 'start'); end if;
  return u;
end $$;
create function pg_temp.total() returns numeric language sql as $$
  select coalesce(sum(balance), 0) from public.money_accounts;
$$;

do $$
declare seller uuid := pg_temp.mk('Sia Seller', 1000); broke uuid := pg_temp.mk('Bo Broke', 0); buyer uuid := pg_temp.mk('Bea Buyer', 500000);
        item record; cap numeric; lst uuid; lst2 uuid; deal uuid; all0 numeric; msg text; r jsonb;
begin
  select m.kind, m.ref as code into item from public.market_refs m order by m.base_nok limit 1;
  cap := private.market_ref_cap(item.kind, item.code, 'NOK');

  perform pg_temp.as_user(seller);
  lst := (public.market_list(jsonb_build_object('id', 'item-1', 'kind', item.kind, 'ref', item.code, 'title', 'Old thing'), cap, 'NOK') ->> 'id')::uuid;
  perform pg_temp.as_user(broke);
  deal := (public.market_buy(lst) ->> 'id')::uuid;
  perform pg_temp.as_user(seller);
  msg := null;
  begin
    perform public.market_respond(deal, 'accept');
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'buyer_cannot_pay' then raise exception 'a sale was paid although the buyer had no money: %', coalesce(msg, 'accepted'); end if;
  if private.money_balance(seller) <> 1000 then raise exception 'money was created: %', private.money_balance(seller); end if;

  all0 := pg_temp.total();
  perform pg_temp.as_user(buyer);
  deal := (public.market_buy(lst) ->> 'id')::uuid;
  perform pg_temp.as_user(seller);
  r := public.market_respond(deal, 'accept');
  if private.money_balance(seller) <> 1000 + cap then raise exception 'seller not paid'; end if;
  if private.money_balance(buyer) <> 500000 - cap then raise exception 'buyer did not pay: %', private.money_balance(buyer); end if;
  if pg_temp.total() <> all0 then raise exception 'a sale between players changed the money in the game'; end if;
  if not exists (select 1 from public.settlements where recipient_id = buyer and kind = 'property_hold' and applied and amount = -cap and (meta ->> 'amount')::numeric = cap)
     or not exists (select 1 from public.settlements where recipient_id = buyer and kind = 'property_release' and not applied and amount = 0 and (meta ->> 'amount')::numeric = cap) then
    raise exception 'the game is not told that the server took the money';
  end if;

  perform pg_temp.as_user(seller);
  lst2 := (public.market_list(jsonb_build_object('id', 'item-2', 'kind', item.kind, 'ref', item.code, 'title', 'Other thing'), cap, 'NOK') ->> 'id')::uuid;
  perform pg_temp.as_user(broke);
  deal := (public.market_offer(lst2, round(cap * 0.5, 2)) ->> 'id')::uuid;
  perform pg_temp.as_user(seller);
  perform public.market_respond(deal, 'discuss', round(cap * 0.8, 2));
  perform pg_temp.as_user(broke);
  msg := null;
  begin
    perform public.market_answer(deal, true);
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'insufficient_funds' then raise exception 'a buyer without money took the new price: %', coalesce(msg, 'accepted'); end if;
end $$;
