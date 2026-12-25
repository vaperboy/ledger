CREATE OR REPLACE FUNCTION private.revoke_transaction(p_original text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t public.store_transactions; w public.gold_wallets; took int; owe int; have int; bids int; extra int; btook int := 0; plans int;
begin
  select * into t from public.store_transactions where original_transaction_id = p_original for update;
  if not found then
    update public.store_plans set revoked_at = now(), updated_at = now() where original_transaction_id = p_original and revoked_at is null;
    get diagnostics plans = row_count;
    return jsonb_build_object('revoked', plans > 0, 'clawed', 0, 'debt', 0);
  end if;
  if t.revoked_at is not null then return jsonb_build_object('revoked', false, 'reason', 'already', 'clawed', 0, 'debt', 0); end if;
  perform pg_advisory_xact_lock(hashtext('store:' || t.user_id::text));
  perform 1 from public.look_listings where leader_id = t.user_id and status = 'live' order by id for update;
  w := private.wallet(t.user_id);
  took := least(t.gold, w.balance - w.held);
  owe := t.gold - took;
  if t.box_kind is not null and t.box_count > 0 then
    have := coalesce((select count from public.gold_box_stock where user_id = t.user_id and kind = t.box_kind), 0);
    btook := least(have, t.box_count);
    update public.gold_box_stock set count = count - btook where user_id = t.user_id and kind = t.box_kind;
    owe := owe + (t.box_count - btook) * coalesce((select price from private.store_box_kinds where kind = t.box_kind), 0);
  end if;
  if owe > 0 then
    select coalesce(sum(top_bid), 0) into bids from public.look_listings where leader_id = t.user_id and status = 'live';
    if bids > 0 then
      update public.look_listings set leader_id = null, top_bid = null where leader_id = t.user_id and status = 'live';
      perform private.look_release(t.user_id, bids);
      extra := least(owe, bids, w.balance - took);
      took := took + extra;
      owe := owe - extra;
    end if;
  end if;
  update public.gold_wallets set balance = balance - took, debt = debt + owe where user_id = t.user_id;
  insert into public.gold_ledger (user_id, delta, kind, ref) values (t.user_id, -took, 'refund', left(p_original, 80));
  if t.product_id in ('com.ledger.season.bundle', 'com.ledger.season.levels') then
    delete from public.pass_owners where user_id = t.user_id and season = t.season and source = t.product_id;
    if t.product_id = 'com.ledger.season.levels' then
      update public.pass_owners set bonus_tiers = case when source = 'founder' then private.store_setting('founderPassTiers') else 0 end
       where user_id = t.user_id and season = t.season;
    end if;
  end if;
  if exists (select 1 from public.store_perks where user_id = t.user_id and original_transaction_id = p_original and perk = 'founder') then
    delete from public.pass_owners where user_id = t.user_id and source = 'founder';
  end if;
  delete from public.store_perks where user_id = t.user_id and original_transaction_id = p_original;
  update public.store_plans set revoked_at = now(), updated_at = now() where original_transaction_id = p_original and revoked_at is null;
  update public.store_transactions set revoked_at = now(), clawed = took, debt_added = owe where original_transaction_id = p_original;
  return jsonb_build_object('revoked', true, 'clawed', took, 'boxes', btook, 'debt', owe);
end $function$;
