\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.firm(u uuid, k text, t text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, k || ' AS', t, 'Oslo', 'NO');
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Owner'); cal uuid := pg_temp.mk('Cal Cleaner'); eve uuid := pg_temp.mk('Eve Else');
  o uuid; d uuid; r jsonb; bal numeric; theirs numeric;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(ann, 'own.1', 'cafe');
  perform pg_temp.firm(cal, 'own.1', 'cleaning');

  perform pg_temp.as_user(cal);
  r := public.city_service_desk('own.1', 'NO', 'oslo');
  if jsonb_array_length(r->'services') < 1 or (r->>'left')::int <> 5 then raise exception 'desk %', r; end if;
  if not exists (select 1 from jsonb_array_elements(r->'businesses') b where b->>'ownerID' = ann::text) then raise exception 'ann not listed'; end if;
  o := public.city_service_approach('own.1', ann, 'own.1', 'dirtyOffice', 1800);

  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.city_service_standing(%L)', o), 'offer_gone');
  perform public.city_service_answer(o, true);
  if jsonb_array_length(public.city_service_more()->'repeatable') <> 1 then raise exception 'not repeatable'; end if;
  d := public.city_service_standing(o);
  perform pg_temp.fails(format('select public.city_service_standing(%L)', o), 'already_offered');
  perform pg_temp.as_user(eve);
  perform pg_temp.fails(format('select public.city_service_standing_end(%L)', d), 'offer_gone');

  bal := private.money_balance(ann);
  perform private.city_service_deal_tick();
  if private.money_balance(ann) <> bal then raise exception 'charged early'; end if;
  update public.city_service_deals set next_due = now() where id = d;
  theirs := private.money_balance(cal);
  perform private.city_service_deal_tick();
  if private.money_balance(ann) <> bal - 1800 or private.money_balance(cal) <> theirs + 1800 then raise exception 'weekly not paid'; end if;
  perform private.city_service_deal_tick();
  if private.money_balance(ann) <> bal - 1800 then raise exception 'paid twice'; end if;

  perform pg_temp.as_user(cal);
  perform public.city_service_standing_end(d);
  update public.city_service_deals set next_due = now() where id = d;
  perform private.city_service_deal_tick();
  if private.money_balance(ann) <> bal - 1800 then raise exception 'paid after end'; end if;

  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at)
    select id, ann, 'dirtyOffice', now() + interval '3 days' from public.city_places where country_code = 'NO' and city_id = 'oslo' and floors > 0 order by id limit 1
    returning id into d;
  perform pg_temp.as_user(ann);
  r := public.city_service_providers(d);
  if jsonb_array_length(r) <> 1 or r->0->>'ownerID' <> cal::text or (r->0->>'done')::int <> 2 then raise exception 'providers %', r; end if;
  perform pg_temp.as_user(eve);
  perform pg_temp.fails(format('select public.city_service_providers(%L)', d), 'job_gone');
  perform pg_temp.fails(format('select public.city_agent_page(%L, %L, ''own.1'')', d, cal), 'not_found');
  perform public.city_service_mute(cal, 'own.1', true);
  if public.city_service_more()->'muted'->0->>'name' <> 'own.1 AS' then raise exception 'muted name'; end if;
end $$;
