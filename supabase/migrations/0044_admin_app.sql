-- The Admin app: one place for every administrator power. Store prices, offer limits, gift codes, grants to a player,
-- the event rotation, test tools on the administrator's own account and the audit log. Every call here is for
-- administrators only (private.require_admin, the guard of admin_set_price) and every change is written to admin_audit.

-- Gift codes made in the app keep a note, the last four characters of the plain code and who made them, so the list can
-- tell them apart. The plain code itself is never stored.
alter table private.gift_codes add column note text not null default '' check (char_length(note) <= 80);
alter table private.gift_codes add column hint text check (hint ~ '^[A-Z0-9]{4}$');
alter table private.gift_codes add column created_by uuid references auth.users (id) on delete set null;

-- An event set an administrator forced on their own account to test it before its turn. Nobody else sees it.
create table private.admin_event_force (
  user_id uuid primary key references auth.users (id) on delete cascade,
  set_id text not null,
  at timestamptz not null default now()
);
revoke all on private.admin_event_force from public, anon, authenticated;

-- The set the calling administrator forced, when it still exists; null for everyone else.
create or replace function private.forced_event_set() returns text language sql stable security definer set search_path = '' as $$
  select f.set_id from private.admin_event_force f
   where f.user_id = auth.uid() and private.is_admin(f.user_id)
     and exists (select 1 from private.store_event_sets s where s.id = f.set_id);
$$;

-- The set the rotation shows on a day, whatever anyone forced.
create or replace function private.event_set_plain(p_day int) returns text language sql stable security definer set search_path = '' as $$
  select s.id from private.store_event_sets s
   where s.pos = (((private.event_rotation(p_day) % (select count(*) from private.store_event_sets)::int)
                   + (select count(*) from private.store_event_sets)::int) % (select count(*) from private.store_event_sets)::int);
$$;

-- The set on sale: the forced one for an administrator testing it, else the rotation's.
create or replace function private.event_set(p_day int default private.era_day()) returns text language sql stable security definer set search_path = '' as $$
  select coalesce(private.forced_event_set(), private.event_set_plain(p_day));
$$;

-- The event as the app reads it (as 0041). With a forced set the rotation number is moved to one that lands on that set,
-- since the app picks the set from the rotation; the next change stays the real one.
create or replace function private.store_events(p_day int default private.era_day()) returns jsonb language sql stable security definer set search_path = '' as $$
  with n as (select greatest(1, count(*))::int as n from private.store_event_sets),
       f as (select s.pos from private.store_event_sets s where s.id = private.forced_event_set()),
       r as (select private.event_rotation(p_day) as r)
  select jsonb_build_object(
    'rotation', (select case when exists (select 1 from f) then r.r + ((((select f.pos from f) - r.r) % n.n) + n.n) % n.n else r.r end from r, n),
    'forced', exists (select 1 from f),
    'set', private.event_set(p_day),
    'title', (select s.title from private.store_event_sets s where s.id = private.event_set(p_day)),
    'nextDay', private.store_setting('eventEpochDay') + (private.event_rotation(p_day) + 1) * private.store_setting('eventRotationDays'),
    'boxes', coalesce((select jsonb_agg(jsonb_build_object('slot', array_position(array['basic', 'premium', 'elite'], b.tier), 'tier', b.tier,
                                                           'kind', b.kind, 'id', b.id, 'title', initcap(b.tier))
                                        order by array_position(array['basic', 'premium', 'elite'], b.tier))
                         from private.store_event_boxes b where b.set_id = private.event_set(p_day)), '[]'::jsonb));
$$;

-- Midnight UTC at the start of an era day, in seconds since 1970.
create or replace function private.era_day_epoch(p_day int) returns double precision language sql immutable set search_path = '' as $$
  select extract(epoch from ((date '0001-01-01' + (p_day - 1))::timestamp at time zone 'utc'))::double precision;
$$;

