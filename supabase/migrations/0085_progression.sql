create table private.pass_settlements (
  user_id uuid not null references public.profiles (id) on delete cascade,
  season int not null,
  rewards int not null default 0,
  settled_at timestamptz not null default now(),
  primary key (user_id, season)
);
revoke all on private.pass_settlements from public, anon, authenticated;

create or replace function private.settle_pass_seasons(uid uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_now int := private.current_season(); n int; top int; prem boolean; rw private.store_pass_rewards; got int; s int; rar text; paid int; total int := 0;
begin
  for n in select x.season from public.pass_season_xp x
            where x.user_id = uid and x.season < v_now
              and not exists (select 1 from private.pass_settlements p where p.user_id = uid and p.season = x.season)
            order by x.season loop
    insert into private.pass_settlements (user_id, season) values (uid, n) on conflict do nothing;
    get diagnostics got = row_count;
    continue when got = 0;
    top := private.pass_tier_ceiling(uid, n, 0);
    prem := private.has_premium(uid, n);
    paid := 0;
    for rw in select * from private.store_pass_rewards r
               where r.season = private.pass_season_def(n) and r.tier <= top and (r.track = 'f' or prem)
               order by r.tier, r.track loop
      insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, n, rw.track, rw.tier, rw.reward_id) on conflict do nothing;
      get diagnostics got = row_count;
      continue when got = 0;
      paid := paid + 1;
      if rw.kind = 'gold' then
        perform private.store_credit(uid, rw.amount, 'pass_settled', n || rw.track || rw.tier);
        insert into public.grant_notices (user_id, gold) values (uid, rw.amount);
      elsif rw.kind = 'box' then
        perform private.add_boxes(uid, 'free', rw.amount);
        insert into public.grant_notices (user_id, box, boxes) values (uid, 'free', rw.amount);
      elsif rw.kind in ('profileCard', 'companyCard', 'artifact') then
        select i.rarity into rar from private.store_items i where i.id = rw.reward_id;
        s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
        perform private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
        insert into public.grant_notices (user_id, item) values (uid, rw.reward_id);
      elsif rw.kind <> 'xp' then
        insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
        insert into public.grant_notices (user_id, item) values (uid, rw.reward_id);
      end if;
    end loop;
    update private.pass_settlements set rewards = paid where user_id = uid and season = n;
    total := total + paid;
  end loop;
  return total;
end $$;
revoke all on function private.settle_pass_seasons(uuid) from public, anon, authenticated;

create or replace function public.claim_login_day() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w public.gold_wallets; v_today int := private.era_day(); n int; gold int; box int;
begin
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  perform private.settle_pass_seasons(uid);
  w := private.wallet(uid);
  if w.streak_day >= v_today then
    return jsonb_build_object('opened', false, 'count', w.streak_count, 'best', w.streak_best, 'gold', 0, 'boxes', 0, 'state', private.store_state_for(uid));
  end if;
  n := case when w.streak_day = 0 then 1 when v_today - w.streak_day <= 7 then w.streak_count + 1 else greatest(1, w.streak_count / 2) + 1 end;
  gold := least(3, 1 + n / 10);
  box := case when n % 7 = 0 then 1 else 0 end;
  update public.gold_wallets set streak_count = n, streak_best = greatest(streak_best, n), streak_day = v_today where user_id = uid;
  perform private.store_credit(uid, gold, 'login', v_today::text);
  if box > 0 then perform private.add_boxes(uid, 'free', box); end if;
  return jsonb_build_object('opened', true, 'count', n, 'best', greatest(w.streak_best, n), 'gold', gold, 'boxes', box, 'state', private.store_state_for(uid));
end $$;
