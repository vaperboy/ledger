-- Player groups: players create the groups that used to be fixed trade associations. The leader sets who may join (open or by
-- application, a minimum player level, a trade and country), the dues, and what members commit to. Safe to run again.

alter table public.association_clubs add column if not exists owner_id uuid references public.profiles (id) on delete set null;
alter table public.association_clubs add column if not exists owner_name text;
alter table public.association_clubs add column if not exists needs_approval boolean not null default false;
alter table public.association_clubs add column if not exists min_level int not null default 0 check (min_level between 0 and 50);
alter table public.association_clubs add column if not exists commitment text check (commitment is null or char_length(commitment) <= 200);
alter table public.association_clubs add column if not exists created_at timestamptz not null default now();
create index if not exists association_clubs_owner on public.association_clubs (owner_id);

create table if not exists public.association_applications (
  id uuid primary key default gen_random_uuid(),
  club_id text not null references public.association_clubs (id) on delete cascade,
  applicant_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  company_name text not null default '' check (char_length(company_name) <= 40),
  trade_name text not null default '' check (char_length(trade_name) <= 40),
  note text not null default '' check (char_length(note) <= 200),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  unique (club_id, applicant_id, company_key)
);
create index if not exists association_applications_club on public.association_applications (club_id, status);

alter table public.association_applications enable row level security;
revoke all on public.association_applications from anon, authenticated;
grant select on public.association_applications to authenticated;
drop policy if exists association_applications_read on public.association_applications;
create policy association_applications_read on public.association_applications for select to authenticated
  using (applicant_id = auth.uid() or exists (select 1 from public.association_clubs c where c.id = club_id and c.owner_id = auth.uid()));

create or replace function private.assoc_club_json(c public.association_clubs) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'name', c.name, 'tradeName', c.trade_name, 'region', c.region, 'monthlyFee', c.monthly_fee, 'discountCap', c.discount_cap,
    'standards', to_jsonb(c.standards), 'members', private.assoc_members(c.id), 'rate', private.assoc_rate(private.assoc_members(c.id), c.discount_cap),
    'ownerID', c.owner_id, 'ownerName', c.owner_name, 'needsApproval', c.needs_approval, 'minLevel', c.min_level, 'commitment', c.commitment);
$$;

create or replace function private.group_rules_ok(p_name text, p_trade text, p_region text, p_dues numeric, p_standards text[], p_min_level int, p_commitment text) returns boolean
language sql immutable as $$
  select char_length(trim(coalesce(p_name, ''))) between 3 and 40 and private.name_problem(trim(p_name)) is null
     and (p_trade is null or char_length(p_trade) between 1 and 40) and (p_region is null or p_region ~ '^[A-Z]{2}$')
     and p_dues between 0 and 60 and p_min_level between 0 and 50 and char_length(coalesce(p_commitment, '')) <= 200
     and not exists (select 1 from unnest(coalesce(p_standards, '{}')) s where s not in ('goodName', 'staffPaid', 'outOfTheRed', 'taxCurrent'));
$$;

create or replace function public.create_player_group(p_name text, p_trade text, p_region text, p_dues numeric, p_standards text[], p_min_level int, p_needs_approval boolean, p_commitment text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.association_clubs; who text;
begin
  perform private.require_free(uid, 'trade');
  if not private.group_rules_ok(p_name, p_trade, p_region, p_dues, p_standards, p_min_level, p_commitment) then raise exception 'invalid_group' using errcode = 'P0001'; end if;
  if (select count(*) from public.association_clubs where owner_id = uid) >= 3 then raise exception 'too_many_groups' using errcode = 'P0001'; end if;
  select display_name into who from public.profiles where id = uid;
  insert into public.association_clubs (id, name, trade_name, region, monthly_fee, discount_cap, standards, owner_id, owner_name, needs_approval, min_level, commitment)
    values ('pg.' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10), trim(p_name), nullif(trim(coalesce(p_trade, '')), ''), p_region, round(p_dues), 0.05,
            array(select s::public.association_standard from unnest(coalesce(p_standards, '{}')) s), uid, who, coalesce(p_needs_approval, false), p_min_level, nullif(trim(coalesce(p_commitment, '')), ''))
    returning * into c;
  return private.assoc_club_json(c);
