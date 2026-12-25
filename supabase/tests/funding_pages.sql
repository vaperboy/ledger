\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 100000000000);
  return u;
end $$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;
create function pg_temp.spot(p_area int, p_kind text default 'emptyPlot') returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and p.kind = p_kind and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) and not exists (select 1 from private.city_popups x where x.place_id = p.id and not x.done)
     and not exists (select 1 from public.city_places q where q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.block = p.block and q.kind = 'house' and p_kind = 'noiseless')
   order by p.block, p.lot limit 1;
$$;
create function pg_temp.own(u uuid, p_place text, p_company text default null, p_floors int default null) returns text language plpgsql as $$
begin
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, billed_until, built_kind, built_floors, built_ready_at)
    values (p_place, u, 'own', 'city', p_company, now() + interval '4 days', case when p_floors is not null then 'shop' end, p_floors, case when p_floors is not null then now() - interval '1 minute' end);
  return p_place;
end $$;
create function pg_temp.firm(u uuid, k text, p_trade text) returns text language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, initcap(k), p_trade, 'oslo', 'NO') returning k;
$$;
create function pg_temp.bal(u uuid) returns numeric language sql as $$ select private.money_balance(u); $$;


do $$
declare
  own uuid := pg_temp.mk('Olga Plaque'); pal uuid := pg_temp.mk('Petter Plaque'); far uuid := pg_temp.mk('Frida Plaque');
  r jsonb; q jsonb; plot text; vid uuid; fid uuid; total bigint; own_before numeric; pal_before numeric; far_before numeric; mill text;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  insert into public.friendships (requester_id, addressee_id, status) values (own, pal, 'accepted');
  perform pg_temp.as_user(own);
  perform public.city_browse('NO', 'oslo');
  plot := pg_temp.own(own, pg_temp.spot(4));
  r := public.venture_fund(plot, 'house', 2, null, 'friends');
  vid := (r ->> 'id')::uuid; fid := (r ->> 'fundingID')::uuid; total := (r ->> 'loan')::bigint;

  perform pg_temp.fails(format('select public.funding_tell(%L, %L)', fid, far), 'friends_only');
  perform public.funding_tell(fid::text, pal);
  perform pg_temp.fails(format('select public.funding_tell(%L, %L)', fid, pal), 'already_invited');
  perform pg_temp.as_user(far);
  perform pg_temp.fails(format('select public.funding_project(%L)', fid), 'not_found');
  perform pg_temp.fails(format('select public.funding_tell(%L, %L)', fid, pal), 'not_found');
  perform pg_temp.as_user(pal);
  q := public.funding_project(fid::text);
  if q ->> 'invitedBy' <> 'Olga Plaque' or q ->> 'address' is null then raise exception 'invited view %', q; end if;
  perform pg_temp.fails(format('select public.funding_tell(%L, %L)', fid, own), 'not_found');
  if not exists (select 1 from jsonb_array_elements(public.funding_friends()) x where x ->> 'id' = fid::text) then raise exception 'invited round not listed'; end if;
  if public.funding_plaque(plot) is not null then raise exception 'plaque before funding'; end if;

  perform pg_temp.as_user(own);
  own_before := pg_temp.bal(own);
  perform pg_temp.as_user(pal);
  pal_before := pg_temp.bal(pal);
  perform public.funding_pledge(gen_random_uuid(), null, null, null, total / 4, fid);
  perform pg_temp.as_user(own);
  perform public.venture_cancel(vid);
  if pg_temp.bal(pal) <> pal_before or pg_temp.bal(own) <> own_before then raise exception 'a cancelled round moved money'; end if;

  r := public.venture_fund(plot, 'house', 2, null, 'friends');
  vid := (r ->> 'id')::uuid; fid := (r ->> 'fundingID')::uuid; total := (r ->> 'loan')::bigint;
  perform pg_temp.as_user(pal);
  pal_before := pg_temp.bal(pal);
  perform public.funding_pledge(gen_random_uuid(), null, null, null, total, fid);
  if pg_temp.bal(own) <> own_before then raise exception 'pledges reached the owner'; end if;
  q := public.funding_plaque(plot);
  if (q -> 'funders' -> 0 ->> 'shareMille')::int <> 1000 or q -> 'funders' -> 0 ->> 'name' <> 'Petter Plaque' or q -> 'funders' -> 0 ? 'amount' then raise exception 'plaque %', q; end if;
  update private.city_ventures set ready_at = now() - interval '1 second' where id = vid;
  update public.city_holds set built_ready_at = now() - interval '1 second' where place_id = plot;
  perform public.venture_mine();
  if pg_temp.bal(own) <> own_before then raise exception 'finishing paid the owner'; end if;
  update private.city_ventures set built_at = now() - interval '400 days' where id = vid;
  r := public.venture_sell_city(gen_random_uuid(), vid);
  if pg_temp.bal(own) - own_before <> (r ->> 'ownerGot')::numeric or (r ->> 'ownerGot')::bigint > (r ->> 'landValue')::bigint then raise exception 'the owner took more than the land %', r; end if;
  if (r ->> 'lenderGot')::bigint < least((r ->> 'saleNet')::bigint, total) or pg_temp.bal(pal) - pal_before <> (r ->> 'lenderGot')::numeric - total then raise exception 'lender short %', r; end if;

  perform pg_temp.as_user(far);
  q := public.funding_project('mill.NO.oslo');
  if q ->> 'status' <> 'none' or (q ->> 'stateShare')::bigint <> (q ->> 'target')::bigint / 2 or q ->> 'id' is not null then raise exception 'unstarted %', q; end if;
  perform pg_temp.fails('select public.funding_project(''mill.NO.nowhere'')', 'not_found');
  insert into public.friendships (requester_id, addressee_id, status) values (far, pal, 'accepted');
  perform public.funding_tell('mill.NO.oslo', pal);
  perform pg_temp.as_user(pal);
  if not exists (select 1 from jsonb_array_elements(public.funding_friends()) x where x ->> 'kind' = 'mill' and x ->> 'invitedBy' = 'Frida Plaque') then raise exception 'city invite not listed'; end if;
  perform pg_temp.as_user(far);
  own_before := pg_temp.bal(own); pal_before := pg_temp.bal(pal);
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'mill', 20000);
  if pg_temp.bal(own) <> own_before or pg_temp.bal(pal) <> pal_before then raise exception 'a city project paid a player'; end if;
  if not exists (select 1 from jsonb_array_elements(r -> 'funders') x where (x ->> 'computer')::boolean = false and (x ->> 'mine')::boolean) or r ->> 'cityID' <> 'oslo' then raise exception 'funders %', r; end if;
  if not exists (select 1 from jsonb_array_elements(public.funding_friend_states('mill.NO.oslo')) x where x ->> 'playerID' = pal::text and (x ->> 'invited')::boolean) then raise exception 'invite state'; end if;
  q := public.funding_project('mill.NO.oslo');
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'mill', (q ->> 'target')::bigint - (q ->> 'raised')::bigint);
  q := public.funding_badge();
  if q ->> 'tier' <> 'gold' or q -> 'helped' -> 0 ->> 'kind' <> 'mill' or (q ->> 'silver')::bigint <> 500000 then raise exception 'badge %', q; end if;
  q := public.funding_plaque((r ->> 'placeID'));
  if (q ->> 'total')::int < 2 or q ->> 'kind' <> 'mill' then raise exception 'mill plaque %', q; end if;
  perform pg_temp.as_user(pal);
  perform pg_temp.own(own, plot);
  q := public.funding_owner(plot);
  if q ->> 'name' <> 'Olga Plaque' then raise exception 'owner badge %', q; end if;
  perform pg_temp.as_user(far);
  if public.export_my_data() -> 'fundingInvites' is null then raise exception 'invites not exported'; end if;
end $$;