-- Every price an administrator can change, with the catalogue price beside the one in force. Items: save slots, today's
-- shelf and any item that has its own administrator price.
create or replace function private.admin_prices() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x.row order by x.sort, x.row ->> 'id'), '[]'::jsonb) from (
    select 1 as sort, jsonb_build_object('kind', 'box', 'id', k.kind, 'catalogue', k.price, 'current', private.box_price(k.kind),
                                         'overridden', private.override_price('box', k.kind) is not null) as row
      from private.store_box_kinds k where k.price > 0
    union all
    select 2, jsonb_build_object('kind', 'bundle', 'id', b.id, 'catalogue', b.price, 'current', private.bundle_price(b.id),
                                 'overridden', private.override_price('bundle', b.id) is not null)
      from private.store_box_bundles b
    union all
    select 3, jsonb_build_object('kind', 'rarity', 'id', r.rarity, 'catalogue', r.price, 'current', private.rarity_price(r.rarity),
                                 'overridden', private.override_price('rarity', r.rarity) is not null)
      from private.store_rarity_prices r
    union all
    select 4, jsonb_build_object('kind', 'item', 'id', c.id,
                                 'catalogue', case when c.kind = 'saveSlot' then c.price
                                                   else coalesce((select r.price from private.store_rarity_prices r where r.rarity = c.rarity), c.price) end,
                                 'current', private.cosmetic_price(c.id),
                                 'overridden', private.override_price('item', c.id) is not null)
      from private.store_cosmetics c
     where c.source in ('store', 'box', 'avatar') and not exists (select 1 from private.store_pass_rewards p where p.reward_id = c.id)
       and ((c.kind = 'saveSlot' and c.source = 'store' and c.price is not null)
            or private.override_price('item', c.id) is not null
            or exists (select 1 from private.store_shelf(private.era_day()) s where s.id = c.id))
    union all
    select 5, jsonb_build_object('kind', 'service', 'id', s.id, 'catalogue', s.price, 'current', private.service_price(s.id),
                                 'overridden', private.override_price('service', s.id) is not null)
      from private.store_services s
  ) x;
$$;

-- Every box bundle and paid money pack, with its purchase limit when it has one.
create or replace function private.admin_offers() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(o.row order by o.row ->> 'kind', o.row ->> 'id'), '[]'::jsonb) from (
    select jsonb_build_object('kind', 'bundle', 'id', b.id, 'price', private.bundle_price(b.id), 'cap', l.cap, 'period', l.period,
                              'featured', coalesce(l.featured, false)) as row
      from private.store_box_bundles b left join private.store_offer_limits l on l.kind = 'bundle' and l.id = b.id
    union all
    select jsonb_build_object('kind', 'money', 'id', m.id, 'price', m.gold, 'cap', l.cap, 'period', l.period, 'featured', coalesce(l.featured, false))
      from private.store_money_packs m left join private.store_offer_limits l on l.kind = 'money' and l.id = m.id
     where not m.free
  ) o;
$$;

-- The rotation now and next, every set, and the set the calling administrator forced.
create or replace function private.admin_events() returns jsonb language sql stable security definer set search_path = '' as $$
  with d as (select private.era_day() as today,
                    private.store_setting('eventEpochDay') + (private.event_rotation(private.era_day()) + 1) * private.store_setting('eventRotationDays') as next)
  select jsonb_build_object(
    'current', private.event_set_plain(d.today),
    'next', private.event_set_plain(d.next),
    'nextAt', private.era_day_epoch(d.next),
    'forced', private.forced_event_set(),
    'sets', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'title', s.title) order by s.pos) from private.store_event_sets s), '[]'::jsonb))
  from d;
$$;

-- Gift codes, newest first, with how often each was used. Never the code itself.
create or replace function private.admin_gifts() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', g.code_id, 'note', g.note, 'hint', g.hint, 'gold', g.gold, 'items', to_jsonb(g.items), 'boxes', g.boxes,
           'uses', g.max_uses, 'used', g.used_count,
           'redeemed', (select count(*) from private.gift_redemptions d where d.code_id = g.code_id),
           'expiresAt', case when g.expires_at is null then null else extract(epoch from g.expires_at)::double precision end,
           'expired', g.expires_at is not null and g.expires_at <= now(),
           'createdAt', extract(epoch from g.created_at)::double precision,
           'by', coalesce(private.display_name(g.created_by), '')) order by g.created_at desc, g.code_id), '[]'::jsonb)
    from (select * from private.gift_codes order by created_at desc limit 200) g;
