create function private.sealed_open(p_place text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.sealed_lots where place_id = p_place and done_at is null);
$$;
revoke all on function private.sealed_open(text) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.city_buy(uuid, text, bigint)'::regprocedure);
  a := 'if seller is null and private.sealed_place(uid, p) then';
  if position(a in def) = 0 then raise exception 'city_buy changed: sealed'; end if;
  execute replace(def, a, 'if seller is null and (private.sealed_place(uid, p) or private.sealed_open(p.id)) then');

  def := pg_get_functiondef('private.city_take_lease(uuid, public.city_places, text)'::regprocedure);
  a := 'perform private.city_starter_ok(uid, p);';
  if position(a in def) = 0 then raise exception 'city_take_lease changed: sealed'; end if;
  execute replace(def, a, 'if private.sealed_open(p.id) then raise exception ''sealed_bids'' using errcode = ''P0001''; end if;
  ' || a);

  def := pg_get_functiondef('private.city_fill_one(text, text)'::regprocedure);
  a := 'and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by private.city_hash(p.id)';
  if position(a in def) = 0 then raise exception 'city_fill_one changed'; end if;
  execute replace(def, a, 'and not exists (select 1 from public.city_holds h where h.place_id = p.id) and not private.sealed_open(p.id) order by private.city_hash(p.id)');
end $$;
