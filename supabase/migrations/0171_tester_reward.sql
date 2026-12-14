-- "Reward game tester": one bundle (the Tester badge, 500 gold and a thank-you line in the Inbox), once per player, administrators only.
-- The thank-you rides on the player's next grant notice; the app shows the popup and writes the Inbox message.

alter table public.grant_notices add column note text check (note is null or char_length(note) <= 200);

create or replace function public.take_grant_notices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); out jsonb;
begin
  if uid is null then return '[]'::jsonb; end if;
  with t as (
    update public.grant_notices set seen = true where user_id = uid and not seen
    returning id, gold, item, box, boxes, note
  )
  select coalesce(jsonb_agg(jsonb_build_object('gold', gold, 'item', item, 'box', box, 'boxes', boxes, 'note', note) order by id), '[]'::jsonb) into out from t;
  return out;
end $$;

create function public.admin_reward_tester(p_player uuid, p_feedback uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); p public.profiles; v_gold constant int := 500; v_item constant text := 'gold.flair.tester'; got int;
        v_note constant text := 'Thanks for helping build Ledger! Your Tester badge and 500 gold are on your account.';
begin
  select * into p from public.profiles x where x.id = p_player and x.deleted_at is null and not x.is_bot;
  if not found then raise exception 'unknown_player' using errcode = 'P0001'; end if;
  if p_feedback is not null and not exists (select 1 from public.feedback f where f.id = p_feedback and f.user_id = p.id) then
    raise exception 'unknown_feedback' using errcode = 'P0001';
  end if;
  if not exists (select 1 from private.store_cosmetics c where c.id = v_item) then raise exception 'tester_item_missing' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('tester:' || p.id::text));
  insert into public.tester_rewards (user_id, feedback_id, granted_by, gold, item) values (p.id, p_feedback, uid, v_gold, v_item) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_rewarded' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || p.id::text));
  perform private.store_credit(p.id, v_gold, 'tester_reward', uid::text);
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (p.id, v_item, 'admin') on conflict do nothing;
  insert into public.grant_notices (user_id, gold, item, note) values (p.id, v_gold, v_item, v_note);
  perform private.audit(uid, 'tester_reward', p.code, null,
                        jsonb_build_object('player', p.id, 'gold', v_gold, 'item', v_item, 'feedback', p_feedback), 'Game tester reward');
  return jsonb_build_object('ok', true, 'player', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.display_name), 'gold', v_gold, 'item', v_item);
end $$;

create function public.admin_tester_rewarded(p_player uuid) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  return exists (select 1 from public.tester_rewards t where t.user_id = p_player);
end $$;

revoke execute on function public.admin_reward_tester(uuid, uuid), public.admin_tester_rewarded(uuid), public.take_grant_notices() from public, anon;
grant execute on function public.admin_reward_tester(uuid, uuid), public.admin_tester_rewarded(uuid), public.take_grant_notices() to authenticated;
