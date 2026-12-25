create table public.sponsorships (
  id uuid primary key default gen_random_uuid(),
  sponsor_id uuid not null references public.profiles (id) on delete cascade,
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  company_name text not null,
  amount bigint not null check (amount > 0),
  created_at timestamptz not null default now(),
  check (sponsor_id <> recipient_id)
);
create index sponsorships_sponsor on public.sponsorships (sponsor_id, created_at desc);
create index sponsorships_recipient on public.sponsorships (recipient_id, created_at desc);
alter table public.sponsorships enable row level security;

create table public.help_points (
  helper_id uuid not null references public.profiles (id) on delete cascade,
  helped_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('sponsor', 'stand', 'buy')),
  ref text not null,
  points int not null check (points > 0),
  created_at timestamptz not null default now(),
  primary key (kind, ref),
  check (helper_id <> helped_id)
);
create index help_points_helper on public.help_points (helper_id, created_at desc);
create index help_points_pair on public.help_points (helper_id, helped_id, created_at desc);
create index help_points_helped on public.help_points (helped_id);
alter table public.help_points enable row level security;

create function private.help_money_back(helper uuid, helped uuid, since timestamptz) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.sponsorships s where s.sponsor_id = helped and s.recipient_id = helper and s.created_at >= since)
      or exists (select 1 from public.player_market_trades t where t.buyer_id = helped and t.seller_id = helper and t.created_at >= since);
$$;

create function private.help_award(helper uuid, helped uuid, p_kind text, p_ref text) returns int language plpgsql security definer set search_path = '' as $$
declare pts int;
begin
  if helper is null or helped is null or helper = helped or private.late_fake(helper) or not private.is_new_player(helped) then return 0; end if;
  if private.linked(helper, helped) or private.same_device(helper, helped) or private.are_friends(helper, helped) then return 0; end if;
  if private.help_money_back(helper, helped, now() - make_interval(days => private.late_num('sp.returnDays')::int)) then return 0; end if;
  perform pg_advisory_xact_lock(hashtextextended('help:' || helper::text || helped::text, 0));
  pts := least(private.late_num('help.' || p_kind), private.late_num('help.pairMonth') - coalesce((select sum(h.points) from public.help_points h
    where h.helper_id = helper and h.helped_id = helped and h.created_at > now() - make_interval(days => private.late_num('help.windowDays')::int)), 0));
  if pts <= 0 then return 0; end if;
  insert into public.help_points (helper_id, helped_id, kind, ref, points) values (helper, helped, p_kind, p_ref, pts) on conflict (kind, ref) do nothing;
  return case when found then pts else 0 end;
end $$;

create function private.help_from_trade() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'goods' and new.total >= private.late_num('help.buyMin') then
    perform private.help_award(new.buyer_id, new.seller_id, 'buy', new.id::text);
  end if;
  return new;
end $$;

create trigger player_market_trades_help after insert on public.player_market_trades for each row execute function private.help_from_trade();

create function private.help_totals() returns table (helper_id uuid, points bigint, helped bigint) language sql stable security definer set search_path = '' as $$
  select h.helper_id, sum(h.points), count(distinct h.helped_id) from public.help_points h
   where h.created_at > now() - make_interval(days => private.late_num('help.windowDays')::int)
     and not private.help_money_back(h.helper_id, h.helped_id, h.created_at - make_interval(days => private.late_num('sp.returnDays')::int))
   group by h.helper_id;
$$;

create function public.helpful_ranking(p_limit int default 50) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); res jsonb;
begin
  with ranked as (
    select t.helper_id, p.display_name, t.points, t.helped, rank() over (order by t.points desc) as place
      from private.help_totals() t join public.profiles p on p.id = t.helper_id and p.deleted_at is null
     where not private.is_blocked_between(uid, t.helper_id))
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object('player', helper_id, 'name', display_name, 'points', points, 'helped', helped, 'place', place, 'mine', helper_id = uid) order by place, display_name)
      from (select * from ranked order by place, display_name limit least(100, greatest(1, coalesce(p_limit, 50)))) top), '[]'::jsonb),
    'mine', (select jsonb_build_object('points', points, 'helped', helped, 'place', place) from ranked where helper_id = uid)) into res;
  return res;
end $$;

revoke all on function private.help_money_back(uuid, uuid, timestamptz), private.help_award(uuid, uuid, text, text), private.help_from_trade(), private.help_totals() from public, anon, authenticated;
revoke execute on function public.helpful_ranking(int) from public, anon, authenticated;
grant execute on function public.helpful_ranking(int) to authenticated;
