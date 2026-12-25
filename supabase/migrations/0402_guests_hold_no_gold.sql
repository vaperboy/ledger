CREATE OR REPLACE FUNCTION public.claim_level_gold(p_level integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); w public.gold_wallets; v_today int := private.era_day(); base int; target int; gold int := 0;
        c record; s int; cards jsonb := '[]'::jsonb; done text[] := '{}'; pace int;
begin
  perform private.require_linked(uid);
  if p_level is null or p_level < 1 or p_level > 1000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  w := private.wallet(uid);
  pace := private.level_pace(uid);
  base := case when w.level_day = v_today then w.level_day_base else w.level_gold_paid end;
  target := least(p_level, base + 30, pace);
  if target > w.level_gold_paid then
    gold := coalesce((select sum(r.gold) from private.store_level_rewards r where r.level > w.level_gold_paid and r.level <= target), 0);
    update public.gold_wallets set level_gold_paid = target, level_day = v_today, level_day_base = base where user_id = uid;
    perform private.store_credit(uid, gold, 'level', target::text);
  end if;
  for c in
    select lc.card_id, coalesce(i.rarity, 'common') as rarity from private.store_level_cards lc
      left join private.store_items i on i.id = lc.card_id
     where lc.level <= greatest(target, w.level_gold_paid)
       and not exists (select 1 from public.level_card_grants g where g.user_id = uid and g.card_id = lc.card_id)
     order by lc.level
  loop
    insert into public.level_card_grants (user_id, card_id) values (uid, c.card_id);
    s := private.pick_serial(uid, c.card_id, c.rarity);
    done := done || private.cabinet_add(uid, c.card_id, s, 'found', 'level');
    cards := cards || jsonb_build_array(jsonb_build_object('defID', c.card_id, 'serial', s));
  end loop;
  return jsonb_build_object('gold', gold, 'paidTo', greatest(target, w.level_gold_paid), 'paced', p_level > pace, 'cards', cards, 'completed', to_jsonb(done),
                            'state', private.store_state_for(uid));
end $function$
;

CREATE OR REPLACE FUNCTION public.claim_pass_tier(p_season integer, p_track text, p_tier integer, p_season_xp integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); v_season int := private.current_season(); rw private.store_pass_rewards; got int;
        done text[] := '{}'; item jsonb; s int; rar text; v_kind text; v_amount int;
begin
  perform private.require_free(uid, 'gold');
  perform private.require_linked(uid);
  if p_season is distinct from v_season then raise exception 'season_over' using errcode = 'P0001'; end if;
  if p_track is null or p_track not in ('f', 'p') or p_tier is null or p_tier < 1 or p_tier > 50
     or p_season_xp is null or p_season_xp < 0 or p_season_xp > 7000 then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select * into rw from private.store_pass_rewards where season = private.pass_season_def(v_season) and track = p_track and tier = p_tier;
  if not found then raise exception 'no_reward' using errcode = 'P0001'; end if;
  if p_track = 'p' and not private.has_premium(uid, v_season) then raise exception 'needs_premium' using errcode = 'P0001'; end if;
  if p_tier > private.pass_tier_ceiling(uid, v_season, p_season_xp) then raise exception 'tier_not_reached' using errcode = 'P0001'; end if;
  insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, v_season, p_track, p_tier, rw.reward_id) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  v_kind := rw.kind;
  v_amount := rw.amount;
  if v_kind = 'box' and p_track = 'p' and private.paid_boxes_barred(uid) then
    v_kind := 'gold';
    v_amount := rw.amount * private.box_gold('cabinet');
  end if;
  if v_kind = 'gold' then
    perform private.store_credit(uid, v_amount, 'pass', v_season || p_track || p_tier);
  elsif v_kind = 'box' then
    perform private.add_boxes(uid, 'free', v_amount);
  elsif v_kind in ('profileCard', 'companyCard', 'artifact') then
    select rarity into rar from private.store_items where id = rw.reward_id;
    s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
    done := private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
    item := jsonb_build_object('defID', rw.reward_id, 'serial', s);
  elsif v_kind <> 'xp' then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
  end if;
  return jsonb_build_object('reward', jsonb_build_object('id', rw.reward_id, 'kind', v_kind, 'amount', v_amount, 'item', item),
                            'completed', to_jsonb(done), 'state', private.store_state_for(uid));
end $function$
;

CREATE OR REPLACE FUNCTION public.claim_pass_bonus(p_season integer, p_season_xp integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); v_season int := private.current_season(); prem boolean; barred boolean; reached int; done int;
        k int; g int; b int; gold int := 0; boxes int := 0; paid int := 0;
begin
  perform private.require_free(uid, 'gold');
  perform private.require_linked(uid);
  if p_season is distinct from v_season then raise exception 'season_over' using errcode = 'P0001'; end if;
  if p_season_xp is null or p_season_xp < 0 or p_season_xp > 100000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  prem := private.has_premium(uid, v_season);
  barred := prem and private.paid_boxes_barred(uid);
  reached := private.pass_bonus_reached(uid, v_season, p_season_xp);
  select coalesce(max(c.step), 0) into done from public.pass_bonus_claims c where c.user_id = uid and c.season = v_season;
  for k in done + 1 .. least(reached, done + 200, 1000) loop
    g := 0; b := 0;
    if k % private.store_setting('passBonusBoxEvery') = 0 and not barred then
      b := private.store_setting(case when prem then 'passBonusPremiumBoxes' else 'passBonusFreeBoxes' end);
    else
      g := private.store_setting(case when prem then 'passBonusPremiumGold' else 'passBonusFreeGold' end);
    end if;
    insert into public.pass_bonus_claims (user_id, season, step, premium, gold, boxes) values (uid, v_season, k, prem, g, b);
    gold := gold + g; boxes := boxes + b; paid := paid + 1;
  end loop;
  if paid = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  perform private.store_credit(uid, gold, 'pass_bonus', v_season || ':' || (done + 1) || '-' || (done + paid));
  if boxes > 0 then perform private.add_boxes(uid, 'free', boxes); end if;
  return jsonb_build_object('steps', paid, 'claimed', done + paid, 'gold', gold, 'boxes', boxes, 'premium', prem, 'state', private.store_state_for(uid));
end $function$
;
