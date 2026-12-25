alter table public.reports add column resolved_at timestamptz;
alter table public.reports add column resolved_by uuid references public.profiles (id) on delete set null;
alter table public.reports add column action text not null default '';
create index reports_resolved_by on public.reports (resolved_by);

create table private.sanctions (
  user_id uuid not null references public.profiles (id) on delete cascade,
  scope text not null check (scope in ('chat', 'listing')),
  until timestamptz not null,
  reason text not null default '',
  by_id uuid,
  created_at timestamptz not null default now(),
  primary key (user_id, scope)
);
alter table private.sanctions enable row level security;
revoke all on private.sanctions from public, anon, authenticated;

create function private.is_suspended(uid uuid, p_scope text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.sanctions s where s.user_id = uid and s.scope = p_scope and s.until > now());
$$;

create function private.check_suspended() returns trigger language plpgsql security definer set search_path = '' as $$
declare author uuid := (to_jsonb(new) ->> tg_argv[1])::uuid;
begin
  if author is distinct from auth.uid() or not private.is_suspended(author, tg_argv[0]) then return new; end if;
  if tg_argv[2] = 'skip' then return null; end if;
  raise exception 'suspended' using errcode = 'P0001';
end $$;

revoke all on function private.is_suspended(uuid, text), private.check_suspended() from public, anon, authenticated;

create trigger check_suspended before insert on public.chat_messages for each row execute function private.check_suspended('chat', 'sender_id', 'raise');
create trigger check_suspended before insert on public.home_notes for each row execute function private.check_suspended('chat', 'author_id', 'raise');
create trigger check_suspended before insert on public.company_listings for each row execute function private.check_suspended('listing', 'owner_id', 'raise');
create trigger check_suspended before insert on public.exchange_listings for each row execute function private.check_suspended('listing', 'owner_id', 'raise');
create trigger check_suspended before insert on public.ventures for each row execute function private.check_suspended('listing', 'chair_id', 'raise');
create trigger check_suspended before insert on public.election_candidates for each row execute function private.check_suspended('listing', 'candidate_id', 'raise');
create trigger check_suspended before insert on public.association_applications for each row execute function private.check_suspended('listing', 'applicant_id', 'raise');
create trigger check_suspended before insert on public.association_clubs for each row execute function private.check_suspended('listing', 'owner_id', 'raise');
create trigger check_suspended before insert on public.franchise_listings for each row execute function private.check_suspended('listing', 'owner_id', 'raise');
create trigger check_suspended before insert on public.market_listings for each row execute function private.check_suspended('listing', 'seller_id', 'raise');
create trigger check_suspended before insert on public.player_market_listings for each row execute function private.check_suspended('listing', 'seller_id', 'raise');
create trigger check_suspended before insert on public.home_listings for each row execute function private.check_suspended('listing', 'seller_id', 'raise');
create trigger check_suspended before insert on public.supply_listings for each row execute function private.check_suspended('listing', 'owner_id', 'skip');

create function private.written_by(uid uuid, seen_by uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', w.kind, 'ref', w.ref, 'text', w.body) order by w.sort, w.ref), '[]'::jsonb) from (
    select 1 as sort, 'name' as kind, p.id::text as ref, p.display_name as body from public.profiles p where p.id = uid and p.deleted_at is null
    union all (select 2, 'chat', m.id::text, m.body from public.chat_messages m
       where m.sender_id = uid and m.kind = 'text' and m.thread like '%' || seen_by::text || '%' order by m.created_at desc limit 10)
    union all (select 3, 'note', n.id::text, n.body from public.home_notes n where n.author_id = uid order by n.created_at desc limit 5)
    union all (select 4, 'company', c.company_key, c.name from public.companies_public c where c.owner_id = uid order by c.updated_at desc limit 12)
    union all (select 5, 'listing', l.id::text, l.company_name from public.company_listings l where l.owner_id = uid and l.status = 'open' limit 12)
    union all (select 6, 'exchange', e.id::text, e.name from public.exchange_listings e where e.owner_id = uid and e.delisted_at is null limit 12)
    union all (select 7, 'venture', v.id::text, v.name from public.ventures v where v.chair_id = uid and v.dissolved_at is null limit 12)
    union all (select 8, 'manifesto', c.election_id::text, c.manifesto from public.election_candidates c where c.candidate_id = uid and c.manifesto <> '' order by c.nominated_at desc limit 3)
    union all (select 9, 'application', a.id::text, a.note from public.association_applications a where a.applicant_id = uid and a.note <> '' order by a.created_at desc limit 5)
    union all (select 10, 'commitment', g.id, g.name || ': ' || coalesce(g.commitment, '') from public.association_clubs g where g.owner_id = uid limit 5)
    union all (select 11, 'home', h.id::text, h.title from public.home_listings h where h.seller_id = uid and h.status = 'live' limit 5)
    union all (select 12, 'brand', f.owner_id::text || '/' || f.company_key, f.brand_name from public.franchise_listings f where f.owner_id = uid limit 12)
    union all (select 13, 'office', o.id::text, o.name from public.accountant_offices o where o.owner_id = uid limit 5)
  ) w;
$$;

create function public.admin_report_count() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object('open', (select count(*) from public.reports where status = 'open'),
    'overdue', (select count(*) from public.reports where status = 'open' and created_at < now() - interval '24 hours'));
end $$;

