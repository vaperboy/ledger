drop function public.read_leaderboards(int);

create function public.read_leaderboards(p_scope text default 'global', p_limit int default 300) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[];
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week, e.net_worth, e.trading_result
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result))
      from (select * from a union select * from b) x), '[]'::jsonb);
end $$;

revoke execute on function public.read_leaderboards(text, int) from public, anon;
grant execute on function public.read_leaderboards(text, int) to authenticated;

create or replace function private.chat_members(p_thread text) returns uuid[] language plpgsql stable security definer set search_path = '' as $$
declare k text := split_part(p_thread, ':', 1); r uuid[]; d uuid;
begin
  if k = 'friend' and p_thread ~ '^friend:[0-9a-f-]{36}:[0-9a-f-]{36}$' then
    r := array[split_part(p_thread, ':', 2)::uuid, split_part(p_thread, ':', 3)::uuid];
    if r[1] >= r[2] or not private.are_friends(r[1], r[2]) or private.is_blocked_between(r[1], r[2]) then return '{}'; end if;
    return r;
  elsif k = 'deal' and p_thread ~ '^deal:[0-9a-f-]{36}$' then
    d := split_part(p_thread, ':', 2)::uuid;
    select array[o.buyer_id, o.seller_id] into r from public.market_offers o where o.id = d;
    if r is null then
      select array[o.buyer_id, l.owner_id] into r from public.company_offers o join public.company_listings l on l.id = o.listing_id where o.id = d;
    end if;
    if r is null then
      select array[q.buyer_id, q.seller_id] into r from public.desk_requests q where q.id = d;
    end if;
    return coalesce(r, '{}');
  elsif k = 'venture' and p_thread ~ '^venture:[0-9a-f-]{36}$' then
    select coalesce(array_agg(member_id), '{}') into r from public.venture_partners where venture_id = split_part(p_thread, ':', 2)::uuid;
    return r;
  end if;
  return '{}';
end $$;

create function private.deal_post(p_deal uuid, p_sender uuid, p_other uuid, p_kind text, p_body text, p_data jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.chat_messages (thread, sender_id, kind, body, data) values ('deal:' || p_deal::text, p_sender, p_kind, left(p_body, 200), p_data);
  perform private.pulse('u:' || p_other::text, 'chat', 'deal:' || p_deal::text);
end $$;

create function private.deal_money(p_amount numeric) returns text language sql immutable as $$
  select trim(to_char(p_amount, 'FM999G999G999G999G990D00')) $$;

create function private.company_offer_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; stake boolean; line text; decision text;
begin
  select * into l from public.company_listings where id = new.listing_id;
  if not found then return new; end if;
  stake := l.share < 1;
  line := case when stake then 'Stake bid' else 'Company bid' end;
  if tg_op = 'INSERT' then
    perform private.deal_post(new.id, new.buyer_id, l.owner_id, 'offer', l.company_name,
      jsonb_build_object('line', line, 'amount', new.price, 'currency', l.currency, 'unit', '',
        'details', jsonb_build_array(jsonb_build_object('label', 'Company', 'value', l.company_name),
                                     jsonb_build_object('label', 'Stake', 'value', round(l.share * 100)::text || '%'),
                                     jsonb_build_object('label', 'Asking', 'value', private.deal_money(l.ask)))));
  elsif new.status <> old.status and new.status in ('accepted', 'declined', 'expired') then
    decision := case new.status when 'accepted' then 'signed' else 'declined' end;
    perform private.deal_post(new.id, l.owner_id, new.buyer_id, 'system',
      case new.status when 'accepted' then 'Accepted' when 'declined' then 'Declined' else 'Expired' end, jsonb_build_object('decision', decision));
  end if;
  return new;
end $$;

create trigger company_offers_chat after insert or update of status on public.company_offers
  for each row execute function private.company_offer_chat();

create function private.desk_request_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare line text; unit text; amount numeric; details jsonb; decision text;
begin
  if tg_op = 'INSERT' then
    if new.kind = 'supply' then
      line := 'Supply offer'; unit := 'each'; amount := new.price;
      details := jsonb_build_array(jsonb_build_object('label', 'Product', 'value', new.product),
                                   jsonb_build_object('label', 'Per week', 'value', new.quantity::text || ' units'),
                                   jsonb_build_object('label', 'Length', 'value', new.weeks::text || ' weeks'),
                                   jsonb_build_object('label', 'Weekly total', 'value', private.deal_money(new.price * new.quantity)));
    elsif new.kind = 'volume' then
      line := 'Weekly contract'; unit := 'units a week'; amount := new.units;
      details := jsonb_build_array(jsonb_build_object('label', 'Length', 'value', new.weeks::text || ' weeks'),
                                   jsonb_build_object('label', 'Price change', 'value', round(new.discount * 100)::text || '%'),
                                   jsonb_build_object('label', 'Pays after', 'value', new.pay_weeks::text || ' weeks'));
    else
      line := 'Key account'; unit := '% of sales'; amount := round(new.share * 100);
      details := jsonb_build_array(jsonb_build_object('label', 'Trade', 'value', new.trade));
    end if;
    perform private.deal_post(new.id, new.buyer_id, new.seller_id, 'offer', new.buyer_name,
      jsonb_build_object('line', line, 'amount', amount, 'currency', coalesce(new.currency, ''), 'unit', unit, 'details', details));
  elsif new.status <> old.status and new.status = 'countered' and new.counter_price is not null then
    perform private.deal_post(new.id, new.seller_id, new.buyer_id, 'offer', 'Counter offer',
      jsonb_build_object('line', 'Counter offer', 'amount', new.counter_price, 'currency', coalesce(new.currency, ''), 'unit', 'each', 'details', '[]'::jsonb, 'decision', 'countered'));
  elsif new.status <> old.status and new.status in ('accepted', 'declined', 'expired') then
    decision := case new.status when 'accepted' then 'signed' else 'declined' end;
    perform private.deal_post(new.id, new.seller_id, new.buyer_id, 'system',
      case new.status when 'accepted' then 'Accepted' when 'declined' then 'Declined' else 'Expired' end, jsonb_build_object('decision', decision));
  end if;
  return new;
end $$;

create trigger desk_requests_chat after insert or update of status on public.desk_requests
  for each row execute function private.desk_request_chat();

revoke execute on function private.deal_post(uuid, uuid, uuid, text, text, jsonb), private.deal_money(numeric),
  private.company_offer_chat(), private.desk_request_chat() from public, anon, authenticated;
