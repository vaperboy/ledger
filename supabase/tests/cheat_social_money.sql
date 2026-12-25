\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, cc, now() - interval '40 days', now());
  perform pg_temp.fund(u, 100000000);
  return u;
end $$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.pay_month(u uuid) returns jsonb language plpgsql as $$
declare was text := current_setting('request.jwt.claim.sub', true); r jsonb; m int; w int;
begin
  select month, week into m, w from private.rent_months where owner_id = u order by month desc limit 1;
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.rent_month(coalesce(m + 1, 24321), coalesce(w + 5, 5));
  perform set_config('request.jwt.claim.sub', coalesce(was, ''), true);
  return r;
end $$;

do $$
declare own uuid; ten uuid; alt uuid; w uuid; pl public.city_places; a numeric; b numeric;
begin
  own := pg_temp.mk('Ken Owner', 'KR'); ten := pg_temp.mk('Nora Tenant', 'NO'); alt := pg_temp.mk('Alt Tenant', 'NO');
  if private.wallet_currency(own) <> 'KRW' then raise exception 'setup: %', private.wallet_currency(own); end if;
  perform pg_temp.as_user(own);
  perform public.city_browse('NO', 'oslo');
  select * into pl from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.area = 3 and (q.kind = 'warehouse' or 'warehouse' = any (q.uses))
    and not exists (select 1 from public.city_holds x where x.place_id = q.id) order by q.id limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source) values (pl.id, own, 'own', 'city');
  w := public.warehouse_space_offer(pl.id, 500);

  insert into private.company_devices (user_id, device_id) values (own, 'one-phone-1234'), (alt, 'one-phone-1234') on conflict do nothing;
  perform pg_temp.as_user(alt);
  perform pg_temp.fails(format('select public.warehouse_space_take(%L)', w), 'linked_account');

  perform pg_temp.as_user(ten);
  a := private.money_balance(ten); b := private.money_balance(own);
  perform public.warehouse_space_take(w);
  if a - private.money_balance(ten) <> 500 or private.money_balance(own) - b <> 500 then
    raise exception 'rent creates money: tenant paid %, owner got %', a - private.money_balance(ten), private.money_balance(own) - b;
  end if;

  perform pg_temp.as_user(own);
  perform public.warehouse_space_offer(pl.id, 20000);
  perform pg_temp.pay_month(ten);
  a := private.money_balance(ten); b := private.money_balance(own);
  perform pg_temp.pay_month(ten);
  if a - private.money_balance(ten) <> 500 or private.money_balance(own) - b <> 500 then
    raise exception 'rent raised under a tenant: tenant paid %, owner got %', a - private.money_balance(ten), private.money_balance(own) - b;
  end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Race Ann', 'NO'); b uuid := pg_temp.mk('Race Alt', 'NO'); wk int := private.friend_week() - 1;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  insert into public.friend_race_scores (user_id, week, growth, start_week, end_week) values (a, wk, 0.5, 0, 1), (b, wk, 0.2, 0, 1);
  update public.profiles set link_key = (select link_key from public.profiles where id = a) where id = b;
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.claim_race_gold(%s)', wk), 'no_reward');
  update public.profiles set link_key = gen_random_uuid()::text where id = b;
  insert into private.company_devices (user_id, device_id) values (a, 'one-phone-9999'), (b, 'one-phone-9999') on conflict do nothing;
  perform pg_temp.fails(format('select public.claim_race_gold(%s)', wk), 'no_reward');
end $$;
