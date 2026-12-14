create or replace function public.redeem_code(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare dev text; uid uuid := private.require_player(); norm text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
        c private.redeem_codes; g private.gift_codes; v_gold int; i text; b record; got int; v_new text[] := '{}'; v_reward jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  delete from private.redeem_attempts where user_id = uid and at < now() - interval '1 day';
  if (select count(*) from private.redeem_attempts where user_id = uid and at > now() - interval '1 hour') >= private.store_extra('codeTriesPerHour') then
    return jsonb_build_object('ok', false, 'reason', 'locked');
  end if;
  dev := (select l.device_id from public.device_leases l where l.user_id = uid);
  if dev is not null and (select count(*) from private.redeem_attempts t where t.device_id = dev and t.at > now() - interval '1 hour') >= private.store_extra('codeTriesPerHour') then
    return jsonb_build_object('ok', false, 'reason', 'locked');
  end if;
  insert into private.redeem_attempts (user_id, device_id) values (uid, dev);
  if char_length(norm) not between 12 and 64 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select * into c from private.redeem_codes r
   where r.kind = 'gift' and r.code_hash = encode(extensions.digest(r.salt || ':' || norm, 'sha256'), 'hex')
   limit 1;
  if not found then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select * into g from private.gift_codes x where x.code_id = c.id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if exists (select 1 from private.gift_redemptions d where d.code_id = c.id and d.user_id = uid) then
    return jsonb_build_object('ok', false, 'kind', 'gift', 'reason', 'gift_used');
  end if;
  if g.expires_at is not null and g.expires_at <= now() then return jsonb_build_object('ok', false, 'kind', 'gift', 'reason', 'expired'); end if;
  if g.used_count >= g.max_uses then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform private.gift_check(g.items, g.boxes);
  if g.gold = 0 and g.boxes = '{}'::jsonb and not exists (
       select 1 from unnest(g.items) x where not exists (select 1 from public.cosmetic_grants k where k.user_id = uid and k.cosmetic_id = x)) then
    return jsonb_build_object('ok', false, 'kind', 'gift', 'reason', 'owned');
  end if;
  insert into private.gift_redemptions (code_id, user_id) values (c.id, uid);
  update private.gift_codes set used_count = used_count + 1 where code_id = c.id;
  v_gold := g.gold;
  perform private.store_credit(uid, v_gold, 'gift_code', c.id::text);
  foreach i in array g.items loop
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, i, 'gift') on conflict do nothing;
    get diagnostics got = row_count;
    if got > 0 then v_new := v_new || i; end if;
  end loop;
  for b in select key, (value::text)::int as n from jsonb_each(g.boxes) loop
    perform private.add_boxes(uid, b.key, b.n);
  end loop;
  v_reward := jsonb_build_object('gold', v_gold, 'items', to_jsonb(v_new), 'boxes', g.boxes);
  perform private.refresh_supporter(uid);
  return jsonb_build_object('ok', true, 'kind', 'gift', 'reason', 'granted', 'gold', v_gold, 'reward', v_reward, 'state', private.store_state_for(uid));
end $$;

revoke execute on function public.redeem_code(text) from public, anon;
grant execute on function public.redeem_code(text) to authenticated;