end $$;

create or replace function public.update_group_rules(p_club text, p_name text, p_trade text, p_region text, p_dues numeric, p_standards text[], p_min_level int, p_needs_approval boolean, p_commitment text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.association_clubs;
begin
  if not private.group_rules_ok(p_name, p_trade, p_region, p_dues, p_standards, p_min_level, p_commitment) then raise exception 'invalid_group' using errcode = 'P0001'; end if;
  update public.association_clubs set name = trim(p_name), trade_name = nullif(trim(coalesce(p_trade, '')), ''), region = p_region, monthly_fee = round(p_dues),
      standards = array(select s::public.association_standard from unnest(coalesce(p_standards, '{}')) s), min_level = p_min_level,
      needs_approval = coalesce(p_needs_approval, false), commitment = nullif(trim(coalesce(p_commitment, '')), '')
    where id = p_club and owner_id = uid returning * into c;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.assoc_club_json(c);
end $$;

create or replace function public.search_groups(p_query text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); q text := '%' || replace(replace(lower(trim(coalesce(p_query, ''))), '%', ''), '_', '') || '%';
begin
  return coalesce((select jsonb_agg(private.assoc_club_json(t.x) order by private.assoc_members((t.x).id) desc, (t.x).name)
                     from (select c as x from public.association_clubs c where c.owner_id is not null
                              and (lower(c.name) like q or lower(coalesce(c.trade_name, '')) like q or lower(coalesce(c.owner_name, '')) like q) limit 50) t), '[]'::jsonb);
end $$;

create or replace function public.apply_to_group(p_club text, p_company_key text, p_company_name text, p_trade text, p_region text, p_note text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.association_clubs; lvl int; a public.association_applications;
begin
  perform private.require_free(uid, 'trade');
  select * into c from public.association_clubs where id = p_club;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or char_length(coalesce(p_note, '')) > 200 or char_length(coalesce(p_company_name, '')) > 40
     or char_length(coalesce(p_trade, '')) not between 1 and 40 or p_region !~ '^[A-Z]{2}$' then raise exception 'invalid_application' using errcode = 'P0001'; end if;
  select level into lvl from public.profiles where id = uid;
  if c.min_level > coalesce(lvl, 0) then raise exception 'level_too_low' using errcode = 'P0001'; end if;
  if (c.trade_name is not null and private.assoc_slug(c.trade_name) <> private.assoc_slug(p_trade)) or (c.region is not null and c.region <> p_region) then raise exception 'not_eligible' using errcode = 'P0001'; end if;
  if not c.needs_approval or c.owner_id = uid then return jsonb_build_object('status', 'open'); end if;
  insert into public.association_applications (club_id, applicant_id, company_key, company_name, trade_name, note)
    values (c.id, uid, p_company_key, coalesce(p_company_name, ''), p_trade, coalesce(p_note, ''))
    on conflict (club_id, applicant_id, company_key) do update
      set status = 'pending', note = excluded.note, company_name = excluded.company_name, trade_name = excluded.trade_name, created_at = now(), decided_at = null
      where public.association_applications.status = 'declined'
    returning * into a;
  if a.id is null then select * into a from public.association_applications where club_id = c.id and applicant_id = uid and company_key = p_company_key; end if;
  return jsonb_build_object('status', a.status, 'id', a.id);
end $$;

create or replace function public.my_group_applications() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'clubID', a.club_id, 'companyKey', a.company_key, 'status', a.status) order by a.created_at desc)
                     from public.association_applications a where a.applicant_id = uid), '[]'::jsonb);
end $$;

