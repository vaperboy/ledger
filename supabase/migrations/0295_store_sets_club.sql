-- Matching sets sold through the existing itemset purchase, and the supporter club piece of the month for Ledger Plus.
-- The rows of both tables come from the generated store catalogue that follows.

create table private.store_matching_sets (set_pos int not null, set_id text not null, item_id text not null, primary key (set_id, item_id));
create table private.store_club (month text primary key, cosmetic_id text not null);

create or replace function private.item_set(p_kind text, p_week int) returns table (id text, price int)
language sql stable security definer set search_path = '' as $$
  (select p.id, p.price from private.deal_pool() p where p.kind = p_kind and p_kind in ('outfit', 'backdrop', 'richListFlair')
    order by md5(p.id || ':set:' || p_kind || ':' || p_week::text), p.id limit 4)
  union all
  select p.id, p.price from private.deal_pool() p join private.store_matching_sets m on m.item_id = p.id and m.set_id = p_kind;
$$;

create or replace function private.store_deals_state(uid uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_day int := private.era_day(); v_season int := private.current_season(); v_end date := private.season_end_date(private.current_season());
        sets jsonb := '[]'::jsonb; k text; items jsonb; singles int;
begin
  foreach k in array array['outfit', 'backdrop', 'richListFlair']
    || coalesce((select array_agg(m.set_id order by m.set_pos) from (select distinct set_id, set_pos from private.store_matching_sets) m), '{}') loop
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

create or replace function private.has_plus(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.store_plans where user_id = uid and revoked_at is null
                  and product_id in ('com.ledger.plus.monthly', 'com.ledger.plus.yearly') and expires_at > now() - interval '3 days');
$$;

create or replace function private.grant_club(uid uuid) returns void language sql security definer set search_path = '' as $$
  insert into public.cosmetic_grants (user_id, cosmetic_id, source)
    select uid, c.cosmetic_id, 'plan' from private.store_club c
     where c.month = to_char(private.utc_today(), 'YYYY-MM') and private.has_plus(uid)
    on conflict do nothing;
$$;

alter function private.store_state_for(uuid) rename to store_state_before_club;
create or replace function private.store_state_for(uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.grant_club(uid);
  return private.store_state_before_club(uid);
end $$;

do $$
begin
  execute replace(pg_get_functiondef('private.market_catalog()'::regprocedure), 'Hyperion Zenith', 'Solvane Zenith');
end $$;

revoke execute on function private.store_state_before_club(uuid), private.store_state_for(uuid), private.has_plus(uuid), private.grant_club(uuid)
  from public, anon, authenticated;
