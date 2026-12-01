create table public.chat_messages (
  id bigint generated always as identity primary key,
  thread text not null check (char_length(thread) between 8 and 90),
  sender_id uuid references public.profiles (id) on delete set null,
  kind text not null check (kind in ('text', 'offer', 'figures', 'payTrack', 'vote', 'system')),
  body text not null default '' check (char_length(body) <= 200),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) <= 2000),
  request_id text check (request_id is null or char_length(request_id) between 8 and 64),
  created_at timestamptz not null default now()
);
create unique index chat_messages_once on public.chat_messages (sender_id, request_id) where request_id is not null;
create index chat_messages_thread on public.chat_messages (thread, id);
create table public.chat_reads (
  thread text not null, user_id uuid not null references public.profiles (id) on delete cascade,
  delivered_upto bigint not null default 0, read_upto bigint not null default 0, primary key (thread, user_id));
alter table public.chat_messages enable row level security; alter table public.chat_reads enable row level security;
revoke all on public.chat_messages, public.chat_reads from anon, authenticated;

create function private.chat_members(p_thread text) returns uuid[] language plpgsql stable security definer set search_path = '' as $$
declare k text := split_part(p_thread, ':', 1); r uuid[];
begin
  if k = 'friend' and p_thread ~ '^friend:[0-9a-f-]{36}:[0-9a-f-]{36}$' then
    r := array[split_part(p_thread, ':', 2)::uuid, split_part(p_thread, ':', 3)::uuid];
    if r[1] >= r[2] or not private.are_friends(r[1], r[2]) or private.is_blocked_between(r[1], r[2]) then return '{}'; end if;
    return r;
  elsif k = 'deal' and p_thread ~ '^deal:[0-9a-f-]{36}$' then
    select array[o.buyer_id, o.seller_id] into r from public.market_offers o where o.id = split_part(p_thread, ':', 2)::uuid;
    return coalesce(r, '{}');
  elsif k = 'venture' and p_thread ~ '^venture:[0-9a-f-]{36}$' then
    select coalesce(array_agg(member_id), '{}') into r from public.venture_partners where venture_id = split_part(p_thread, ':', 2)::uuid;
    return r;
  end if;
  return '{}';
end $$;

create function private.message_problem(t text) returns text language plpgsql immutable as $$
declare flat text := regexp_replace(translate(lower(t), '0134578@$', 'oieatsass'), '[^a-z0-9]', '', 'g'); w text;
begin
  if t ~ '[[:cntrl:]]' then return 'bad'; end if;
  foreach w in array array['fuck', 'shit', 'cunt', 'nazi', 'bitch', 'whore', 'rape', 'nigg', 'fagg'] loop
    if position(w in flat) > 0 then return 'bad'; end if;
  end loop;
  return null;
end $$;

create function public.send_chat(p_thread text, p_kind text, p_body text, p_data jsonb, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); m public.chat_messages; b text := btrim(coalesce(p_body, '')); mem uuid[]; u uuid;
begin
  if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into m from public.chat_messages where sender_id = uid and request_id = p_request;
  if found then return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at), 'replayed', true); end if;
  mem := private.chat_members(p_thread);
  if not (uid = any (mem)) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  if p_kind not in ('text', 'offer', 'figures', 'payTrack', 'vote') then raise exception 'invalid_request' using errcode = 'P0001'; end if;

  if p_kind = 'text' and split_part(p_thread, ':', 1) <> 'friend' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and (char_length(b) not between 1 and 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
  if (select count(*) from public.chat_messages where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into public.chat_messages (thread, sender_id, kind, body, data, request_id) values (p_thread, uid, p_kind, b, coalesce(p_data, '{}'::jsonb), p_request) returning * into m;
  foreach u in array mem loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat', p_thread); end if;
  end loop;
  return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at));
end $$;