$$;

-- Everything the Admin app shows, in one answer.
create or replace function public.admin_console() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  return jsonb_build_object('prices', private.admin_prices(), 'offers', private.admin_offers(), 'events', private.admin_events(),
                            'gifts', private.admin_gifts(), 'audit', private.audit_json(null, 50));
end $$;

-- A purchase limit for a box bundle or paid money pack: cap 1 to 1000 per day or week; a null cap removes the limit.
-- The featured bundle keeps a limit: it is the Offers card.
create or replace function public.admin_set_limit(p_kind text, p_id text, p_cap int, p_period text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old private.store_offer_limits;
begin
  if not coalesce(case p_kind
       when 'bundle' then exists (select 1 from private.store_box_bundles b where b.id = p_id)
       when 'money' then exists (select 1 from private.store_money_packs m where m.id = p_id and not m.free)
       else false end, false) then
    raise exception 'unknown_item' using errcode = 'P0001';
  end if;
  select * into old from private.store_offer_limits l where l.kind = p_kind and l.id = p_id for update;
  if p_cap is null then
    if old.featured then raise exception 'featured_offer' using errcode = 'P0001'; end if;
    delete from private.store_offer_limits where kind = p_kind and id = p_id;
  else
    if p_cap < 1 or p_cap > 1000 or p_period is null or p_period not in ('day', 'week') then raise exception 'invalid_value' using errcode = 'P0001'; end if;
    insert into private.store_offer_limits (kind, id, cap, period) values (p_kind, p_id, p_cap, p_period)
      on conflict (kind, id) do update set cap = excluded.cap, period = excluded.period;
  end if;
  perform private.audit(uid, 'offer_limit', p_kind || ':' || p_id,
                        case when old.kind is null then null else jsonb_build_object('cap', old.cap, 'period', old.period) end,
                        case when p_cap is null then null else jsonb_build_object('cap', p_cap, 'period', p_period) end, 'purchase limit changed');
  return jsonb_build_object('ok', true, 'offers', private.admin_offers(), 'state', private.store_state_for(uid));
end $$;

-- A new gift code made on the server: the plain code is in this answer only; the database keeps its salted hash like
-- every other code (0037). p_expiry is the last day it works (UTC), or null for no expiry.
create or replace function public.admin_create_gift(p_gold int, p_items text[], p_boxes jsonb, p_uses int, p_expiry date, p_note text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); alphabet text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; raw bytea; body text := ''; i int := 0;
        b int; v_code text; v_norm text; v_salt text; v_id uuid; v_note text := trim(coalesce(p_note, ''));
begin
  if char_length(v_note) > 80 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if p_expiry is not null and p_expiry < private.utc_today() then raise exception 'invalid_expiry' using errcode = 'P0001'; end if;
  -- Twelve characters from 31 letters and digits; bytes of 248 and above are skipped so every character is equally likely.
  while char_length(body) < 12 loop
    if raw is null or i >= length(raw) then raw := extensions.gen_random_bytes(32); i := 0; end if;
    b := get_byte(raw, i);
    i := i + 1;
    if b < 248 then body := body || substr(alphabet, 1 + b % 31, 1); end if;
  end loop;
  v_code := 'LEDGER-' || substr(body, 1, 4) || '-' || substr(body, 5, 4) || '-' || substr(body, 9, 4);
  v_norm := upper(regexp_replace(v_code, '[^A-Za-z0-9]', '', 'g'));
  v_salt := encode(extensions.gen_random_bytes(16), 'hex');
  perform private.add_gift_codes(array[v_salt || ':' || encode(extensions.digest(v_salt || ':' || v_norm, 'sha256'), 'hex')],
                                 coalesce(p_gold, 0), coalesce(p_items, '{}'::text[]), coalesce(p_boxes, '{}'::jsonb), p_uses, p_expiry);
  select r.id into v_id from private.redeem_codes r where r.kind = 'gift' and r.salt = v_salt;
  update private.gift_codes set note = v_note, hint = right(v_norm, 4), created_by = uid where code_id = v_id;
  perform private.audit(uid, 'gift_created', v_id::text, null,
                        jsonb_build_object('gold', coalesce(p_gold, 0), 'items', to_jsonb(coalesce(p_items, '{}'::text[])), 'boxes', coalesce(p_boxes, '{}'::jsonb),
                                           'uses', p_uses, 'expiry', p_expiry, 'note', v_note), 'gift code made');
  return jsonb_build_object('ok', true, 'id', v_id, 'code', v_code, 'gifts', private.admin_gifts());
end $$;

-- Players by player code (ABC-DEFG), username or name, for a grant.
create or replace function public.admin_find_players(p_query text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); q text := trim(coalesce(p_query, ''));
begin
  if char_length(q) < 2 or char_length(q) > 40 then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'code', p.code, 'name', p.display_name, 'username', p.username)
                                    order by (upper(p.code) = upper(q)) desc, p.display_name)
                     from (select * from public.profiles x
                            where x.deleted_at is null and not x.is_bot
                              and (upper(x.code) = upper(q) or upper(replace(x.code, '-', '')) = upper(replace(q, '-', ''))
                                   or lower(x.username) = lower(q) or x.display_name ilike '%' || replace(replace(q, '%', ''), '_', '') || '%')
                            order by x.display_name limit 20) p), '[]'::jsonb);
