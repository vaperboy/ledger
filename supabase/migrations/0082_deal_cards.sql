create or replace function public.send_chat(p_thread text, p_kind text, p_body text, p_data jsonb, p_request text) returns jsonb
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
  if p_kind = 'offer' and split_part(p_thread, ':', 1) = 'deal' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and (char_length(b) not between 1 and 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
  if (select count(*) from public.chat_messages where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into public.chat_messages (thread, sender_id, kind, body, data, request_id) values (p_thread, uid, p_kind, b, coalesce(p_data, '{}'::jsonb), p_request) returning * into m;
  foreach u in array mem loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat', p_thread); end if;
  end loop;
  return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at));
end $$;
