create function public.home_average(p_design text, p_country text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); got jsonb;
begin
  if p_design is null or p_country is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select private.market_stats(array_agg(x.price), array_agg(x.buyer_id), array_agg(x.seller_id), array_agg(x.sold_at), private.pm_num('average.days')::int) into got
    from public.home_listings x where x.design = p_design and x.country_code = p_country and x.status = 'sold';
  return got || jsonb_build_object('scope', case when got ->> 'price' is null then 'none' else 'country' end, 'country', p_country);
end $$;

revoke all on function public.home_average(text, text) from public, anon;
grant execute on function public.home_average(text, text) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('home_average', 60, 3000, false, false)
on conflict (rpc) do nothing;