end $$;

-- Gold, one cosmetic and/or boxes for a player, with a reason. Cosmetics follow the gift rules: sold or box items only,
-- never a Battle Pass reward.
create or replace function public.admin_grant(p_player uuid, p_gold int, p_item text, p_box text, p_box_count int, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); why text := trim(coalesce(p_reason, '')); p public.profiles; v_gold int := coalesce(p_gold, 0);
        v_item text := nullif(trim(coalesce(p_item, '')), ''); v_box text := nullif(trim(coalesce(p_box, '')), ''); n int := coalesce(p_box_count, 0); got int := 0;
begin
  if char_length(why) < 3 or char_length(why) > 300 then raise exception 'reason_required' using errcode = 'P0001'; end if;
  select * into p from public.profiles x where x.id = p_player and x.deleted_at is null;
  if not found then raise exception 'unknown_player' using errcode = 'P0001'; end if;
  if v_gold < 0 or v_gold > 1000000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if v_box is not null and (n < 1 or n > 100) then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if v_gold = 0 and v_item is null and v_box is null then raise exception 'empty_gift' using errcode = 'P0001'; end if;
  perform private.gift_check(case when v_item is null then '{}'::text[] else array[v_item] end,
                             case when v_box is null then '{}'::jsonb else jsonb_build_object(v_box, n) end);
  perform pg_advisory_xact_lock(hashtext('store:' || p.id::text));
  perform private.store_credit(p.id, v_gold, 'admin_grant', uid::text);
  if v_item is not null then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (p.id, v_item, 'admin') on conflict do nothing;
    get diagnostics got = row_count;
  end if;
  if v_box is not null then perform private.add_boxes(p.id, v_box, n); end if;
  perform private.audit(uid, 'player_grant', p.code, null,
                        jsonb_build_object('player', p.id, 'gold', v_gold, 'item', v_item, 'box', v_box, 'boxes', case when v_box is null then 0 else n end), why);
  return jsonb_build_object('ok', true, 'player', jsonb_build_object('id', p.id, 'code', p.code, 'name', p.display_name),
                            'gold', v_gold, 'item', v_item, 'itemNew', got > 0, 'box', v_box, 'boxes', case when v_box is null then 0 else n end);
end $$;

