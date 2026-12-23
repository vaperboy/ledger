-- Bank cards and screen backgrounds in the store are listed every day, so they sell every day, like save slots.
create or replace function private.store_buy_unlimited(p_kind text, p_id text, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; out jsonb; b private.store_box_bundles; v_price int;
        mp private.store_money_packs; used int; cap int := private.store_setting('moneyPackWeeklyGold'); v_today int := private.era_day();
begin
  perform private.require_free(uid, 'gold');
  prev := private.store_request(uid, p_request, 'buy', 20, 300);
  if prev is not null then return prev || jsonb_build_object('state', private.store_state_for(uid)); end if;
  if p_kind = 'bundle' then
    select * into b from private.store_box_bundles where id = p_id;
    if not found then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    perform private.store_spend(uid, private.bundle_price(p_id), 'bundle', p_id);
    perform private.add_boxes(uid, b.kind, b.count);
    out := jsonb_build_object('kind', p_kind, 'id', p_id);
  elsif p_kind = 'cosmetic' then
    if exists (select 1 from private.store_pass_rewards r where r.reward_id = p_id) then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    select private.cosmetic_price(k.id) into v_price from private.store_cosmetics k
     where k.id = p_id and k.source = 'store' and k.kind in ('saveSlot', 'bankCard', 'screenBackground') and k.price is not null and private.theme_live(k.theme);
    if v_price is null then select s.price into v_price from private.store_shelf(v_today) s where s.id = p_id; end if;
    if v_price is null then select s.price into v_price from private.store_shelf(v_today - 1) s where s.id = p_id; end if;
    if v_price is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    if exists (select 1 from public.cosmetic_grants where user_id = uid and cosmetic_id = p_id) then raise exception 'already_owned' using errcode = 'P0001'; end if;
    perform private.store_spend(uid, v_price, p_kind, p_id);
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, p_id, 'store');
    out := jsonb_build_object('kind', p_kind, 'id', p_id);
  elsif p_kind = 'avatar' then
    select private.cosmetic_price(k.id) into v_price from private.store_cosmetics k
     where k.id = p_id and k.price is not null and private.theme_live(k.theme) and k.source = 'avatar';
    if v_price is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    if exists (select 1 from public.cosmetic_grants where user_id = uid and cosmetic_id = p_id) then raise exception 'already_owned' using errcode = 'P0001'; end if;
    perform private.store_spend(uid, v_price, p_kind, p_id);
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, p_id, 'store');
    out := jsonb_build_object('kind', p_kind, 'id', p_id);
  elsif p_kind = 'service' then
    v_price := private.service_price(p_id);
    if v_price is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    perform private.store_spend(uid, v_price, 'service', p_id);
    out := jsonb_build_object('kind', p_kind, 'id', p_id);
  elsif p_kind = 'money' then
    select * into mp from private.store_money_packs where id = p_id and not free;
    if not found then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    if private.is_admin(uid) then cap := 1000000000; end if;
    used := coalesce((select sum(gold) from public.money_claims where user_id = uid and kind = 'pack' and created_at > now() - interval '7 days'), 0);
    if used + mp.gold > cap then raise exception 'weekly_limit:%', greatest(0, cap - used) using errcode = 'P0001'; end if;
    perform private.store_spend(uid, mp.gold, 'money_pack', p_id);
    insert into public.money_claims (id, user_id, kind, pack_id, gold, day) values (p_request, uid, 'pack', p_id, mp.gold, private.era_day());
    out := jsonb_build_object('kind', p_kind, 'id', p_id, 'claimID', p_request);
  else
    raise exception 'unknown_item' using errcode = 'P0001';
  end if;
  perform private.store_done(uid, p_request, 'buy', out);
  return out || jsonb_build_object('state', private.store_state_for(uid));
end $$;

revoke execute on function private.store_buy_unlimited(text, text, text) from public, anon, authenticated;
