-- Forward-only: the Startups app is retired. Its tables, functions and job go; rules that company sales share (band.startup_low, band.startup_high) stay.
delete from public.job_runs where name = 'startups';
drop trigger if exists startup_investment_viral on public.startup_investments;

CREATE OR REPLACE FUNCTION private.has_open_obligations(uid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
AS $function$
  select private.supply_open(uid) or private.ventures_open(uid) or private.exchange_open(uid) or private.auctions_open(uid);
$function$;

CREATE OR REPLACE FUNCTION private.acct_settle(uid uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.ventures; r record; pay numeric; ml public.market_listings;
begin
  -- Ventures this player owns close. Each human partner is paid out and the company leaves their game.
  for v in select * from public.ventures where chair_id = uid and dissolved_at is null order by id for update loop
    for r in select p.member_id, p.shares from public.venture_partners p join public.profiles q on q.id = p.member_id
              where p.venture_id = v.id and p.member_id <> uid and not q.is_bot loop
      pay := coalesce(private.acct_venture_payout(v, r.member_id, r.shares), 0);
      perform private.settle(r.member_id, pay, v.currency, 'venture_dissolved', v.id::text, v.name || ' closed because its owner left the game',
        jsonb_build_object('ventureID', v.id, 'reason', 'accountDeleted'));
    end loop;
    update public.venture_meetings set closed_at = now() where venture_id = v.id and closed_at is null;
    update public.venture_invites set status = 'expired' where venture_id = v.id and status = 'pending';
    update public.venture_buybacks set status = 'withdrawn', answered_at = now() where venture_id = v.id and status = 'pending';
    update public.ventures set dissolved_at = now() where id = v.id;
  end loop;

  -- A stake in someone else's venture goes back to its owner, as when a partner leaves; the owner's game sees the partner gone at no price.
  for r in select p.venture_id, p.shares from public.venture_partners p join public.ventures x on x.id = p.venture_id
            where p.member_id = uid and x.chair_id <> uid and x.dissolved_at is null order by p.venture_id loop
    select * into v from public.ventures where id = r.venture_id for update;
    update public.venture_partners set shares = shares + r.shares where venture_id = v.id and member_id = v.chair_id;
    delete from public.venture_partners where venture_id = v.id and member_id = uid;
    delete from public.venture_votes x using public.venture_items i, public.venture_meetings m
     where x.item_id = i.id and i.meeting_id = m.id and m.venture_id = v.id and m.closed_at is null and x.member_id = uid;
    update public.venture_buybacks set status = 'withdrawn', answered_at = now() where venture_id = v.id and seller_id = uid and status = 'pending';
  end loop;

  update public.supply_contracts set ended_at = now(), end_reason = 'accountDeleted'
   where ended_at is null and (supplier_id = uid or buyer_id = uid);
  update public.supply_listings set stopped = true where owner_id = uid and not stopped;


  -- A listed company leaves the exchange. Human shareholders get back what they paid, at most what the shares are worth.
  update public.exchange_orders set status = 'cancelled' where trader_id = uid and status = 'open';
  for r in select * from public.exchange_listings where owner_id = uid and delisted_at is null order by id for update loop
    perform private.acct_exchange_buyout(r.id);
    update public.exchange_orders set status = 'cancelled' where listing_id = r.id and status = 'open';
    update public.exchange_listings set delisted_at = now() where id = r.id;
  end loop;
  -- Shares in other players' listed companies go back to the company's owner.
  for r in select h.listing_id, h.shares, l.owner_id as lister from public.exchange_holdings h join public.exchange_listings l on l.id = h.listing_id
            where h.owner_id = uid and l.owner_id <> uid and h.shares > 0 order by h.listing_id loop
    insert into public.exchange_holdings (listing_id, owner_id, shares, cost) values (r.listing_id, r.lister, r.shares, 0)
      on conflict (listing_id, owner_id) do update set shares = public.exchange_holdings.shares + excluded.shares;
    delete from public.exchange_holdings where listing_id = r.listing_id and owner_id = uid;
  end loop;

  -- Auctions: this player's live auctions end unsold, and their bids are taken back so the next bid leads.
  update public.artifact_pieces set in_auction = null where in_auction in (select id from public.auctions where seller_id = uid and status = 'live');
  update public.auctions set status = 'cancelled' where seller_id = uid and status = 'live';
  delete from public.auction_bids b using public.auctions a where a.id = b.auction_id and a.status = 'live' and b.bidder_id = uid;
  -- Old auctions by other sellers point at pieces this player now owns; they would stop the pieces from being removed.
  delete from public.auctions a using public.artifact_pieces p where p.owner_id = uid and a.def_id = p.def_id and a.serial = p.serial and a.seller_id <> uid;

  -- Marketplace: listings come down and waiting buyers get their money back; this player's own requests are withdrawn.
  for ml in select * from public.market_listings where seller_id = uid and status = 'active' order by id for update loop
    update public.market_listings set status = 'cancelled', closed_at = now() where id = ml.id;
    perform private.market_close_open(ml, ml.title || ' is no longer for sale because the seller left the game. Your money is back.', 'gone');
  end loop;
  for r in select o.id, o.listing_id, o.seller_id, l.title, l.currency from public.market_offers o join public.market_listings l on l.id = o.listing_id
            where o.buyer_id = uid and o.status in ('pending', 'discussing') order by o.id loop
    update public.market_offers set status = 'withdrawn', closed_at = now() where id = r.id;
    perform private.market_notice(r.seller_id, r.id::text || ':gone', 'Request withdrawn: ' || r.title,
      'The buyer left the game, so the request for ' || r.title || ' is closed.', 'n', r.currency, jsonb_build_object('dealID', r.id, 'listingID', r.listing_id));
  end loop;

  delete from public.username_reservations where owner_id = uid;
end $function$;

CREATE OR REPLACE FUNCTION public.export_my_data()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_user();
begin
  return jsonb_build_object(
    'exportedAt', now(),
    'account', (select jsonb_build_object('id', u.id, 'email', u.email, 'createdAt', u.created_at) from auth.users u where u.id = uid),
    'signIns', case when to_regclass('auth.identities') is null then '[]'::jsonb
                    else private.acct_rows('select provider from auth.identities where user_id = $1', uid) end,
    'profile', (select to_jsonb(p) from public.profiles p where id = uid),
    'username', private.acct_rows('select name_key, claimed_at from public.username_reservations where owner_id = $1', uid),
    'companies', private.acct_rows('select * from public.companies_public where owner_id = $1', uid),
    'friendships', private.acct_rows('select * from public.friendships where requester_id = $1 or addressee_id = $1', uid),
    'blocks', private.acct_rows('select * from public.blocks where blocker_id = $1', uid),
    'reportsMade', private.acct_rows('select reason, note, status, created_at from public.reports where reporter_id = $1', uid),
    'saves', private.acct_rows('select slot, version, updated_at, char_length(payload) as size from public.save_blobs where user_id = $1', uid),
    'settlements', private.acct_rows('select * from public.settlements where recipient_id = $1 order by created_at', uid),
    'supplyListings', private.acct_rows('select * from public.supply_listings where owner_id = $1', uid),
    'supplyContracts', private.acct_rows('select * from public.supply_contracts where buyer_id = $1 or supplier_id = $1', uid),
    'supplyOrders', private.acct_rows('select o.* from public.supply_orders o join public.supply_contracts c on c.id = o.contract_id where c.buyer_id = $1 or c.supplier_id = $1', uid)) || jsonb_build_object(
    'ventures', private.acct_rows('select v.* from public.ventures v where v.chair_id = $1 or exists (select 1 from public.venture_partners p where p.venture_id = v.id and p.member_id = $1)', uid),
    'ventureStakes', private.acct_rows('select * from public.venture_partners where member_id = $1', uid),
    'ventureInvites', private.acct_rows('select i.* from public.venture_invites i join public.ventures v on v.id = i.venture_id where i.invitee_id = $1 or v.chair_id = $1', uid),
    'ventureVotes', private.acct_rows('select * from public.venture_votes where member_id = $1', uid),
    'ventureBuybacks', private.acct_rows('select * from public.venture_buybacks where buyer_id = $1 or seller_id = $1', uid),
    'exchangeListings', private.acct_rows('select * from public.exchange_listings where owner_id = $1', uid),
    'exchangeHoldings', private.acct_rows('select * from public.exchange_holdings where owner_id = $1', uid),
    'exchangeOrders', private.acct_rows('select * from public.exchange_orders where trader_id = $1', uid),
    'exchangeTrades', private.acct_rows('select * from public.exchange_trades where buyer_id = $1 or seller_id = $1', uid)) || jsonb_build_object(
    'goldWallet', private.acct_rows('select * from public.gold_wallets where user_id = $1', uid),
    'goldLedger', private.acct_rows('select * from public.gold_ledger where user_id = $1 order by created_at', uid),
    'goldPurchases', private.acct_rows('select * from public.gold_purchases where user_id = $1', uid),
    'collectionPieces', private.acct_rows('select * from public.artifact_pieces where owner_id = $1', uid),
    'cosmetics', private.acct_rows('select * from public.cosmetic_grants where user_id = $1', uid),
    'auctions', private.acct_rows('select * from public.auctions where seller_id = $1 or winner_id = $1', uid),
    'auctionBids', private.acct_rows('select * from public.auction_bids where bidder_id = $1', uid),
    'auctionNotices', private.acct_rows('select * from public.auction_notices where user_id = $1', uid),
    'marketListings', private.acct_rows('select * from public.market_listings where seller_id = $1 or buyer_id = $1', uid),
    'marketDeals', private.acct_rows('select * from public.market_offers where buyer_id = $1 or seller_id = $1', uid)) || jsonb_build_object(
    'associations', private.acct_rows('select * from public.association_members where owner_id = $1', uid),
    'associationBans', private.acct_rows('select * from public.association_bans where owner_id = $1', uid),
    'events', private.acct_rows('select * from public.player_events where player_id = $1', uid),
    'activity', private.acct_rows('select * from public.player_activity where player_id = $1', uid),
    'offices', private.acct_rows('select * from public.country_offices where holder_id = $1', uid),
    'electionsWon', private.acct_rows('select * from public.elections where winner_id = $1', uid),
    'candidacies', private.acct_rows('select * from public.election_candidates where candidate_id = $1', uid),
    'votedIn', private.acct_rows('select * from public.election_voters where voter_id = $1', uid),
    'convictions', private.acct_rows('select * from public.convictions where player_id = $1', uid),
    'linkReward', private.acct_rows('select provider, gold, claimed_at from public.link_reward_claims where user_id = $1', uid),
    'admin', private.acct_rows('select * from public.admins where user_id = $1', uid),
    'adminActions', private.acct_rows('select * from public.admin_audit where actor_id = $1', uid),
    'leaderboard', private.acct_rows('select * from public.leaderboard_entries where user_id = $1', uid),
    'accountantOffice', private.acct_rows('select * from public.accountant_offices where owner_id = $1', uid),
    'accountantHires', private.acct_rows('select h.* from public.accountant_hires h left join public.accountant_offices o on o.id = h.office_id where h.client_id = $1 or o.owner_id = $1', uid),
    'deviceAndNetwork', private.acct_rows('select kind, hash, first_seen, last_seen from public.account_signals where user_id = $1', uid),
    'pushDevices', private.acct_rows('select * from public.device_tokens where user_id = $1', uid),
    'pushMessages', private.acct_rows('select * from public.push_outbox where user_id = $1', uid),
    'friendRace', private.acct_rows('select * from public.friend_race_scores where user_id = $1', uid),
    'friendGoals', private.acct_rows('select * from public.friend_goal_units where user_id = $1', uid),
    'friendGoalClaims', private.acct_rows('select * from public.friend_goal_claims where user_id = $1', uid),
    'gifts', private.acct_rows('select * from public.friend_gifts where sender_id = $1 or recipient_id = $1', uid),
    'friendNotes', private.acct_rows('select * from public.friend_notices where sender_id = $1 or recipient_id = $1', uid));
end $function$;

CREATE OR REPLACE FUNCTION private.link_accounts(a uuid, b uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare ka text; kb text;
begin
  select link_key into ka from public.profiles where id = a;
  select link_key into kb from public.profiles where id = b;
  if ka is null or kb is null or ka = kb then return; end if;
  update public.profiles set link_key = ka where link_key = kb;
  update public.supply_contracts c set ended_at = now(), end_reason = 'stopped', acknowledged = false
   where c.ended_at is null and private.linked(c.buyer_id, c.supplier_id);
  update public.exchange_orders o set status = 'cancelled'
   where o.status = 'open' and exists (select 1 from public.exchange_listings l where l.id = o.listing_id and private.linked(l.owner_id, o.trader_id));
end $function$;

CREATE OR REPLACE FUNCTION private.run_due_jobs()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare j public.job_runs; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_claims text := current_setting('request.jwt.claims', true);
begin
  for j in select * from public.job_runs where last_run is null or last_run + every <= now() order by name for update skip locked loop
    update public.job_runs set last_run = now() where name = j.name;
    begin
      if j.name = 'auctions' then perform private.settle_due_auctions();
      elsif j.name = 'orders' then perform private.expire_orders();
      elsif j.name = 'supply' then perform private.run_supply_week(date_trunc('week', now())::date - 7);
      elsif j.name = 'ventures' then perform private.run_venture_housekeeping();
      elsif j.name = 'news' then perform private.run_news_cleanup();
      elsif j.name = 'elections' then perform private.run_election_cycle();
      elsif j.name = 'market' then perform private.market_tick();
      elsif j.name = 'exchange' then perform private.exchange_tick();
      elsif j.name = 'computer_players' then perform private.cp_run_all();
      end if;
      n := n + 1;
    exception when others then
      raise warning 'job % failed: %', j.name, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claims', coalesce(was_claims, ''), true);
  return n;
end $function$;

CREATE OR REPLACE FUNCTION private.acct_obligations(uid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare items jsonb := '[]'::jsonb; r record; n bigint; g bigint;
begin
  for r in select v.name, count(p.member_id) filter (where p.member_id <> uid and not coalesce(q.is_bot, false)) as partners
             from public.ventures v left join public.venture_partners p on p.venture_id = v.id left join public.profiles q on q.id = p.member_id
            where v.chair_id = uid and v.dissolved_at is null group by v.id, v.name order by v.name loop
    items := items || to_jsonb(case when r.partners = 0 then 'Your shared company ' || r.name || ' is closed.'
      else r.name || ' is closed. ' || case when r.partners = 1 then 'Your partner gets' else 'Your ' || r.partners || ' partners get' end
           || ' back what they paid in, up to what their shares are worth.' end);
  end loop;
  for r in select v.name, round(100.0 * p.shares / nullif(private.jv_total_shares(v.id), 0), 1) as pct
             from public.venture_partners p join public.ventures v on v.id = p.venture_id
            where p.member_id = uid and v.chair_id <> uid and v.dissolved_at is null order by v.name loop
    items := items || to_jsonb('Your ' || r.pct || '% of ' || r.name || ' goes back to its owner without payment.');
  end loop;

  select count(*) into n from public.supply_contracts where ended_at is null and (supplier_id = uid or buyer_id = uid);
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'supply deal ends.', 'supply deals end.')); end if;
  select count(*) into n from public.supply_listings where owner_id = uid and not stopped;
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'supply offer is taken down.', 'supply offers are taken down.')); end if;


  for r in select name from public.exchange_listings where owner_id = uid and delisted_at is null order by name loop
    items := items || to_jsonb(r.name || ' leaves the exchange. Other shareholders get back what they paid, up to what their shares are worth.');
  end loop;
  select count(*) into n from public.exchange_holdings h join public.exchange_listings l on l.id = h.listing_id
   where h.owner_id = uid and l.owner_id <> uid and h.shares > 0 and l.delisted_at is null;
  if n > 0 then items := items || to_jsonb('Your shares in ' || private.acct_count(n, 'listed company go', 'listed companies go') || ' back to their owners without payment.'); end if;
  select count(*) into n from public.exchange_orders where trader_id = uid and status = 'open';
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'exchange order is cancelled.', 'exchange orders are cancelled.')); end if;

  select count(*) into n from public.auctions where seller_id = uid and status = 'live';
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'auction ends without a sale.', 'auctions end without a sale.')); end if;
  select count(distinct a.id) into n from public.auction_bids b join public.auctions a on a.id = b.auction_id where b.bidder_id = uid and a.status = 'live';
  if n > 0 then items := items || to_jsonb('Your bids in ' || private.acct_count(n, 'auction are', 'auctions are') || ' taken back.'); end if;

  select count(*) into n from public.market_listings where seller_id = uid and status = 'active';
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'marketplace listing is taken down. Buyers waiting on it get their money back.', 'marketplace listings are taken down. Buyers waiting on them get their money back.')); end if;
  select count(*) into n from public.market_offers where buyer_id = uid and status in ('pending', 'discussing');
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'open marketplace request is withdrawn.', 'open marketplace requests are withdrawn.')); end if;

  select coalesce(balance, 0) into g from public.gold_wallets where user_id = uid;
  if coalesce(g, 0) > 0 then items := items || to_jsonb(private.acct_count(g, 'gold on your account is removed.', 'gold on your account is removed.')); end if;
  select count(*) into n from public.artifact_pieces where owner_id = uid;
  if n > 0 then items := items || to_jsonb(private.acct_count(n, 'collection piece is removed.', 'collection pieces are removed.')); end if;
  return items;
