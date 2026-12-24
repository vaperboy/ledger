insert into private.funding_kinds (kind, label, target, min_pledge, open_days, work_days, owned) values
  ('building', 'Large building', 2000000, 10000, 56, 1, true),
  ('centre', 'Shopping centre', 2000000, 10000, 56, 1, true),
  ('jointBuild', 'Joint build', 2000000, 10000, 56, 1, true);

create function public.venture_fund(p_place text, p_kind text, p_floors int, p_builder uuid default null, p_audience text default 'friends') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made jsonb; v private.city_ventures; p public.city_places; k private.funding_kinds; f private.city_funding; wanted text;
begin
  if p_audience is null or p_audience not in ('open', 'friends') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  made := private.venture_new(uid, p_place, p_kind, p_floors, p_builder, null, true);
  select * into v from private.city_ventures where id = (made ->> 'id')::uuid for update;
  if exists (select 1 from private.city_funding where venture_id = v.id and status in ('open', 'funded')) then return made; end if;
  select * into p from public.city_places where id = v.place_id;
  wanted := case when v.builder_id is not null then 'jointBuild'
    when v.kind = 'shop' and p.land_m2 * 6 / 10 * v.floors >= private.city_num('centreMinM2') then 'centre' else 'building' end;
  select * into k from private.funding_kinds where kind = wanted;
  if v.cost + v.builder_fee < k.target then raise exception 'too_small' using errcode = 'P0001', detail = k.target::text; end if;
  insert into private.city_funding (country_code, city_id, kind, place_id, target, expires_at, owned, owner_id, venture_id, audience)
    values (p.country_code, p.city_id, wanted, p.id, v.cost + v.builder_fee, now() + private.game_days(k.open_days), true, uid, v.id, p_audience);
  return private.venture_json(uid, v);
end $$;

create function public.funding_invite(p_funding uuid, p_friend uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f private.city_funding; p public.city_places;
begin
  select * into f from private.city_funding where id = p_funding and owner_id = uid and status = 'open';
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_friend is null or not private.are_friends(uid, p_friend) or private.is_blocked_between(uid, p_friend) then raise exception 'friends_only' using errcode = 'P0001'; end if;
  perform private.sale_people(uid, p_friend);
  select * into p from public.city_places where id = f.place_id;
  perform private.city_note(p_friend, 0, 'city_news', 'Invitation to fund a building', private.display_name(uid) || ' invites you to lend for ' || p.address || '.', p.id,
    jsonb_build_object('tone', 'n', 'fundingID', f.id));
  return jsonb_build_object('id', f.id, 'invited', p_friend);
end $$;

create function public.venture_buy_out(p_key uuid, p_venture uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v private.city_ventures; p public.city_places; s record; done jsonb; net bigint; due bigint; args jsonb := jsonb_build_object('venture', p_venture);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'venture_buy_out', args);
  if done is not null then return done; end if;
  perform private.venture_finish(p_venture);
  select * into v from private.city_ventures where id = p_venture and owner_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if v.status <> 'built' then raise exception 'not_yet' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = v.place_id;
  net := greatest(p.base_price, v.cost + v.builder_fee);
  select * into s from private.venture_split(v, net);
  due := s.to_builder + s.to_lender;
  if not private.city_can_pay(uid, due) then raise exception 'insufficient_funds' using errcode = 'P0001', detail = due::text; end if;
  update private.city_ventures set status = 'sold', sale_net = net, owner_got = s.to_owner, builder_got = s.to_builder, lender_got = s.to_lender where id = v.id returning * into v;
  perform private.city_note(uid, -due, 'venture_buyout', 'You bought out your funders', p.address || '.', p.id, jsonb_build_object('tone', 'n', 'ventureID', v.id, 'amount', due));
  if s.to_builder > 0 and private.together_alive(v.builder_id) then
    perform private.city_note(v.builder_id, s.to_builder, 'venture_share', 'Your share', p.address || ' stays with its owner.', p.id, jsonb_build_object('tone', 'good', 'ventureID', v.id));
  end if;
  perform private.venture_pay_lenders(v, s.to_lender, 'venture_share', 'Loan and share paid back', p.address || ' stays with its owner.', 'good');
  return private.city_remember(uid, p_key, 'venture_buy_out', args, private.venture_json(uid, v));
end $$;

create function private.funding_start_venture() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'funded' then
    perform private.venture_start(new.venture_id);
  else
    update private.city_ventures x set status = 'cancelled' where x.id = new.venture_id and x.status = 'open' and exists (select 1 from public.profiles u where u.id = x.owner_id);
  end if;
  return new;
end $$;
create trigger funding_start_venture after update of status on private.city_funding for each row
  when (new.owned and new.venture_id is not null and old.status = 'open' and new.status <> 'open') execute function private.funding_start_venture();

create function private.venture_round_gone() returns trigger language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from private.city_funding where venture_id = old.id and status = 'open' loop
    update private.city_funding set venture_id = null, owner_id = (select p.id from public.profiles p where p.id = city_funding.owner_id) where id = r.id;
    perform private.funding_refund(r.id, 'cancelled');
  end loop;
  return old;
end $$;
create trigger venture_round_gone before delete on private.city_ventures for each row execute function private.venture_round_gone();

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('venture_fund', 10, 50, true, true), ('funding_invite', 10, 100, true, true), ('venture_buy_out', 10, 100, true, true)
on conflict (rpc) do nothing;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'wallet_deposit', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'venture_buy_out' then r := public.venture_buy_out(md5(p_request)::uuid, (a ->> 'venture')::uuid);
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'venture_buy_out', 'wallet_deposit', $a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;

revoke all on function private.funding_start_venture(), private.venture_round_gone() from public, anon, authenticated;
revoke execute on function public.venture_fund(text, text, int, uuid, text), public.funding_invite(uuid, uuid), public.venture_buy_out(uuid, uuid) from public, anon, authenticated;
grant execute on function public.venture_fund(text, text, int, uuid, text), public.funding_invite(uuid, uuid), public.venture_buy_out(uuid, uuid) to authenticated;
