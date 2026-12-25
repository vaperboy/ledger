create function public.import_quotes(p_to text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object('to', p_to, 'goods', coalesce((
    select jsonb_object_agg(r.good, r.lines) from (
      select o.good, jsonb_agg(jsonb_build_object('from', o.code, 'price', o.price, 'freight', o.freight, 'duty', o.duty, 'days', o.days) order by o.total, o.code) as lines
        from (select t.good, c.code, q.price, q.freight, q.duty, q.days, q.price + q.freight + q.duty as total,
                     row_number() over (partition by t.good order by q.price + q.freight + q.duty, c.code) as place
                from private.trade_goods t
                cross join private.trade_countries c
                cross join lateral private.trade_quote(p_to, c.code, t.good) q) o
       where o.place <= 3
       group by o.good) r), '{}'::jsonb));
end $$;

revoke all on function public.import_quotes(text) from public, anon;
grant execute on function public.import_quotes(text) to authenticated;
