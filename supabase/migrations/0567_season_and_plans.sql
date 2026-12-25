create table private.store_first_buys (
  user_id uuid not null references public.profiles (id) on delete cascade,
  product_id text not null,
  bought_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
create table private.plan_gold (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles (id) on delete set null,
  original_transaction_id text not null,
  gold int not null check (gold >= 0),
  granted_at timestamptz not null default now(),
  revoked_at timestamptz
);
create index plan_gold_user on private.plan_gold (user_id, granted_at desc);
create index plan_gold_source on private.plan_gold (original_transaction_id, granted_at desc);
revoke all on private.store_first_buys, private.plan_gold from public, anon, authenticated;

create function private.season_first() returns date language sql stable security definer set search_path = '' as $$
  select coalesce((select (c.at at time zone 'utc')::date from private.store_config c where c.key = 'season_start'),
                  (select s.starts from private.store_seasons s where s.season = 1));
$$;

create or replace function private.season_start(n int) returns date language sql stable set search_path = '' as $$
  select private.season_first() + (greatest(1, n) - 1) * private.store_setting('seasonDays');
$$;

create or replace function private.current_season() returns int language sql stable set search_path = '' as $$
  select greatest(1, (private.utc_today() - private.season_first()) / private.store_setting('seasonDays') + 1);
$$;

create or replace function private.theme_live(th text) returns boolean language sql stable set search_path = '' as $$
  select th = 'classic'
      or not exists (select 1 from private.store_seasons s where s.theme = th)
      or exists (select 1 from private.store_seasons s where s.theme = th and private.season_start(s.season) <= private.utc_today());
$$;

create function public.admin_season_start() returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return jsonb_build_object('start', private.season_first()::text,
                            'usual', (select s.starts::text from private.store_seasons s where s.season = 1),
                            'season', private.current_season(), 'days', private.store_setting('seasonDays'));
end $$;

create function public.admin_set_season_start(p_date date) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); was date := private.season_first();
begin
  if p_date is null or p_date < date '2026-01-01' or p_date > date '2035-01-01' then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  insert into private.store_config (key, at) values ('season_start', p_date::timestamp at time zone 'utc')
    on conflict (key) do update set at = excluded.at;
  perform private.audit(me, 'season_start', 'season 1', to_jsonb(was::text), to_jsonb(p_date::text), '');
  return public.admin_season_start();
end $$;
revoke all on function private.season_first() from public, anon, authenticated;
revoke all on function public.admin_season_start(), public.admin_set_season_start(date) from public, anon;
grant execute on function public.admin_season_start(), public.admin_set_season_start(date) to authenticated;

create or replace function private.has_plus(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.store_plans where user_id = uid and revoked_at is null
                  and product_id in ('com.ledger.plus.monthly', 'com.ledger.plus.yearly', 'com.ledger.pro.yearly') and expires_at > now() - interval '3 days')
      or exists (select 1 from public.store_perks where user_id = uid);
$$;

create or replace function private.has_premium(uid uuid, n int) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_admin(uid)
      or exists (select 1 from public.pass_owners where user_id = uid and season = n)
      or private.has_plus(uid);
$$;

create or replace function private.store_extra(k text) returns int language sql immutable as $$
  select ('{"shelfSize": 6, "adsPerDay": 10, "adGold": 1, "supporterAdGold": 2, "adCooldown": 300, "supporterAdCooldown": 180,
            "supporterAds": 50, "betaGold": 500, "adminFloor": 1000000, "codeTriesPerHour": 10,
            "missionGold": 4, "missionGoldPerDay": 12, "missionGoldPerWeek": 40}'::jsonb ->> k)::int;
$$;

create or replace function private.pass_tier_ceiling(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(7000, greatest(0, coalesce(p_reported, 0))); kept int; xp int; bonus int;
        days int := greatest(1, (private.utc_today() - private.season_start(n)) + 1); paced int;
begin
  if private.is_admin(uid) then return 50; end if;
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) > 1 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  bonus := coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0);
  paced := (days * 200 + ceil(days / 7.0)::int * 120 + ceil(days / 30.0)::int * 240) / 90;
  xp := least(coalesce(kept, 0), private.pass_xp_allowed(n)) + bonus * 70;
  return least(50, xp / 70, paced + bonus);
end $$;

