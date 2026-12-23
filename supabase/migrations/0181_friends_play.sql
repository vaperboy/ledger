create table public.friend_invites (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  token text unique check (token ~ '^[0-9a-f]{20}$'),
  updated_at timestamptz not null default now()
);

create table public.friend_challenges (
  id uuid primary key default gen_random_uuid(),
  challenger_id uuid not null references public.profiles (id) on delete cascade,
  opponent_id uuid not null references public.profiles (id) on delete cascade,
  goal text not null check (goal in ('growth', 'sales')),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'cancelled', 'expired', 'done')),
  week int,
  created_at timestamptz not null default now(),
  settled_at timestamptz,
  challenger_score numeric(12, 4),
  opponent_score numeric(12, 4),
  winner_id uuid references public.profiles (id) on delete set null,
  gold int not null default 0 check (gold between 0 and 2),
  claimed_at timestamptz,
  constraint friend_challenge_not_self check (challenger_id <> opponent_id)
);
create unique index friend_challenges_one_open on public.friend_challenges (least(challenger_id, opponent_id), greatest(challenger_id, opponent_id))
  where status in ('pending', 'accepted');
create index friend_challenges_challenger on public.friend_challenges (challenger_id, created_at);
create index friend_challenges_opponent on public.friend_challenges (opponent_id, created_at);
create index friend_challenges_winner on public.friend_challenges (winner_id, week) where gold > 0;

alter table public.friend_invites enable row level security;
alter table public.friend_challenges enable row level security;
revoke all on public.friend_invites, public.friend_challenges from anon, authenticated;

create function private.new_invite_token() returns text language sql volatile security definer set search_path = '' as $$
  select encode(extensions.gen_random_bytes(10), 'hex');
$$;

create function public.my_friend_invite() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); t text;
begin
  insert into public.friend_invites (user_id, token) values (uid, private.new_invite_token()) on conflict (user_id) do nothing;
  select token into t from public.friend_invites where user_id = uid;
  return jsonb_build_object('token', t);
end $$;

create function public.renew_friend_invite() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); t text := private.new_invite_token();
begin
  insert into public.friend_invites (user_id, token) values (uid, t)
    on conflict (user_id) do update set token = excluded.token, updated_at = now();
  return jsonb_build_object('token', t);
end $$;

create function public.revoke_friend_invite() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user();
begin
  insert into public.friend_invites (user_id, token) values (uid, null)
    on conflict (user_id) do update set token = null, updated_at = now();
  return jsonb_build_object('token', null);
end $$;

create function public.friend_invite_profile(p_token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); target uuid;
begin
  select i.user_id into target from public.friend_invites i join public.profiles p on p.id = i.user_id
   where i.token = lower(p_token) and p.deleted_at is null;
  if target is null or (target <> uid and private.is_blocked_between(uid, target)) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.profile_json(uid, target);
end $$;

