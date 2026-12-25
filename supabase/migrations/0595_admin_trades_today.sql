create function public.admin_today() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  return jsonb_build_object('trades',
    (select count(*) from public.player_market_trades where created_at >= (date_trunc('day', now() at time zone 'utc') at time zone 'utc')));
end $$;

revoke execute on function public.admin_today() from public, anon;
grant execute on function public.admin_today() to authenticated;
