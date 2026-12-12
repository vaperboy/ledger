-- Daily deals, season picks, item sets and the starter pack, all paid with gold. Every price is worked out here from the
-- catalogue prices; the app sends only an id, so it cannot invent a discount.

create or replace function private.deal_pool() returns table (id text, kind text, price int)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, private.cosmetic_price(c.id)
    from private.store_cosmetics c
   where c.source in ('box', 'store') and c.kind not in ('saveSlot', 'tradePlate') and c.rarity <> 'legendary' and private.theme_live(c.theme)
     and not exists (select 1 from private.store_pass_rewards r where r.reward_id = c.id)
     and coalesce(private.cosmetic_price(c.id), 0) > 0;
$$;

create or replace function private.discounted(p_base int, p_percent int) returns int language sql immutable set search_path = '' as $$
  select greatest(1, (p_base * (100 - p_percent) + 50) / 100);
$$;

create or replace function private.season_picks(p_season int) returns table (id text, price int)
language sql stable security definer set search_path = '' as $$
  select p.id, p.price from private.deal_pool() p order by md5(p.id || ':season:' || p_season::text), p.id limit 4;
$$;

create or replace function private.daily_deals(p_day int) returns table (id text, base int, percent int, price int)
language sql stable security definer set search_path = '' as $$
  select q.id, q.price, q.pct, private.discounted(q.price, q.pct)
    from (select p.id, p.price, (array[20, 25, 30, 40])[1 + (('x' || substr(md5(p.id || ':percent:' || p_day::text), 1, 4))::bit(16)::int % 4)] as pct
            from private.deal_pool() p
           where p.id not in (select s.id from private.season_picks(private.current_season()) s)
           order by md5(p.id || ':deal:' || p_day::text), p.id limit 3) q;
$$;

create or replace function private.item_set(p_kind text, p_week int) returns table (id text, price int)
language sql stable security definer set search_path = '' as $$
  select p.id, p.price from private.deal_pool() p where p.kind = p_kind and p_kind in ('outfit', 'backdrop', 'richListFlair')
   order by md5(p.id || ':set:' || p_kind || ':' || p_week::text), p.id limit 4;
$$;

create or replace function private.starter_singles() returns int language sql stable security definer set search_path = '' as $$
  select 3 * private.box_price('cabinet') + private.box_price('grand');
$$;

create or replace function private.season_end_date(p_season int) returns date language sql stable set search_path = '' as $$
  select private.season_start(p_season) + private.store_setting('seasonDays');
$$;

create or replace function private.owns_cosmetic(uid uuid, p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = p_id);
$$;

create or replace function private.store_deals_state(uid uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_day int := private.era_day(); v_season int := private.current_season(); v_end date := private.season_end_date(private.current_season());
        sets jsonb := '[]'::jsonb; k text; items jsonb; singles int;
begin
  foreach k in array array['outfit', 'backdrop', 'richListFlair'] loop
    select coalesce(jsonb_agg(s.id order by s.id), '[]'::jsonb), coalesce(sum(s.price), 0) into items, singles
      from private.item_set(k, v_day / 7) s where not private.owns_cosmetic(uid, s.id);
    if jsonb_array_length(items) >= 2 then
      sets := sets || jsonb_build_array(jsonb_build_object('id', k, 'items', items, 'singles', singles, 'percent', 25, 'price', private.discounted(singles, 25)));
    end if;
  end loop;
  return jsonb_build_object(
    'deals', jsonb_build_object('day', v_day, 'endsAt', private.offer_resets_at('day'),
      'items', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'base', d.base, 'percent', d.percent, 'price', d.price) order by d.id)
                           from private.daily_deals(v_day) d where not private.owns_cosmetic(uid, d.id)), '[]'::jsonb)),
    'limited', jsonb_build_object('season', v_season, 'daysLeft', greatest(0, v_end - private.utc_today()),
      'endsAt', extract(epoch from (v_end::timestamp at time zone 'utc'))::double precision,
      'items', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'price', s.price) order by s.id)
                           from private.season_picks(v_season) s where not private.owns_cosmetic(uid, s.id)), '[]'::jsonb)),
    'itemSets', sets,
    'starter', jsonb_build_object('bought', exists (select 1 from public.store_offer_buys b where b.user_id = uid and b.kind = 'starter' and b.id = 'starter'),
      'singles', private.starter_singles(), 'percent', 34, 'price', private.discounted(private.starter_singles(), 34),
      'boxes', jsonb_build_object('cabinet', 3, 'grand', 1)));
