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
create function pg_temp.mk(nm text, anon boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  return u;
end $$;
do $$
declare c uuid; p uuid; v public.ventures; m uuid; paid numeric;
begin
  c := pg_temp.mk('Cora Kent'); p := pg_temp.mk('Pia Kent');
  perform private.money_post(private.money_wallet(c), 1000000, 'start_cash', 'start');
  perform private.money_post(private.money_wallet(p), 1000000, 'start_cash', 'start');
  insert into public.ventures (chair_id, company_key, name, currency, value, dividend_policy) values (c, 'own.1', 'Kent Co', 'NOK', 100000, 'mid') returning * into v;
  insert into public.venture_partners (venture_id, member_id, shares) values (v.id, c, v.total_shares);
  insert into public.venture_partners (venture_id, member_id, shares) values (v.id, p, v.total_shares / 4);
  insert into public.venture_meetings (venture_id, planned, called_by, deadline, profitable, cash_tight, closed_at)
    values (v.id, false, c, now(), true, false, now()) returning id into m;
  insert into public.venture_items (meeting_id, kind, params, proposed_by, outcome) values (m, 'dividend', '{"amount": 20000}', c, 'passed');
  perform pg_temp.as_user(c);
  perform pg_temp.expect_error(format('select public.pay_venture_dividend(%L, 20000, %L)', v.id, 'q1'), 'too_soon');
  if private.money_balance(p) <> 1000000 then raise exception 'no second dividend in the same window'; end if;
  update public.venture_meetings set closed_at = now() - interval '13 days' where id = m;
  paid := public.pay_venture_dividend(v.id, 20000, 'q2');
  if paid <= 0 then raise exception 'the next window pays'; end if;
end $$;
