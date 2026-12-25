create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  return u;
end $$;

do $$
declare seller uuid := pg_temp.mk('Sia Seller'); s text; ref numeric; many jsonb; msg text;
begin
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (seller, 'equipment', 7, 1, 1000), (seller, 'building', 9, 1, 100000);
  select subject into s from public.player_market_base_prices where country_code = 'NO' and subject like 'model:%' order by price limit 1;
  ref := private.pm_reference_server('NO', s, 0);
  select jsonb_agg(jsonb_build_object('kind', 'equipment', 'id', 7)) into many from generate_series(1, 100);
  perform pg_temp.as_user(seller);
  msg := null;
  begin
    perform public.player_market_create('equipmentOrVehicle', 'NO', substr(s, 7), many, 1, round(ref * 100, 2));
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'invalid_listing' then raise exception 'one machine was listed a hundred times in one lot: %', coalesce(msg, 'listed'); end if;

  msg := null;
  begin
    perform public.player_market_create('wholeBusiness', 'NO', null, null, 1, 100000, null,
      jsonb_build_object('buildings', jsonb_build_array(jsonb_build_object('kind', 'building', 'id', 9), jsonb_build_object('kind', 'building', 'id', 9))));
  exception when others then msg := sqlerrm;
  end;
  if msg is distinct from 'invalid_listing' then raise exception 'one building was sold twice in one business: %', coalesce(msg, 'listed'); end if;

  perform public.player_market_create('equipmentOrVehicle', 'NO', substr(s, 7), jsonb_build_array(jsonb_build_object('kind', 'equipment', 'id', 7)), 1, round(ref, 2));
end $$;
