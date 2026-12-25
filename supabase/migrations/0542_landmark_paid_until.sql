create or replace function public.landmarks_read(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); one uuid;
begin
  for one in select id from public.landmarks where country_code = p_country and city_id = p_city and opened_at is null order by id loop
    perform private.landmark_tick(one);
  end loop;
  return coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'status', case when l.opened_at is null then 'building' else 'open' end,
      'stagesDone', l.done_stages, 'stages', private.late_num('lm.' || l.kind || '.stages'),
      'materialNeeded', case when l.opened_at is null then private.landmark_material(l.kind, l.done_stages) end,
      'materialSupplied', case when l.opened_at is null then private.landmark_supplied(l.id, l.done_stages) end,
      'maySupply', private.landmark_backer(l, uid) is null,
      'materials', (select coalesce(jsonb_agg(jsonb_build_object('good', g.good, 'price', private.landmark_quote(l.country_code, g.good)) order by g.good), '[]'::jsonb)
        from private.landmark_goods g where g.kind = l.kind),
      'upkeep', private.late_num('lm.' || l.kind || '.upkeep'), 'upkeepPaid', coalesce(l.upkeep_until > now(), false), 'paidUntil', extract(epoch from l.upkeep_until), 'openedAt', l.opened_at,
      'funders', (select coalesce(jsonb_agg(jsonb_build_object('name', case when x.funder_id is not null then private.display_name(x.funder_id) end, 'amount', x.amount, 'mine', coalesce(x.funder_id = uid, false), 'state', x.funder_id is null) order by x.amount desc, x.first), '[]'::jsonb)
        from (select funder_id, sum(amount)::bigint as amount, min(id) as first from private.city_pledges where funding_id = l.funding_id and refunded_at is null group by funder_id) x),
      'suppliers', coalesce((select jsonb_agg(distinct s.name) from public.landmark_supplies s where s.landmark_id = l.id and not s.imported), '[]'::jsonb))
      order by l.kind)
    from public.landmarks l where l.country_code = p_country and l.city_id = p_city), '[]'::jsonb);
end $$;
