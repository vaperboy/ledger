create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

do $$
declare guest uuid := gen_random_uuid(); full_player uuid := gen_random_uuid(); name text; msg text;
begin
  insert into auth.users (id, aud, role, is_anonymous) values (guest, 'authenticated', 'authenticated', true), (full_player, 'authenticated', 'authenticated', false);
  insert into auth.identities (user_id, provider, provider_id) values (full_player, 'apple', 'cheat-apple-1');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values
    (guest, 'Gil Guest', true, now() - interval '40 days'), (full_player, 'Fay Full', true, now() - interval '40 days');

  foreach name in array array['home_buy', 'home_list', 'home_like', 'home_note', 'home_flip_buy', 'sale_bid', 'sale_offer', 'sale_pay', 'sale_list_place', 'sealed_bid',
                              'city_service_bid', 'city_service_answer', 'city_agent_ask', 'goods_deal_offer', 'goods_deal_answer', 'warehouse_space_take',
                              'pitch_back', 'store_buy', 'xray_buy'] loop
    perform pg_temp.as_user(guest);
    perform set_config('request.path', '/rest/v1/rpc/' || name, true);
    msg := null;
    begin
      perform gate.online_gate();
    exception when others then msg := sqlerrm;
    end;
    if msg is distinct from 'apple_required' then raise exception 'a guest may call %: %', name, coalesce(msg, 'allowed'); end if;
    perform pg_temp.as_user(full_player);
    perform gate.online_gate();
  end loop;

  perform pg_temp.as_user(guest);
  msg := null;
  begin
    perform public.redeem_code('AAAA-BBBB-CCCC-DDDD');
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'link_account' then raise exception 'a guest may redeem gift codes: %', coalesce(msg, 'allowed'); end if;

  perform pg_temp.as_user(full_player);
  if public.redeem_code('AAAA-BBBB-CCCC-DDDD') ->> 'reason' <> 'invalid' then raise exception 'a signed in player lost gift codes'; end if;
end $$;
