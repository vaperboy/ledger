create function private.purchase_from_gone_account(p_token text, p_original text, p_product text, p_tx jsonb, p_user uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.store_gold_products where product_id = p_product and kind in ('plan', 'perk'))
     and coalesce(p_tx ->> 'inAppOwnershipType', '') <> 'FAMILY_SHARED'
     and not exists (select 1 from public.profiles where id::text = p_token and deleted_at is null)
     and exists (select 1 from private.purchase_claims where original_transaction_id = p_original and claimed_at is not null and (user_id is null or user_id = p_user));
$$;
revoke all on function private.purchase_from_gone_account(text, text, text, jsonb, uuid) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.grant_purchase(uuid, text, text, jsonb)'::regprocedure);
  a := 'if token is not null and token <> p_user::text then raise exception ''wrong_account'' using errcode = ''P0001''; end if;';
  if position(a in def) = 0 then raise exception 'grant_purchase changed: token'; end if;
  execute replace(def, a, 'if token is not null and token <> p_user::text
     and not private.purchase_from_gone_account(token, p_original_transaction_id, p_product_id, p_tx, p_user) then
    raise exception ''wrong_account'' using errcode = ''P0001'';
  end if;');
end $$;
