create function private.cabinet_held(uid uuid, p_source text, p_acquired timestamptz) returns boolean language sql stable security definer set search_path = '' as $$
  select p_source in ('box', 'pass') and exists (
    select 1 from public.store_transactions t
     where t.user_id = uid and t.revoked_at is null and (t.gold > 0 or t.box_count > 0) and t.granted_at <= p_acquired
    having max(t.granted_at) + make_interval(days => private.pm_num('look.hold_days')::int) > now());
$$;

create function private.bought_money_held(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(private.claim_value(c)), 0) from public.money_claims c
   where c.user_id = uid and c.kind = 'pack' and c.created_at > now() - make_interval(days => private.pm_num('look.hold_days')::int)
     and exists (select 1 from public.store_transactions t where t.user_id = uid and t.revoked_at is null and (t.gold > 0 or t.box_count > 0)
          and t.granted_at <= c.created_at and t.granted_at > c.created_at - make_interval(days => private.pm_num('look.hold_days')::int));
$$;
revoke all on function private.cabinet_held(uuid, text, timestamptz), private.bought_money_held(uuid) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.send_friend_gift(uuid, text, integer)'::regprocedure);
  a := 'delete from public.store_cabinet k';
  if position(a in def) = 0 then raise exception 'send_friend_gift changed'; end if;
  execute replace(def, a, 'if exists (select 1 from public.store_cabinet h where h.user_id = uid and h.def_id = p_def_id and h.serial = p_serial and private.cabinet_held(uid, h.source, h.acquired_at)) then
    raise exception ''item_held'' using errcode = ''P0001'';
  end if;
  ' || a);

  def := pg_get_functiondef('public.list_auction(text, integer, bigint, bigint, bigint, integer, text)'::regprocedure);
  a := 'if (select count(*) from public.auctions where seller_id = uid and status = ''live'') >= 10';
  if position(a in def) = 0 then raise exception 'list_auction changed'; end if;
  execute replace(def, a, 'if private.cabinet_held(uid, k.source, k.acquired_at) then raise exception ''item_held'' using errcode = ''P0001''; end if;
  ' || a);

  def := pg_get_functiondef('private.auction_cash_check(uuid, uuid, bigint, bigint)'::regprocedure);
  a := 'usable := private.wallet_in(uid, ''NOK'');';
  if position(a in def) = 0 then raise exception 'auction_cash_check changed'; end if;
  execute replace(def, a, 'usable := private.wallet_in(uid, ''NOK'') - private.bought_money_held(uid);');
end $$;
