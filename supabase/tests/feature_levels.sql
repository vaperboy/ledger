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

create function pg_temp.mk_player(nm text, lvl int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, level, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', lvl, now());
  return u;
end $$;

do $$
declare n int;
begin
  select count(*) into n from public.feature_levels;
  if n <> 20 then raise exception 'expected 20 gated features, found %', n; end if;
  if (select min(level) from public.feature_levels) <> 2 or (select max(level) from public.feature_levels) <> 22 then raise exception 'levels must run from 2 to 22'; end if;
  if (select count(distinct level) from public.feature_levels) <> 20 then raise exception 'no level opens two features'; end if;
  if exists (select 1 from public.feature_levels where feature = 'desk' or level = 15) then raise exception 'level 15 opens nothing'; end if;
  if (select level from public.feature_levels where feature = 'auctions') <> 7 then raise exception 'auctions open at level 7'; end if;
  if (select level from public.feature_levels where feature = 'marketplace') <> 13 then raise exception 'marketplace opens at level 13'; end if;
  if (select level from public.feature_levels where feature = 'franchise') <> 18 then raise exception 'franchise opens at level 18'; end if;
  if (select level from public.feature_levels where feature = 'jointVentures') <> 19 then raise exception 'joint ventures open at level 19'; end if;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values
  ('l6', pg_temp.mk_player('Level Six', 6)), ('l7', pg_temp.mk_player('Level Seven', 7)),
  ('l12', pg_temp.mk_player('Level Twelve', 12)), ('l13', pg_temp.mk_player('Level Thirteen', 13)),
  ('l17', pg_temp.mk_player('Level Seventeen', 17)), ('l18', pg_temp.mk_player('Level Eighteen', 18)),
  ('l19', pg_temp.mk_player('Level Nineteen', 19));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

do $$
begin
  perform private.auction_gate(pg_temp.id('l7'));
  perform pg_temp.expect_error($q$select private.auction_gate(pg_temp.id('l6'))$q$, 'auction_level');

  perform private.feature_gate(pg_temp.id('l13'), 'marketplace');
  perform pg_temp.expect_error($q$select private.feature_gate(pg_temp.id('l12'), 'marketplace')$q$, 'feature_level');
  perform private.feature_gate(pg_temp.id('l18'), 'franchise');
  perform pg_temp.expect_error($q$select private.feature_gate(pg_temp.id('l17'), 'franchise')$q$, 'feature_level');
  perform private.feature_gate(pg_temp.id('l19'), 'jointVentures');
  perform pg_temp.expect_error($q$select private.feature_gate(pg_temp.id('l18'), 'jointVentures')$q$, 'feature_level');
  perform pg_temp.expect_error($q$select private.feature_gate(pg_temp.id('l19'), 'castle')$q$, 'unknown_feature');

  perform pg_temp.expect_error(format($q$insert into public.market_listings (seller_id, kind, title, item, price, currency) values (%L, 'car', 'Car', '{"id":"i1","kind":"car","title":"Car"}'::jsonb, 100, 'NOK')$q$, pg_temp.id('l12')), 'feature_level');
  insert into public.market_listings (seller_id, kind, title, item, price, currency)
    values (pg_temp.id('l13'), 'car', 'Car', '{"id":"i1","kind":"car","title":"Car"}'::jsonb, 100, 'NOK');
  perform pg_temp.expect_error(format($q$insert into public.ventures (chair_id, company_key, name, currency, value) values (%L, 'a', 'A', 'NOK', 1)$q$, pg_temp.id('l18')), 'feature_level');
  insert into public.ventures (chair_id, company_key, name, currency, value) values (pg_temp.id('l19'), 'a', 'A', 'NOK', 1);
end $$;

do $$
declare admin_id uuid := pg_temp.mk_player('Low Rank', 1);
begin
  insert into public.admins (user_id) values (admin_id);
  perform private.feature_gate(admin_id, 'franchise');
  perform private.auction_gate(admin_id);
end $$;

do $$
declare viewer uuid := pg_temp.id('l6');
begin
  perform set_config('request.jwt.claim.sub', viewer::text, true);
  perform set_config('role', 'authenticated', true);
  if (select count(*) from public.feature_levels) <> 20 then raise exception 'players must read the gates'; end if;
  perform set_config('role', 'postgres', true);
  if has_function_privilege('authenticated', 'private.feature_gate(uuid, text)', 'execute') then raise exception 'gate function open to players'; end if;
end $$;
