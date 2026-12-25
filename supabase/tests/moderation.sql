-- Reports (0361): only an administrator reads and acts on them; hide, warn and suspend are enforced by the server.
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, level, game_week) values (u, nm, true, now() - interval '40 days', 40, 500);
  return u;
end $$;
create function pg_temp.fails(q text, code text) returns void language plpgsql as $$
begin
  begin
    execute q;
  exception when others then
    if sqlerrm like code || '%' then return; end if;
    raise;
  end;
  raise exception 'expected % but the call worked: %', code, q;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'admin', pg_temp.mk_player('Ada Ames');
insert into cast_ids select 'p', pg_temp.mk_player('Pia Player');
insert into cast_ids select 'q', pg_temp.mk_player('Quin Quick');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.admins (user_id) values (pg_temp.id('admin'));

insert into public.reports (reporter_id, target_id, reason, note) values (pg_temp.id('p'), pg_temp.id('q'), 'harassment', 'Rude to me');
insert into public.companies_public (owner_id, company_key, name, trade, city, country, health, price_level, staff)
  values (pg_temp.id('q'), 'k1', 'Quin Cafe', 'cafe', 'Oslo', 'NO', 'new', 0, 0);

do $$
declare ada uuid := pg_temp.id('admin'); pia uuid := pg_temp.id('p'); quin uuid := pg_temp.id('q'); got jsonb; rep uuid;
begin
  select id into rep from public.reports;
  perform pg_temp.as_user(pia);
  perform pg_temp.fails('select public.admin_reports()', 'not_admin');
  perform pg_temp.fails('select public.admin_report_count()', 'not_admin');
  perform pg_temp.fails(format('select public.admin_report_act(%L, ''dismiss'')', rep), 'not_admin');

  perform pg_temp.as_user(ada);
  got := public.admin_reports();
  if (got ->> 'open')::int <> 1 or got -> 'rows' -> 0 ->> 'target' <> 'Quin Quick' or got -> 'rows' -> 0 ->> 'reporter' <> 'Pia Player'
     or got -> 'rows' -> 0 ->> 'note' <> 'Rude to me' or (got -> 'rows' -> 0 ->> 'at') is null then raise exception 'list %', got; end if;
  if not (got -> 'rows' -> 0 -> 'content') @> '[{"kind":"company","ref":"k1","text":"Quin Cafe"}]'::jsonb then raise exception 'content %', got; end if;
  if (public.admin_report_count() ->> 'open')::int <> 1 then raise exception 'count'; end if;

  perform public.admin_report_act(rep, 'hide', 'company', 'k1');
  if (select name from public.companies_public where owner_id = quin) <> 'Company' then raise exception 'not hidden'; end if;
  if (public.admin_report_count() ->> 'open')::int <> 0 or (select status::text from public.reports) <> 'reviewed' then raise exception 'not closed'; end if;
  perform public.admin_report_act(rep, 'hide', 'name', quin::text);
  if (select display_name from public.profiles where id = quin) not like 'Player %' then raise exception 'name kept'; end if;

  perform public.admin_report_act(rep, 'warn');
  if not exists (select 1 from public.grant_notices where user_id = quin and gold = 0 and note like 'Moderators:%') then raise exception 'no warning'; end if;

  perform public.admin_report_act(rep, 'suspend_chat', null, null, 3);
  perform public.admin_report_act(rep, 'suspend_listing', null, null, 3);
  perform pg_temp.as_user(quin);
  perform pg_temp.fails(format('insert into public.chat_messages (thread, sender_id, kind, body) values (%L, %L, ''text'', ''hello'')', 'friend:' || quin, quin), 'suspended');
  perform pg_temp.fails(format('insert into public.ventures (chair_id, company_key, name, currency, value, total_shares) values (%L, ''k1'', ''Fine'', ''NOK'', 1, 100)', quin), 'suspended');

  perform pg_temp.as_user(ada);
  perform public.admin_report_act(rep, 'lift');
  perform pg_temp.as_user(quin);
  insert into public.chat_messages (thread, sender_id, kind, body) values ('friend:' || quin, quin, 'text', 'hello');
  if (select count(*) from public.admin_audit where action like 'report_%') < 6 then raise exception 'audit'; end if;

  perform pg_temp.fails(format('insert into public.ventures (chair_id, company_key, name, currency, value, total_shares) values (%L, ''k2'', ''Shit Co'', ''NOK'', 1, 100)', quin), 'text_not_allowed');
  insert into public.ventures (chair_id, company_key, name, currency, value, total_shares) values (quin, 'k3', 'Grape House', 'NOK', 1, 100);
  perform pg_temp.fails(format('update public.ventures set name = ''Bitch Ltd'' where chair_id = %L', quin), 'text_not_allowed');
  insert into public.companies_public (owner_id, company_key, name, trade, city, country, health, price_level, staff)
    values (quin, 'k4', 'Cunt Cafe', 'cafe', 'Oslo', 'NO', 'new', 0, 0);
  if (select name from public.companies_public where company_key = 'k4') <> 'Company' then raise exception 'not masked'; end if;
end $$;
