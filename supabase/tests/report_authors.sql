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

do $$
declare pia uuid := pg_temp.mk_player('Pia Player'); quin uuid := pg_temp.mk_player('Quin Quick'); ada uuid := pg_temp.mk_player('Ada Ames');
  v uuid; got jsonb; rep uuid;
begin
  insert into public.admins (user_id) values (ada);
  insert into public.ventures (chair_id, company_key, name, currency) values (quin, 'k1', 'Rude Name Works', 'NOK') returning id into v;

  perform pg_temp.as_user(pia);
  perform public.report_author('venture', v::text, 'offensiveName', 'look');
  if (select target_id from public.reports) <> quin or (select note from public.reports) <> '[venture] Rude Name Works: look' then raise exception 'report %', (select note from public.reports); end if;
  perform public.report_author('player', quin::text, 'spam', '');
  perform public.block_author('venture', v::text);
  perform public.block_author('venture', v::text);
  if (select count(*) from public.blocks where blocker_id = pia and blocked_id = quin) <> 1 then raise exception 'block'; end if;
  perform pg_temp.fails(format('select public.report_author(''player'', %L, ''spam'')', pia), 'cannot_target_self');
  perform pg_temp.fails('select public.report_author(''venture'', ''nothing'', ''spam'')', 'not_found');
  perform pg_temp.fails('select public.report_author(''planet'', ''x'', ''spam'')', 'invalid_input');
  perform pg_temp.fails('select public.block_author(''centre'', ''nowhere'')', 'not_found');

  perform pg_temp.fails(format('insert into public.museum_loans (lender_id, borrower_id, thing_id, title, kind, art_item, until) values (%L, %L, ''t1'', ''shit'', ''art'', ''a'', current_date + 7)', quin, pia), 'text_not_allowed');
  insert into public.museum_loans (lender_id, borrower_id, thing_id, title, kind, art_item, until) values (quin, pia, 't1', 'Vase', 'art', 'a', current_date + 7);
  perform public.report_author('loan', (select id::text from public.museum_loans), 'offensiveName', '');
  if not exists (select 1 from public.reports where target_id = quin and note = '[loan] Vase: ') then raise exception 'loan report'; end if;

  perform pg_temp.as_user(ada);
  select id into rep from public.reports where note like '[venture]%';
  got := public.admin_reports();
  if not (got -> 'rows' -> 0 -> 'content') @> jsonb_build_array(jsonb_build_object('kind', 'venture', 'ref', v::text)) then raise exception 'content %', got; end if;
  perform public.admin_report_act(rep, 'hide', 'venture', v::text);
  if (select name from public.ventures where id = v) <> 'Company' then raise exception 'kept'; end if;
end $$;