create function private.challenge_eligible(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_linked(uid) and exists (select 1 from public.profiles p where p.id = uid and p.deleted_at is null and p.created_at <= now() - interval '7 days');
$$;

create function private.challenge_score(uid uuid, p_goal text, p_week int) returns numeric language sql stable security definer set search_path = '' as $$
  select case p_goal
    when 'growth' then (select s.growth from public.friend_race_scores s where s.user_id = uid and s.week = p_week)
    else (select u.units from public.friend_goal_units u where u.user_id = uid and u.week = p_week) end;
$$;

create function private.settle_challenges(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c public.friend_challenges; closed_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
        a numeric; b numeric; win uuid; pay int;
begin
  update public.friend_challenges set status = 'expired'
   where status = 'pending' and created_at <= now() - interval '3 days' and (challenger_id = uid or opponent_id = uid);
  update public.friend_challenges x set status = 'cancelled', settled_at = now()
   where x.status in ('pending', 'accepted') and (x.challenger_id = uid or x.opponent_id = uid)
     and not exists (select 1 from private.friend_ids(x.challenger_id) f where f = x.opponent_id);
  for c in select * from public.friend_challenges
            where status = 'accepted' and week < closed_week and (challenger_id = uid or opponent_id = uid)
            order by id for update loop
    a := private.challenge_score(c.challenger_id, c.goal, c.week);
    b := private.challenge_score(c.opponent_id, c.goal, c.week);
    win := case when a is not null and (b is null or a > b) then c.challenger_id
                when b is not null and (a is null or b > a) then c.opponent_id end;
    pay := 0;
    if win is not null and a is not null and b is not null then
      perform pg_advisory_xact_lock(hashtext('challenge:' || win::text));
      if (select count(*) from public.friend_challenges d where d.winner_id = win and d.week = c.week and d.gold > 0) < 2 then pay := 2; end if;
    end if;
    update public.friend_challenges set status = 'done', settled_at = now(), challenger_score = a, opponent_score = b, winner_id = win, gold = pay
     where id = c.id;
  end loop;
end $$;

create function public.send_friend_challenge(p_to uuid, p_goal text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cid uuid;
begin
  perform private.require_linked(uid);
  if p_to is null or p_to = uid then raise exception 'cannot_target_self' using errcode = 'P0001'; end if;
  if p_goal is null or p_goal not in ('growth', 'sales') then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if not exists (select 1 from private.friend_ids(uid) f where f = p_to) or private.linked(uid, p_to) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not private.challenge_eligible(uid) or not private.challenge_eligible(p_to) then raise exception 'too_new' using errcode = 'P0001'; end if;
  perform private.settle_challenges(uid);
  perform private.settle_challenges(p_to);
  perform pg_advisory_xact_lock(hashtext('challenge_send:' || uid::text));
  if (select count(*) from public.friend_challenges where challenger_id = uid and status = 'pending') >= 5 then
    raise exception 'challenge_limit' using errcode = 'P0001';
  end if;
  begin
    insert into public.friend_challenges (challenger_id, opponent_id, goal) values (uid, p_to, p_goal) returning id into cid;
  exception when unique_violation then
    raise exception 'challenge_open' using errcode = 'P0001';
  end;
  return jsonb_build_object('id', cid);
end $$;

create function public.answer_friend_challenge(p_id uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.friend_challenges; wk int := private.friend_week();
        day_of_week int := ((((now() at time zone 'utc')::date) - date '0001-01-01') + 1) % 7;
begin
  select * into c from public.friend_challenges where id = p_id and opponent_id = uid for update;
  if not found or c.status <> 'pending' or c.created_at <= now() - interval '3 days' then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not coalesce(p_accept, false) then
    update public.friend_challenges set status = 'declined' where id = c.id;
    return jsonb_build_object('status', 'declined');
  end if;
  perform private.require_linked(uid);
  if not exists (select 1 from private.friend_ids(uid) f where f = c.challenger_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not private.challenge_eligible(uid) then raise exception 'too_new' using errcode = 'P0001'; end if;
  if day_of_week > 2 then wk := wk + 1; end if;
  update public.friend_challenges set status = 'accepted', week = wk where id = c.id;
  return jsonb_build_object('status', 'accepted', 'week', wk);
end $$;

create function public.cancel_friend_challenge(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.friend_challenges set status = 'cancelled' where id = p_id and challenger_id = uid and status = 'pending';
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
end $$;

create function public.read_friend_challenges() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week();
begin
  perform private.settle_challenges(uid);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', c.id, 'friendID', p.id, 'friendName', p.display_name, 'goal', c.goal, 'status', c.status, 'week', c.week,
             'sentByMe', c.challenger_id = uid,
             'started', coalesce(c.week <= wk, false),
             'ended', coalesce(c.week < wk, false),
             'yours', case when c.status = 'done' then case when c.challenger_id = uid then c.challenger_score else c.opponent_score end
                           when c.status = 'accepted' then private.challenge_score(uid, c.goal, c.week) end,
             'theirs', case when c.status = 'done' then case when c.challenger_id = uid then c.opponent_score else c.challenger_score end
                            when c.status = 'accepted' then private.challenge_score(p.id, c.goal, c.week) end,
             'result', case when c.status <> 'done' then '' when c.winner_id = uid then 'won' when c.winner_id is null then 'draw' else 'lost' end,
             'gold', case when c.winner_id = uid and c.claimed_at is null and c.week >= wk - 4 then c.gold else 0 end)
             order by c.created_at desc)
      from public.friend_challenges c
      join public.profiles p on p.id = case when c.challenger_id = uid then c.opponent_id else c.challenger_id end
     where (c.challenger_id = uid or c.opponent_id = uid)
       and p.deleted_at is null and not private.is_blocked_between(uid, p.id)
       and (c.status in ('pending', 'accepted') or (c.status = 'done' and c.settled_at > now() - interval '14 days'))), '[]'::jsonb);
end $$;

create function public.claim_challenge_gold(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.friend_challenges;
begin
  perform private.require_linked(uid);
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  perform private.settle_challenges(uid);
  select * into c from public.friend_challenges where id = p_id and winner_id = uid for update;
  if not found or c.status <> 'done' or c.gold <= 0 or c.week < private.friend_week() - 4 then raise exception 'no_reward' using errcode = 'P0001'; end if;
  if c.claimed_at is not null then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  update public.friend_challenges set claimed_at = now() where id = c.id;
  perform private.store_credit(uid, c.gold, 'challenge', c.id::text);
  return jsonb_build_object('gold', c.gold, 'state', private.store_state_for(uid));
end $$;

alter function public.export_my_data() rename to export_account_rows;
alter function public.export_account_rows() set schema private;
revoke all on function private.export_account_rows() from public, anon, authenticated;

create function public.export_my_data() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_user();
begin
  return private.export_account_rows() || jsonb_build_object(
    'friendInvite', private.acct_rows('select token, updated_at from public.friend_invites where user_id = $1', uid),
    'friendChallenges', private.acct_rows('select * from public.friend_challenges where challenger_id = $1 or opponent_id = $1', uid),
    'marketReport', private.acct_rows('select r.country_code, r.game_week, l.good, l.bought, l.wanted, l.produced, l.imported from private.market_reports r join private.market_report_lines l on l.user_id = r.user_id where r.user_id = $1', uid),
    'pushSettings', private.acct_rows('select timezone, reminder_hour, updated_at from private.push_players where user_id = $1', uid),
    'pushPlanned', private.acct_rows('select category, fire_at from private.push_local where user_id = $1', uid));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('my_friend_invite', 20, 400, false, false), ('renew_friend_invite', 5, 20, false, false), ('revoke_friend_invite', 5, 20, false, false),
  ('friend_invite_profile', 20, 200, false, false),
  ('send_friend_challenge', 10, 40, true, true), ('answer_friend_challenge', 20, 200, true, true), ('cancel_friend_challenge', 20, 200, true, true),
  ('claim_challenge_gold', 10, 100, true, true);

revoke all on function private.new_invite_token(), private.challenge_eligible(uuid), private.challenge_score(uuid, text, int), private.settle_challenges(uuid)
  from public, anon, authenticated;
revoke execute on function public.my_friend_invite(), public.renew_friend_invite(), public.revoke_friend_invite(), public.friend_invite_profile(text),
  public.send_friend_challenge(uuid, text), public.answer_friend_challenge(uuid, boolean), public.cancel_friend_challenge(uuid),
  public.read_friend_challenges(), public.claim_challenge_gold(uuid), public.export_my_data() from public, anon;
grant execute on function public.my_friend_invite(), public.renew_friend_invite(), public.revoke_friend_invite(), public.friend_invite_profile(text),
  public.send_friend_challenge(uuid, text), public.answer_friend_challenge(uuid, boolean), public.cancel_friend_challenge(uuid),
  public.read_friend_challenges(), public.claim_challenge_gold(uuid), public.export_my_data() to authenticated;

create function private.push_friend_challenge() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform private.queue_push(new.opponent_id, 'friends', private.push_name(new.challenger_id) || ' challenged you', 'Open Ledger to accept or decline.', 'challenge:' || new.id);
  elsif new.status is distinct from old.status and new.status in ('accepted', 'declined') then
    perform private.queue_push(new.challenger_id, 'friends', private.push_name(new.opponent_id) || ' ' || new.status || ' your challenge', 'Open Ledger to see your challenges.', 'challenge:' || new.id || ':' || new.status);
  elsif new.status is distinct from old.status and new.status = 'done' then
    perform private.queue_push(new.challenger_id, 'race', 'Your challenge is over', 'Open Ledger to see who won.', 'challenge:' || new.id || ':done');
    perform private.queue_push(new.opponent_id, 'race', 'Your challenge is over', 'Open Ledger to see who won.', 'challenge:' || new.id || ':done');
  end if;
  return new;
end $$;
revoke all on function private.push_friend_challenge() from public, anon, authenticated;
create trigger push_friend_challenge after insert or update on public.friend_challenges for each row execute function private.push_friend_challenge();