end $function$;

CREATE OR REPLACE FUNCTION private.check_expect(a jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t text := a #>> '{expect,table}'; cur int;
begin
  if a -> 'expect' is null then return; end if;
  if t is null or t not in ('market_listings', 'market_offers', 'company_listings', 'company_offers', 'venture_invites', 'venture_buybacks', 'auctions') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  execute format('select rev from public.%I where id = $1', t) into cur using (a #>> '{expect,id}')::uuid;
  if cur is null then raise exception 'gone' using errcode = 'P0001'; end if;
  if cur <> (a #>> '{expect,rev}')::int then raise exception 'changed_meanwhile' using errcode = 'P0001'; end if;
end $function$;

CREATE OR REPLACE FUNCTION private.money_ops()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array['market_buy', 'player_market_buy', 'player_market_start_lease', 'market_offer', 'market_answer', 'market_respond', 'make_company_offer', 'answer_company_offer', 'place_live_order',
               'place_bid', 'buy_now', 'reply_to_venture_offer', 'reply_to_venture_buyback'] $function$;

CREATE OR REPLACE FUNCTION private.pulse_row()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare j jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end; k text := lower(tg_op);
begin
  case tg_table_name
    when 'market_listings' then perform private.pulse('market', k, j ->> 'id'); perform private.pulse('u:' || (j ->> 'seller_id'), 'listing', j ->> 'id');
    when 'market_offers' then perform private.pulse('u:' || (j ->> 'seller_id'), 'deal', j ->> 'id'); perform private.pulse('u:' || (j ->> 'buyer_id'), 'deal', j ->> 'id');
    when 'auctions' then perform private.pulse('auctions', k, j ->> 'id');
    when 'auction_bids' then perform private.pulse('auctions', 'bid', j ->> 'auction_id');
    when 'exchange_listings' then perform private.pulse('exchange', k, j ->> 'id');
    when 'exchange_orders' then perform private.pulse('exchange:' || (j ->> 'listing_id'), 'order', j ->> 'id');
    when 'exchange_trades' then perform private.pulse('exchange:' || (j ->> 'listing_id'), 'trade', j ->> 'id'); perform private.pulse('exchange', 'trade', j ->> 'listing_id');
    when 'friendships' then perform private.pulse('u:' || (j ->> 'requester_id'), 'friends', j ->> 'id'); perform private.pulse('u:' || (j ->> 'addressee_id'), 'friends', j ->> 'id');
    when 'friend_gifts' then perform private.pulse('u:' || (j ->> 'recipient_id'), 'gift', j ->> 'id');
    when 'settlements' then perform private.pulse('u:' || (j ->> 'recipient_id'), 'settlement', j ->> 'id');
    when 'company_listings' then perform private.pulse('market', 'company', j ->> 'id');
    when 'company_offers' then
      perform private.pulse('u:' || (j ->> 'buyer_id'), 'deal', j ->> 'id');
      perform private.pulse('u:' || (select l.owner_id::text from public.company_listings l where l.id = (j ->> 'listing_id')::uuid), 'deal', j ->> 'id');
    when 'venture_votes' then
      perform private.pulse('u:' || p.member_id::text, 'vote', j ->> 'item_id')
        from public.venture_items i join public.venture_meetings m on m.id = i.meeting_id join public.venture_partners p on p.venture_id = m.venture_id
       where i.id = (j ->> 'item_id')::uuid;
    when 'venture_invites' then perform private.pulse('u:' || (j ->> 'invitee_id'), 'venture', j ->> 'id');
    when 'venture_buybacks' then perform private.pulse('u:' || (j ->> 'buyer_id'), 'venture', j ->> 'id'); perform private.pulse('u:' || (j ->> 'seller_id'), 'venture', j ->> 'id');
    when 'supply_contracts' then perform private.pulse('u:' || (j ->> 'buyer_id'), 'supply', j ->> 'id'); perform private.pulse('u:' || (j ->> 'supplier_id'), 'supply', j ->> 'id');
    when 'elections' then perform private.pulse('world', 'election', j ->> 'id');
    when 'election_ballots' then perform private.pulse('world', 'ballot', j ->> 'election_id');
    when 'world_rules' then perform private.pulse('world', 'rule', j ->> 'key');
    when 'country_policy' then perform private.pulse('world', 'policy', j ->> 'country_code');
    when 'player_events' then perform private.pulse('news', 'event', j ->> 'id');
    else null;
  end case;
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.live_since(p_after bigint DEFAULT NULL::bigint, p_topics text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); want text[]; rows jsonb; last bigint; oldest bigint;
begin
  select coalesce(array_agg(t), '{}') into want from unnest(coalesce(p_topics, array['auctions', 'market', 'exchange', 'news', 'world'])) t
   where t in ('auctions', 'market', 'exchange', 'news', 'world') or t like 'exchange:%';
  want := want || array['u:' || uid::text];
  if p_after is null then
    return jsonb_build_object('cursor', coalesce((select max(id) from public.live_feed), 0), 'events', '[]'::jsonb, 'reset', false, 'now', extract(epoch from now()));
  end if;
  select min(id) into oldest from public.live_feed;
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'topic', f.topic, 'kind', f.kind, 'ref', f.ref) order by f.id), '[]'::jsonb), coalesce(max(f.id), p_after)
    into rows, last from (select * from public.live_feed where id > p_after and topic = any (want) order by id limit 200) f;
  return jsonb_build_object('cursor', last, 'events', rows, 'reset', oldest is not null and p_after < oldest - 1 and p_after > 0, 'now', extract(epoch from now()));
