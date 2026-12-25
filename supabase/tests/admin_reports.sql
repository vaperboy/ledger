\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Report'); ben uuid := pg_temp.mk('Ben Report'); boss uuid := pg_temp.mk('Boss Report'); r jsonb; one uuid;
begin
  insert into public.admins (user_id) values (boss);
  insert into public.reports (reporter_id, target_id, reason, note) values (ann, ben, 'harassment', 'Bad words'), (boss, ben, 'harassment', 'Bad words');

  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select public.admin_reports()', 'not_admin');
  perform pg_temp.fails(format('select public.admin_report_act(%L, ''dismiss'')', gen_random_uuid()), 'not_admin');

  perform pg_temp.as_user(boss);
  r := public.admin_reports();
  if jsonb_array_length(r -> 'reports') <> 1 or (r -> 'reports' -> 0 ->> 'players')::int <> 2 then raise exception 'list wrong %', r; end if;
  one := (r -> 'reports' -> 0 ->> 'id')::uuid;
  perform pg_temp.fails(format('select public.admin_report_act(%L, ''hide'')', one), 'nothing_to_hide');
  perform public.admin_report_act(one, 'suspend');
  if not private.is_barred(ben, 'trade') or private.is_barred(ann, 'trade') then raise exception 'suspension wrong'; end if;
  if jsonb_array_length(public.admin_reports() -> 'reports') <> 0 then raise exception 'report still open'; end if;
  if not exists (select 1 from public.admin_audit where actor_id = boss and action = 'report_suspend') then raise exception 'not logged'; end if;
end $$;
