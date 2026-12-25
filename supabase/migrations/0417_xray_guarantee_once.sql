CREATE OR REPLACE FUNCTION public.xray_buy(p_kind text, p_request text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); prev jsonb; sc public.xray_scans; w public.gold_wallets; v_pity int; one jsonb; out jsonb;
begin
  perform private.require_free(uid, 'gold');
  prev := private.store_request(uid, p_request, 'open', 30, 500);
  if prev is not null then return prev || jsonb_build_object('state', private.store_state_for(uid)); end if;
  select * into sc from public.xray_scans where user_id = uid and kind = p_kind for update;
  if not found then raise exception 'no_scan' using errcode = 'P0001'; end if;
  if sc.pick -> 'content' ->> 'type' = 'cosmetic'
     and exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = sc.pick -> 'content' ->> 'id') then
    delete from public.xray_scans where user_id = uid and kind = p_kind;
    return jsonb_build_object('kind', p_kind, 'stale', true, 'results', '[]'::jsonb, 'completed', '[]'::jsonb, 'state', private.store_state_for(uid));
  end if;
  if sc.guaranteed and (private.wallet(uid)).pity < 9 then
    delete from public.xray_scans where user_id = uid and kind = p_kind;
    return jsonb_build_object('kind', p_kind, 'stale', true, 'results', '[]'::jsonb, 'completed', '[]'::jsonb, 'state', private.store_state_for(uid));
  end if;
  perform private.store_spend(uid, private.box_price(p_kind), 'box', p_kind || ':xray:' || p_request);
  delete from public.xray_scans where user_id = uid and kind = p_kind;
  w := private.wallet(uid);
  one := private.box_grant(uid, jsonb_build_object('rarity', sc.rarity, 'content', sc.pick -> 'content'), true, sc.guaranteed, p_request || ':1');
  v_pity := case when private.rarity_rank(sc.rarity) >= 1 and (sc.pick -> 'content' ->> 'type') not in ('gold', 'money') then 0 else least(100, w.pity + 1) end;
  update public.gold_wallets set pity = v_pity, boxes_opened = boxes_opened + 1 where user_id = uid;
  out := jsonb_build_object('kind', p_kind, 'results', jsonb_build_array(one - 'completed'), 'completed', one -> 'completed');
  perform private.store_done(uid, p_request, 'open', out);
  return out || jsonb_build_object('state', private.store_state_for(uid));
end $function$;
