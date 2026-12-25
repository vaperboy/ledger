create function private.push_on_shared_goal() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid; total numeric; members int;
begin
  if new.week < private.friend_week() then return new; end if;
  for who in select new.user_id union select private.friend_ids(new.user_id) loop
    continue when exists (select 1 from public.friend_goal_claims c where c.user_id = who and c.week = new.week);
    select coalesce(sum(private.units_average(u.units, u.start_week, u.end_week)), 0), count(*) filter (where f.id <> who) into total, members
      from (select who as id union select private.friend_ids(who)) f
      left join public.friend_goal_units u on u.user_id = f.id and u.week = new.week;
    continue when total < 300 * greatest(2, members + 1);
    perform private.push_event(who, 'friends', 'Shared goal reached', 'Open Friends to claim your reward.', 'sharedgoal:' || new.week);
  end loop;
  return new;
end $$;
create trigger push_on_shared_goal after insert or update of units on public.friend_goal_units for each row execute function private.push_on_shared_goal();

create function private.push_on_funding_ended() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid; what text;
begin
  select label into what from private.funding_kinds where kind = new.kind;
  for who in select distinct g.funder_id from private.city_pledges g where g.funding_id = new.id and g.funder_id is not null loop
    perform private.push_event(who, 'city', 'Your pledge is back', what || ' did not go ahead. Open Map to see others.', 'fundend:' || new.id, 'map');
  end loop;
  return new;
end $$;
create trigger push_on_funding_ended after update of status on private.city_funding for each row
  when (old.status = 'open' and new.status in ('cancelled', 'expired')) execute function private.push_on_funding_ended();

create function private.push_on_project_open() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid; round record;
begin
  for round in select f.id, k.label from private.city_funding f join private.funding_kinds k on k.kind = f.kind
                where f.place_id = new.place_id and f.status = 'funded' and not f.owned loop
    for who in select distinct g.funder_id from private.city_pledges g where g.funding_id = round.id and g.refunded_at is null and g.funder_id is not null loop
      perform private.push_event(who, 'city', 'A project you funded is open', round.label || '. Open Map to see it.', 'projectopen:' || round.id, 'map');
    end loop;
  end loop;
  return new;
end $$;
create trigger push_on_project_open after update of opened_at on private.city_landmarks for each row
  when (old.opened_at is null and new.opened_at is not null) execute function private.push_on_project_open();

create function public.admin_activity(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := private.require_admin();
  first_day date := private.analytics_from(p_days);
  since timestamptz := private.analytics_from(p_days)::timestamp at time zone 'utc';
begin
  return jsonb_build_object('from', first_day, 'rows', (
    select jsonb_agg(jsonb_build_object('group', x.head, 'title', x.title, 'value', x.value) order by x.n, x.title) from (
      select 1 as n, 'Looks' as head, 'Listed' as title, count(*) as value from public.look_listings l where l.created_at >= since and private.usage_player(l.seller_id)
      union all select 2, 'Looks', 'Sold', count(*) from public.look_listings l where l.status = 'sold' and l.closed_at >= since and private.usage_player(l.seller_id)
      union all select 3, 'Looks', 'Gold paid', coalesce(sum(l.sold_for), 0) from public.look_listings l where l.status = 'sold' and l.closed_at >= since and private.usage_player(l.seller_id)
      union all select 4, 'Services', 'Jobs on player buildings', count(*) from public.city_service_jobs j where j.opened_at >= since and private.usage_player(j.owner_id)
      union all select 5, 'Services', 'Offers and requests', count(*) from public.city_service_offers o where o.created_at >= since and private.usage_player(o.from_id)
      union all select 6, 'Services', 'Accepted', count(*) from public.city_service_offers o where o.status = 'accepted' and o.answered_at >= since and private.usage_player(o.from_id)
      union all select 7, 'Funding', 'Rounds opened', count(*) from private.city_funding f where f.created_at >= since
      union all select 8, 'Funding', 'Goals reached', count(*) from private.city_funding f where f.funded_at >= since
      union all select 9, 'Funding', 'Players funding', count(distinct g.funder_id) from private.city_pledges g where g.at >= since and private.usage_player(g.funder_id)
      union all select 10, 'Traffic', 'Streets jammed now', count(*) from private.road_jams j where j.level = 2
      union all select 11, 'Traffic', 'Road projects', count(*) from private.road_projects j where j.created_at >= since
      union all select 12, 'Traffic', 'Places asked for', count(*) from private.road_takings t join private.road_projects j on j.id = t.project_id where j.created_at >= since and private.usage_player(t.owner_id)
      union all select 13, 'Traffic', 'Lawsuits', count(*) from private.road_takings t join private.road_projects j on j.id = t.project_id where j.created_at >= since and t.court_fee > 0 and private.usage_player(t.owner_id)
      union all select 14, 'Shared goal', 'Players adding units', count(distinct u.user_id) from public.friend_goal_units u where u.updated_at >= since and private.usage_player(u.user_id)
      union all select 15, 'Shared goal', 'Rewards claimed', count(*) from public.friend_goal_claims c where c.claimed_at >= since and private.usage_player(c.user_id)
      union all select 16, 'Notifications sent', initcap(p.word), sum(c.value)::bigint from private.usage_counters c join private.push_categories p on p.id = c.key
                 where c.metric = 'push_sent' and c.day >= first_day group by p.word
      union all select 17, 'Notifications opened', 'All', count(*) from private.analytics_events e where e.name = 'push_open' and e.day >= first_day) x));
end $$;

revoke all on function private.push_on_shared_goal(), private.push_on_funding_ended(), private.push_on_project_open() from public, anon, authenticated;
revoke execute on function public.admin_activity(int) from public, anon, authenticated;
grant execute on function public.admin_activity(int) to authenticated;