create or replace function public.group_applications(p_club text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.association_clubs where id = p_club and owner_id = uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'profile', private.profile_json(uid, a.applicant_id), 'companyKey', a.company_key,
                      'companyName', a.company_name, 'tradeName', a.trade_name, 'note', a.note) order by a.created_at)
                     from public.association_applications a join public.profiles p on p.id = a.applicant_id
                    where a.club_id = p_club and a.status = 'pending' and p.deleted_at is null and not private.is_blocked_between(uid, a.applicant_id)), '[]'::jsonb);
end $$;

create or replace function public.decide_group_application(p_application uuid, p_accept boolean) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.association_applications a set status = case when p_accept then 'accepted' else 'declined' end, decided_at = now()
    where a.id = p_application and a.status = 'pending' and exists (select 1 from public.association_clubs c where c.id = a.club_id and c.owner_id = uid);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
end $$;

-- Joining now also honours the leader's rules: minimum level, country, and an accepted application when the leader accepts members.
create or replace function public.join_club(p_club text, p_company_key text, p_trade text, p_city text, p_region text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.association_clubs; ban timestamptz; lvl int;
begin
  perform private.require_free(uid, 'trade');
  if p_region !~ '^[A-Z]{2}$' or char_length(coalesce(p_trade, '')) not between 1 and 40 then raise exception 'invalid_company' using errcode = 'P0001'; end if;
  select * into c from public.association_clubs where id = p_club;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if c.trade_name is not null and (private.assoc_slug(c.trade_name) <> private.assoc_slug(p_trade) or c.region <> p_region) then raise exception 'not_eligible' using errcode = 'P0001'; end if;
  if c.region is not null and c.region <> p_region then raise exception 'not_eligible' using errcode = 'P0001'; end if;
  select level into lvl from public.profiles where id = uid;
  if c.min_level > coalesce(lvl, 0) then raise exception 'level_too_low' using errcode = 'P0001'; end if;
  if c.needs_approval and c.owner_id is distinct from uid
     and not exists (select 1 from public.association_applications a where a.club_id = c.id and a.applicant_id = uid and a.company_key = p_company_key and a.status = 'accepted') then
    raise exception 'approval_needed' using errcode = 'P0001';
  end if;
  select until into ban from public.association_bans where owner_id = uid and company_key = p_company_key and club_id = c.id;
  if ban is not null and ban > now() then raise exception 'removed_until:%', ban using errcode = 'P0001'; end if;
  if exists (select 1 from public.association_members where owner_id = uid and company_key = p_company_key) then raise exception 'already_member' using errcode = 'P0001'; end if;
  insert into public.association_members (club_id, owner_id, company_key, trade_name, city) values (c.id, uid, p_company_key, p_trade, coalesce(p_city, ''));
  return private.assoc_club_json(c);
end $$;

-- Leaving also spends the accepted application, so rejoining a group that accepts members needs a new acceptance.
create or replace function public.leave_club(p_company_key text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  delete from public.association_members where owner_id = uid and company_key = p_company_key;
  delete from public.association_applications where applicant_id = uid and company_key = p_company_key and status = 'accepted';
end $$;

revoke execute on function public.create_player_group(text, text, text, numeric, text[], int, boolean, text), public.update_group_rules(text, text, text, text, numeric, text[], int, boolean, text),
  public.search_groups(text), public.apply_to_group(text, text, text, text, text, text), public.my_group_applications(), public.group_applications(text),
  public.decide_group_application(uuid, boolean), public.join_club(text, text, text, text, text), public.leave_club(text), public.club_members(text), public.my_club(text)
  from public, anon;
grant execute on function public.create_player_group(text, text, text, numeric, text[], int, boolean, text), public.update_group_rules(text, text, text, text, numeric, text[], int, boolean, text),
  public.search_groups(text), public.apply_to_group(text, text, text, text, text, text), public.my_group_applications(), public.group_applications(text),
  public.decide_group_application(uuid, boolean), public.join_club(text, text, text, text, text), public.leave_club(text), public.club_members(text), public.my_club(text) to authenticated;
