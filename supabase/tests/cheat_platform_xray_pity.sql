create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

do $$
declare u uuid := gen_random_uuid(); r jsonb; g int;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Pia Peek', true, now() - interval '40 days');
  perform private.store_credit(u, 1000, 'test', '');
  update public.gold_wallets set pity = 9 where user_id = u;
  perform pg_temp.as_user(u);
  r := public.xray_scan('cabinet');
  if not (r ->> 'guaranteed')::boolean then raise exception 'the scan at full pity is not guaranteed: %', r; end if;
  perform public.open_boxes('cabinet', 1, 'cheat-open-001');
  if (select pity from public.gold_wallets where user_id = u) >= 9 then update public.gold_wallets set pity = 0 where user_id = u; end if;
  g := (select balance from public.gold_wallets where user_id = u);
  r := public.xray_buy('cabinet', 'cheat-xray-001');
  if coalesce((r ->> 'stale')::boolean, false) is not true then raise exception 'one guarantee was used twice: %', r -> 'results'; end if;
  if (select balance from public.gold_wallets where user_id = u) > g then raise exception 'gold appeared'; end if;
  if (select balance from public.gold_wallets where user_id = u) <> g then raise exception 'a stale scan was charged'; end if;

  update public.gold_wallets set pity = 9 where user_id = u;
  perform public.xray_scan('cabinet');
  r := public.xray_buy('cabinet', 'cheat-xray-002');
  if coalesce((r ->> 'stale')::boolean, false) or jsonb_array_length(r -> 'results') <> 1 then raise exception 'an honest guaranteed scan was refused: %', r; end if;
end $$;