-- Forces an event set on the administrator's own account (null goes back to the rotation). Other players keep the rotation.
create or replace function public.admin_force_event(p_set text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old text;
begin
  select set_id into old from private.admin_event_force where user_id = uid;
  if p_set is null then
    delete from private.admin_event_force where user_id = uid;
  else
    if not exists (select 1 from private.store_event_sets s where s.id = p_set) then raise exception 'unknown_item' using errcode = 'P0001'; end if;
    insert into private.admin_event_force (user_id, set_id) values (uid, p_set)
      on conflict (user_id) do update set set_id = excluded.set_id, at = now();
  end if;
  perform private.audit(uid, 'event_force', coalesce(p_set, ''), to_jsonb(old), to_jsonb(p_set), 'event set forced on own account');
  return jsonb_build_object('ok', true, 'events', private.admin_events(), 'state', private.store_state_for(uid));
end $$;

-- Test tools on the administrator's own account:
--   gold         adds p_amount gold (1 to 1 000 000)
--   unlock_all   tops the wallet up and grants every current cosmetic again
--   reset_daily  forgets today's mission gold and loot, ads, free money, login day and this period's offer purchases
--   reset_shelf  takes today's shelf items back so they can be bought again
--   level        server level gold counts again from level p_amount (1 to 100); the app sets the save's level
create or replace function public.admin_self(p_action text, p_amount int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); v_today int := private.era_day(); n int := 0;
begin
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  perform private.wallet(uid);
  if p_action = 'gold' then
    if p_amount is null or p_amount < 1 or p_amount > 1000000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
    perform private.store_credit(uid, p_amount, 'admin_gold', '');
    n := p_amount;
  elsif p_action = 'unlock_all' then
    perform private.admin_grant_all(uid);
  elsif p_action = 'reset_daily' then
    delete from public.mission_gold where user_id = uid and day = v_today;
    delete from public.mission_drops where user_id = uid and day = v_today;
    delete from public.ad_claims where user_id = uid and day = v_today;
    delete from public.money_claims where user_id = uid and kind = 'free' and day = v_today;
    delete from public.store_offer_buys b where b.user_id = uid
       and b.period_key = (select private.offer_period_key(l.period) from private.store_offer_limits l where l.kind = b.kind and l.id = b.id);
    update public.gold_wallets set streak_day = v_today - 1 where user_id = uid and streak_day = v_today;
  elsif p_action = 'reset_shelf' then
    delete from public.cosmetic_grants where user_id = uid and cosmetic_id in (select s.id from private.store_shelf(v_today) s);
    get diagnostics n = row_count;
  elsif p_action = 'level' then
    if p_amount is null or p_amount < 1 or p_amount > 100 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
    update public.gold_wallets set level_gold_paid = least(level_gold_paid, p_amount), level_day = 0 where user_id = uid;
    n := p_amount;
  else
    raise exception 'unknown_action' using errcode = 'P0001';
  end if;
  perform private.audit(uid, 'admin_self', p_action, null, jsonb_build_object('amount', n), 'test tool on own account');
  return jsonb_build_object('ok', true, 'action', p_action, 'amount', n, 'state', private.store_state_for(uid));
end $$;

revoke execute on function private.forced_event_set(), private.event_set_plain(int), private.era_day_epoch(int), private.admin_prices(),
  private.admin_offers(), private.admin_events(), private.admin_gifts(), private.event_set(int), private.store_events(int)
  from public, anon, authenticated;
revoke execute on function public.admin_console(), public.admin_set_limit(text, text, int, text),
  public.admin_create_gift(int, text[], jsonb, int, date, text), public.admin_find_players(text),
  public.admin_grant(uuid, int, text, text, int, text), public.admin_force_event(text), public.admin_self(text, int)
  from public, anon;
grant execute on function public.admin_console(), public.admin_set_limit(text, text, int, text),
  public.admin_create_gift(int, text[], jsonb, int, date, text), public.admin_find_players(text),
  public.admin_grant(uuid, int, text, text, int, text), public.admin_force_event(text), public.admin_self(text, int)
  to authenticated;
