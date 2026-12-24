alter table public.company_looks add column if not exists sign text not null default '' check (sign in ('', 'board', 'painted', 'neon'));
alter table public.company_looks add column if not exists lettering text not null default '' check (lettering in ('', 'clean', 'classic', 'hand'));

create or replace function public.share_company_looks(p_looks jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_looks is null or jsonb_typeof(p_looks) <> 'array' or jsonb_array_length(p_looks) > 50
     or exists (select 1 from jsonb_array_elements(p_looks) e where jsonb_typeof(e) <> 'object' or coalesce(e ->> 'id', '') = '') then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  delete from public.company_looks where owner_id = uid;
  insert into public.company_looks (owner_id, company_key, logo, hue, mark, trade_id, sign, lettering)
    select uid, e ->> 'id', coalesce(e ->> 'logo', ''), coalesce(e ->> 'hue', ''), coalesce(e ->> 'mark', ''), coalesce(e ->> 'trade', ''),
           case when e ->> 'sign' in ('board', 'painted', 'neon') then e ->> 'sign' else '' end,
           case when e ->> 'lettering' in ('clean', 'classic', 'hand') then e ->> 'lettering' else '' end
      from jsonb_array_elements(p_looks) e
    on conflict (owner_id, company_key) do nothing;
end $$;

create or replace function public.player_profile_extras(p_player uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.profiles; friend boolean; see_detail boolean; see_companies boolean; worth numeric;
begin
  select * into p from public.profiles where id = p_player and deleted_at is null;
  if not found or (p_player <> uid and private.is_blocked_between(uid, p_player)) then raise exception 'not_found' using errcode = 'P0001'; end if;
  friend := private.are_friends(uid, p_player);
  see_detail := p_player = uid or p.privacy = 'public' or (p.privacy = 'friends' and friend);
  see_companies := p_player = uid or (friend and p.privacy <> 'private');
  if see_detail then
    select e.net_worth into worth from public.leaderboard_entries e
     where e.user_id = p_player and e.net_worth <= private.board_const('review_nok');
  end if;
  return jsonb_build_object(
    'netWorth', worth,
    'looks', case when see_companies then coalesce((select jsonb_agg(jsonb_build_object('id', l.company_key, 'logo', l.logo, 'hue', l.hue, 'mark', l.mark, 'trade', l.trade_id, 'sign', l.sign, 'lettering', l.lettering))
                     from public.company_looks l where l.owner_id = p_player), '[]'::jsonb) else '[]'::jsonb end);
end $$;
