create table public.pass_season_xp (
  user_id uuid not null references public.profiles (id) on delete cascade,
  season int not null,
  xp int not null check (xp between 0 and 7000),
  updated_at timestamptz not null default now(),
  primary key (user_id, season)
);
alter table public.pass_season_xp enable row level security;
revoke all on public.pass_season_xp from anon, authenticated;

create or replace function private.level_xp_ceiling(p_level int) returns int language sql immutable set search_path = '' as $$
  select case when p_level >= 100 then 7000 else 25 * (p_level + 1) * p_level - 1 end;
$$;

drop function if exists private.pass_tier_ceiling(uuid, int);

create or replace function private.pass_tier_ceiling(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(7000, greatest(0, coalesce(p_reported, 0))); kept int; xp int;
begin
  if private.is_admin(uid) then return 50; end if;
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) > 1 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  xp := coalesce(kept, 0) + coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0) * 140;
  return least(50, xp / 140);
end $$;

drop function if exists public.claim_pass_tier(int, text, int);

create function public.claim_pass_tier(p_season int, p_track text, p_tier int, p_season_xp int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v_season int := private.current_season(); rw private.store_pass_rewards; got int;
        done text[] := '{}'; item jsonb; s int; rar text;
begin
  perform private.require_free(uid, 'gold');
  if p_season is distinct from v_season then raise exception 'season_over' using errcode = 'P0001'; end if;
  if p_track is null or p_track not in ('f', 'p') or p_tier is null or p_tier < 1 or p_tier > 50
     or p_season_xp is null or p_season_xp < 0 or p_season_xp > 7000 then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select * into rw from private.store_pass_rewards where season = private.pass_season_def(v_season) and track = p_track and tier = p_tier;
  if not found then raise exception 'no_reward' using errcode = 'P0001'; end if;
  if p_track = 'p' and not private.has_premium(uid, v_season) then raise exception 'needs_premium' using errcode = 'P0001'; end if;
  if p_tier > private.pass_tier_ceiling(uid, v_season, p_season_xp) then raise exception 'tier_not_reached' using errcode = 'P0001'; end if;
  insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, v_season, p_track, p_tier, rw.reward_id) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  if rw.kind = 'gold' then
    perform private.store_credit(uid, rw.amount, 'pass', v_season || p_track || p_tier);
  elsif rw.kind = 'box' then
    perform private.add_boxes(uid, 'free', rw.amount);
  elsif rw.kind in ('profileCard', 'companyCard', 'artifact') then
    select rarity into rar from private.store_items where id = rw.reward_id;
    s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
    done := private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
    item := jsonb_build_object('defID', rw.reward_id, 'serial', s);
  elsif rw.kind <> 'xp' then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
  end if;
  return jsonb_build_object('reward', jsonb_build_object('id', rw.reward_id, 'kind', rw.kind, 'amount', rw.amount, 'item', item),
                            'completed', to_jsonb(done), 'state', private.store_state_for(uid));
end $$;

revoke execute on function public.claim_pass_tier(int, text, int, int) from public, anon;
grant execute on function public.claim_pass_tier(int, text, int, int) to authenticated;
