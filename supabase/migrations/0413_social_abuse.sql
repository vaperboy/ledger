revoke update (country_code) on public.profiles from authenticated, anon;

revoke insert on public.reports from authenticated, anon;
grant insert (reporter_id, target_id, reason, note) on public.reports to authenticated;

create function private.limit_reports() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.reporter_id is distinct from auth.uid() then return new; end if;
  perform pg_advisory_xact_lock(hashtextextended('report:' || new.reporter_id::text, 0));
  if (select count(*) from public.reports where reporter_id = new.reporter_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function private.limit_reports() from public, anon, authenticated;
create trigger limit_reports before insert on public.reports for each row execute function private.limit_reports();

CREATE OR REPLACE FUNCTION public.send_chat(p_thread text, p_kind text, p_body text, p_data jsonb, p_request text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); m public.chat_messages; b text := btrim(coalesce(p_body, '')); mem uuid[]; u uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended('chat:' || uid::text, 0));
  if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into m from public.chat_messages where sender_id = uid and request_id = p_request;
  if found then return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at), 'replayed', true); end if;
  mem := private.chat_members(p_thread);
  if not (uid = any (mem)) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  if p_kind not in ('text', 'offer', 'figures', 'payTrack', 'vote') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and split_part(p_thread, ':', 1) <> 'friend' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'offer' and split_part(p_thread, ':', 1) = 'deal' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and (char_length(b) not between 1 and 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
  if split_part(p_thread, ':', 1) = 'deal' and exists (select 1 from unnest(mem) x where private.is_blocked_between(uid, x)) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  if b <> '' and (char_length(b) > 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
  if exists (select 1 from jsonb_path_query(coalesce(p_data, '{}'::jsonb), 'strict $.** ? (@.type() == "string")') v where private.message_problem(v #>> '{}') is not null) then
    raise exception 'message_rejected' using errcode = 'P0001';
  end if;
  if (select count(*) from public.chat_messages where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into public.chat_messages (thread, sender_id, kind, body, data, request_id) values (p_thread, uid, p_kind, b, coalesce(p_data, '{}'::jsonb), p_request) returning * into m;
  foreach u in array mem loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat', p_thread); end if;
  end loop;
  return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at));
end $function$;

CREATE OR REPLACE FUNCTION public.funding_invite(p_funding uuid, p_friend uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); f private.city_funding; p public.city_places;
begin
  select * into f from private.city_funding where id = p_funding and owner_id = uid and status = 'open';
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_friend is null or not private.are_friends(uid, p_friend) or private.is_blocked_between(uid, p_friend) then raise exception 'friends_only' using errcode = 'P0001'; end if;
  perform private.sale_people(uid, p_friend);
  insert into private.funding_invites (from_id, to_id, ref) values (uid, p_friend, f.id::text) on conflict do nothing;
  if not found then raise exception 'already_invited' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = f.place_id;
  perform private.city_note(p_friend, 0, 'city_news', 'Invitation to fund a building', private.display_name(uid) || ' invites you to lend for ' || p.address || '.', p.id,
    jsonb_build_object('tone', 'n', 'fundingID', f.id));
  return jsonb_build_object('id', f.id, 'invited', p_friend);
end $function$;

CREATE OR REPLACE FUNCTION public.send_pass_notices(p_to uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); me public.profiles; r uuid; n int := 0; got int; today int;
begin
  perform pg_advisory_xact_lock(hashtextextended('pass:' || uid::text, 0));
  select count(*) into today from public.friend_notices where sender_id = uid and sent_day = (now() at time zone 'utc')::date;
  select * into me from public.profiles where id = uid;
  foreach r in array (coalesce(p_to, '{}'::uuid[]))[1:50] loop
    exit when today + n >= 50;
    continue when r = uid or private.is_blocked_between(uid, r);
    continue when not exists (select 1 from public.profiles o where o.id = r and o.deleted_at is null and not o.is_bot and o.adult_confirmed);
    continue when not (exists (select 1 from private.friend_ids(uid) f where f = r)
                       or exists (select 1 from public.leaderboard_entries e join public.profiles o on o.id = e.user_id where e.user_id = r and o.privacy = 'public'));
    insert into public.friend_notices (recipient_id, sender_id, text)
      values (r, uid, case when me.privacy = 'public' then me.display_name else 'A player' end || ' passed you in net worth.')
      on conflict do nothing;
    get diagnostics got = row_count;
    n := n + got;
  end loop;
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.join_club(p_club text, p_company_key text, p_trade text, p_city text, p_region text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); c public.association_clubs; ban timestamptz; lvl int;
begin
  perform private.require_free(uid, 'trade');
  if p_region is null or p_region !~ '^[A-Z]{2}$' or char_length(coalesce(p_trade, '')) not between 1 and 40 then raise exception 'invalid_company' using errcode = 'P0001'; end if;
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
  if (select count(*) from public.association_members where owner_id = uid) >= 50 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into public.association_members (club_id, owner_id, company_key, trade_name, city) values (c.id, uid, p_company_key, p_trade, coalesce(p_city, ''));
  return private.assoc_club_json(c);
end $function$;

CREATE OR REPLACE FUNCTION public.apply_to_group(p_club text, p_company_key text, p_company_name text, p_trade text, p_region text, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); c public.association_clubs; lvl int; a public.association_applications;
begin
  perform private.require_free(uid, 'trade');
  select * into c from public.association_clubs where id = p_club;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or char_length(coalesce(p_note, '')) > 200 or char_length(coalesce(p_company_name, '')) > 40
     or char_length(coalesce(p_trade, '')) not between 1 and 40 or p_region is null or p_region !~ '^[A-Z]{2}$' then raise exception 'invalid_application' using errcode = 'P0001'; end if;
  if c.owner_id is not null and c.owner_id <> uid and private.is_blocked_between(uid, c.owner_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  select level into lvl from public.profiles where id = uid;
  if c.min_level > coalesce(lvl, 0) then raise exception 'level_too_low' using errcode = 'P0001'; end if;
  if (c.trade_name is not null and private.assoc_slug(c.trade_name) <> private.assoc_slug(p_trade)) or (c.region is not null and c.region <> p_region) then raise exception 'not_eligible' using errcode = 'P0001'; end if;
  if not c.needs_approval or c.owner_id = uid then return jsonb_build_object('status', 'open'); end if;
  if not exists (select 1 from public.association_applications x where x.club_id = c.id and x.applicant_id = uid and x.company_key = p_company_key)
     and (select count(*) from public.association_applications x where x.applicant_id = uid and x.status = 'pending') >= 10 then
    raise exception 'too_many_applications' using errcode = 'P0001';
  end if;
  insert into public.association_applications (club_id, applicant_id, company_key, company_name, trade_name, note)
    values (c.id, uid, p_company_key, coalesce(p_company_name, ''), p_trade, coalesce(p_note, ''))
    on conflict (club_id, applicant_id, company_key) do update
      set status = 'pending', note = excluded.note, company_name = excluded.company_name, trade_name = excluded.trade_name, created_at = now(), decided_at = null
      where public.association_applications.status = 'declined'
    returning * into a;
  if a.id is null then select * into a from public.association_applications where club_id = c.id and applicant_id = uid and company_key = p_company_key; end if;
  return jsonb_build_object('status', a.status, 'id', a.id);
end $function$;
