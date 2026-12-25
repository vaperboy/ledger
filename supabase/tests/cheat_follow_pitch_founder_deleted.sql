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
\ir fixtures/market.sql

do $$
declare founder uuid := pg_temp.mk('Gone Founder'); b1 uuid := pg_temp.mk('Backer One'); b2 uuid := pg_temp.mk('Backer Two'); p uuid := gen_random_uuid(); kept uuid := gen_random_uuid(); other uuid := pg_temp.mk('Staying Founder');
        one numeric; two numeric;
begin
  perform pg_temp.fund(founder, 100000::numeric);
  perform pg_temp.fund(b1, 100000::numeric);
  perform pg_temp.fund(b2, 100000::numeric);
  one := private.money_balance(b1); two := private.money_balance(b2);
  perform pg_temp.as_user(founder);
  perform public.pitch_open(p, 20000, 4);
  perform pg_temp.as_user(other);
  perform public.pitch_open(kept, 20000, 4);
  perform pg_temp.as_user(founder);
  perform public.pitch_back(p, 1000, gen_random_uuid());
  perform pg_temp.as_user(b1);
  perform public.pitch_back(p, 5000, gen_random_uuid());
  perform public.pitch_back(kept, 500, gen_random_uuid());
  perform pg_temp.as_user(b2);
  perform public.pitch_back(p, 4000, gen_random_uuid());

  perform pg_temp.as_user(founder);
  perform public.delete_my_account();

  if private.money_balance(b1) <> one - 500 then raise exception 'backer one has % of %', private.money_balance(b1), one - 500; end if;
  if private.money_balance(b2) <> two then raise exception 'backer two has % of %', private.money_balance(b2), two; end if;
  if (select balance from public.money_accounts where owner_kind = 'pitch' and owner_id = p) <> 1000 then raise exception 'money of other backers stayed in the pitch'; end if;
  if exists (select 1 from public.pitch_escrow where pitch_id = p and state = 'held') then raise exception 'escrow is still held'; end if;
  if (select balance from public.money_accounts where owner_kind = 'pitch' and owner_id = kept) <> 500 then raise exception 'another pitch was touched'; end if;
end $$;
