alter table public.warehouse_tenants add column rent bigint check (rent > 0);
update public.warehouse_tenants t set rent = w.price from public.warehouse_spaces w where w.id = t.space_id;

CREATE OR REPLACE FUNCTION private.warehouse_space_charge(p_space warehouse_spaces, p_tenant uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare charged bigint; ref text := md5(p_space.id::text || ':' || p_tenant::text) || ':' || extract(epoch from now())::bigint::text;
begin
  charged := least(p_space.price, coalesce((select t.rent from public.warehouse_tenants t where t.space_id = p_space.id and t.tenant_id = p_tenant), p_space.price));
  if not private.city_can_pay(p_tenant, charged) then return false; end if;
  perform private.city_note(p_tenant, -charged, 'city_space_paid', 'Warehouse space', 'A week of rented warehouse space.', ref, jsonb_build_object('tone', 'n'));
  perform private.city_note(p_space.owner_id, charged, 'city_space_rent', 'Warehouse space', 'A week of rent for space in your warehouse.', ref, jsonb_build_object('tone', 'good'));
  return true;
end $function$;

CREATE OR REPLACE FUNCTION public.warehouse_space_take(p_space uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); w public.warehouse_spaces;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into w from public.warehouse_spaces where id = p_space and status = 'open' for update;
  if not found or w.owner_id = uid or private.is_blocked_between(uid, w.owner_id) or not private.warehouse_holds(w.owner_id, w.place_id) then
    raise exception 'offer_gone' using errcode = 'P0001';
  end if;
  if private.linked(uid, w.owner_id) or private.same_device(uid, w.owner_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if exists (select 1 from public.warehouse_tenants where space_id = w.id and tenant_id = uid) then raise exception 'already_offered' using errcode = 'P0001'; end if;
  if (select count(*) from public.warehouse_tenants where space_id = w.id) >= private.city_num('spaceSlots') then raise exception 'company_full' using errcode = 'P0001'; end if;
  if not private.warehouse_space_charge(w, uid) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.warehouse_tenants (space_id, tenant_id, next_due, rent) values (w.id, uid, now() + make_interval(days => private.city_num('spaceDays')::int), w.price);
  perform private.city_service_tell(w.owner_id, 'city_service_answer', 'Space rented', 'A player rents space in your warehouse.', w.id::text || ':' || uid::text, 'bid');
end $function$;

CREATE OR REPLACE FUNCTION public.claim_race_gold(p_week integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); wk int := private.friend_week(); mine numeric; my_name text; racers int; place int; gold int; got int;
begin
  perform private.require_linked(uid);
  if p_week is null or p_week >= wk or p_week < wk - 4 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select private.race_average(growth, start_week, end_week) into mine from public.friend_race_scores where user_id = uid and week = p_week;
  if mine is null then raise exception 'no_reward' using errcode = 'P0001'; end if;
  my_name := private.display_name(uid);
  with field as (
    select s.user_id, private.race_average(s.growth, s.start_week, s.end_week) as growth, private.display_name(s.user_id) as nm from public.friend_race_scores s
     where s.week = p_week and (s.user_id = uid or (s.user_id in (select private.friend_ids(uid)) and private.is_linked(s.user_id)
       and not private.linked(uid, s.user_id) and not private.same_device(uid, s.user_id))))
  select count(*), 1 + count(*) filter (where user_id <> uid and (growth > mine or (growth = mine and nm < my_name)))
    into racers, place from field;
  gold := case when place < racers then (array[3, 2, 1])[place] else null end;
  if gold is null then raise exception 'no_reward' using errcode = 'P0001'; end if;
  insert into public.race_gold_claims (user_id, week, gold) values (uid, p_week, gold) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  perform private.store_credit(uid, gold, 'race', p_week::text);
  return jsonb_build_object('gold', gold, 'place', place, 'state', private.store_state_for(uid));
end $function$;