end $$;

alter function private.store_state_for(uuid) rename to store_state_before_deals;
create or replace function private.store_state_for(uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  return private.store_state_before_deals(uid) || private.store_deals_state(uid);
end $$;

alter function public.store_buy(text, text, text) rename to store_buy_before_deals;
alter function public.store_buy_before_deals(text, text, text) set schema private;

create or replace function public.store_buy(p_kind text, p_id text, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; out jsonb; v_price int; v_ids text[]; v_day int := private.era_day(); v_singles int;
begin
  if p_kind not in ('deal', 'limited', 'itemset', 'starter') then return private.store_buy_before_deals(p_kind, p_id, p_request); end if;
  perform private.require_free(uid, 'gold');
  prev := private.store_request(uid, p_request, 'buy', 20, 300);
  if prev is not null then return prev || jsonb_build_object('state', private.store_state_for(uid)); end if;
  if p_kind = 'deal' then
    select d.price into v_price from private.daily_deals(v_day) d where d.id = p_id;
    if v_price is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    v_ids := array[p_id];
  elsif p_kind = 'limited' then
    select s.price into v_price from private.season_picks(private.current_season()) s where s.id = p_id;
    if v_price is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    v_ids := array[p_id];
  elsif p_kind = 'itemset' then
    select coalesce(array_agg(s.id order by s.id), '{}'), coalesce(sum(s.price), 0) into v_ids, v_singles
      from private.item_set(p_id, v_day / 7) s where not private.owns_cosmetic(uid, s.id);
    if (select count(*) from private.item_set(p_id, v_day / 7)) = 0 then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    if coalesce(array_length(v_ids, 1), 0) < 2 then raise exception 'already_owned' using errcode = 'P0001'; end if;
    v_price := private.discounted(v_singles, 25);
  else
    if p_id <> 'starter' then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    if not private.is_admin(uid) and exists (select 1 from public.store_offer_buys b where b.user_id = uid and b.kind = 'starter' and b.id = 'starter') then
      raise exception 'already_bought' using errcode = 'P0001';
    end if;
    v_price := private.discounted(private.starter_singles(), 34);
  end if;
  if p_kind <> 'starter' then
    if exists (select 1 from unnest(v_ids) i where private.owns_cosmetic(uid, i)) then raise exception 'already_owned' using errcode = 'P0001'; end if;
  end if;
  perform private.store_spend(uid, v_price, p_kind, left(p_id, 80));
  if p_kind = 'starter' then
    perform private.add_boxes(uid, 'cabinet', 3);
    perform private.add_boxes(uid, 'grand', 1);
    insert into public.store_offer_buys (user_id, kind, id, period_key, count) values (uid, 'starter', 'starter', 0, 1)
      on conflict (user_id, kind, id, period_key) do update set count = public.store_offer_buys.count + 1;
  else
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) select uid, i, 'store' from unnest(v_ids) i on conflict do nothing;
  end if;
  out := jsonb_build_object('kind', p_kind, 'id', p_id);
  perform private.store_done(uid, p_request, 'buy', out);
  return out || jsonb_build_object('state', private.store_state_for(uid));
end $$;

revoke execute on function private.store_buy_before_deals(text, text, text), private.store_state_before_deals(uuid), private.deal_pool(), private.discounted(int, int),
  private.season_picks(int), private.daily_deals(int), private.item_set(text, int), private.starter_singles(), private.season_end_date(int),
  private.owns_cosmetic(uuid, text), private.store_deals_state(uuid) from public, anon, authenticated;
revoke execute on function public.store_buy(text, text, text) from public, anon;
grant execute on function public.store_buy(text, text, text) to authenticated;
