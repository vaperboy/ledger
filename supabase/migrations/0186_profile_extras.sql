create table if not exists public.company_looks (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  logo text not null default '' check (logo ~ '^[A-Za-z0-9._-]{0,60}$'),
  hue text not null default '' check (hue ~ '^[A-Za-z0-9._#-]{0,40}$'),
  mark text not null default '' check (mark ~ '^[A-Za-z0-9._-]{0,60}$'),
  trade_id text not null default '' check (trade_id ~ '^[A-Za-z0-9._-]{0,40}$'),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_key)
);
alter table public.company_looks enable row level security;
revoke all on public.company_looks from anon, authenticated;

create or replace function public.share_company_looks(p_looks jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_looks is null or jsonb_typeof(p_looks) <> 'array' or jsonb_array_length(p_looks) > 50
     or exists (select 1 from jsonb_array_elements(p_looks) e where jsonb_typeof(e) <> 'object' or coalesce(e ->> 'id', '') = '') then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  delete from public.company_looks where owner_id = uid;
  insert into public.company_looks (owner_id, company_key, logo, hue, mark, trade_id)
    select uid, e ->> 'id', coalesce(e ->> 'logo', ''), coalesce(e ->> 'hue', ''), coalesce(e ->> 'mark', ''), coalesce(e ->> 'trade', '')
      from jsonb_array_elements(p_looks) e
    on conflict (owner_id, company_key) do nothing;
end $$;

create or replace function public.player_profile_extras(p_player uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.profiles; friend boolean; see_detail boolean; see_companies boolean; worth numeric; my_fx numeric;
begin
  select * into p from public.profiles where id = p_player and deleted_at is null;
  if not found or (p_player <> uid and private.is_blocked_between(uid, p_player)) then raise exception 'not_found' using errcode = 'P0001'; end if;
  friend := private.are_friends(uid, p_player);
  see_detail := p_player = uid or p.privacy = 'public' or (p.privacy = 'friends' and friend);
  see_companies := p_player = uid or (friend and p.privacy <> 'private');
  if see_detail then
    select private.market_fx(private.country_currency(country_code)) into my_fx from public.profiles where id = uid;
    select round(e.net_worth * private.market_fx(private.country_currency(p.country_code)) / my_fx, 2) into worth
      from public.leaderboard_entries e
     where e.user_id = p_player and e.net_worth * private.market_fx(private.country_currency(p.country_code)) <= private.board_const('review_nok');
  end if;
  return jsonb_build_object(
    'netWorth', worth,
    'looks', case when see_companies then coalesce((select jsonb_agg(jsonb_build_object('id', l.company_key, 'logo', l.logo, 'hue', l.hue, 'mark', l.mark, 'trade', l.trade_id))
                     from public.company_looks l where l.owner_id = p_player), '[]'::jsonb) else '[]'::jsonb end);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('share_company_looks', 12, 500, false, false), ('player_profile_extras', 60, 3000, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position('companyLooks' in def) > 0 then return; end if;
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'companyLooks', private.acct_rows('select * from public.company_looks where owner_id = $1', uid),
    $a$ || marker);
end $$;

revoke execute on function public.share_company_looks(jsonb), public.player_profile_extras(uuid) from public, anon;
grant execute on function public.share_company_looks(jsonb), public.player_profile_extras(uuid) to authenticated;
