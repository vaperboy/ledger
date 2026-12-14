do $$
declare def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        marker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        added text := $a$    when 'player_market_create' then r := public.player_market_create(a ->> 'kind', a ->> 'country', a ->> 'good', coalesce((a ->> 'assets')::jsonb, '[]'::jsonb), (a ->> 'quantity')::int,
      (a ->> 'price')::numeric, (a ->> 'term')::int, (a ->> 'bundle')::jsonb, (a ->> 'base')::numeric, md5(p_request)::uuid);
    when 'player_market_renew' then r := public.player_market_renew((a ->> 'listing')::uuid);
    when 'player_market_withdraw' then r := public.player_market_withdraw((a ->> 'listing')::uuid);
    when 'player_market_buy' then r := public.player_market_buy((a ->> 'listing')::uuid, md5(p_request)::uuid, (a ->> 'quantity')::int, coalesce((a ->> 'logistics')::boolean, false));
    when 'player_market_start_lease' then r := public.player_market_start_lease((a ->> 'listing')::uuid, md5(p_request)::uuid);
$a$;
        ops text := pg_get_functiondef('private.money_ops()'::regprocedure);
        ops_marker text := $a$array['market_buy',$a$;
begin
  def := replace(def, E'\r', '');
  ops := replace(ops, E'\r', '');
  if position(marker in def) = 0 then raise exception 'dispatch has changed: its closing branch was not found'; end if;
  if position(ops_marker in ops) = 0 then raise exception 'money_ops has changed: its first entry was not found'; end if;
  execute replace(def, marker, added || marker);
  execute replace(ops, ops_marker, $a$array['market_buy', 'player_market_buy', 'player_market_start_lease',$a$);
end $$;
