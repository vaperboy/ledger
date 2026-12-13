insert into public.shared_company_rules (key, value, minimum, maximum) values
  ('pitch.min_goal_nok', 10000, 100, 1000000000),
  ('pitch.min_backing_nok', 100, 1, 1000000),
  ('pitch.convert_share', 0.8, 0.5, 1),
  ('pitch.own_share_max', 0.5, 0, 1),
  ('pitch.outside_share_min', 0.3, 0, 1),
  ('pitch.open_per_founder', 2, 1, 20),
  ('pitch.computer_cash_share', 0.05, 0, 1),
  ('pitch.computer_goal_share', 0.15, 0, 1),
  ('pitch.computer_weekly_chance', 0.12, 0, 1);

create table public.pitches (
  id uuid primary key default gen_random_uuid(),
  founder_id uuid not null references public.profiles (id),
  name text not null check (char_length(name) between 2 and 60),
  style text not null check (style in ('writtenPage', 'sampleBox', 'videoAndSamples', 'launchEvent')),
  goal numeric(18, 2) not null check (goal > 0),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  trade_id text not null check (trade_id ~ '^[a-z0-9_]{2,32}$'),
  city_id text not null check (char_length(city_id) between 1 and 60),
  samples_paid numeric(18, 2) not null,
  marketing_paid numeric(18, 2) not null,
  started_week int not null,
  deadline_week int not null,
  status text not null default 'open' check (status in ('open', 'converted', 'refunded')),
  account_id uuid not null references public.money_accounts (id),
  company_id uuid,
  created_at timestamptz not null default now(),
  ended_at timestamptz
);
create index pitches_open on public.pitches (status, deadline_week);

create table public.pitch_backings (
  id bigint generated always as identity primary key,
  pitch_id uuid not null references public.pitches (id) on delete cascade,
  backer_id uuid not null references public.profiles (id),
  amount numeric(18, 2) not null check (amount > 0),
  week int not null,
  refunded boolean not null default false,
  created_at timestamptz not null default now()
);
create index pitch_backings_pitch on public.pitch_backings (pitch_id);
create index pitch_backings_backer on public.pitch_backings (backer_id);

alter table public.pitches enable row level security;
alter table public.pitch_backings enable row level security;
revoke all on public.pitches, public.pitch_backings from anon, authenticated;

create function private.pitch_style_cost_nok(style text) returns numeric[] language sql immutable set search_path = '' as $$
  select case style when 'writtenPage' then array[300, 700] when 'sampleBox' then array[1500, 1500] when 'videoAndSamples' then array[3000, 5000]
    when 'launchEvent' then array[8000, 17000] end::numeric[];
$$;

create function private.pitch_raised(pid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount), 0) from public.pitch_backings where pitch_id = pid and not refunded;
$$;

create function private.pitch_outside(p public.pitches) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(b.amount), 0) from public.pitch_backings b where b.pitch_id = p.id and not b.refunded and b.backer_id <> p.founder_id and not private.linked(b.backer_id, p.founder_id);
$$;

create function private.pitch_json(p public.pitches, viewer uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', p.id, 'name', p.name, 'style', p.style, 'goal', p.goal, 'currency', p.currency, 'countryCode', p.country_code, 'tradeID', p.trade_id, 'cityID', p.city_id,
    'founderID', p.founder_id, 'founderName', private.display_name(p.founder_id), 'raised', private.pitch_raised(p.id), 'status', p.status, 'deadlineWeek', p.deadline_week,
    'startedWeek', p.started_week, 'serverWeek', private.sc_week(), 'companyID', p.company_id,
    'backers', (select count(distinct backer_id) from public.pitch_backings where pitch_id = p.id and not refunded),
    'mine', coalesce((select sum(amount) from public.pitch_backings where pitch_id = p.id and backer_id = viewer and not refunded), 0),
    'canConvert', p.status = 'open' and private.pitch_raised(p.id) * 100 >= p.goal * private.sc_num('pitch.convert_share') * 100
                  and private.pitch_outside(p) >= p.goal * private.sc_num('pitch.outside_share_min'));
$$;

