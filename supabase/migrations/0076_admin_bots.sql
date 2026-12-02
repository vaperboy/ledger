create table if not exists public.bot_settings (
  id boolean primary key default true check (id),
  paused boolean not null default false,
  count_override int check (count_override between 0 and 40)
);
alter table public.bot_settings enable row level security;
revoke all on public.bot_settings from anon, authenticated;
insert into public.bot_settings (id) values (true) on conflict do nothing;

create or replace function private.bot_target_auto() returns int language sql stable security definer set search_path = '' as $$
  select least(40, greatest(0, 36 - (select count(*) / 2 from public.profiles
                                      where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days')::int));
$$;

create or replace function private.bot_target() returns int language sql stable security definer set search_path = '' as $$
  select case when private.fakes_removed() then 0
              else coalesce((select s.count_override from public.bot_settings s where s.id), private.bot_target_auto()) end;
$$;

alter function private.bot_tick() rename to bot_tick_run;

create or replace function private.bot_tick() returns int language plpgsql security definer set search_path = '' as $$
begin
  if coalesce((select s.paused from public.bot_settings s where s.id), false) then return 0; end if;
  return private.bot_tick_run();
end $$;

create or replace function private.bot_actions_json(cid uuid, owner uuid, ckey text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', u.at, 'kind', u.kind, 'amount', u.amount) order by u.at desc), '[]'::jsonb)
    from (select x.at, x.kind, x.amount
            from (select extract(epoch from l.posted_at)::double precision as at,
                         case k.account when 'revenue' then 'sales' when 'costs' then 'costs' else 'capital' end as kind,
                         abs(l.amount) as amount
                    from public.bot_ledger l join public.bot_ledger k on k.entry = l.entry and k.account <> 'cash'
                   where l.company_id = cid and l.account = 'cash'
                   union all
                  select extract(epoch from s.signed_at)::double precision, 'contract', null::numeric
                    from public.supply_contracts s where s.buyer_id = owner and s.buyer_company_key = ckey) x
           order by x.at desc limit 5) u;
$$;

create or replace function public.admin_bots() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); st public.bot_settings;
begin
  select * into st from public.bot_settings where id;
  return jsonb_build_object(
    'paused', st.paused,
    'count', st.count_override,
    'automatic', private.bot_target_auto(),
    'active', (select count(*) from public.bots b where b.active and not b.supplier and not b.collector),
    'companies', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', c.id, 'name', c.name, 'trade', c.trade, 'city', c.city, 'country', c.country, 'currency', c.currency,
               'cash', c.cash, 'status', c.status, 'staff', c.staff,
               'health', coalesce(cp.health::text, 'steady'),
               'actions', private.bot_actions_json(c.id, c.owner_id, c.company_key)) order by c.cash desc, c.name)
        from (select * from public.bot_companies where status <> 'closed' order by cash desc, name limit 100) c
        left join public.companies_public cp on cp.owner_id = c.owner_id and cp.company_key = c.company_key), '[]'::jsonb));
end $$;

create or replace function public.admin_bots_pause(p_paused boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old boolean;
begin
  if p_paused is null then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select paused into old from public.bot_settings where id;
  update public.bot_settings set paused = p_paused where id;
  if old is distinct from p_paused then
    perform private.audit(uid, 'bots_pause', 'bots', to_jsonb(old), to_jsonb(p_paused), case when p_paused then 'bots paused' else 'bots resumed' end);
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_bots_count(p_count int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old int;
begin
  if p_count is not null and p_count not between 0 and 40 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select count_override into old from public.bot_settings where id;
  update public.bot_settings set count_override = p_count where id;
  if old is distinct from p_count then
    perform private.audit(uid, 'bots_count', 'bots', to_jsonb(old), to_jsonb(p_count), case when p_count is null then 'bot count automatic' else 'bot count set' end);
  end if;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.admin_bots(), public.admin_bots_pause(boolean), public.admin_bots_count(int) from public, anon;
grant execute on function public.admin_bots(), public.admin_bots_pause(boolean), public.admin_bots_count(int) to authenticated;
revoke execute on function private.bot_actions_json(uuid, uuid, text), private.bot_target_auto(), private.bot_tick_run() from public, anon, authenticated;
