create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.entry(code text) returns text language sql as $$
  with s as (select md5(random()::text || clock_timestamp()::text) as salt)
  select s.salt || ':' || encode(extensions.digest(s.salt || ':' || upper(regexp_replace(code, '[^A-Za-z0-9]', '', 'g')), 'sha256'), 'hex') from s;
$$;

do $$
declare u uuid := gen_random_uuid(); e text; r jsonb;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Gift Only', true, now() - interval '40 days');
  e := pg_temp.entry('LEDGER-ADMIN-TEST-0001');
  insert into private.redeem_codes (kind, salt, code_hash) values ('admin', split_part(e, ':', 1), split_part(e, ':', 2));
  e := pg_temp.entry('LEDGER-BETA-TEST-0001');
  insert into private.redeem_codes (kind, salt, code_hash) values ('beta', split_part(e, ':', 1), split_part(e, ':', 2));
  e := pg_temp.entry('LEDGER-GIFT-ONLY-0001');
  perform private.add_gift_codes(array[e], 50, '{}', '{}'::jsonb, 1, null);
  perform pg_temp.as_user(u);

  r := public.redeem_code('LEDGER-ADMIN-TEST-0001');
  if (r->>'ok')::boolean or r->>'reason' <> 'invalid' then raise exception 'admin code redeemed: %', r; end if;
  if exists (select 1 from public.admins where user_id = u) then raise exception 'admin granted by code'; end if;
  r := public.redeem_code('LEDGER-BETA-TEST-0001');
  if (r->>'ok')::boolean or r->>'reason' <> 'invalid' then raise exception 'beta code redeemed: %', r; end if;
  if exists (select 1 from private.redeem_codes where redeemed_by = u) then raise exception 'code marked redeemed'; end if;

  r := public.redeem_code('LEDGER-GIFT-ONLY-0001');
  if not (r->>'ok')::boolean or r->>'kind' <> 'gift' or (r->>'gold')::int <> 50 then raise exception 'gift not granted: %', r; end if;
  r := public.redeem_code('LEDGER-GIFT-ONLY-0001');
  if (r->>'ok')::boolean or r->>'reason' <> 'gift_used' then raise exception 'gift redeemed twice: %', r; end if;
end $$;