create function public.pitch_start(p_name text, p_style text, p_goal numeric, p_deadline_weeks int, p_trade text, p_city text, p_country text, p_currency text, p_request uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f numeric; costs numeric[]; samples numeric; marketing numeric; acc uuid; p public.pitches; goal numeric := round(p_goal, 2);
begin
  perform private.require_free(uid, 'trade');
  perform private.require_linked(uid);
  if p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_name is null or char_length(btrim(p_name)) < 2 then raise exception 'invalid_name' using errcode = 'P0001'; end if;
  if not private.fx_known(p_currency) or p_country !~ '^[A-Z]{2}$' or p_trade !~ '^[a-z0-9_]{2,32}$' or p_city is null or char_length(p_city) not between 1 and 60 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if p_deadline_weeks not in (4, 8, 13, 26) then raise exception 'invalid_deadline' using errcode = 'P0001'; end if;
  costs := private.pitch_style_cost_nok(p_style);
  if costs is null then raise exception 'invalid_style' using errcode = 'P0001'; end if;
  f := private.market_fx(p_currency);
  if goal is null or goal * f < private.sc_num('pitch.min_goal_nok') or goal * f > 100000000000 then raise exception 'goal_too_small' using errcode = 'P0001'; end if;
  if exists (select 1 from public.pitches where id = p_request) then raise exception 'duplicate' using errcode = 'P0001'; end if;
  if (select count(*) from public.pitches where founder_id = uid and status = 'open') >= private.sc_num('pitch.open_per_founder') then raise exception 'too_many_pitches' using errcode = 'P0001'; end if;
  samples := round(costs[1] / f, 2);
  marketing := round(costs[2] / f, 2);
  perform private.sc_take(uid, samples, p_currency, 'pitch_samples', p_request::text, 'Pitch samples: ' || left(btrim(p_name), 60), jsonb_build_object('pitchID', p_request));
  perform private.sc_take(uid, marketing, p_currency, 'pitch_marketing', p_request::text, 'Pitch marketing: ' || left(btrim(p_name), 60), jsonb_build_object('pitchID', p_request));
  acc := private.money_account_for('company', p_request, p_currency);
  insert into public.pitches (id, founder_id, name, style, goal, currency, country_code, trade_id, city_id, samples_paid, marketing_paid, started_week, deadline_week, account_id)
    values (p_request, uid, btrim(p_name), p_style, goal, p_currency, p_country, p_trade, p_city, samples, marketing, private.sc_week(), private.sc_week() + p_deadline_weeks, acc) returning * into p;
  return private.pitch_json(p, uid);
end $$;

create function private.pitch_refund(p public.pitches, why text) returns void language plpgsql security definer set search_path = '' as $$
declare b record;
begin
  for b in select * from public.pitch_backings where pitch_id = p.id and not refunded order by id loop
    perform private.money_post(p.account_id, -b.amount, 'pitch_refund', 'b' || b.id);
    perform private.sc_give(b.backer_id, b.amount, p.currency, 'pitch_refund', 'b' || b.id, 'Pitch refund: ' || p.name, jsonb_build_object('pitchID', p.id));
    update public.pitch_backings set refunded = true where id = b.id;
    perform private.sc_notice(b.backer_id, null, 'closed', p.name || ': money returned', left(why, 200), true);
  end loop;
  update public.pitches set status = 'refunded', ended_at = now() where id = p.id;
end $$;

create function public.pitch_back(p_pitch uuid, p_amount numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.pitches; amt numeric := round(p_amount, 2); raised numeric; own numeric; bid bigint; f numeric;
begin
  perform private.require_free(uid, 'trade');
  perform private.require_linked(uid);
  perform private.supply_limit(uid, 'pitch_back', 60);
  select * into p from public.pitches where id = p_pitch for update;
  if not found or p.status <> 'open' then raise exception 'pitch_closed' using errcode = 'P0001'; end if;
  if private.sc_week() >= p.deadline_week then raise exception 'past_deadline' using errcode = 'P0001'; end if;
  f := private.market_fx(p.currency);
  raised := private.pitch_raised(p.id);
  if amt is null or amt * f < private.sc_num('pitch.min_backing_nok') and amt < p.goal - raised then raise exception 'backing_too_small' using errcode = 'P0001'; end if;
  if amt > p.goal - raised or amt <= 0 then raise exception 'over_goal' using errcode = 'P0001'; end if;
  if uid = p.founder_id or private.linked(uid, p.founder_id) then
    select coalesce(sum(amount), 0) into own from public.pitch_backings where pitch_id = p.id and not refunded and (backer_id = p.founder_id or private.linked(backer_id, p.founder_id));
    if own + amt > p.goal * private.sc_num('pitch.own_share_max') then raise exception 'own_share_limit' using errcode = 'P0001'; end if;
  end if;
  if not exists (select 1 from public.pitch_backings where pitch_id = p.id and backer_id = uid and not refunded)
     and (select count(distinct backer_id) from public.pitch_backings where pitch_id = p.id and not refunded) >= private.sc_num('owners.max') then raise exception 'too_many_backers' using errcode = 'P0001'; end if;
  perform private.sc_take(uid, amt, p.currency, 'pitch_backing', 'p' || p.id || ':' || (select count(*) from public.pitch_backings where pitch_id = p.id), 'Pitch backing: ' || p.name, jsonb_build_object('pitchID', p.id));
  insert into public.pitch_backings (pitch_id, backer_id, amount, week) values (p.id, uid, amt, private.sc_week()) returning public.pitch_backings.id into bid;
  perform private.money_post(p.account_id, amt, 'pitch_backing', 'b' || bid, null, jsonb_build_object('backer', uid));
  perform private.sc_notice(p.founder_id, null, 'payout', p.name || ' got a backer', private.display_name(uid) || ' backed your pitch.', true);
  select * into p from public.pitches where id = p_pitch;
  return private.pitch_json(p, uid);
end $$;

create function public.pitch_cancel(p_pitch uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.pitches;
begin
  select * into p from public.pitches where id = p_pitch for update;
  if not found or p.founder_id <> uid then raise exception 'not_founder' using errcode = 'P0001'; end if;
  if p.status <> 'open' then raise exception 'pitch_closed' using errcode = 'P0001'; end if;
  perform private.pitch_refund(p, 'The founder withdrew the pitch. Your backing is back in your account.');
  select * into p from public.pitches where id = p_pitch;
  return private.pitch_json(p, uid);
end $$;

create function private.pitch_convert(p public.pitches) returns uuid language plpgsql security definer set search_path = '' as $$
declare raised numeric := private.pitch_raised(p.id); total int := private.sc_total_shares(); r record; given int := 0; t private.shared_company_trades := private.sc_trade(p.trade_id);
        f numeric := private.market_fx(p.currency); cnt int;
begin
  insert into public.shared_companies (id, name, trade_id, city_id, country_code, currency, account_id, price, last_week, staff)
    values (p.id, p.name, p.trade_id, p.city_id, p.country_code, p.currency, p.account_id, round(t.ref_price_nok / f, 2), private.sc_week(), 1);
  create temp table if not exists pitch_split (owner uuid, base int, frac numeric) on commit drop;
  delete from pitch_split;
  insert into pitch_split (owner, base, frac)
    select backer_id, floor(total * sum(amount) / raised)::int, (total * sum(amount) / raised) - floor(total * sum(amount) / raised)
      from public.pitch_backings where pitch_id = p.id and not refunded group by backer_id;
  select coalesce(sum(base), 0) into given from pitch_split;
  for r in select owner from pitch_split order by frac desc, owner limit total - given loop
    update pitch_split set base = base + 1 where owner = r.owner;
  end loop;
  insert into public.shared_company_owners (company_id, owner_id, shares) select p.id, owner, base from pitch_split where base > 0;
  update public.pitches set status = 'converted', company_id = p.id, ended_at = now() where id = p.id;
  perform private.sc_notice_owners(p.id, 'decision', p.name || ' is now a company', 'The pitch reached its goal. The money sits in the company account and the shares are yours.', true);
  return p.id;
end $$;

create function public.pitch_convert(p_pitch uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.pitches; cid uuid;
begin
  perform private.require_free(uid, 'trade');
  select * into p from public.pitches where id = p_pitch for update;
  if not found or p.founder_id <> uid then raise exception 'not_founder' using errcode = 'P0001'; end if;
  if p.status <> 'open' then raise exception 'pitch_closed' using errcode = 'P0001'; end if;
  if private.pitch_raised(p.id) * 100 < p.goal * private.sc_num('pitch.convert_share') * 100 then raise exception 'below_convert_line' using errcode = 'P0001'; end if;
  if private.pitch_outside(p) < p.goal * private.sc_num('pitch.outside_share_min') then raise exception 'needs_outside_backers' using errcode = 'P0001'; end if;
  if (select count(*) from public.shared_company_owners o join public.shared_companies c on c.id = o.company_id where o.owner_id = uid and c.status <> 'closed') >= private.sc_num('companies.max_per_player') then raise exception 'too_many_companies' using errcode = 'P0001'; end if;
  cid := private.pitch_convert(p);
  return jsonb_build_object('companyID', cid);
end $$;

create function public.pitch_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.pitch_json(p, uid) order by p.created_at desc) from public.pitches p
    where p.status = 'open' or p.founder_id = uid or exists (select 1 from public.pitch_backings b where b.pitch_id = p.id and b.backer_id = uid)), '[]'::jsonb);
end $$;

create function private.pitch_week() returns void language plpgsql security definer set search_path = '' as $$
declare p public.pitches; w int := private.sc_week(); c record; pick public.pitches; amt numeric; have numeric; cc text; roll numeric; f numeric; bid bigint;
begin
  for p in select * from public.pitches where status = 'open' and deadline_week <= w order by created_at for update loop
    if private.pitch_raised(p.id) >= p.goal and private.pitch_outside(p) >= p.goal * private.sc_num('pitch.outside_share_min') then
      perform private.pitch_convert(p);
    else
      perform private.pitch_refund(p, 'The pitch did not reach its goal. Your backing is back in your account.');
    end if;
  end loop;
  for c in select cp.user_id, cp.cash from private.computer_players cp order by cp.user_id loop
    roll := (abs(hashtextextended(c.user_id::text || ':' || w, 0)) % 1000000) / 1000000.0;
    continue when roll >= private.sc_num('pitch.computer_weekly_chance');
    select * into pick from public.pitches x where x.status = 'open' and x.founder_id <> c.user_id and x.deadline_week > w
      and private.pitch_raised(x.id) < x.goal and not exists (select 1 from public.pitch_backings b where b.pitch_id = x.id and b.backer_id = c.user_id and not b.refunded)
      order by (abs(hashtextextended(x.id::text || c.user_id::text || w, 0))) limit 1;
    continue when not found;
    f := private.market_fx(pick.currency);
    cc := private.sc_cp_currency(c.user_id);
    have := c.cash * private.market_fx(cc) / f;
    amt := floor(least(pick.goal * private.sc_num('pitch.computer_goal_share'), have * private.sc_num('pitch.computer_cash_share'), pick.goal - private.pitch_raised(pick.id)) * 100) / 100;
    continue when amt * f < private.sc_num('pitch.min_backing_nok');
    begin
      perform private.sc_take(c.user_id, amt, pick.currency, 'pitch_backing', 'cp' || pick.id || w, 'Pitch backing', '{}'::jsonb);
      insert into public.pitch_backings (pitch_id, backer_id, amount, week) values (pick.id, c.user_id, amt, w) returning id into bid;
      perform private.money_post(pick.account_id, amt, 'pitch_backing', 'b' || bid);
    exception when others then
      raise warning 'computer pitch backing skipped: %', sqlerrm;
    end;
  end loop;
end $$;

create or replace function private.sc_run() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.pitch_week();
  perform private.sc_tick();
end $$;

revoke all on function private.pitch_week(), private.pitch_convert(public.pitches), private.pitch_refund(public.pitches, text), private.pitch_raised(uuid), private.pitch_outside(public.pitches),
  private.pitch_json(public.pitches, uuid), private.pitch_style_cost_nok(text) from public, anon, authenticated;
revoke all on function public.pitch_start(text, text, numeric, int, text, text, text, text, uuid), public.pitch_back(uuid, numeric), public.pitch_cancel(uuid), public.pitch_convert(uuid), public.pitch_list() from public, anon;
grant execute on function public.pitch_start(text, text, numeric, int, text, text, text, text, uuid), public.pitch_back(uuid, numeric), public.pitch_cancel(uuid), public.pitch_convert(uuid), public.pitch_list() to authenticated;
