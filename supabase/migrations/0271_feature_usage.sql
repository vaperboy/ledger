insert into private.analytics_names (name) values ('push_open'), ('push_local') on conflict (name) do nothing;

create table private.usage_counters (
  day date not null,
  metric text not null,
  key text not null default '',
  value bigint not null,
  primary key (day, metric, key)
);

create table private.usage_weeks (
  week date not null,
  metric text not null,
  key text not null default '',
  value numeric not null,
  primary key (week, metric, key)
);

alter table private.usage_counters enable row level security;
alter table private.usage_weeks enable row level security;
revoke all on private.usage_counters, private.usage_weeks from public, anon, authenticated;

create function private.usage_count_push() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.sent_at is null and new.sent_at is not null and new.released_at is not null and new.bundled_into is null then
    insert into private.usage_counters as c (day, metric, key, value) values (private.analytics_today(), 'push_sent', new.category, 1)
      on conflict (day, metric, key) do update set value = c.value + 1;
  end if;
  return new;
end $$;
create trigger usage_count_push after update of sent_at on public.push_outbox for each row execute function private.usage_count_push();

create function private.usage_player(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select uid is not null and not private.is_admin(uid) and not private.is_computer(uid);
$$;

create function private.usage_set(p_kind text, p_ref text, p_at timestamptz) returns text language plpgsql stable security definer set search_path = '' as $$
declare head text := split_part(p_ref, ':', 1); got text;
begin
  if p_kind = 'box' and head like 'event%' then
    select s.title into got from private.store_event_sets s
     where s.id = private.event_set_plain(private.era_day() - (private.analytics_today() - (p_at at time zone 'utc')::date));
  elsif p_kind = 'box' then
    got := head;
  else
    select s.title into got from private.store_event_boxes b join private.store_event_sets s on s.id = b.set_id
     where b.id = p_ref or b.id in (select i.box_id from private.store_event_items i where i.item_id = p_ref) limit 1;
    if got is null then select s.title into got from private.store_event_sets s where s.id = p_ref; end if;
    if got is null then select i.collection into got from private.store_items i where i.id = p_ref; end if;
  end if;
  return coalesce(got, p_kind);
end $$;

create function private.usage_rollup(p_week date) returns void language plpgsql security definer set search_path = '' as $$
declare
  w date := date_trunc('week', p_week::timestamp)::date;
  a timestamptz := (date_trunc('week', p_week::timestamp)) at time zone 'utc';
  b timestamptz := (date_trunc('week', p_week::timestamp) + interval '7 days') at time zone 'utc';
  current_week boolean := date_trunc('week', p_week::timestamp)::date = date_trunc('week', private.analytics_today()::timestamp)::date;
begin
  delete from private.usage_weeks where week = w and (current_week or metric <> 'places_held');

  insert into private.usage_weeks (week, metric, key, value)
    select w, x.metric, x.key, x.value from (
      select 'home_listed' as metric, '' as key, count(*)::numeric as value from public.home_listings h where h.created_at >= a and h.created_at < b and private.usage_player(h.seller_id)
      union all select 'home_sold', '', count(*) from public.home_listings h where h.status = 'sold' and h.sold_at >= a and h.sold_at < b and private.usage_player(h.seller_id)
      union all select 'home_sellers', '', count(distinct h.seller_id) from public.home_listings h where h.created_at >= a and h.created_at < b and private.usage_player(h.seller_id)
      union all select 'home_sharers', '', count(distinct h.owner_id) from public.home_shows h where h.updated_at >= a and h.updated_at < b and private.usage_player(h.owner_id)
      union all select 'home_likes', '', count(*) from public.home_likes h where h.created_at >= a and h.created_at < b and private.usage_player(h.visitor_id)
      union all select 'home_notes', '', count(*) from public.home_notes h where h.created_at >= a and h.created_at < b and private.usage_player(h.author_id)
      union all select 'company_listed', '', count(*) from public.company_listings l where l.opened_at >= a and l.opened_at < b and private.usage_player(l.owner_id)
      union all select 'company_bids', '', count(*) from public.company_offers o where o.created_at >= a and o.created_at < b and private.usage_player(o.buyer_id)
      union all select 'company_sold', case when l.share >= 1 then 'whole' else 'stake' end, count(*) from public.company_offers o join public.company_listings l on l.id = o.listing_id
                 where o.status = 'accepted' and o.answered_at >= a and o.answered_at < b and private.usage_player(l.owner_id) group by 2
      union all select 'private_offers', o.kind, count(*) from public.private_offers o where o.created_at >= a and o.created_at < b and private.usage_player(o.buyer_id) group by 2
      union all select 'private_offers_done', o.kind, count(*) from public.private_offers o where o.status = 'accepted' and o.answered_at >= a and o.answered_at < b and private.usage_player(o.buyer_id) group by 2
      union all select 'city_taken', '', count(*) from public.city_places p where p.first_taken_at >= a and p.first_taken_at < b
      union all select 'pass_owners', o.source, count(*) from public.pass_owners o where o.granted_at >= a and o.granted_at < b and private.usage_player(o.user_id) group by 2
      union all select 'pass_claims', case c.track when 'p' then 'premium' else 'free' end, count(*) from public.pass_claims c where c.claimed_at >= a and c.claimed_at < b and private.usage_player(c.user_id) group by 2
      union all select 'pass_players', '', count(distinct c.user_id) from public.pass_claims c where c.claimed_at >= a and c.claimed_at < b and private.usage_player(c.user_id)
      union all select 'mission_claims', '', count(*) from public.mission_gold m where m.created_at >= a and m.created_at < b and private.usage_player(m.user_id)
      union all select 'mission_players', '', count(distinct m.user_id) from public.mission_gold m where m.created_at >= a and m.created_at < b and private.usage_player(m.user_id)
      union all select 'store_money', t.product_id, count(*) from public.store_transactions t where t.granted_at >= a and t.granted_at < b and t.revoked_at is null and private.usage_player(t.user_id) group by 2) x
     where x.value > 0;

  insert into private.usage_weeks (week, metric, key, value)
    select w, m.metric, q.set_name, m.value from (
      select private.usage_set(g.kind, g.ref, g.created_at) as set_name, count(*)::numeric as n, sum(-g.delta)::numeric as gold from public.gold_ledger g
       where g.created_at >= a and g.created_at < b and g.delta < 0 and private.usage_player(g.user_id)
         and g.kind in ('bundle', 'box', 'cosmetic', 'avatar', 'service', 'money_pack', 'deal', 'limited', 'itemset', 'starter')
       group by 1) q
      cross join lateral (values ('store_set', q.n), ('store_set_gold', q.gold)) m (metric, value);

  insert into private.usage_weeks (week, metric, key, value)
    select w, 'push_sent', c.key, sum(c.value) from private.usage_counters c where c.metric = 'push_sent' and c.day >= w and c.day < w + 7 group by c.key;

  insert into private.usage_weeks (week, metric, key, value)
    select w, e.name, coalesce(e.props ->> 'category', ''), sum(greatest(1, coalesce(private.analytics_num(e.props -> 'count'), 1)))
      from private.analytics_events e where e.day >= w and e.day < w + 7 and e.name in ('push_open', 'push_local') group by 2, 3;

  insert into private.usage_weeks (week, metric, value)
    select w, m.metric, m.value from (
      with latest as (
        select distinct on (e.player) e.props from private.analytics_events e
         where e.day >= w and e.day < w + 7 and e.name = 'week_snapshot' order by e.player, e.client_at desc),
      n as (select coalesce(private.analytics_num(props -> 'homes'), 0) as homes, coalesce(private.analytics_num(props -> 'homes_let'), 0) as lets,
                   coalesce(private.analytics_num(props -> 'agencies'), 0) as agencies, coalesce(private.analytics_num(props -> 'places'), 0) as places from latest)
      select v.metric, v.value from (
        select count(*) as players, count(*) filter (where homes > 0) as with_homes, sum(homes) as homes, count(*) filter (where lets > 0) as letting,
               count(*) filter (where agencies > 0) as with_agency, sum(agencies) as agencies, count(*) filter (where places > 0) as with_places, sum(places) as places from n) s
        cross join lateral (values ('players_snapshot', s.players), ('players_with_homes', s.with_homes), ('homes_owned', s.homes), ('players_letting', s.letting),
          ('players_with_agency', s.with_agency), ('agency_campaigns', s.agencies), ('players_with_places', s.with_places), ('places_owned', s.places)) v (metric, value)
       where s.players > 0) m;

  if current_week then
    insert into private.usage_weeks (week, metric, key, value)
      select w, 'places_held', h.tenure, count(*) from public.city_holds h where private.usage_player(h.owner_id) group by h.tenure;
  end if;
end $$;

create function private.usage_run() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.usage_rollup(private.analytics_today() - 7);
  perform private.usage_rollup(private.analytics_today());
  delete from private.usage_counters where day < private.analytics_today() - 180;
end $$;

do $$
declare
  def text := pg_get_functiondef('private.analytics_run()'::regprocedure);
  marker text := $a$delete from private.analytics_events where created_at < now() - interval '180 days';$a$;
begin
  if position(marker in def) = 0 then raise exception 'analytics_run has changed: the event cleanup was not found'; end if;
  execute replace(def, marker, E'perform private.usage_run();\n  ' || marker);
end $$;

create function public.admin_usage(p_weeks int default 12) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); first_week date := date_trunc('week', private.analytics_today()::timestamp)::date - 7 * (greatest(1, least(coalesce(p_weeks, 12), 104)) - 1);
begin
  perform private.usage_run();
  return jsonb_build_object('from', first_week,
    'rows', coalesce((select jsonb_agg(jsonb_build_object('week', u.week, 'metric', u.metric, 'key', u.key, 'value', u.value) order by u.week, u.metric, u.key)
                        from private.usage_weeks u where u.week >= first_week), '[]'::jsonb));
end $$;

revoke all on function private.usage_count_push(), private.usage_player(uuid), private.usage_set(text, text, timestamptz), private.usage_rollup(date), private.usage_run()
  from public, anon, authenticated;
revoke execute on function public.admin_usage(int) from public, anon, authenticated;
grant execute on function public.admin_usage(int) to authenticated;
