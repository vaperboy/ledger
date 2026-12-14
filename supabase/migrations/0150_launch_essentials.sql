create table private.launch_config (
  singleton boolean primary key default true check (singleton),
  min_build int not null default 0 check (min_build >= 0),
  maintenance boolean not null default false,
  message text not null default '' check (char_length(message) <= 300),
  store_url text not null default '' check (char_length(store_url) <= 300)
);
insert into private.launch_config (singleton) values (true);
alter table private.launch_config enable row level security;

create table private.crash_reports (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  build int not null,
  version text not null,
  os text not null,
  device text not null,
  kind text not null check (kind in ('crash', 'hang', 'cpu', 'disk')),
  signature text not null,
  summary text not null
);
create index crash_reports_build on private.crash_reports (build, created_at desc);
alter table private.crash_reports enable row level security;

create function public.launch_status(p_build int default 0) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c private.launch_config; uid uuid := auth.uid(); admin boolean := false;
begin
  select * into c from private.launch_config;
  if uid is not null then admin := private.is_admin(uid); end if;
  return jsonb_build_object(
    'updateRequired', coalesce(p_build, 0) < c.min_build,
    'maintenance', c.maintenance and not admin,
    'message', c.message,
    'storeUrl', c.store_url,
    'minBuild', c.min_build);
end $$;

create function public.admin_launch_config() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin(); c private.launch_config;
begin
  select * into c from private.launch_config;
  return jsonb_build_object('minBuild', c.min_build, 'maintenance', c.maintenance, 'message', c.message, 'storeUrl', c.store_url);
end $$;

create function public.admin_set_launch_config(p_min_build int, p_maintenance boolean, p_message text, p_store_url text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); before_v jsonb; after_v jsonb;
begin
  if p_min_build is null or p_min_build < 0 or p_min_build > 1000000 or p_maintenance is null or char_length(coalesce(p_message, '')) > 300
     or char_length(coalesce(p_store_url, '')) > 300 or (coalesce(p_store_url, '') <> '' and p_store_url !~ '^https://') then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  before_v := public.admin_launch_config();
  update private.launch_config set min_build = p_min_build, maintenance = p_maintenance, message = coalesce(p_message, ''), store_url = coalesce(p_store_url, '');
  after_v := public.admin_launch_config();
  perform private.audit(me, 'launch_config', 'launch', before_v, after_v, '');
  return after_v;
end $$;

create function public.report_crash(p_build int, p_version text, p_os text, p_device text, p_kind text, p_signature text, p_summary text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user();
begin
  if p_build is null or p_build < 0 or p_build > 1000000 or p_kind not in ('crash', 'hang', 'cpu', 'disk')
     or char_length(coalesce(p_version, '')) not between 1 and 32 or char_length(coalesce(p_os, '')) not between 1 and 64
     or char_length(coalesce(p_device, '')) not between 1 and 64 or char_length(coalesce(p_signature, '')) not between 1 and 200
     or char_length(coalesce(p_summary, '')) > 2000 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  insert into private.crash_reports (build, version, os, device, kind, signature, summary) values (p_build, p_version, p_os, p_device, p_kind, p_signature, coalesce(p_summary, ''));
  if random() < 0.02 then delete from private.crash_reports where created_at < now() - interval '90 days'; end if;
end $$;

create function public.admin_crash_list(p_limit int default 20) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  return coalesce((
    select jsonb_agg(b order by b ->> 'build' desc) from (
      select jsonb_build_object(
        'build', g.build, 'version', g.version, 'count', g.n, 'lastAt', extract(epoch from g.last_at),
        'signatures', (select coalesce(jsonb_agg(jsonb_build_object('signature', s.signature, 'kind', s.kind, 'count', s.n, 'os', s.os, 'device', s.device, 'summary', s.summary) order by s.n desc), '[]'::jsonb)
                       from (select r.signature, r.kind, count(*) as n, max(r.os) as os, max(r.device) as device, max(r.summary) as summary
                               from private.crash_reports r where r.build = g.build group by r.signature, r.kind order by count(*) desc limit 5) s)) as b
      from (select build, max(version) as version, count(*) as n, max(created_at) as last_at from private.crash_reports group by build order by build desc limit greatest(1, least(coalesce(p_limit, 20), 50))) g
    ) x), '[]'::jsonb);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('report_crash', 5, 30, false, false);

revoke execute on function public.launch_status(int), public.admin_launch_config(), public.admin_set_launch_config(int, boolean, text, text),
  public.report_crash(int, text, text, text, text, text, text), public.admin_crash_list(int) from public, anon, authenticated;
grant execute on function public.launch_status(int) to authenticated;
grant execute on function public.admin_launch_config(), public.admin_set_launch_config(int, boolean, text, text),
  public.report_crash(int, text, text, text, text, text, text), public.admin_crash_list(int) to authenticated;
