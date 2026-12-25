\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;

do $$
declare sid uuid := pg_temp.mk('Siri Seller'); bid uuid := pg_temp.mk('Bo Buyer'); l jsonb; note jsonb;
begin
  update public.player_market_rules set value = 0 where key in ('holdings.enforce', 'grace.block_big');
  perform pg_temp.as_user(sid);
  l := pg_temp.pmc('equipmentOrVehicle', 'NO', 'veh.van_s', '[{"kind":"vehicle","id":7}]', 1, round(330000 * 0.78 * power(0.86, 5) * 0.6), null, '{"ageYears":5}', 1);
  if (l ->> 'ageYears')::numeric is distinct from 5 then raise exception 'listing hides the age: %', l; end if;
  perform pg_temp.as_user(bid);
  perform pg_temp.pmb((l ->> 'id')::uuid, gen_random_uuid());
  select s.meta into note from public.settlements s where s.recipient_id = bid and s.kind = 'pm_purchase';
  if (note ->> 'ageYears')::numeric is distinct from 5 then raise exception 'purchase hides the age: %', note; end if;
end $$;
