CREATE OR REPLACE FUNCTION public.city_lease(p_key uuid, p_place text, p_company_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; done jsonb; args jsonb := jsonb_build_object('place', p_place, 'company', p_company_key);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'lease', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  if p.role not in ('home', 'public') then perform private.sealed_guard(p.id); end if;
  if p.role not in ('home', 'public') and private.sealed_place(uid, p) and not exists (select 1 from public.companies_public c join public.city_trades t on t.trade = private.city_trade_id(c.trade)
        where c.owner_id = uid and c.company_key = p_company_key and t.use = any (p.uses)) then
    raise exception 'sealed_bids' using errcode = 'P0001';
  end if;
  h := private.city_take_lease(uid, p, p_company_key);
  perform private.city_taken_more(p.country_code, p.city_id, p.area);
  return private.city_remember(uid, p_key, 'lease', args, private.city_hold_json(h) || jsonb_build_object('charged', h.deposit + h.monthly_rent));
end $function$;
