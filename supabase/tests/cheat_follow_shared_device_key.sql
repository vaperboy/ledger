create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Co', 'Bakery', 'Oslo', 'NO');
  return u;
end $$;
create function pg_temp.register(u uuid, key text) returns void language sql as $$
  select public.attest_register_key(u, key, 'pk', 'production', public.attest_issue_challenge(u, 'register'));
  select null::void;
$$;

do $$
declare a uuid := pg_temp.mk('Phone Owner'); b uuid := pg_temp.mk('Second Account'); c uuid := pg_temp.mk('Another Phone');
        key text := 'sharedkey-abcdefghijklmnop'; lid uuid; subject text := 'apple-subject-1';
begin
  insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week, lead_days, min_order, terms_days, unit_value, currency)
    values (a, 'own.1', 'Supplier Co', 'bakery', 'Oslo', '', 'bread', 1000, 2, 1, 14, 10, 'NOK') returning id into lid;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price)
    values (b, 'own.1', 'bread', lid, a, 'Supplier', 10, 10);
  perform pg_temp.register(a, key);
  perform pg_temp.register(c, 'otherkey-abcdefghijklmnopq');
  if private.linked(a, c) then raise exception 'two phones were linked'; end if;
  perform pg_temp.register(b, key);
  if not private.linked(a, b) then raise exception 'two accounts on one device key are not linked'; end if;
  if private.linked(a, c) then raise exception 'an unrelated account was linked'; end if;
  if exists (select 1 from public.supply_contracts where buyer_id = b and ended_at is null) then raise exception 'the deal between linked accounts is still running'; end if;

  insert into auth.identities (provider, provider_id, user_id, identity_data) values ('apple', subject, a, jsonb_build_object('sub', subject));
  if not private.apple_linked(a) then raise exception 'the first account is not Apple linked'; end if;
  delete from auth.identities where user_id = a;
  insert into auth.identities (provider, provider_id, user_id, identity_data) values ('apple', subject, c, jsonb_build_object('sub', subject));
  perform pg_temp.expect_error(format('select private.apple_linked(%L)', c), 'apple_taken');
end $$;