create function public.admin_reports(p_open boolean default true) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return jsonb_build_object('open', (select count(*) from public.reports where status = 'open'),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'at', extract(epoch from r.created_at), 'reason', r.reason, 'note', r.note,
        'status', r.status, 'action', r.action, 'reporter', coalesce(private.display_name(r.reporter_id), 'Deleted player'),
        'targetId', r.target_id, 'target', coalesce(private.display_name(r.target_id), 'Deleted player'),
        'chatStopped', private.is_suspended(r.target_id, 'chat'), 'listingStopped', private.is_suspended(r.target_id, 'listing'),
        'content', case when r.status = 'open' then private.written_by(r.target_id, r.reporter_id) else '[]'::jsonb end)
        order by case when r.status = 'open' then r.created_at end asc, r.created_at desc)
      from (select * from public.reports x where (x.status = 'open') = coalesce(p_open, true)
             order by case when x.status = 'open' then x.created_at end asc, x.created_at desc limit 50) r), '[]'::jsonb));
end $$;

create function private.hide_written(uid uuid, p_kind text, p_ref text) returns text language plpgsql security definer set search_path = '' as $$
declare was text;
begin
  select e ->> 'text' into was from jsonb_array_elements(private.written_by(uid, uid)) e where e ->> 'kind' = p_kind and e ->> 'ref' = p_ref limit 1;
  case p_kind
    when 'name' then update public.profiles set display_name = 'Player ' || substr(md5(uid::text), 1, 6) where id = uid and p_ref = uid::text;
    when 'chat' then
      select body into was from public.chat_messages where id::text = p_ref and sender_id = uid;
      update public.chat_messages set body = 'Removed by a moderator', data = '{}'::jsonb where id::text = p_ref and sender_id = uid;
    when 'note' then delete from public.home_notes where id::text = p_ref and author_id = uid;
    when 'company' then update public.companies_public set name = 'Company' where owner_id = uid and company_key = p_ref;
    when 'listing' then update public.company_listings set company_name = 'Company' where owner_id = uid and id::text = p_ref;
    when 'exchange' then update public.exchange_listings set name = 'Company' where owner_id = uid and id::text = p_ref;
    when 'venture' then update public.ventures set name = 'Company' where chair_id = uid and id::text = p_ref;
    when 'manifesto' then update public.election_candidates set manifesto = '' where candidate_id = uid and election_id::text = p_ref;
    when 'application' then update public.association_applications set note = '' where applicant_id = uid and id::text = p_ref;
    when 'commitment' then update public.association_clubs set name = 'Group', commitment = null where owner_id = uid and id = p_ref;
    when 'home' then update public.home_listings set title = 'Home' where seller_id = uid and id::text = p_ref;
    when 'brand' then update public.franchise_listings set brand_name = 'Brand' where owner_id = uid and owner_id::text || '/' || company_key = p_ref;
    when 'office' then update public.accountant_offices set name = 'Office' where owner_id = uid and id::text = p_ref;
    else raise exception 'invalid_input' using errcode = 'P0001';
  end case;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return was;
end $$;
revoke all on function private.written_by(uuid, uuid), private.hide_written(uuid, text, text) from public, anon, authenticated;

create function public.admin_report_act(p_report uuid, p_action text, p_kind text default null, p_ref text default null, p_days int default 7)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); r public.reports; was text; days int := greatest(1, least(coalesce(p_days, 7), 3650)); what text;
begin
  select * into r from public.reports where id = p_report for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_action = 'dismiss' then
    null;
  elsif r.target_id is null then
    raise exception 'not_found' using errcode = 'P0001';
  elsif p_action = 'hide' then
    was := private.hide_written(r.target_id, p_kind, p_ref);
  elsif p_action = 'warn' then
    insert into public.grant_notices (user_id, gold, note)
      values (r.target_id, 0, 'Moderators: something you wrote or did broke the rules. Please stop, or your account can be paused.');
  elsif p_action in ('suspend_chat', 'suspend_listing') then
    what := split_part(p_action, '_', 2);
    insert into private.sanctions (user_id, scope, until, reason, by_id) values (r.target_id, what, now() + make_interval(days => days), r.reason, me)
      on conflict (user_id, scope) do update set until = excluded.until, reason = excluded.reason, by_id = excluded.by_id, created_at = now();
    insert into public.grant_notices (user_id, gold, note)
      values (r.target_id, 0, 'Moderators paused ' || case what when 'chat' then 'your messages' else 'your listings' end || ' for ' || days || ' days for breaking the rules.');
  elsif p_action = 'lift' then
    delete from private.sanctions where user_id = r.target_id;
  else
    raise exception 'invalid_input' using errcode = 'P0001';
  end if;
  update public.reports set status = case when p_action = 'dismiss' then 'dismissed'::public.report_status else 'reviewed'::public.report_status end,
    action = p_action, resolved_at = now(), resolved_by = me where id = p_report;
  perform private.audit(me, 'report_' || p_action, coalesce(r.target_id::text, ''), to_jsonb(was), jsonb_build_object('report', p_report, 'kind', p_kind), r.reason::text);
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.admin_report_count(), public.admin_reports(boolean), public.admin_report_act(uuid, text, text, text, int) from public, anon;
grant execute on function public.admin_report_count(), public.admin_reports(boolean), public.admin_report_act(uuid, text, text, text, int) to authenticated;
