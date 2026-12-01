create function private.bump_rev() returns trigger language plpgsql as $$
begin new.rev := old.rev + 1; return new; end $$;
do $$
declare t text;
begin
  foreach t in array array['market_listings', 'market_offers', 'company_listings', 'company_offers', 'startup_offers', 'venture_invites', 'venture_buybacks', 'auctions'] loop
    execute format('alter table public.%I add column if not exists rev int not null default 0', t);
    execute format('drop trigger if exists %I on public.%I', t || '_rev', t);
    execute format('create trigger %I before update on public.%I for each row execute function private.bump_rev()', t || '_rev', t);
  end loop;
end $$;

create or replace function private.market_deal_json(o public.market_offers, viewer uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare l public.market_listings; other uuid; p public.profiles;
begin
  select * into l from public.market_listings where id = o.listing_id;
  other := case when viewer = o.buyer_id then o.seller_id else o.buyer_id end;
  select * into p from public.profiles where id = other;
  return jsonb_build_object(
    'id', o.id, 'rev', o.rev, 'listingID', o.listing_id, 'role', case when viewer = o.buyer_id then 'buyer' else 'seller' end,
    'kind', o.kind, 'price', o.price, 'specialPrice', o.special_price, 'finalPrice', o.final_price, 'status', o.status,
    'title', l.title, 'itemKind', l.kind, 'family', l.item ->> 'family', 'currency', l.currency, 'listingPrice', l.price, 'listingStatus', l.status,
    'otherID', other, 'otherName', coalesce(p.display_name, 'Player'), 'otherCode', p.code,
    'otherOnline', coalesce(p.last_seen_at > now() - interval '5 minutes', false),
    'createdAt', extract(epoch from o.created_at),
    'answeredAt', case when o.answered_at is null then null else to_jsonb(extract(epoch from o.answered_at)) end);
end $$;

create or replace function private.market_listing_json(l public.market_listings, viewer uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare p public.profiles; mine public.market_offers;
begin
  select * into p from public.profiles where id = l.seller_id;
  select * into mine from public.market_offers where listing_id = l.id and buyer_id = viewer order by created_at desc limit 1;
  return jsonb_build_object(
    'id', l.id, 'rev', l.rev, 'sellerID', l.seller_id, 'sellerName', coalesce(p.display_name, 'Player'), 'sellerCode', p.code,
    'avatarColour', p.avatar_colour, 'avatarIcon', p.avatar_icon, 'sellerCountry', p.country_code, 'sellerLevel', p.level,
    'sellerOnline', coalesce(p.last_seen_at > now() - interval '5 minutes', false),
    'sellerLastSeen', case when p.last_seen_at is null then null else to_jsonb(extract(epoch from p.last_seen_at)) end,
    'kind', l.kind, 'title', l.title, 'item', l.item, 'price', l.price, 'currency', l.currency, 'status', l.status,
    'postedAt', extract(epoch from l.created_at), 'mine', l.seller_id = viewer,
    'offerUsed', exists (select 1 from public.market_offers where listing_id = l.id and buyer_id = viewer and kind = 'offer'),
    'myDeal', case when mine.id is null then null else private.market_deal_json(mine, viewer) end);
end $$;

create function private.check_expect(a jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare t text := a #>> '{expect,table}'; cur int;
begin
  if a -> 'expect' is null then return; end if;
  if t is null or t not in ('market_listings', 'market_offers', 'company_listings', 'company_offers', 'startup_offers', 'venture_invites', 'venture_buybacks', 'auctions') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  execute format('select rev from public.%I where id = $1', t) into cur using (a #>> '{expect,id}')::uuid;
  if cur is null then raise exception 'gone' using errcode = 'P0001'; end if;
  if cur <> (a #>> '{expect,rev}')::int then raise exception 'changed_meanwhile' using errcode = 'P0001'; end if;
end $$;

create function private.money_ops() returns text[] language sql immutable as $$
  select array['market_buy', 'market_offer', 'market_answer', 'market_respond', 'make_company_offer', 'answer_company_offer', 'place_live_order', 'sign_supply_contract',
               'buy_startup_offer', 'place_bid', 'buy_now', 'invest_in_startup', 'reply_to_venture_offer', 'reply_to_venture_buyback'] $$;

create function private.dispatch(p_op text, a jsonb, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r jsonb;
begin
  case p_op
    when 'market_buy' then r := public.market_buy((a ->> 'listing')::uuid);
    when 'market_offer' then r := public.market_offer((a ->> 'listing')::uuid, (a ->> 'price')::numeric);
    when 'market_list' then r := public.market_list(a -> 'item', (a ->> 'price')::numeric, a ->> 'currency');
    when 'market_cancel' then perform public.market_cancel((a ->> 'listing')::uuid);
    when 'market_respond' then r := public.market_respond((a ->> 'deal')::uuid, a ->> 'action', (a ->> 'price')::numeric);
    when 'market_answer' then r := public.market_answer((a ->> 'deal')::uuid, (a ->> 'accept')::boolean);
    when 'market_withdraw' then r := public.market_withdraw((a ->> 'deal')::uuid);
    when 'make_company_offer' then r := public.make_company_offer((a ->> 'listing')::uuid, (a ->> 'price')::numeric, (a ->> 'cash')::numeric);
    when 'answer_company_offer' then r := public.answer_company_offer((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
    when 'place_live_order' then r := public.place_live_order((a ->> 'listing')::uuid, (a ->> 'side')::public.exchange_side, (a ->> 'shares')::bigint, (a ->> 'price')::numeric, a ->> 'currency', (a ->> 'cash')::numeric);
    when 'cancel_exchange_order' then perform public.cancel_exchange_order((a ->> 'order')::uuid);
    when 'send_friend_request' then perform public.send_friend_request((a ->> 'target')::uuid);
    when 'accept_friend_request' then perform public.accept_friend_request((a ->> 'from')::uuid);
    when 'send_friend_gift' then r := jsonb_build_object('giftID', public.send_friend_gift((a ->> 'to')::uuid, a ->> 'def', (a ->> 'serial')::int));
    when 'claim_race_gold' then r := public.claim_race_gold((a ->> 'week')::int);
    when 'claim_friend_goal' then r := jsonb_build_object('claimed', public.claim_friend_goal((a ->> 'week')::int));
    when 'cast_ballot' then perform public.cast_ballot((a ->> 'election')::uuid, (a ->> 'candidate')::uuid);
    when 'cast_venture_vote' then perform public.cast_venture_vote((a ->> 'item')::uuid, (a ->> 'choice')::public.venture_choice);
    when 'reply_to_venture_offer' then perform public.reply_to_venture_offer((a ->> 'invite')::uuid, (a ->> 'accept')::boolean, a ->> 'currency');
    when 'reply_to_venture_buyback' then perform public.reply_to_venture_buyback((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
    when 'buy_startup_offer' then r := public.buy_startup_offer((a ->> 'offer')::uuid, a ->> 'currency');
    when 'sign_supply_contract' then r := public.sign_supply_contract(a ->> 'company', a ->> 'line', (a ->> 'listing')::uuid, (a ->> 'units')::int, a ->> 'currency');
    when 'place_bid' then r := public.place_bid((a ->> 'auction')::uuid, (a ->> 'amount')::bigint, (a ->> 'cash')::bigint, p_request);
    when 'buy_now' then r := public.buy_now((a ->> 'auction')::uuid, (a ->> 'cash')::bigint, p_request);
    when 'invest_in_startup' then r := public.invest_in_startup((a ->> 'startup')::uuid, (a ->> 'amount')::numeric, a ->> 'currency', p_request);
    else raise exception 'unknown_action' using errcode = 'P0001';
  end case;
  return case when r is null then '{}'::jsonb when jsonb_typeof(r) = 'object' then r else jsonb_build_object('value', r) end;
end $$;

create function public.run_once(p_request text, p_op text, p_args jsonb default '{}'::jsonb, p_device text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a jsonb := coalesce(p_args, '{}'::jsonb); prev jsonb; out jsonb;
        own boolean := p_op in ('place_bid', 'buy_now', 'invest_in_startup');
begin
  if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_op = any (private.money_ops()) then perform private.require_lease(uid, p_device); end if;
  if not own then
    prev := private.store_request(uid, p_request, 'once:' || left(p_op, 32), 120, 3000);
    if prev is not null then return prev || jsonb_build_object('replayed', true); end if;
  end if;
  perform private.check_expect(a);
  out := private.dispatch(p_op, a, p_request);
  if not own then perform private.store_done(uid, p_request, 'once:' || left(p_op, 32), out); end if;
  return out;
end $$;

create function public.request_status(p_request text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.store_requests;
begin
  select * into r from public.store_requests where user_id = uid and request_id = p_request;
  if not found then
    if exists (select 1 from public.startup_investments where investor_id = uid and ref = p_request) then return jsonb_build_object('done', true, 'kind', 'invest'); end if;
    return jsonb_build_object('done', false);
  end if;
  return jsonb_build_object('done', true, 'kind', r.kind, 'result', r.result);
end $$;
revoke execute on function public.run_once(text, text, jsonb, text), public.request_status(text) from public, anon;
grant execute on function public.run_once(text, text, jsonb, text), public.request_status(text) to authenticated;
