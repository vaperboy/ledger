create function public.admin_health(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := private.require_admin();
  today date := private.analytics_today();
  first_day date := private.analytics_from(p_days);
  since timestamptz := private.analytics_from(p_days)::timestamp at time zone 'utc';
  first_week date := date_trunc('week', private.analytics_today()::timestamp)::date - 7 * 11;
begin
  return jsonb_build_object(
    'from', first_day,
    'days', (select jsonb_agg(jsonb_build_object('day', d.day,
          'active', (select count(*) from private.analytics_player_days a where a.day = d.day),
          'new', (select count(*) from private.analytics_players n where n.first_day = d.day),
          'sessions', (select count(distinct e.session) from private.analytics_events e where e.day = d.day)) order by d.day)
        from (select g::date as day from generate_series(first_day::timestamp, today::timestamp, interval '1 day') g) d),
    'weeks', (select jsonb_agg(jsonb_build_object('week', w.week,
          'active', (select count(distinct a.player) from private.analytics_player_days a where a.day >= w.week and a.day < w.week + 7)) order by w.week)
        from (select g::date as week from generate_series(first_week::timestamp, today::timestamp, interval '7 days') g) w),
    'items', coalesce((select jsonb_agg(jsonb_build_object('kind', q.kind, 'item', q.ref, 'times', q.times, 'gold', q.gold) order by q.gold desc, q.kind, q.ref)
        from (select g.kind, g.ref, count(*) as times, sum(-g.delta) as gold from public.gold_ledger g
               where g.created_at >= since and g.delta < 0 and g.kind not in ('refund', 'debt_paid') and private.usage_player(g.user_id)
               group by g.kind, g.ref order by sum(-g.delta) desc, g.kind, g.ref limit 20) q), '[]'::jsonb),
    'purchases', coalesce((select jsonb_agg(jsonb_build_object('product', q.product_id, 'times', q.times, 'buyers', q.buyers) order by q.times desc, q.product_id)
        from (select t.product_id, count(*) as times, count(distinct t.user_id) as buyers from public.store_transactions t
               where t.granted_at >= since and t.revoked_at is null and private.usage_player(t.user_id) group by t.product_id) q), '[]'::jsonb),
    'economy', jsonb_build_object(
      'money', (select round(coalesce(sum(private.fx_convert(a.balance, a.currency, 'NOK')), 0)) from public.money_accounts a
                 where a.owner_kind = 'player' and private.usage_player(a.owner_id)),
      'gold', (select coalesce(sum(w.balance), 0) from public.gold_wallets w where private.usage_player(w.user_id)),
      'places', (select count(*) from public.city_places p where p.floors > 0),
      'vacant', (select count(*) from public.city_places p where p.floors > 0 and not exists (select 1 from public.city_holds h where h.place_id = p.id)),
      'salePrice', (select round(avg(c.amount)) from private.city_deals c where c.tenure = 'own' and c.amount is not null and c.at >= since),
      'sales', (select count(*) from private.city_deals c where c.tenure = 'own' and c.amount is not null and c.at >= since),
      'rentPrice', (select round(avg(c.amount)) from private.city_deals c where c.tenure = 'lease' and c.amount is not null and c.at >= since),
      'askPrice', (select round(avg(h.ask_price)) from public.city_holds h where h.ask_price is not null)),
    'stability', (select jsonb_build_object('build', b.build, 'sessions', b.sessions,
          'crashes', (select count(*) from private.crash_reports r where r.build = b.build and r.kind = 'crash' and r.created_at >= since))
        from (select e.build, count(distinct e.session) as sessions from private.analytics_events e where e.day >= first_day group by e.build order by e.build desc limit 1) b));
end $$;

revoke execute on function public.admin_health(int) from public, anon, authenticated;
grant execute on function public.admin_health(int) to authenticated;