create or replace function private.pass_bonus_reached(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(100000, greatest(0, coalesce(p_reported, 0))); kept int; bought int; allowed int;
        days int := greatest(1, (private.utc_today() - private.season_start(n)) + 1);
begin
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) between 2 and 99 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  bought := least(50, coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0));
  allowed := case when private.is_admin(uid) then 100000
                  else (days * 200 + ceil(days / 7.0)::int * 120 + ceil(days / 30.0)::int * 240) * 140 / 180 end;
  return greatest(0, least(coalesce(kept, 0), allowed, case when private.is_admin(uid) then 100000 else private.pass_xp_allowed(n) end) + bought * 70 - 3500) / private.store_setting('passBonusXP');
end $$;

create function private.grant_plan_gold(uid uuid) returns int language plpgsql security definer set search_path = '' as $$
declare amount int := private.store_setting('plusGoldMonthly'); wait interval := make_interval(days => private.store_setting('plusGoldDays')); source text;
begin
  if not private.has_plus(uid) or not private.is_linked(uid) then return 0; end if;
  if exists (select 1 from private.plan_gold where user_id = uid and revoked_at is null and granted_at > now() - wait) then return 0; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  if exists (select 1 from private.plan_gold where user_id = uid and revoked_at is null and granted_at > now() - wait) then return 0; end if;
  select s.original into source from (
      select k.original_transaction_id as original, 0 as rank from public.store_perks k where k.user_id = uid
      union all
      select p.original_transaction_id, 1 from public.store_plans p where p.user_id = uid and p.revoked_at is null
         and p.product_id in ('com.ledger.plus.monthly', 'com.ledger.plus.yearly', 'com.ledger.pro.yearly') and p.expires_at > now() - interval '3 days') s
   where not exists (select 1 from private.plan_gold g where g.original_transaction_id = s.original and g.revoked_at is null and g.granted_at > now() - wait)
   order by s.rank, s.original limit 1;
  if source is null then return 0; end if;
  insert into private.plan_gold (user_id, original_transaction_id, gold) values (uid, source, amount);
  perform private.store_credit(uid, amount, 'plan_monthly', left(source, 80));
  return amount;
end $$;

create function private.grant_perk_looks(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare due text[] := '{}';
begin
  if exists (select 1 from public.store_perks where user_id = uid and perk = 'pro') then due := due || 'gold.flair.plus'::text; end if;
  if exists (select 1 from public.store_perks where user_id = uid and perk = 'founder') then
    due := due || array['gold.flair.founder', 'gold.flair.plus', 'gold.style.founder', 'card.founder'];
  end if;
  if exists (select 1 from public.store_transactions where user_id = uid and product_id = 'com.ledger.starter.pack' and revoked_at is null) then
    due := due || 'gold.flair.starter'::text;
  end if;
  delete from public.cosmetic_grants where user_id = uid and source = 'perk' and not (cosmetic_id = any (due));
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) select uid, d, 'perk' from unnest(due) d on conflict do nothing;
end $$;

alter function private.store_state_for(uuid) rename to store_state_before_plans;
create or replace function private.store_state_for(uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.grant_perk_looks(uid);
  return private.store_state_before_plans(uid) || jsonb_build_object(
    'doubledPacks', coalesce((select jsonb_agg(b.product_id order by b.product_id) from private.store_first_buys b where b.user_id = uid), '[]'::jsonb),
    'starterPackBought', exists (select 1 from public.store_transactions t where t.user_id = uid and t.product_id = 'com.ledger.starter.pack' and t.revoked_at is null),
    'paid', exists (select 1 from public.store_transactions t where t.user_id = uid)
            or exists (select 1 from public.store_plans p where p.user_id = uid),
    'seasonStart', private.season_first()::text);
end $$;
revoke all on function private.grant_plan_gold(uuid), private.grant_perk_looks(uuid), private.store_state_before_plans(uuid), private.store_state_for(uuid),
  private.has_plus(uuid), private.has_premium(uuid, int), private.pass_tier_ceiling(uuid, int, int), private.pass_bonus_reached(uuid, int, int)
  from public, anon, authenticated;

create or replace function public.store_state() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.grant_plan_gold(uid);
  return private.store_state_for(uid);
end $$;

create function public.founders_wall() returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_player();
  return coalesce((select jsonb_agg(case when p.display_name is null or private.bad_text(p.display_name) then 'A founder' else p.display_name end
                                    order by k.granted_at, k.user_id)
                     from public.store_perks k join public.profiles p on p.id = k.user_id
                    where k.perk = 'founder' and p.deleted_at is null), '[]'::jsonb);
end $$;
revoke all on function public.founders_wall() from public, anon;
grant execute on function public.founders_wall() to authenticated;
