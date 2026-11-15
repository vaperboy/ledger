-- What an administrator sent a player is kept until the app has shown it once, so the player sees a popup listing it.

create table public.grant_notices (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  gold int not null default 0,
  item text,
  box text,
  boxes int not null default 0,
  created_at timestamptz not null default now(),
  seen boolean not null default false
);
create index grant_notices_unseen on public.grant_notices (user_id) where not seen;
alter table public.grant_notices enable row level security;

-- Same as before, plus the notice row for the player.
create or replace function public.admin_grant(p_player uuid, p_gold int, p_item text, p_box text, p_box_count int, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); why text := trim(coalesce(p_reason, '')); p public.profiles; v_gold int := coalesce(p_gold, 0);
        v_item text := nullif(trim(coalesce(p_item, '')), ''); v_box text := nullif(trim(coalesce(p_box, '')), ''); n int := coalesce(p_box_count, 0); got int := 0;
begin
  if char_length(why) < 3 or char_length(why) > 300 then raise exception 'reason_required' using errcode = 'P0001'; end if;
  select * into p from public.profiles x where x.id = p_player and x.deleted_at is null;
  if not found then raise exception 'unknown_player' using errcode = 'P0001'; end if;
  if v_gold < 0 or v_gold > 1000000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if v_box is not null and (n < 1 or n > 100) then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if v_gold = 0 and v_item is null and v_box is null then raise exception 'empty_gift' using errcode = 'P0001'; end if;
  perform private.gift_check(case when v_item is null then '{}'::text[] else array[v_item] end,
                             case when v_box is null then '{}'::jsonb else jsonb_build_object(v_box, n) end);
  perform pg_advisory_xact_lock(hashtext('store:' || p.id::text));
  perform private.store_credit(p.id, v_gold, 'admin_grant', uid::text);
  if v_item is not null then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (p.id, v_item, 'admin') on conflict do nothing;
    get diagnostics got = row_count;
  end if;
  if v_box is not null then perform private.add_boxes(p.id, v_box, n); end if;
  insert into public.grant_notices (user_id, gold, item, box, boxes)
    values (p.id, v_gold, case when got > 0 then v_item else null end, v_box, case when v_box is null then 0 else n end);
  perform private.audit(uid, 'player_grant', p.code, null,
                        jsonb_build_object('player', p.id, 'gold', v_gold, 'item', v_item, 'box', v_box, 'boxes', case when v_box is null then 0 else n end), why);
  return jsonb_build_object('ok', true, 'player', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.display_name),
                            'gold', v_gold, 'item', v_item, 'itemNew', got > 0, 'box', v_box, 'boxes', case when v_box is null then 0 else n end);
end $$;

-- The caller's unseen grants, marked seen as they are handed over.
create or replace function public.take_grant_notices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); out jsonb;
begin
  if uid is null then return '[]'::jsonb; end if;
  with t as (
    update public.grant_notices set seen = true where user_id = uid and not seen
    returning id, gold, item, box, boxes
  )
  select coalesce(jsonb_agg(jsonb_build_object('gold', gold, 'item', item, 'box', box, 'boxes', boxes) order by id), '[]'::jsonb) into out from t;
  return out;
end $$;

revoke execute on function public.take_grant_notices() from public, anon;
grant execute on function public.take_grant_notices() to authenticated;
