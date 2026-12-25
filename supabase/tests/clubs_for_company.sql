\ir fixtures/market.sql

do $$
declare ann uuid := gen_random_uuid(); r jsonb;
begin
  insert into auth.users (id, aud, role) values (ann, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (ann, 'Ann Owner', true, 'NO', now() - interval '40 days', now());
  if not has_function_privilege('authenticated', 'public.clubs_for_company(text, text)', 'execute') then raise exception 'players may not call it'; end if;
  if has_function_privilege('anon', 'public.clubs_for_company(text, text)', 'execute') then raise exception 'anon can call it'; end if;
  if not exists (select 1 from private.gate_rules where rpc = 'clubs_for_company') then raise exception 'no gate'; end if;
  perform set_config('request.jwt.claim.sub', ann::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.clubs_for_company('Cafe', 'NO');
  if not exists (select 1 from jsonb_array_elements(r) c where c ->> 'id' = 'tr.cafe.no') then raise exception 'built-in club missing: %', r; end if;
  r := public.join_club('tr.cafe.no', 'own.1', 'Cafe', 'Oslo', 'NO');
  if r ->> 'id' <> 'tr.cafe.no' then raise exception 'not joined: %', r; end if;
end $$;
