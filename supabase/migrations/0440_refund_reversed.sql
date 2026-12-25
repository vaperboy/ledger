create function private.restore_transaction(p_original text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare t public.store_transactions; w public.gold_wallets; price int; boxes int := 0; forgiven int; back int; n int; restored boolean := false; v_perk text;
begin
  update private.purchase_claims set revoked_at = null where original_transaction_id = p_original and revoked_at is not null;
  get diagnostics n = row_count;
  restored := n > 0;
  update public.store_plans set revoked_at = null, updated_at = now() where original_transaction_id = p_original and revoked_at is not null;
  get diagnostics n = row_count;
  restored := restored or n > 0;
  select * into t from public.store_transactions where original_transaction_id = p_original for update;
  if not found or t.revoked_at is null then
    return jsonb_build_object('restored', restored, 'gold', 0, 'boxes', 0, 'forgiven', 0);
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || t.user_id::text));
  w := private.wallet(t.user_id);
  if t.box_kind is not null and t.box_count > 0 then
    select k.price into price from private.store_box_kinds k where k.kind = t.box_kind;
    boxes := case when coalesce(price, 0) > 0 then least(t.box_count, greatest(0, (t.gold + t.box_count * price - t.clawed - t.debt_added) / price)) else t.box_count end;
    if boxes > 0 then perform private.add_boxes(t.user_id, t.box_kind, boxes); end if;
  end if;
  forgiven := least(w.debt, t.debt_added);
  back := t.clawed + t.debt_added - forgiven;
  update public.gold_wallets set debt = debt - forgiven where user_id = t.user_id;
  update public.store_transactions set revoked_at = null, clawed = 0, debt_added = 0 where original_transaction_id = p_original;
  if back > 0 then perform private.store_credit(t.user_id, back, 'refund_reversed', left(p_original, 80)); end if;
  if t.product_id in ('com.ledger.season.bundle', 'com.ledger.season.levels') then
    insert into public.pass_owners (user_id, season, source, bonus_tiers)
      values (t.user_id, t.season, t.product_id, case when t.product_id = 'com.ledger.season.levels' then private.store_setting('levelsTiers') else 0 end)
      on conflict (user_id, season) do update set bonus_tiers = greatest(public.pass_owners.bonus_tiers, excluded.bonus_tiers);
  end if;
  if exists (select 1 from private.store_gold_products where product_id = t.product_id and kind = 'perk') then
    v_perk := case when t.product_id = 'com.ledger.founder' then 'founder' else 'pro' end;
    insert into public.store_perks (user_id, perk, original_transaction_id, gold) values (t.user_id, v_perk, p_original, t.gold) on conflict do nothing;
    if v_perk = 'founder' and t.season = 1 then
      insert into public.pass_owners (user_id, season, source, bonus_tiers) values (t.user_id, 1, 'founder', private.store_setting('founderPassTiers')) on conflict do nothing;
    end if;
  end if;
  return jsonb_build_object('restored', true, 'gold', back, 'boxes', boxes, 'forgiven', forgiven);
end $$;
revoke all on function private.restore_transaction(text) from public, anon, authenticated;

create function public.restore_purchase(p_original_transaction_id text, p_product_id text, p_tx jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform private.check_transaction(p_original_transaction_id, p_product_id, p_tx);
  return private.restore_transaction(p_original_transaction_id);
end $$;
revoke all on function public.restore_purchase(text, text, jsonb) from public, anon, authenticated;
grant execute on function public.restore_purchase(text, text, jsonb) to service_role;
