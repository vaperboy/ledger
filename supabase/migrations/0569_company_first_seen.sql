create table public.company_first_seen (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null,
  first_seen timestamptz not null default now(),
  primary key (owner_id, company_key)
);
alter table public.company_first_seen enable row level security;
revoke all on public.company_first_seen from anon, authenticated;
insert into public.company_first_seen (owner_id, company_key, first_seen) select owner_id, company_key, updated_at from public.companies_public on conflict do nothing;

create function private.note_company_seen() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.company_first_seen (owner_id, company_key) values (new.owner_id, new.company_key) on conflict do nothing;
  return new;
end $$;
create trigger companies_public_first_seen after insert on public.companies_public for each row execute function private.note_company_seen();

create function public.sponsor_company_card(p_owner uuid, p_company text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); seen timestamptz;
begin
  if private.is_blocked_between(uid, p_owner) then raise exception 'not_found' using errcode = 'P0001'; end if;
  select first_seen into seen from public.company_first_seen where owner_id = p_owner and company_key = p_company;
  if seen is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('day', ((now() at time zone 'utc')::date - (seen at time zone 'utc')::date) + 1);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('sponsor_company_card', 60, 2000, false, false) on conflict (rpc) do nothing;

revoke all on function private.note_company_seen() from public, anon, authenticated;
revoke execute on function public.sponsor_company_card(uuid, text) from public, anon, authenticated;
grant execute on function public.sponsor_company_card(uuid, text) to authenticated;
