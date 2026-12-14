\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute stmt; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, last_seen_at) values (u, nm, true, now() - interval '40 days', now());
  return u;
end $$;

do $$
declare f uuid := pg_temp.mk('Founder Esc'); b uuid := pg_temp.mk('Backer Esc'); p uuid := gen_random_uuid(); p2 uuid := gen_random_uuid(); r jsonb; co uuid;
begin
  perform pg_temp.set_wallet(f, 100000);
  perform pg_temp.set_wallet(b, 100000);
  perform pg_temp.as_user(f);
  perform public.pitch_open(p, 10000, 8);
  r := public.pitch_back(p, 7000, gen_random_uuid());
  if private.money_balance(f) <> 93000 then raise exception 'the founder backing own pitch must be held'; end if;
  perform pg_temp.expect_error(format('select public.pitch_convert(%L)', p), 'below_convert_line');
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.pitch_back(%L, 5000, gen_random_uuid())', p), 'over_goal');
  perform public.pitch_back(p, 3000, gen_random_uuid());
  perform pg_temp.expect_error(format('select public.pitch_convert(%L)', p), 'not_open');
  perform pg_temp.expect_error(format('select public.pitch_refund(%L)', p), 'not_yet');
  if private.money_balance(b) <> 97000 then raise exception 'backing must leave the account'; end if;
  perform pg_temp.as_user(f);
  r := public.pitch_convert(p);
  if (r ->> 'funded')::numeric <> 10000 then raise exception 'convert wrong %', r; end if;
  select id into co from public.money_accounts where owner_kind = 'company' and owner_id = p;
  if (select balance from public.money_accounts where id = co) <> 10000 then raise exception 'company account not funded'; end if;
  if private.money_balance(f) <> 93000 then raise exception 'the founder must not receive the backers money'; end if;
  perform pg_temp.expect_error(format('select public.pitch_refund(%L)', p), 'not_open');

  perform public.pitch_open(p2, 10000, 8);
  perform pg_temp.as_user(b);
  perform public.pitch_back(p2, 2000, gen_random_uuid());
  perform pg_temp.as_user(f);
  perform public.pitch_back(p2, 1000, gen_random_uuid());
  r := public.pitch_refund(p2);
  if private.money_balance(b) <> 97000 or private.money_balance(f) <> 93000 then raise exception 'refund must return exactly what was held'; end if;
end $$;
