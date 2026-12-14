-- In-app feedback: a player sends text, a type, a device line and an optional screenshot. Administrators read it in the Admin app.
-- Screenshots live in the private storage bucket 'feedback', one folder per player. The Discord ping is skipped unless
-- the vault secret 'ledger_feedback_webhook' holds a webhook URL.

create table public.feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('bug', 'idea', 'other')),
  body text not null check (char_length(body) between 3 and 2000),
  screenshot text check (screenshot is null or screenshot ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]jpg$'),
  device text not null default '' check (char_length(device) <= 60),
  os text not null default '' check (char_length(os) <= 30),
  build text not null default '' check (char_length(build) <= 30),
  created_at timestamptz not null default now()
);
create index feedback_newest on public.feedback (created_at desc);
create index feedback_kind_newest on public.feedback (kind, created_at desc);
create index feedback_by_player on public.feedback (user_id, created_at desc);
alter table public.feedback enable row level security;
revoke all on public.feedback from anon, authenticated;

create table public.tester_rewards (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  feedback_id uuid references public.feedback (id) on delete set null,
  granted_by uuid not null,
  gold int not null,
  item text not null,
  granted_at timestamptz not null default now()
);
create index tester_rewards_feedback on public.tester_rewards (feedback_id);
alter table public.tester_rewards enable row level security;
revoke all on public.tester_rewards from anon, authenticated;

create function public.feedback_access() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid and deleted_at is null) then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  return jsonb_build_object('send', true, 'read', private.is_admin(uid));
end $$;

do $$
begin
  if to_regclass('storage.buckets') is null then return; end if;
  execute $q$ insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
              values ('feedback', 'feedback', false, 614400, array['image/jpeg']) on conflict (id) do nothing $q$;
  execute $q$ create policy feedback_shot_upload on storage.objects for insert to authenticated
              with check (bucket_id = 'feedback' and (storage.foldername(name))[1] = auth.uid()::text) $q$;
  execute $q$ create policy feedback_shot_read on storage.objects for select to authenticated
              using (bucket_id = 'feedback' and coalesce((public.feedback_access() ->> 'read')::boolean, false)) $q$;
end $$;

create function private.feedback_discord(p_text text) returns void language plpgsql security definer set search_path = '' as $$
declare hook text;
begin
  if to_regclass('vault.decrypted_secrets') is null then return; end if;
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then return; end if;
  execute 'select s.decrypted_secret from vault.decrypted_secrets s where s.name = ''ledger_feedback_webhook''' into hook;
  if hook is null or hook !~ '^https://' then return; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
    using hook, jsonb_build_object('content', left(p_text, 1800), 'allowed_mentions', jsonb_build_object('parse', '[]'::jsonb)),
          jsonb_build_object('Content-Type', 'application/json');
exception when others then
  raise warning 'feedback ping failed: %', sqlerrm;
end $$;

create function public.submit_feedback(p_kind text, p_body text, p_screenshot text default null, p_device text default '', p_os text default '', p_build text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); k text := lower(trim(coalesce(p_kind, ''))); b text := trim(coalesce(p_body, ''));
        shot text := nullif(trim(coalesce(p_screenshot, '')), ''); v_id uuid; who text;
begin
  if k not in ('bug', 'idea', 'other') then raise exception 'invalid_feedback_kind' using errcode = 'P0001'; end if;
  if char_length(b) < 3 or char_length(b) > 2000 then raise exception 'invalid_feedback_text' using errcode = 'P0001'; end if;
  if shot is not null and (shot !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]jpg$' or split_part(shot, '/', 1) <> uid::text) then
    raise exception 'invalid_screenshot' using errcode = 'P0001';
  end if;
  if (select count(*) from public.feedback f where f.user_id = uid and f.created_at > now() - interval '1 hour') >= 10
     or (select count(*) from public.feedback f where f.user_id = uid and f.created_at > now() - interval '1 day') >= 30 then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  insert into public.feedback (user_id, kind, body, screenshot, device, os, build)
    values (uid, k, b, shot, left(trim(coalesce(p_device, '')), 60), left(trim(coalesce(p_os, '')), 30), left(trim(coalesce(p_build, '')), 30))
    returning id into v_id;
  select display_name into who from public.profiles where id = uid;
  perform private.feedback_discord(
    'New Ledger feedback (' || k || case when shot is null then '' else ', with screenshot' end || ') from ' || who
    || case when trim(coalesce(p_build, '')) = '' then '' else ', build ' || left(trim(p_build), 30) end
    || E':\n' || left(regexp_replace(b, '[\r\n`]+', ' ', 'g'), 300));
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;

create function public.admin_feedback_list(p_kind text default null, p_before timestamptz default null, p_limit int default 50)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); k text := nullif(lower(trim(coalesce(p_kind, ''))), '');
begin
  if k is not null and k not in ('bug', 'idea', 'other') then raise exception 'invalid_feedback_kind' using errcode = 'P0001'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', f.id, 'kind', f.kind, 'preview', left(f.body, 140), 'hasScreenshot', f.screenshot is not null, 'at', f.created_at,
             'build', f.build, 'player', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.display_name),
             'rewarded', exists (select 1 from public.tester_rewards t where t.user_id = f.user_id)) order by f.created_at desc, f.id)
      from (select * from public.feedback x
             where (k is null or x.kind = k) and (p_before is null or x.created_at < p_before)
             order by x.created_at desc, x.id limit least(greatest(coalesce(p_limit, 50), 1), 100)) f
      join public.profiles p on p.id = f.user_id), '[]'::jsonb);
end $$;

create function public.admin_feedback_get(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); f public.feedback; p public.profiles;
begin
  select * into f from public.feedback x where x.id = p_id;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into p from public.profiles x where x.id = f.user_id;
  return jsonb_build_object('id', f.id, 'kind', f.kind, 'body', f.body, 'screenshot', f.screenshot, 'device', f.device, 'os', f.os, 'build', f.build,
                            'at', f.created_at, 'player', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.display_name),
                            'rewarded', exists (select 1 from public.tester_rewards t where t.user_id = f.user_id));
end $$;

revoke execute on function public.feedback_access(), public.submit_feedback(text, text, text, text, text, text),
  public.admin_feedback_list(text, timestamptz, int), public.admin_feedback_get(uuid), private.feedback_discord(text) from public, anon;
grant execute on function public.feedback_access(), public.submit_feedback(text, text, text, text, text, text),
  public.admin_feedback_list(text, timestamptz, int), public.admin_feedback_get(uuid) to authenticated;
