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
  perform private.money_post(private.money_wallet(u), 1000000, 'start_cash', 'start');
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric) returns numeric language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return (public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', cash, 'netWorth', cash, 'gameWeek', 1, 'graceWeek', 0)) ->> 'cash')::numeric;
end $$;

do $$
declare c uuid; p uuid; v public.ventures; held int; part numeric; o public.venture_buybacks;
begin
  c := pg_temp.mk('Cora Kent'); p := pg_temp.mk('Pia Kent');
  perform pg_temp.sync(c, 1000000);
  update public.profiles set level = 40;
  insert into public.ventures (chair_id, company_key, name, currency, value, dividend_policy) values (c, 'own.1', 'Kent Co', 'NOK', 500000, 'mid') returning * into v;
  insert into public.venture_partners (venture_id, member_id, shares) values (v.id, c, v.total_shares);
  insert into public.venture_partners (venture_id, member_id, shares) values (v.id, p, v.total_shares / 4);
  select shares into held from public.venture_partners where venture_id = v.id and member_id = p;

  update public.money_accounts set balance = 10 where owner_id = c;
  perform pg_temp.as_user(c);
  perform pg_temp.expect_error(format('select public.pay_venture_dividend(%L, 100000, %L)', v.id, 'q0'), 'insufficient_funds');
  if private.money_balance(p) <> 1000000 then raise exception 'an uncovered dividend must pay nobody'; end if;
  update public.money_accounts set balance = 1000000 where owner_id = c;
  update public.player_accounts set base_cash = 1000000 where owner_id = c;

  part := public.pay_venture_dividend(v.id, 100000, 'q1');
  if part <= 0 then raise exception 'the partner is paid'; end if;
  if private.money_balance(p) <> 1000000 + part then raise exception 'partner got %', private.money_balance(p) - 1000000; end if;
  if private.money_balance(c) <> 1000000 - part then raise exception 'the chair must pay what the partner gets: % of %', 1000000 - private.money_balance(c), part; end if;
  if not exists (select 1 from public.settlements where recipient_id = c and kind = 'venture_company_payout' and applied and amount = -part) then
    raise exception 'the chair needs a record the game reads as already taken from the account';
  end if;
  if pg_temp.sync(c, 1000000) <> 1000000 - part then raise exception 'a game that never deducts stays charged'; end if;
  if pg_temp.sync(c, 1000000 - part) <> 1000000 - part then raise exception 'and is charged once'; end if;
  update public.profiles set level = 40;

  insert into public.venture_buybacks (venture_id, buyer_id, seller_id, shares, price, fair, proposed_by, status, expires_at)
    values (v.id, c, p, held, 100000, 100000, c, 'pending', now() + interval '1 day') returning * into o;
  update public.money_accounts set balance = 99999 where owner_id = c;
  perform pg_temp.expect_error(format('select private.jv_buyback_settle(b) from public.venture_buybacks b where b.id = %L', o.id), 'insufficient_funds');
  update public.money_accounts set balance = 200000 where owner_id = c;
  perform private.jv_buyback_settle(o);
  if private.money_balance(c) <> 100000 then raise exception 'the buyback is taken from the chair, left %', private.money_balance(c); end if;
  if private.money_balance(p) <> 1000000 + part + 100000 then raise exception 'the seller is paid once'; end if;

  insert into public.venture_partners (venture_id, member_id, shares) values (v.id, p, v.total_shares / 4);
  update public.money_accounts set balance = 1000000 where owner_id = c;
  perform pg_temp.as_user(p);
  part := public.leave_venture(v.id);
  if private.money_balance(c) <> 1000000 - part then raise exception 'leaving is paid by the chair: % of %', 1000000 - private.money_balance(c), part; end if;
end $$;
