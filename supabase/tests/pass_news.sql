create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, game_week) values (u, nm, true, now() - interval '400 days', 160);
  return u;
end $$;

do $$
declare u uuid := pg_temp.mk('Pass Finisher'); v uuid := pg_temp.mk('News Reader'); p public.profiles; h bigint; feed jsonb; msg text;
begin
  insert into public.player_events (player_id, kind, count, dedupe_key) values (u, 'seasonMilestone', 3, 'old:season:3');
  insert into public.player_events (player_id, kind, trade, company, count, dedupe_key) values (u, 'branchMilestone', 'cafe', 'Finisher Cafe', 4, 'old:branch:4');

  perform pg_temp.as_user(v);
  feed := public.news_feed('everyone', 100);
  if exists (select 1 from jsonb_array_elements(feed) e where e ->> 'kind' = 'seasonMilestone') then raise exception 'an old season row is still shown: %', feed; end if;
  if not exists (select 1 from jsonb_array_elements(feed) e where e ->> 'kind' = 'branchMilestone') then raise exception 'other news vanished: %', feed; end if;

  perform private.post_event(u, 'seasonMilestone', null, null, null, 4, null, null, 'direct:season:4');
  if exists (select 1 from public.player_events where player_id = u and dedupe_key = 'direct:season:4') then raise exception 'post_event still posts season news'; end if;

  perform pg_temp.as_user(u);
  begin
    perform public.record_player_event('seasonMilestone', null, null, null, 5, null);
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'not_reportable' then raise exception 'a player can still report season news: %', msg; end if;

  select * into p from public.profiles where id = u;
  for h in 1..4000 loop
    perform private.bot_events(null::public.bots, p, h);
  end loop;
  if exists (select 1 from public.player_events where player_id = u and kind = 'seasonMilestone' and dedupe_key like 'bot:%') then raise exception 'bots still post season news'; end if;
  if (select count(*) from public.player_events where player_id = u and dedupe_key like 'bot:%') < 3 then raise exception 'bots stopped posting other news'; end if;

  if exists (select 1 from pg_proc f join pg_namespace n on n.oid = f.pronamespace
              where n.nspname in ('public', 'private') and f.prosrc ~ 'post_event\([^;]*''seasonMilestone''') then
    raise exception 'a function still posts season news';
  end if;
end $$;
