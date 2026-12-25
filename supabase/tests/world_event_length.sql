do $$
declare
  u uuid := gen_random_uuid();
  r jsonb;
  e jsonb;
  s int;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Ada', true, now() - interval '40 days');
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  select step into s from private.economy where country_code = 'UK';
  delete from private.economy_events where country_code = 'UK';
  insert into private.economy_events (country_code, kind, goods, supply, starts_step, ends_step) values ('UK', 'drought', array['grain'], 0.6, s - 2, s + 6);
  r := public.world_economy();
  select x into e from jsonb_array_elements(r -> 'countries') c, jsonb_array_elements(c -> 'events') x where c ->> 'country' = 'UK' limit 1;
  if (e ->> 'total')::int <> 8 or (e ->> 'stepsLeft')::int <> 6 then raise exception 'the event has no length: %', e; end if;
end $$;