end $function$;

CREATE OR REPLACE FUNCTION private.dispatch(p_op text, a jsonb, p_request text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    when 'place_bid' then r := public.place_bid((a ->> 'auction')::uuid, (a ->> 'amount')::bigint, (a ->> 'cash')::bigint, p_request);
    when 'buy_now' then r := public.buy_now((a ->> 'auction')::uuid, (a ->> 'cash')::bigint, p_request);
    when 'player_market_create' then r := public.player_market_create(a ->> 'kind', a ->> 'country', a ->> 'good', coalesce((a ->> 'assets')::jsonb, '[]'::jsonb), (a ->> 'quantity')::int,
      (a ->> 'price')::numeric, (a ->> 'term')::int, (a ->> 'bundle')::jsonb, (a ->> 'base')::numeric, md5(p_request)::uuid);
    when 'player_market_renew' then r := public.player_market_renew((a ->> 'listing')::uuid);
    when 'player_market_withdraw' then r := public.player_market_withdraw((a ->> 'listing')::uuid);
    when 'player_market_buy' then r := public.player_market_buy((a ->> 'listing')::uuid, md5(p_request)::uuid, (a ->> 'quantity')::int, coalesce((a ->> 'logistics')::boolean, false));
    when 'player_market_start_lease' then r := public.player_market_start_lease((a ->> 'listing')::uuid, md5(p_request)::uuid);
    else raise exception 'unknown_action' using errcode = 'P0001';
  end case;
  return case when r is null then '{}'::jsonb when jsonb_typeof(r) = 'object' then r else jsonb_build_object('value', r) end;
end $function$;

CREATE OR REPLACE FUNCTION public.request_status(p_request text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); r public.store_requests;
begin
  select * into r from public.store_requests where user_id = uid and request_id = p_request;
  if not found then
    return jsonb_build_object('done', false);
  end if;
  return jsonb_build_object('done', true, 'kind', r.kind, 'result', r.result);
end $function$;

CREATE OR REPLACE FUNCTION public.run_once(p_request text, p_op text, p_args jsonb DEFAULT '{}'::jsonb, p_device text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); a jsonb := coalesce(p_args, '{}'::jsonb); prev jsonb; out jsonb;
        own boolean := p_op in ('place_bid', 'buy_now');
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
end $function$;

drop function if exists private.cs_bot_for(cc text, avoid uuid, salt text);
drop function if exists private.cs_bot_invest(s startups, salt text);
drop function if exists private.cs_bot_new(cc text);
drop function if exists private.cs_const(k text);
drop function if exists private.cs_currencies();
drop function if exists private.cs_fail(sid uuid, final startup_status);
drop function if exists private.cs_fill_open(cur text);
drop function if exists private.cs_founder_record(uid uuid);
drop function if exists private.cs_invested_by(sid uuid, uid uuid);
drop function if exists private.cs_investor_target(s startups);
drop function if exists private.cs_is_bot(uid uuid);
drop function if exists private.cs_json(s startups, viewer uuid);
drop function if exists private.cs_multiple(stage integer);
drop function if exists private.cs_names(k text);
drop function if exists private.cs_open_bot_startup(cur text, salt integer);
drop function if exists private.cs_price_per_percent(s startups, stage integer);
drop function if exists private.cs_raised(sid uuid, stage integer);
drop function if exists private.cs_real_value(s startups);
drop function if exists private.cs_release(s startups);
drop function if exists private.cs_share(stage integer);
drop function if exists private.cs_sold_percent(sid uuid);
drop function if exists private.cs_stage_target(s startups, stage integer);
drop function if exists private.cs_tick();
drop function if exists private.cs_valuation(s startups, stage integer);
drop function if exists private.event_startup_viral();
drop function if exists private.run_startup_expiry();
drop function if exists private.startups_open(uid uuid);
drop function if exists public.buy_startup_offer(p_offer uuid, p_currency text);
drop function if exists public.cancel_startup_offer(p_offer uuid);
drop function if exists public.invest_in_startup(p_startup uuid, p_amount numeric, p_currency text, p_ref text);
drop function if exists public.list_startup(p_company_key text, p_name text, p_trade text, p_pitch text, p_plan_cost numeric, p_founder_put_in numeric, p_currency text);
drop function if exists public.list_startups();
drop function if exists public.my_startup_holdings();
drop function if exists public.offer_startup_shares(p_startup uuid, p_percent numeric, p_price numeric, p_ref text);
drop function if exists public.report_startup_closed(p_startup uuid);
drop function if exists public.report_startup_progress(p_startup uuid, p_milestones integer, p_assets numeric, p_weekly_profit numeric);
drop function if exists public.startup_market(p_currency text);
drop function if exists public.startup_offers_for(p_startup uuid);
drop table if exists public.startup_offers, public.startup_holdings, public.startup_investments, public.startups;
drop type if exists public.startup_offer_status, public.startup_status;
