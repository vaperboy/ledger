create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at, level, game_week) values (u, nm, true, 'NO', now() - interval '40 days', now(), 40, 500);
  perform private.wallet(u);
  update public.gold_wallets set balance = 5000 where user_id = u;
  perform private.add_boxes(u, 'cabinet', 2);
  return u;
end $$;
create function pg_temp.fails(q text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute q; exception when others then msg := sqlerrm; end;
  if msg is null or msg not like code || '%' then raise exception 'expected % got %: %', code, coalesce(msg, 'nothing'), q; end if;
end $$;

do $$
declare be uuid := pg_temp.mk('Bea Signed'); nl uuid := pg_temp.mk('Nel Stock'); no uuid := pg_temp.mk('Nora North'); moved uuid := pg_temp.mk('Mia Moved');
begin
  insert into private.store_regions (user_id, storefront) values (be, 'BEL'), (moved, 'BEL');
  update private.store_regions set seen_at = now() - interval '200 days' where user_id = moved;
  perform pg_temp.as_user(be);
  perform pg_temp.fails('select public.open_boxes(''cabinet'', 1, ''round2-be-1'')', 'boxes_unavailable');
  perform pg_temp.fails(format('select private.store_spend(%L, 10, ''bundle'', ''b'')', be), 'boxes_unavailable');
  perform public.set_storefront('NOR');
  perform pg_temp.fails('select public.open_boxes(''cabinet'', 1, ''round2-be-2'')', 'boxes_unavailable');
  perform pg_temp.as_user(nl);
  perform public.set_storefront('NLD');
  perform pg_temp.fails('select public.open_boxes(''cabinet'', 1, ''round2-nl-1'')', 'boxes_unavailable');
  perform pg_temp.fails('select public.open_boxes(''cabinet'', 3, ''round2-nl-2'')', 'boxes_unavailable');
  perform pg_temp.as_user(no);
  perform public.open_boxes('cabinet', 3, 'round2-no-1');
  perform pg_temp.as_user(moved);
  perform public.set_storefront('NOR');
  perform public.open_boxes('cabinet', 1, 'round2-mv-1');
end $$;