create function public.chat_since(p_thread text, p_after bigint default 0, p_limit int default 60) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); rows jsonb; top bigint; other record;
begin
  if not (uid = any (private.chat_members(p_thread))) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'sender', c.sender_id, 'kind', c.kind, 'body', c.body, 'data', c.data, 'at', extract(epoch from c.created_at)) order by c.id), '[]'::jsonb),
         coalesce(max(c.id), 0) into rows, top
    from (select * from public.chat_messages where thread = p_thread and id > coalesce(p_after, 0) order by id limit least(greatest(coalesce(p_limit, 60), 1), 100)) c;

  insert into public.chat_reads (thread, user_id, delivered_upto) values (p_thread, uid, top)
    on conflict (thread, user_id) do update set delivered_upto = greatest(public.chat_reads.delivered_upto, excluded.delivered_upto);
  return jsonb_build_object('messages', rows,
    'theirs', coalesce((select jsonb_object_agg(r.user_id::text, jsonb_build_object('delivered', r.delivered_upto, 'read', r.read_upto)) from public.chat_reads r where r.thread = p_thread and r.user_id <> uid), '{}'::jsonb));
end $$;

create function public.chat_read(p_thread text, p_upto bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); u uuid;
begin
  if not (uid = any (private.chat_members(p_thread))) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  insert into public.chat_reads (thread, user_id, delivered_upto, read_upto) values (p_thread, uid, p_upto, p_upto)
    on conflict (thread, user_id) do update set read_upto = greatest(public.chat_reads.read_upto, p_upto), delivered_upto = greatest(public.chat_reads.delivered_upto, p_upto);
  foreach u in array private.chat_members(p_thread) loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat-read', p_thread); end if;
  end loop;
end $$;

create function public.chat_unread() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('thread', t.thread, 'count', t.n, 'last', t.last)), '[]'::jsonb) from (
    select c.thread, count(*) as n, max(c.id) as last from public.chat_messages c
     left join public.chat_reads r on r.thread = c.thread and r.user_id = private.require_player()
     where c.sender_id is distinct from private.require_player() and c.id > coalesce(r.read_upto, 0)
       and private.require_player() = any (private.chat_members(c.thread)) group by c.thread order by max(c.id) desc limit 50) t
$$;

create function public.friends_presence() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object('now', extract(epoch from now()),
    'friends', coalesce((select jsonb_agg(jsonb_build_object('playerID', p.id, 'lastSeen', extract(epoch from p.last_seen_at),
               'online', coalesce(p.last_seen_at > now() - interval '150 seconds', false)))
          from public.profiles p where p.deleted_at is null and private.are_friends(uid, p.id) and p.privacy <> 'private'
           and not private.is_blocked_between(uid, p.id)), '[]'::jsonb));
end $$;

create function private.may_talk(topic text) returns boolean language sql stable security definer set search_path = '' as $$
  select case when topic ~ '^thread:(friend|deal|venture):[0-9a-f:-]+$' then auth.uid() = any (private.chat_members(substr(topic, 8))) else false end $$;
do $$ begin
  if to_regclass('realtime.messages') is not null then
    execute 'drop policy if exists chat_listen on realtime.messages';
    execute 'create policy chat_listen on realtime.messages for select to authenticated using (realtime.messages.extension = ''broadcast'' and private.may_talk((select realtime.topic())))';
    execute 'drop policy if exists chat_speak on realtime.messages';
    execute 'create policy chat_speak on realtime.messages for insert to authenticated with check (realtime.messages.extension = ''broadcast'' and private.may_talk((select realtime.topic())))';
  end if;
end $$;

revoke execute on function public.send_chat(text, text, text, jsonb, text), public.chat_since(text, bigint, int), public.chat_read(text, bigint), public.chat_unread(), public.friends_presence() from public, anon;
grant execute on function public.send_chat(text, text, text, jsonb, text), public.chat_since(text, bigint, int), public.chat_read(text, bigint), public.chat_unread(), public.friends_presence() to authenticated;
