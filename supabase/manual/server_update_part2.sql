create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);
do $run0079$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0079') then
    execute $mig0079$
drop function public.read_leaderboards(int);

create function public.read_leaderboards(p_scope text default 'global', p_limit int default 300) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[];
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week, e.net_worth, e.trading_result
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result))
      from (select * from a union select * from b) x), '[]'::jsonb);
end $$;

revoke execute on function public.read_leaderboards(text, int) from public, anon;
grant execute on function public.read_leaderboards(text, int) to authenticated;

create or replace function private.chat_members(p_thread text) returns uuid[] language plpgsql stable security definer set search_path = '' as $$
declare k text := split_part(p_thread, ':', 1); r uuid[]; d uuid;
begin
  if k = 'friend' and p_thread ~ '^friend:[0-9a-f-]{36}:[0-9a-f-]{36}$' then
    r := array[split_part(p_thread, ':', 2)::uuid, split_part(p_thread, ':', 3)::uuid];
    if r[1] >= r[2] or not private.are_friends(r[1], r[2]) or private.is_blocked_between(r[1], r[2]) then return '{}'; end if;
    return r;
  elsif k = 'deal' and p_thread ~ '^deal:[0-9a-f-]{36}$' then
    d := split_part(p_thread, ':', 2)::uuid;
    select array[o.buyer_id, o.seller_id] into r from public.market_offers o where o.id = d;
    if r is null then
      select array[o.buyer_id, l.owner_id] into r from public.company_offers o join public.company_listings l on l.id = o.listing_id where o.id = d;
    end if;
    if r is null then
      select array[q.buyer_id, q.seller_id] into r from public.desk_requests q where q.id = d;
    end if;
    return coalesce(r, '{}');
  elsif k = 'venture' and p_thread ~ '^venture:[0-9a-f-]{36}$' then
    select coalesce(array_agg(member_id), '{}') into r from public.venture_partners where venture_id = split_part(p_thread, ':', 2)::uuid;
    return r;
  end if;
  return '{}';
end $$;

create function private.deal_post(p_deal uuid, p_sender uuid, p_other uuid, p_kind text, p_body text, p_data jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.chat_messages (thread, sender_id, kind, body, data) values ('deal:' || p_deal::text, p_sender, p_kind, left(p_body, 200), p_data);
  perform private.pulse('u:' || p_other::text, 'chat', 'deal:' || p_deal::text);
end $$;

create function private.deal_money(p_amount numeric) returns text language sql immutable as $$
  select trim(to_char(p_amount, 'FM999G999G999G999G990D00')) $$;

create function private.company_offer_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; stake boolean; line text; decision text;
begin
  select * into l from public.company_listings where id = new.listing_id;
  if not found then return new; end if;
  stake := l.share < 1;
  line := case when stake then 'Stake bid' else 'Company bid' end;
  if tg_op = 'INSERT' then
    perform private.deal_post(new.id, new.buyer_id, l.owner_id, 'offer', l.company_name,
      jsonb_build_object('line', line, 'amount', new.price, 'currency', l.currency, 'unit', '',
        'details', jsonb_build_array(jsonb_build_object('label', 'Company', 'value', l.company_name),
                                     jsonb_build_object('label', 'Stake', 'value', round(l.share * 100)::text || '%'),
                                     jsonb_build_object('label', 'Asking', 'value', private.deal_money(l.ask)))));
  elsif new.status <> old.status and new.status in ('accepted', 'declined', 'expired') then
    decision := case new.status when 'accepted' then 'signed' else 'declined' end;
    perform private.deal_post(new.id, l.owner_id, new.buyer_id, 'system',
      case new.status when 'accepted' then 'Accepted' when 'declined' then 'Declined' else 'Expired' end, jsonb_build_object('decision', decision));
  end if;
  return new;
end $$;

create trigger company_offers_chat after insert or update of status on public.company_offers
  for each row execute function private.company_offer_chat();

create function private.desk_request_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare line text; unit text; amount numeric; details jsonb; decision text;
begin
  if tg_op = 'INSERT' then
    if new.kind = 'supply' then
      line := 'Supply offer'; unit := 'each'; amount := new.price;
      details := jsonb_build_array(jsonb_build_object('label', 'Product', 'value', new.product),
                                   jsonb_build_object('label', 'Per week', 'value', new.quantity::text || ' units'),
                                   jsonb_build_object('label', 'Length', 'value', new.weeks::text || ' weeks'),
                                   jsonb_build_object('label', 'Weekly total', 'value', private.deal_money(new.price * new.quantity)));
    elsif new.kind = 'volume' then
      line := 'Weekly contract'; unit := 'units a week'; amount := new.units;
      details := jsonb_build_array(jsonb_build_object('label', 'Length', 'value', new.weeks::text || ' weeks'),
                                   jsonb_build_object('label', 'Price change', 'value', round(new.discount * 100)::text || '%'),
                                   jsonb_build_object('label', 'Pays after', 'value', new.pay_weeks::text || ' weeks'));
    else
      line := 'Key account'; unit := '% of sales'; amount := round(new.share * 100);
      details := jsonb_build_array(jsonb_build_object('label', 'Trade', 'value', new.trade));
    end if;
    perform private.deal_post(new.id, new.buyer_id, new.seller_id, 'offer', new.buyer_name,
      jsonb_build_object('line', line, 'amount', amount, 'currency', coalesce(new.currency, ''), 'unit', unit, 'details', details));
  elsif new.status <> old.status and new.status = 'countered' and new.counter_price is not null then
    perform private.deal_post(new.id, new.seller_id, new.buyer_id, 'offer', 'Counter offer',
      jsonb_build_object('line', 'Counter offer', 'amount', new.counter_price, 'currency', coalesce(new.currency, ''), 'unit', 'each', 'details', '[]'::jsonb, 'decision', 'countered'));
  elsif new.status <> old.status and new.status in ('accepted', 'declined', 'expired') then
    decision := case new.status when 'accepted' then 'signed' else 'declined' end;
    perform private.deal_post(new.id, new.seller_id, new.buyer_id, 'system',
      case new.status when 'accepted' then 'Accepted' when 'declined' then 'Declined' else 'Expired' end, jsonb_build_object('decision', decision));
  end if;
  return new;
end $$;

create trigger desk_requests_chat after insert or update of status on public.desk_requests
  for each row execute function private.desk_request_chat();

revoke execute on function private.deal_post(uuid, uuid, uuid, text, text, jsonb), private.deal_money(numeric),
  private.company_offer_chat(), private.desk_request_chat() from public, anon, authenticated;

$mig0079$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0079', 'board_scopes');
    raise notice 'applied 0079';
  else
    raise notice 'already applied 0079';
  end if;
end $run0079$;

do $run0080$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0080') then
    execute $mig0080$
create table public.pass_season_xp (
  user_id uuid not null references public.profiles (id) on delete cascade,
  season int not null,
  xp int not null check (xp between 0 and 7000),
  updated_at timestamptz not null default now(),
  primary key (user_id, season)
);
alter table public.pass_season_xp enable row level security;
revoke all on public.pass_season_xp from anon, authenticated;

create or replace function private.level_xp_ceiling(p_level int) returns int language sql immutable set search_path = '' as $$
  select case when p_level >= 100 then 7000 else 25 * (p_level + 1) * p_level - 1 end;
$$;

drop function if exists private.pass_tier_ceiling(uuid, int);

create or replace function private.pass_tier_ceiling(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(7000, greatest(0, coalesce(p_reported, 0))); kept int; xp int;
begin
  if private.is_admin(uid) then return 50; end if;
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) > 1 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  xp := coalesce(kept, 0) + coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0) * 140;
  return least(50, xp / 140);
end $$;

drop function if exists public.claim_pass_tier(int, text, int);

create function public.claim_pass_tier(p_season int, p_track text, p_tier int, p_season_xp int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v_season int := private.current_season(); rw private.store_pass_rewards; got int;
        done text[] := '{}'; item jsonb; s int; rar text;
begin
  perform private.require_free(uid, 'gold');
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
  if rw.kind = 'gold' then
    perform private.store_credit(uid, rw.amount, 'pass', v_season || p_track || p_tier);
  elsif rw.kind = 'box' then
    perform private.add_boxes(uid, 'free', rw.amount);
  elsif rw.kind in ('profileCard', 'companyCard', 'artifact') then
    select rarity into rar from private.store_items where id = rw.reward_id;
    s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
    done := private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
    item := jsonb_build_object('defID', rw.reward_id, 'serial', s);
  elsif rw.kind <> 'xp' then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
  end if;
  return jsonb_build_object('reward', jsonb_build_object('id', rw.reward_id, 'kind', rw.kind, 'amount', rw.amount, 'item', item),
                            'completed', to_jsonb(done), 'state', private.store_state_for(uid));
end $$;

revoke execute on function public.claim_pass_tier(int, text, int, int) from public, anon;
grant execute on function public.claim_pass_tier(int, text, int, int) to authenticated;

$mig0080$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0080', 'season_claims');
    raise notice 'applied 0080';
  else
    raise notice 'already applied 0080';
  end if;
end $run0080$;

do $run0081$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0081') then
    execute $mig0081$
-- store catalog begin (generated by supabase/tools/store_catalog.py; do not edit by hand)
truncate private.store_box_kinds, private.store_box_rows, private.store_box_bundles, private.store_items, private.store_collections,
  private.store_cosmetics, private.store_seasons, private.store_pass_rewards, private.store_level_rewards, private.store_level_cards, private.store_retired,
  private.store_gold_products, private.store_money_packs, private.store_services, private.store_rarity_prices,
  private.store_event_sets, private.store_event_boxes, private.store_event_items;
insert into private.store_box_kinds (kind, price, card_pack) values
  ('free', 0, false),
  ('cabinet', 25, false),
  ('grand', 75, false),
  ('elite', 200, false),
  ('cardBasic', 15, true),
  ('cardPremium', 50, true),
  ('cardElite', 150, true),
  ('eventBasic', 40, false),
  ('eventPremium', 110, false),
  ('eventElite', 260, false);

insert into private.store_box_rows (kind, pos, rarity, prize, amount, weight) values
  ('free', 1, 'common', 'gold', 1, 3000),
  ('free', 2, 'common', 'money', 1000, 50),
  ('free', 3, 'common', 'artifact', 0, 3450),
  ('free', 4, 'common', 'cosmetic', 0, 1500),
  ('free', 5, 'rare', 'gold', 2, 500),
  ('free', 6, 'rare', 'money', 5000, 30),
  ('free', 7, 'rare', 'artifact', 0, 800),
  ('free', 8, 'rare', 'cosmetic', 0, 370),
  ('free', 9, 'epic', 'artifact', 0, 150),
  ('free', 10, 'epic', 'cosmetic', 0, 100),
  ('free', 11, 'legendary', 'artifact', 0, 30),
  ('free', 12, 'legendary', 'cosmetic', 0, 20),
  ('cabinet', 1, 'common', 'gold', 5, 1400),
  ('cabinet', 2, 'common', 'artifact', 0, 2800),
  ('cabinet', 3, 'common', 'cosmetic', 0, 2800),
  ('cabinet', 4, 'rare', 'money', 1000, 200),
  ('cabinet', 5, 'rare', 'gold', 8, 400),
  ('cabinet', 6, 'rare', 'artifact', 0, 900),
  ('cabinet', 7, 'rare', 'cosmetic', 0, 800),
  ('cabinet', 8, 'epic', 'artifact', 0, 200),
  ('cabinet', 9, 'epic', 'cosmetic', 0, 350),
  ('cabinet', 10, 'legendary', 'artifact', 0, 20),
  ('cabinet', 11, 'legendary', 'cosmetic', 0, 130),
  ('grand', 1, 'common', 'gold', 6, 500),
  ('grand', 2, 'common', 'artifact', 0, 2500),
  ('grand', 3, 'common', 'cosmetic', 0, 1500),
  ('grand', 4, 'rare', 'money', 2000, 200),
  ('grand', 5, 'rare', 'gold', 12, 400),
  ('grand', 6, 'rare', 'artifact', 0, 1900),
  ('grand', 7, 'rare', 'cosmetic', 0, 1300),
  ('grand', 8, 'epic', 'artifact', 0, 700),
  ('grand', 9, 'epic', 'cosmetic', 0, 600),
  ('grand', 10, 'legendary', 'artifact', 0, 100),
  ('grand', 11, 'legendary', 'cosmetic', 0, 300),
  ('elite', 1, 'common', 'gold', 10, 300),
  ('elite', 2, 'common', 'cosmetic', 0, 700),
  ('elite', 3, 'rare', 'money', 5000, 200),
  ('elite', 4, 'rare', 'gold', 20, 400),
  ('elite', 5, 'rare', 'artifact', 0, 1400),
  ('elite', 6, 'rare', 'cosmetic', 0, 2000),
  ('elite', 7, 'epic', 'artifact', 0, 1200),
  ('elite', 8, 'epic', 'cosmetic', 0, 2300),
  ('elite', 9, 'legendary', 'artifact', 0, 300),
  ('elite', 10, 'legendary', 'cosmetic', 0, 1200),
  ('cardBasic', 1, 'common', 'profileCard', 0, 3650),
  ('cardBasic', 2, 'common', 'companyCard', 0, 3650),
  ('cardBasic', 3, 'rare', 'profileCard', 0, 1100),
  ('cardBasic', 4, 'rare', 'companyCard', 0, 1100),
  ('cardBasic', 5, 'epic', 'profileCard', 0, 200),
  ('cardBasic', 6, 'epic', 'companyCard', 0, 200),
  ('cardBasic', 7, 'legendary', 'profileCard', 0, 50),
  ('cardBasic', 8, 'legendary', 'companyCard', 0, 50),
  ('cardPremium', 1, 'common', 'profileCard', 0, 1800),
  ('cardPremium', 2, 'common', 'companyCard', 0, 1800),
  ('cardPremium', 3, 'rare', 'profileCard', 0, 1800),
  ('cardPremium', 4, 'rare', 'companyCard', 0, 1800),
  ('cardPremium', 5, 'epic', 'profileCard', 0, 1000),
  ('cardPremium', 6, 'epic', 'companyCard', 0, 1000),
  ('cardPremium', 7, 'legendary', 'profileCard', 0, 400),
  ('cardPremium', 8, 'legendary', 'companyCard', 0, 400),
  ('cardElite', 1, 'common', 'profileCard', 0, 500),
  ('cardElite', 2, 'common', 'companyCard', 0, 500),
  ('cardElite', 3, 'rare', 'profileCard', 0, 1700),
  ('cardElite', 4, 'rare', 'companyCard', 0, 1700),
  ('cardElite', 5, 'epic', 'profileCard', 0, 1600),
  ('cardElite', 6, 'epic', 'companyCard', 0, 1600),
  ('cardElite', 7, 'legendary', 'profileCard', 0, 1200),
  ('cardElite', 8, 'legendary', 'companyCard', 0, 1200),
  ('eventBasic', 1, 'common', 'gold', 5, 1400),
  ('eventBasic', 2, 'common', 'cosmetic', 0, 5600),
  ('eventBasic', 3, 'rare', 'money', 1000, 200),
  ('eventBasic', 4, 'rare', 'gold', 8, 400),
  ('eventBasic', 5, 'rare', 'cosmetic', 0, 1700),
  ('eventBasic', 6, 'epic', 'cosmetic', 0, 700),
  ('eventPremium', 1, 'common', 'gold', 6, 500),
  ('eventPremium', 2, 'common', 'cosmetic', 0, 4000),
  ('eventPremium', 3, 'rare', 'money', 2000, 200),
  ('eventPremium', 4, 'rare', 'gold', 12, 400),
  ('eventPremium', 5, 'rare', 'cosmetic', 0, 3200),
  ('eventPremium', 6, 'epic', 'cosmetic', 0, 1300),
  ('eventPremium', 7, 'legendary', 'cosmetic', 0, 400),
  ('eventElite', 1, 'common', 'gold', 10, 300),
  ('eventElite', 2, 'common', 'cosmetic', 0, 700),
  ('eventElite', 3, 'rare', 'money', 5000, 200),
  ('eventElite', 4, 'rare', 'gold', 20, 400),
  ('eventElite', 5, 'rare', 'cosmetic', 0, 3400),
  ('eventElite', 6, 'epic', 'cosmetic', 0, 3500),
  ('eventElite', 7, 'legendary', 'cosmetic', 0, 1500);

insert into private.store_box_bundles (id, kind, count, price) values
  ('cabinetx5', 'cabinet', 5, 110),
  ('cabinetx10', 'cabinet', 10, 200),
  ('grandx3', 'grand', 3, 200),
  ('elitex3', 'elite', 3, 540);

insert into private.store_rarity_prices (rarity, price) values
  ('common', 20),
  ('rare', 60),
  ('epic', 260),
  ('legendary', 600);

insert into private.store_items (id, kind, rarity, collection, theme, bound) values
  ('abacus', 'artifact', 'common', 'counting', 'classic', false),
  ('scales', 'artifact', 'rare', 'counting', 'classic', false),
  ('strongbox', 'artifact', 'epic', 'counting', 'classic', false),
  ('seal', 'artifact', 'legendary', 'counting', 'classic', false),
  ('rope', 'artifact', 'common', 'harbour', 'classic', false),
  ('lantern', 'artifact', 'rare', 'harbour', 'classic', false),
  ('chart', 'artifact', 'epic', 'harbour', 'classic', false),
  ('compass', 'artifact', 'legendary', 'harbour', 'classic', false),
  ('token', 'artifact', 'common', 'market', 'classic', false),
  ('banner', 'artifact', 'rare', 'market', 'classic', false),
  ('bell', 'artifact', 'epic', 'market', 'classic', false),
  ('weights', 'artifact', 'legendary', 'market', 'classic', false),
  ('stamp', 'artifact', 'common', 'archive', 'classic', false),
  ('map', 'artifact', 'rare', 'archive', 'classic', false),
  ('scroll', 'artifact', 'epic', 'archive', 'classic', false),
  ('charter', 'artifact', 'legendary', 'archive', 'classic', false),
  ('spring.egg', 'artifact', 'common', 'spring', 'spring', false),
  ('spring.blossom', 'artifact', 'rare', 'spring', 'spring', false),
  ('spring.hare', 'artifact', 'epic', 'spring', 'spring', false),
  ('spring.jewel', 'artifact', 'legendary', 'spring', 'spring', false),
  ('card.p.slate', 'profileCard', 'common', null, 'classic', false),
  ('card.p.olive', 'profileCard', 'common', null, 'classic', false),
  ('card.p.clay', 'profileCard', 'common', null, 'classic', false),
  ('card.p.ink', 'profileCard', 'common', null, 'classic', false),
  ('card.p.twilight', 'profileCard', 'rare', null, 'classic', false),
  ('card.p.harbour', 'profileCard', 'rare', null, 'classic', false),
  ('card.p.ember', 'profileCard', 'rare', null, 'founder', false),
  ('card.p.glass', 'profileCard', 'epic', null, 'classic', false),
  ('card.p.gilt', 'profileCard', 'epic', null, 'founder', false),
  ('card.p.aurora', 'profileCard', 'legendary', null, 'founder', false),
  ('card.p.flare', 'profileCard', 'legendary', null, 'classic', false),
  ('card.p.tide', 'profileCard', 'legendary', null, 'classic', false),
  ('card.c.navy', 'companyCard', 'common', null, 'classic', false),
  ('card.c.forest', 'companyCard', 'common', null, 'classic', false),
  ('card.c.burgundy', 'companyCard', 'common', null, 'founder', false),
  ('card.c.charcoal', 'companyCard', 'common', null, 'classic', false),
  ('card.c.brass', 'companyCard', 'rare', null, 'founder', false),
  ('card.c.teal', 'companyCard', 'rare', null, 'classic', false),
  ('card.c.copper', 'companyCard', 'rare', null, 'founder', false),
  ('card.c.silver', 'companyCard', 'epic', null, 'founder', false),
  ('card.c.violet', 'companyCard', 'epic', null, 'classic', false),
  ('card.c.standard', 'companyCard', 'legendary', null, 'classic', false),
  ('card.c.skyline', 'companyCard', 'legendary', null, 'classic', false),
  ('card.c.diamond', 'companyCard', 'legendary', null, 'classic', false),
  ('card.p.meadow', 'profileCard', 'common', null, 'spring', false),
  ('card.p.blossom', 'profileCard', 'rare', null, 'spring', false),
  ('card.p.pastel', 'profileCard', 'epic', null, 'spring', false),
  ('card.p.dawn', 'profileCard', 'legendary', null, 'spring', false),
  ('card.c.hare', 'companyCard', 'common', null, 'spring', false),
  ('card.c.regatta', 'companyCard', 'rare', null, 'spring', false),
  ('card.c.roadster', 'companyCard', 'epic', null, 'spring', false),
  ('card.c.yacht', 'companyCard', 'legendary', null, 'spring', false);

insert into private.store_level_cards (level, card_id) values
  (2, 'card.p.slate'),
  (4, 'card.c.navy'),
  (6, 'card.p.olive'),
  (9, 'card.c.forest'),
  (12, 'card.p.harbour'),
  (16, 'card.c.teal');

insert into private.store_collections (id, reward_id, theme) values
  ('counting', 'gold.coll.counting.backdrop', 'classic'),
  ('harbour', 'gold.coll.harbour', 'classic'),
  ('market', 'gold.coll.market', 'classic'),
  ('archive', 'gold.coll.archive', 'classic'),
  ('spring', 'gold.coll.spring', 'spring');

insert into private.store_cosmetics (id, kind, rarity, source, price, theme, bound, backdrop_use) values
  ('outfit.shirt', 'outfit', 'common', 'free', null, 'classic', false, null),
  ('outfit.polo', 'outfit', 'common', 'free', null, 'classic', false, null),
  ('outfit.hoodie', 'outfit', 'common', 'mission', null, 'classic', true, null),
  ('outfit.blazer', 'outfit', 'common', 'mission', null, 'classic', true, null),
  ('outfit.intern', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.clerk', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.sales', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.suit', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.courier', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.manager', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.whites', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.turtleneck', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.trench', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.vest', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.pinstripe', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.tux', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.camel', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.threepiece', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.bomber', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.velvet', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.mandarin', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.cashmere', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.opera', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.brocade', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.whitetux', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.goldthread', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.tailcoat', 'outfit', 'legendary', 'level', null, 'classic', true, null),
  ('outfit.rank.shopkeeper', 'outfit', 'common', 'rank', null, 'classic', true, null),
  ('outfit.rank.trader', 'outfit', 'common', 'rank', null, 'classic', true, null),
  ('outfit.rank.merchant', 'outfit', 'rare', 'rank', null, 'classic', true, null),
  ('outfit.rank.entrepreneur', 'outfit', 'rare', 'rank', null, 'classic', true, null),
  ('outfit.rank.executive', 'outfit', 'rare', 'rank', null, 'classic', true, null),
  ('outfit.rank.magnate', 'outfit', 'epic', 'rank', null, 'classic', true, null),
  ('outfit.rank.mogul', 'outfit', 'epic', 'rank', null, 'classic', true, null),
  ('outfit.rank.tycoon', 'outfit', 'legendary', 'rank', null, 'classic', true, null),
  ('outfit.goal.regulars', 'outfit', 'common', 'goal', null, 'classic', true, null),
  ('outfit.goal.coinvest', 'outfit', 'common', 'goal', null, 'classic', true, null),
  ('outfit.goal.laurelcoat', 'outfit', 'rare', 'goal', null, 'classic', true, null),
  ('outfit.goal.trophyblazer', 'outfit', 'rare', 'goal', null, 'classic', true, null),
  ('outfit.goal.bannercardigan', 'outfit', 'rare', 'goal', null, 'classic', true, null),
  ('outfit.goal.diamondjacket', 'outfit', 'epic', 'goal', null, 'classic', true, null),
  ('outfit.goal.crowncollar', 'outfit', 'epic', 'goal', null, 'classic', true, null),
  ('outfit.goal.skylinesuit', 'outfit', 'epic', 'goal', null, 'classic', true, null),
  ('outfit.goal.bellsleeve', 'outfit', 'common', 'goal', null, 'classic', true, null),
  ('outfit.goal.sealedlapel', 'outfit', 'rare', 'goal', null, 'classic', true, null),
  ('outfit.goal.crestblazer', 'outfit', 'epic', 'goal', null, 'classic', true, null),
  ('outfit.charcoal', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.greyflannel', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.linensuit', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.navypin', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.camelcoat', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.redpower', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.boardroom', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.chalkstripe', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.denim', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.bomberjk', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.cableknit', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.trackjk', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.flannel', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.leather', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.smoking', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.kimono', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.evening', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.minkcoat', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.lame', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.diamondtux', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.captain', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.aviator', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.baker', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.safari', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.labcoat', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.pirate', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.racing', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.astronaut', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.parka', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.tweed', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.sunlinen', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.rainmac', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.skijacket', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.holiday', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('face.100', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.101', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.102', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.103', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.104', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.105', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.106', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.107', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.108', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.109', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.110', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.111', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.112', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.113', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.114', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.115', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.116', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.117', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.118', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.119', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.120', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.121', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.122', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.123', 'face', 'common', 'free', null, 'classic', false, null),
  ('hair.short', 'hair', 'common', 'free', null, 'classic', false, null),
  ('hair.side', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.buzz', 'hair', 'common', 'free', null, 'classic', false, null),
  ('hair.long', 'hair', 'common', 'free', null, 'classic', false, null),
  ('hair.bun', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.curly', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.tail', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.bald', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.pompadour', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.bob', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.braids', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.waves', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.afro', 'hair', 'rare', 'store', 60, 'classic', true, null),
  ('hair.undercut', 'hair', 'rare', 'store', 60, 'classic', true, null),
  ('hair.topknot', 'hair', 'rare', 'store', 60, 'classic', true, null),
  ('hair.pixie', 'hair', 'epic', 'store', 260, 'classic', true, null),
  ('hair.slicked', 'hair', 'epic', 'store', 260, 'classic', true, null),
  ('hair.mohawk', 'hair', 'legendary', 'box', null, 'classic', false, null),
  ('skin.fair', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.light', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.olive', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.tan', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.brown', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.deep', 'skin', 'common', 'free', null, 'classic', false, null),
  ('gold.backdrop.fog', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.slate', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.sandstone', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.pine', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.harbourdusk', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.brickloft', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.paperwhite', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.cafeterrace', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.greenhouse', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.plum', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.citynight', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.library', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.desert', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.rainwindow', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.snowpeaks', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.marketsquare', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.lighthouse', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.orchardrow', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.aurora', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.marbleatrium', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.skyline', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.rooftopdusk', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.vaultdoor', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.cherrygarden', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.goldhall', 'backdrop', 'legendary', 'box', null, 'classic', false, 'company'),
  ('gold.backdrop.nebula', 'backdrop', 'legendary', 'box', null, 'classic', false, 'profile'),
  ('gold.backdrop.opera', 'backdrop', 'legendary', 'box', null, 'classic', false, 'company'),
  ('gold.backdrop.crystalcave', 'backdrop', 'legendary', 'box', null, 'classic', false, 'profile'),
  ('gold.coll.harbour', 'backdrop', 'epic', 'collection', null, 'harbour', false, 'profile'),
  ('gold.coll.spring', 'backdrop', 'epic', 'collection', null, 'spring', false, 'profile'),
  ('gold.coll.counting.backdrop', 'backdrop', 'epic', 'collection', null, 'classic', false, 'company'),
  ('gold.flair.laurel', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.spark', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.pennant', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.ember', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.crown', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.laurelgold', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.comet', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.ink', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.signet', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.coinrain', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.sun', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.diamond', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.phoenix', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.dragon', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.aurora', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.galaxy', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.vault', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.hallofame', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.plus', 'richListFlair', 'rare', 'plan', null, 'classic', true, null),
  ('gold.flair.founder', 'richListFlair', 'legendary', 'plan', null, 'classic', true, null),
  ('gold.coll.archive', 'richListFlair', 'epic', 'collection', null, 'archive', false, null),
  ('gold.trade.pewter', 'tradePlate', 'common', 'store', 20, 'classic', true, null),
  ('gold.trade.rose', 'tradePlate', 'epic', 'store', 260, 'classic', true, null),
  ('gold.coll.market', 'tradePlate', 'epic', 'collection', null, 'market', false, null),
  ('gold.slot.1', 'saveSlot', 'common', 'store', 75, 'classic', true, null),
  ('gold.slot.2', 'saveSlot', 'common', 'store', 120, 'classic', true, null),
  ('gold.slot.3', 'saveSlot', 'common', 'store', 175, 'classic', true, null),
  ('outfit.oxford', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.chinos', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.fleecevest', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.windbreaker', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.herringbone', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.pilotjk', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.cord', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.peacoat', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.fieldcoat', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.silkwrap', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.dinnerrose', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.cavalry', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.houndstooth', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.emeraldvelvet', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.neonsuit', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.gildedmail', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.holotrench', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.smokecape', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.sunburst', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('gold.backdrop.bookshelf', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.terrace', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.concrete', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.yachtdeck', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.tradingfloor', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.vineyardhills', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.rooftopgarden', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.operafoyer', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.glasslobby', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.marinasunset', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.neonstreet', 'backdrop', 'legendary', 'box', null, 'classic', false, 'company'),
  ('gold.backdrop.observatory', 'backdrop', 'legendary', 'box', null, 'classic', false, 'profile'),
  ('gold.flair.quill', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.bull', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.ticker', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.monocle', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.lightning', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.neonhalo', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.smokering', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('face.0', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.1', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.2', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.3', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.4', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.5', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.6', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.7', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.8', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.9', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.10', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.11', 'face', 'rare', 'retired', null, 'classic', true, null),
  ('face.12', 'face', 'rare', 'retired', null, 'classic', true, null),
  ('face.13', 'face', 'rare', 'retired', null, 'classic', true, null),
  ('face.14', 'face', 'epic', 'retired', null, 'classic', true, null),
  ('face.15', 'face', 'epic', 'retired', null, 'classic', true, null),
  ('skin.porcelain', 'skin', 'common', 'retired', null, 'classic', true, null),
  ('skin.sand', 'skin', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.pewter', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.ribbon', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.chalk', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.woodsign', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.tape', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.copper', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.brassplaque', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.enamel', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.slate', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.neonbar', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.marbleslab', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.carbon', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.onyx', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.leaf', 'namePlate', 'legendary', 'retired', null, 'classic', true, null),
  ('gold.plate.mosaic', 'namePlate', 'legendary', 'retired', null, 'classic', true, null),
  ('gold.coll.counting', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('plate.ledger', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.brass', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.walnut', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.marble', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.egg', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('plate.marble.s2', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.theme.sage', 'theme', 'common', 'retired', null, 'classic', true, null),
  ('gold.theme.amber', 'theme', 'rare', 'retired', null, 'classic', true, null),
  ('gold.theme.indigo', 'theme', 'epic', 'retired', null, 'classic', true, null),
  ('gold.theme.crimson', 'theme', 'legendary', 'retired', null, 'classic', true, null),
  ('badge.s1.first', 'badge', 'common', 'retired', null, 'classic', true, null),
  ('badge.s1.cash', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('theme.dusk', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('badge.s1.complete', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('theme.moss', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('badge.s1.plus', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('theme.rose', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('theme.ocean', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('badge.s1.crown', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('badge.s2.sprout', 'badge', 'common', 'retired', null, 'spring', true, null),
  ('badge.s2.complete', 'badge', 'epic', 'retired', null, 'spring', true, null),
  ('theme.mint', 'theme', 'rare', 'retired', null, 'spring', true, null),
  ('badge.s2.plus', 'badge', 'rare', 'retired', null, 'spring', true, null),
  ('theme.lilac', 'theme', 'rare', 'retired', null, 'spring', true, null),
  ('badge.s2.crown', 'badge', 'legendary', 'retired', null, 'spring', true, null),
  ('card.gold', 'bankCard', 'common', 'retired', null, 'classic', true, null),
  ('card.charcoal', 'bankCard', 'common', 'retired', null, 'classic', true, null),
  ('card.navy', 'bankCard', 'common', 'retired', null, 'classic', true, null),
  ('card.forest', 'bankCard', 'common', 'retired', null, 'classic', true, null),
  ('card.burgundy', 'bankCard', 'common', 'retired', null, 'classic', true, null),
  ('card.silver', 'bankCard', 'rare', 'retired', null, 'classic', true, null),
  ('card.copper', 'bankCard', 'rare', 'retired', null, 'classic', true, null),
  ('card.teal', 'bankCard', 'rare', 'retired', null, 'classic', true, null),
  ('card.alpine', 'bankCard', 'epic', 'retired', null, 'alpine', true, null),
  ('card.glass', 'bankCard', 'legendary', 'retired', null, 'classic', true, null),
  ('screen.default', 'screenBackground', 'common', 'retired', null, 'classic', true, null),
  ('screen.fog', 'screenBackground', 'common', 'retired', null, 'classic', true, null),
  ('screen.brickloft', 'screenBackground', 'common', 'retired', null, 'classic', true, null),
  ('screen.citynight', 'screenBackground', 'rare', 'retired', null, 'classic', true, null),
  ('screen.library', 'screenBackground', 'rare', 'retired', null, 'classic', true, null),
  ('screen.tradingfloor', 'screenBackground', 'epic', 'retired', null, 'classic', true, null),
  ('screen.aurorapeaks', 'screenBackground', 'epic', 'retired', null, 'alpine', true, null),
  ('screen.velvetvault', 'screenBackground', 'epic', 'retired', null, 'heist', true, null),
  ('backdrop.dawn', 'backdrop', 'common', 'retired', null, 'classic', true, 'profile'),
  ('backdrop.sand', 'backdrop', 'common', 'retired', null, 'classic', true, 'profile'),
  ('backdrop.harbour', 'backdrop', 'common', 'retired', null, 'classic', true, 'profile'),
  ('outfit.ev.neon.pixelbomber', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.arcadehall', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.neon.highscoresuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.chromesunsetjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.neon.cassettestar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.retrowavegrid', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.neon.lasergrid', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.neon.prismspark', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.lasertux', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.racingleathers', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.tunergarage', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.neon.exhaustflare', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.glowstickvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.neon.basswave', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.djheadlinercoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.hololobby', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.neon.datastreamshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.hologramskyline', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.harvest.applepickerssmock', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.orcharddusk', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.harvest.harvestkingcoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.ciderhousewaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.harvest.goldencider', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.cidercellar', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.harvest.pumpkinpatch', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.harvest.lanterngourd', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.pumpkinvelvetsuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.millersjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.goldenfields', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.harvest.sheafcrest', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.mapleflannel', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.harvest.fallingleaf', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.maplegroverobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.farmersmarket', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.harvest.stallholdersapron', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.harvestmoonsquare', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.heist.getawayjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.tunnelescape', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.heist.mastermindcoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.safecrackersvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.heist.dialtumbler', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.velvetvault', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.heist.diamondshowroom', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.heist.cutdiamond', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.diamondheisttux', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.plannersturtleneck', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.blueprintroom', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.heist.masterkey', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.nightshiftguardcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.heist.lasertripwire', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.vaultkingssuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.casinofloor', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.heist.dealerswaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.highrollerlounge', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.winter.snowflakeknit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.snowglobevillage', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.winter.frostcrowncape', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.icebluetailcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.winter.icecrystal', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.icepalacehall', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.winter.gingerbreadstreet', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.winter.candycane', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.gingerbreadchefscoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.sleighdriverscoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.northernpines', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.winter.silverbells', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.frostedvelvet', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.winter.snowqueenstar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.wintermonarchrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.firesidelodge', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.winter.cosycardigan', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.galaballroom', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.newyear.sparklersuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.harbourfireworks', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.newyear.grandfinalecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.champagnejacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.newyear.bubbles', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.champagnetower', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.newyear.clocktower', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.newyear.countdowndial', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.midnighttux', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.confettiblazer', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.partystreet', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.newyear.confettistorm', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.ballroomwaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.newyear.partypopper', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.yearoneregalia', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.rooftopcountdown', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.newyear.freshstartshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.goldennewdawn', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.alpine.retroskisuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.powderslope', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.alpine.championsskijacket', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.chaletknit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.alpine.edelweiss', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.chaletterrace', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.alpine.summitridge', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.alpine.summitflag', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.mountaineersparka', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.cablecarjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.cablecarvalley', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.alpine.gondolastar', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.sparobe', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.alpine.steamswirl', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.alpinespacoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.glaciercave', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.alpine.mountainguideshell', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.aurorapeaks', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.lunar.lanternsilkjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.lanternstreet', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.lunar.dragondancerobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.jadebuttontunic', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.lunar.jadedisc', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.jadegarden', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.lunar.luckyredcourtyard', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.lunar.luckyenvelope', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.fortunebrocade', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.scalepatterncoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.pearlofthedragon', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.lunar.goldendragonsuit', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.teamastersrobe', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.lunar.teasteam', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.teahousenight', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.templegate', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.lunar.fortunesilkshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.dragonfestivalsky', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.hearts.roseredblazer', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.rosegardenarch', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.hearts.roseprincecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.letterwriterscardigan', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.hearts.sealedletter', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.writingdesk', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.hearts.chocolateshop', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.hearts.truffle', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.chocolatierscoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.cupidwingjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.cupidsarrow', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.hearts.cloudnine', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.candlelightvelvet', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.hearts.candleflame', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.sweetheartgalasuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.parisbalcony', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.hearts.locketwaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.starlitbridge', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.space.flightjumpsuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.launchpad', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.space.commandersspacesuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.space.orbitbomber', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.space.ringedplanet', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.earthrise', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.space.moonbase', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.space.moonrock', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.space.lunarwalkersuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.space.roverengineerscoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.redplanetdunes', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.space.satellite', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.space.nebulasilkshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.space.shootingstar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.space.galaxycaptaincoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.missioncontrol', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.space.flightdirectorvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.deepspacewindow', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.carnival.masqueradejacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.maskedballroom', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.carnival.grandmasqueradecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.paradeshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.carnival.paradedrum', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.paradeavenue', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.carnival.featherplaza', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.carnival.peacockplume', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.plumedshowmansuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.sambasequinjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.beachparade', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.carnival.maracas', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.ringmastercoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.carnival.bigtopstar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.carnivalkingrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.canalcarnival', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.carnival.harlequinvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.goldenmaskhall', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.jungle.explorersshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.rivercamp', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.jungle.expeditionleadercoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.templescoutjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.jungle.carvedglyph', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.losttemple', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.jungle.parrotcanopy', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.jungle.macawfeather', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.tropicalprintsuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.vinegreenutilityvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.ropebridge', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.jungle.firefly', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.idolhunterjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.jungle.goldenidol', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.jadejaguarrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.hiddenwaterfall', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.jungle.rainforestlinen', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.emeraldvalley', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.garden.tulipblazer', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.tuliprows', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.garden.gardenprincecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.topiarygardenervest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.garden.topiaryswan', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.mazegarden', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.garden.palmhouse', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.garden.orchid', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.botanistscoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.fountainbluesuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.fountaincourt', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.garden.waterlily', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.orangerylinen', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.garden.orangeblossom', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.royalgardenersrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.palacerosegarden', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.garden.gardenpartyshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.goldengategardens', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('av.briefcase', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.coffee', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.leaf', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.bolt', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.star', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.sun', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.moon', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.drop', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.hare', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.bird', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.flame', 'avatar', 'rare', 'avatar', null, 'classic', true, null),
  ('av.sparkle', 'avatar', 'rare', 'avatar', null, 'classic', true, null),
  ('av.infinity', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.plus.ink', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.pro.gilded', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.founder.quill', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.founder.vault', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.founder.seal', 'avatar', 'legendary', 'avatar', null, 'classic', true, null),
  ('av.key', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.paw', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.tortoise', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.summit', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.sailboat', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.workshop', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.jet', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.toast', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.diamond', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.goldstar', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.sleight', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('outfit.s1.pennant', 'outfit', 'common', 'season', null, 'classic', true, null),
  ('backdrop.ledger', 'backdrop', 'common', 'season', null, 'founder', false, 'profile'),
  ('outfit.s1.cash', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('outfit.s1.brass', 'outfit', 'common', 'season', null, 'founder', true, null),
  ('outfit.s1.dusk', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('outfit.s1.finisher', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('outfit.s1.moss', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('outfit.s1.walnut', 'outfit', 'common', 'season', null, 'founder', true, null),
  ('advisor.patience', 'advisorLine', 'common', 'season', null, 'founder', false, null),
  ('outfit.s1.plus', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('trade.engraved', 'tradePlate', 'common', 'season', null, 'founder', false, null),
  ('outfit.s1.rose', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('flair.crest', 'richListFlair', 'common', 'season', null, 'founder', false, null),
  ('advisor.horizon', 'advisorLine', 'common', 'season', null, 'founder', false, null),
  ('slot.extra', 'saveSlot', 'common', 'season', null, 'founder', false, null),
  ('backdrop.marble', 'backdrop', 'common', 'season', null, 'founder', false, 'profile'),
  ('outfit.s1.ocean', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('trade.gilded', 'tradePlate', 'common', 'season', null, 'founder', false, null),
  ('outfit.s1.crown', 'outfit', 'legendary', 'season', null, 'founder', true, null),
  ('outfit.s1.ledgergreen', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('backdrop.s1.countinghouse', 'backdrop', 'rare', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.foundry', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('flair.s1.brassseal', 'richListFlair', 'rare', 'season', null, 'founder', false, null),
  ('outfit.s1.midnight', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('backdrop.s1.ledgervault', 'backdrop', 'rare', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.brassbtn', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('flair.s1.founderstar', 'richListFlair', 'epic', 'season', null, 'founder', false, null),
  ('outfit.s1.inkgold', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('backdrop.s1.foundershall', 'backdrop', 'epic', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.chairman', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('flair.s1.inkcrest', 'richListFlair', 'legendary', 'season', null, 'founder', false, null),
  ('outfit.s1.regalia', 'outfit', 'legendary', 'season', null, 'founder', true, null),
  ('outfit.s1.clerkvest', 'outfit', 'common', 'season', null, 'founder', true, null),
  ('outfit.s1.dayone', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('backdrop.s1.quietoffice', 'backdrop', 'common', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.laurelcoat', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('card.gilt', 'bankCard', 'epic', 'season', null, 'founder', true, null),
  ('screen.dawn', 'screenBackground', 'common', 'season', null, 'founder', true, null),
  ('screen.sand', 'screenBackground', 'common', 'season', null, 'founder', true, null),
  ('screen.harbour', 'screenBackground', 'rare', 'season', null, 'founder', true, null),
  ('outfit.s2.sprout', 'outfit', 'common', 'season', null, 'spring', false, null),
  ('advisor.s2.spring', 'advisorLine', 'common', 'season', null, 'spring', false, null),
  ('backdrop.orchard', 'backdrop', 'rare', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.fairday', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s2.mint', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('outfit.s2.egg', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('advisor.s2.market', 'advisorLine', 'common', 'season', null, 'spring', false, null),
  ('backdrop.pastel', 'backdrop', 'rare', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.plus', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('trade.market', 'tradePlate', 'rare', 'season', null, 'spring', false, null),
  ('outfit.s2.lilac', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('flair.egg', 'richListFlair', 'epic', 'season', null, 'spring', false, null),
  ('advisor.s2.patience', 'advisorLine', 'common', 'season', null, 'spring', false, null),
  ('backdrop.dawn.s2', 'backdrop', 'epic', 'season', null, 'spring', false, 'profile'),
  ('backdrop.marble.s2', 'backdrop', 'epic', 'season', null, 'spring', false, 'company'),
  ('trade.gilded.s2', 'tradePlate', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s2.crown', 'outfit', 'legendary', 'season', null, 'spring', false, null),
  ('outfit.s2.daffodil', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('backdrop.s2.tulipfield', 'backdrop', 'rare', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.tulip', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('flair.s2.daisychain', 'richListFlair', 'rare', 'season', null, 'spring', false, null),
  ('outfit.s2.blossombrocade', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('backdrop.s2.greenhouse', 'backdrop', 'rare', 'season', null, 'spring', false, 'company'),
  ('outfit.s2.harestitch', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('flair.s2.petals', 'richListFlair', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s2.marketlinen', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('backdrop.s2.blossomlane', 'backdrop', 'epic', 'season', null, 'spring', false, 'company'),
  ('outfit.s2.orchardgala', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('flair.s2.goldegg', 'richListFlair', 'legendary', 'season', null, 'spring', false, null),
  ('outfit.s2.mantle', 'outfit', 'legendary', 'season', null, 'spring', false, null),
  ('outfit.s2.greenhousesmock', 'outfit', 'common', 'season', null, 'spring', false, null),
  ('outfit.s2.meadowknit', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('backdrop.s2.meadow', 'backdrop', 'common', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.springfinish', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('card.aurora', 'bankCard', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s3.deckpolo', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('backdrop.s3.promenade', 'backdrop', 'common', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.terraceshirt', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('backdrop.s3.marinamorning', 'backdrop', 'rare', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.finisher', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.azurelinen', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.sailorstripe', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('backdrop.s3.azurebay', 'backdrop', 'rare', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.coralblazer', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('flair.s3.seashell', 'richListFlair', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.harbourwind', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('outfit.s3.sunsetsilk', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.regatta', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.cabanabeach', 'backdrop', 'common', 'season', null, 'riviera', false, 'profile'),
  ('flair.s3.sunglint', 'richListFlair', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.marinaevening', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('flair.s3.anchor', 'richListFlair', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.yachtsunset', 'backdrop', 'epic', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.terracotta', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.casinoterrace', 'backdrop', 'rare', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.yachtclub', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.casinotux', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('flair.s3.champagne', 'richListFlair', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.crown', 'outfit', 'legendary', 'season', null, 'riviera', false, null),
  ('outfit.s3.seersucker', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.lemongrove', 'backdrop', 'rare', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.cabana', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('flair.s3.goldwave', 'richListFlair', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.cannes', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('backdrop.s3.hillvilla', 'backdrop', 'rare', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.dunekaftan', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('flair.s3.beam', 'richListFlair', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.sapphire', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('backdrop.s3.hotelpool', 'backdrop', 'epic', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.whitetux', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('flair.s3.neonpalm', 'richListFlair', 'legendary', 'season', null, 'riviera', false, null),
  ('outfit.s3.sunsetrobe', 'outfit', 'legendary', 'season', null, 'riviera', false, null),
  ('outfit.s3.boattee', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('outfit.s3.resortshirt', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.palmboulevard', 'backdrop', 'common', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.seasoncoat', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('screen.yachtsunset', 'screenBackground', 'legendary', 'season', null, 'riviera', false, null);

insert into private.store_event_sets (pos, id, title, art) values
  (0, 'neon', 'Neon Nights', 'box.event.neon'),
  (1, 'harvest', 'Harvest Market', 'box.event.harvest'),
  (2, 'heist', 'Grand Heist', 'box.event.heist'),
  (3, 'winter', 'Winter Gala', 'box.event.winter'),
  (4, 'newyear', 'New Year Countdown', 'box.event.newyear'),
  (5, 'alpine', 'Alpine Lodge', 'box.event.alpine'),
  (6, 'lunar', 'Lunar Dragon', 'box.event.lunar'),
  (7, 'hearts', 'Hearts and Roses', 'box.event.hearts'),
  (8, 'space', 'Space Race', 'box.event.space'),
  (9, 'carnival', 'Carnival', 'box.event.carnival'),
  (10, 'jungle', 'Jungle Expedition', 'box.event.jungle'),
  (11, 'garden', 'Royal Garden', 'box.event.garden');

insert into private.store_event_boxes (id, set_id, tier, kind) values
  ('ev.neon.basic', 'neon', 'basic', 'eventBasic'),
  ('ev.neon.premium', 'neon', 'premium', 'eventPremium'),
  ('ev.neon.elite', 'neon', 'elite', 'eventElite'),
  ('ev.harvest.basic', 'harvest', 'basic', 'eventBasic'),
  ('ev.harvest.premium', 'harvest', 'premium', 'eventPremium'),
  ('ev.harvest.elite', 'harvest', 'elite', 'eventElite'),
  ('ev.heist.basic', 'heist', 'basic', 'eventBasic'),
  ('ev.heist.premium', 'heist', 'premium', 'eventPremium'),
  ('ev.heist.elite', 'heist', 'elite', 'eventElite'),
  ('ev.winter.basic', 'winter', 'basic', 'eventBasic'),
  ('ev.winter.premium', 'winter', 'premium', 'eventPremium'),
  ('ev.winter.elite', 'winter', 'elite', 'eventElite'),
  ('ev.newyear.basic', 'newyear', 'basic', 'eventBasic'),
  ('ev.newyear.premium', 'newyear', 'premium', 'eventPremium'),
  ('ev.newyear.elite', 'newyear', 'elite', 'eventElite'),
  ('ev.alpine.basic', 'alpine', 'basic', 'eventBasic'),
  ('ev.alpine.premium', 'alpine', 'premium', 'eventPremium'),
  ('ev.alpine.elite', 'alpine', 'elite', 'eventElite'),
  ('ev.lunar.basic', 'lunar', 'basic', 'eventBasic'),
  ('ev.lunar.premium', 'lunar', 'premium', 'eventPremium'),
  ('ev.lunar.elite', 'lunar', 'elite', 'eventElite'),
  ('ev.hearts.basic', 'hearts', 'basic', 'eventBasic'),
  ('ev.hearts.premium', 'hearts', 'premium', 'eventPremium'),
  ('ev.hearts.elite', 'hearts', 'elite', 'eventElite'),
  ('ev.space.basic', 'space', 'basic', 'eventBasic'),
  ('ev.space.premium', 'space', 'premium', 'eventPremium'),
  ('ev.space.elite', 'space', 'elite', 'eventElite'),
  ('ev.carnival.basic', 'carnival', 'basic', 'eventBasic'),
  ('ev.carnival.premium', 'carnival', 'premium', 'eventPremium'),
  ('ev.carnival.elite', 'carnival', 'elite', 'eventElite'),
  ('ev.jungle.basic', 'jungle', 'basic', 'eventBasic'),
  ('ev.jungle.premium', 'jungle', 'premium', 'eventPremium'),
  ('ev.jungle.elite', 'jungle', 'elite', 'eventElite'),
  ('ev.garden.basic', 'garden', 'basic', 'eventBasic'),
  ('ev.garden.premium', 'garden', 'premium', 'eventPremium'),
  ('ev.garden.elite', 'garden', 'elite', 'eventElite');

insert into private.store_event_items (box_id, item_id, rarity) values
  ('ev.neon.basic', 'outfit.ev.neon.pixelbomber', 'epic'),
  ('ev.neon.basic', 'outfit.ev.neon.chromesunsetjacket', 'epic'),
  ('ev.neon.basic', 'backdrop.ev.neon.lasergrid', 'epic'),
  ('ev.neon.basic', 'outfit.ev.neon.racingleathers', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.pixelbomber', 'epic'),
  ('ev.neon.premium', 'backdrop.ev.neon.arcadehall', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.chromesunsetjacket', 'epic'),
  ('ev.neon.premium', 'flair.ev.neon.cassettestar', 'epic'),
  ('ev.neon.premium', 'backdrop.ev.neon.lasergrid', 'epic'),
  ('ev.neon.premium', 'flair.ev.neon.prismspark', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.racingleathers', 'epic'),
  ('ev.neon.premium', 'backdrop.ev.neon.tunergarage', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.highscoresuit', 'legendary'),
  ('ev.neon.premium', 'backdrop.ev.neon.retrowavegrid', 'legendary'),
  ('ev.neon.premium', 'outfit.ev.neon.lasertux', 'legendary'),
  ('ev.neon.elite', 'outfit.ev.neon.pixelbomber', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.arcadehall', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.chromesunsetjacket', 'epic'),
  ('ev.neon.elite', 'flair.ev.neon.cassettestar', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.lasergrid', 'epic'),
  ('ev.neon.elite', 'flair.ev.neon.prismspark', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.racingleathers', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.tunergarage', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.glowstickvest', 'epic'),
  ('ev.neon.elite', 'flair.ev.neon.basswave', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.hololobby', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.datastreamshirt', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.highscoresuit', 'legendary'),
  ('ev.neon.elite', 'backdrop.ev.neon.retrowavegrid', 'legendary'),
  ('ev.neon.elite', 'outfit.ev.neon.lasertux', 'legendary'),
  ('ev.neon.elite', 'flair.ev.neon.exhaustflare', 'legendary'),
  ('ev.neon.elite', 'outfit.ev.neon.djheadlinercoat', 'legendary'),
  ('ev.neon.elite', 'backdrop.ev.neon.hologramskyline', 'legendary'),
  ('ev.harvest.basic', 'outfit.ev.harvest.applepickerssmock', 'epic'),
  ('ev.harvest.basic', 'outfit.ev.harvest.ciderhousewaistcoat', 'epic'),
  ('ev.harvest.basic', 'backdrop.ev.harvest.pumpkinpatch', 'epic'),
  ('ev.harvest.basic', 'outfit.ev.harvest.millersjacket', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.applepickerssmock', 'epic'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.orcharddusk', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.ciderhousewaistcoat', 'epic'),
  ('ev.harvest.premium', 'flair.ev.harvest.goldencider', 'epic'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.pumpkinpatch', 'epic'),
  ('ev.harvest.premium', 'flair.ev.harvest.lanterngourd', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.millersjacket', 'epic'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.goldenfields', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.harvestkingcoat', 'legendary'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.cidercellar', 'legendary'),
  ('ev.harvest.premium', 'outfit.ev.harvest.pumpkinvelvetsuit', 'legendary'),
  ('ev.harvest.elite', 'outfit.ev.harvest.applepickerssmock', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.orcharddusk', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.ciderhousewaistcoat', 'epic'),
  ('ev.harvest.elite', 'flair.ev.harvest.goldencider', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.pumpkinpatch', 'epic'),
  ('ev.harvest.elite', 'flair.ev.harvest.lanterngourd', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.millersjacket', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.goldenfields', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.mapleflannel', 'epic'),
  ('ev.harvest.elite', 'flair.ev.harvest.fallingleaf', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.farmersmarket', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.stallholdersapron', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.harvestkingcoat', 'legendary'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.cidercellar', 'legendary'),
  ('ev.harvest.elite', 'outfit.ev.harvest.pumpkinvelvetsuit', 'legendary'),
  ('ev.harvest.elite', 'flair.ev.harvest.sheafcrest', 'legendary'),
  ('ev.harvest.elite', 'outfit.ev.harvest.maplegroverobe', 'legendary'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.harvestmoonsquare', 'legendary'),
  ('ev.heist.basic', 'outfit.ev.heist.getawayjacket', 'epic'),
  ('ev.heist.basic', 'outfit.ev.heist.safecrackersvest', 'epic'),
  ('ev.heist.basic', 'backdrop.ev.heist.diamondshowroom', 'epic'),
  ('ev.heist.basic', 'outfit.ev.heist.plannersturtleneck', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.getawayjacket', 'epic'),
  ('ev.heist.premium', 'backdrop.ev.heist.tunnelescape', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.safecrackersvest', 'epic'),
  ('ev.heist.premium', 'flair.ev.heist.dialtumbler', 'epic'),
  ('ev.heist.premium', 'backdrop.ev.heist.diamondshowroom', 'epic'),
  ('ev.heist.premium', 'flair.ev.heist.cutdiamond', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.plannersturtleneck', 'epic'),
  ('ev.heist.premium', 'backdrop.ev.heist.blueprintroom', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.mastermindcoat', 'legendary'),
  ('ev.heist.premium', 'backdrop.ev.heist.velvetvault', 'legendary'),
  ('ev.heist.premium', 'outfit.ev.heist.diamondheisttux', 'legendary'),
  ('ev.heist.elite', 'outfit.ev.heist.getawayjacket', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.tunnelescape', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.safecrackersvest', 'epic'),
  ('ev.heist.elite', 'flair.ev.heist.dialtumbler', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.diamondshowroom', 'epic'),
  ('ev.heist.elite', 'flair.ev.heist.cutdiamond', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.plannersturtleneck', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.blueprintroom', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.nightshiftguardcoat', 'epic'),
  ('ev.heist.elite', 'flair.ev.heist.lasertripwire', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.casinofloor', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.dealerswaistcoat', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.mastermindcoat', 'legendary'),
  ('ev.heist.elite', 'backdrop.ev.heist.velvetvault', 'legendary'),
  ('ev.heist.elite', 'outfit.ev.heist.diamondheisttux', 'legendary'),
  ('ev.heist.elite', 'flair.ev.heist.masterkey', 'legendary'),
  ('ev.heist.elite', 'outfit.ev.heist.vaultkingssuit', 'legendary'),
  ('ev.heist.elite', 'backdrop.ev.heist.highrollerlounge', 'legendary'),
  ('ev.winter.basic', 'outfit.ev.winter.snowflakeknit', 'epic'),
  ('ev.winter.basic', 'outfit.ev.winter.icebluetailcoat', 'epic'),
  ('ev.winter.basic', 'backdrop.ev.winter.gingerbreadstreet', 'epic'),
  ('ev.winter.basic', 'outfit.ev.winter.sleighdriverscoat', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.snowflakeknit', 'epic'),
  ('ev.winter.premium', 'backdrop.ev.winter.snowglobevillage', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.icebluetailcoat', 'epic'),
  ('ev.winter.premium', 'flair.ev.winter.icecrystal', 'epic'),
  ('ev.winter.premium', 'backdrop.ev.winter.gingerbreadstreet', 'epic'),
  ('ev.winter.premium', 'flair.ev.winter.candycane', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.sleighdriverscoat', 'epic'),
  ('ev.winter.premium', 'backdrop.ev.winter.northernpines', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.frostcrowncape', 'legendary'),
  ('ev.winter.premium', 'backdrop.ev.winter.icepalacehall', 'legendary'),
  ('ev.winter.premium', 'outfit.ev.winter.gingerbreadchefscoat', 'legendary'),
  ('ev.winter.elite', 'outfit.ev.winter.snowflakeknit', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.snowglobevillage', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.icebluetailcoat', 'epic'),
  ('ev.winter.elite', 'flair.ev.winter.icecrystal', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.gingerbreadstreet', 'epic'),
  ('ev.winter.elite', 'flair.ev.winter.candycane', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.sleighdriverscoat', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.northernpines', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.frostedvelvet', 'epic'),
  ('ev.winter.elite', 'flair.ev.winter.snowqueenstar', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.firesidelodge', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.cosycardigan', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.frostcrowncape', 'legendary'),
  ('ev.winter.elite', 'backdrop.ev.winter.icepalacehall', 'legendary'),
  ('ev.winter.elite', 'outfit.ev.winter.gingerbreadchefscoat', 'legendary'),
  ('ev.winter.elite', 'flair.ev.winter.silverbells', 'legendary'),
  ('ev.winter.elite', 'outfit.ev.winter.wintermonarchrobe', 'legendary'),
  ('ev.winter.elite', 'backdrop.ev.winter.galaballroom', 'legendary'),
  ('ev.newyear.basic', 'outfit.ev.newyear.sparklersuit', 'epic'),
  ('ev.newyear.basic', 'outfit.ev.newyear.champagnejacket', 'epic'),
  ('ev.newyear.basic', 'backdrop.ev.newyear.clocktower', 'epic'),
  ('ev.newyear.basic', 'outfit.ev.newyear.confettiblazer', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.sparklersuit', 'epic'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.harbourfireworks', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.champagnejacket', 'epic'),
  ('ev.newyear.premium', 'flair.ev.newyear.bubbles', 'epic'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.clocktower', 'epic'),
  ('ev.newyear.premium', 'flair.ev.newyear.countdowndial', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.confettiblazer', 'epic'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.partystreet', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.grandfinalecoat', 'legendary'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.champagnetower', 'legendary'),
  ('ev.newyear.premium', 'outfit.ev.newyear.midnighttux', 'legendary'),
  ('ev.newyear.elite', 'outfit.ev.newyear.sparklersuit', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.harbourfireworks', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.champagnejacket', 'epic'),
  ('ev.newyear.elite', 'flair.ev.newyear.bubbles', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.clocktower', 'epic'),
  ('ev.newyear.elite', 'flair.ev.newyear.countdowndial', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.confettiblazer', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.partystreet', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.ballroomwaistcoat', 'epic'),
  ('ev.newyear.elite', 'flair.ev.newyear.partypopper', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.rooftopcountdown', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.freshstartshirt', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.grandfinalecoat', 'legendary'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.champagnetower', 'legendary'),
  ('ev.newyear.elite', 'outfit.ev.newyear.midnighttux', 'legendary'),
  ('ev.newyear.elite', 'flair.ev.newyear.confettistorm', 'legendary'),
  ('ev.newyear.elite', 'outfit.ev.newyear.yearoneregalia', 'legendary'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.goldennewdawn', 'legendary'),
  ('ev.alpine.basic', 'outfit.ev.alpine.retroskisuit', 'epic'),
  ('ev.alpine.basic', 'outfit.ev.alpine.chaletknit', 'epic'),
  ('ev.alpine.basic', 'backdrop.ev.alpine.summitridge', 'epic'),
  ('ev.alpine.basic', 'outfit.ev.alpine.cablecarjacket', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.retroskisuit', 'epic'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.powderslope', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.chaletknit', 'epic'),
  ('ev.alpine.premium', 'flair.ev.alpine.edelweiss', 'epic'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.summitridge', 'epic'),
  ('ev.alpine.premium', 'flair.ev.alpine.summitflag', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.cablecarjacket', 'epic'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.cablecarvalley', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.championsskijacket', 'legendary'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.chaletterrace', 'legendary'),
  ('ev.alpine.premium', 'outfit.ev.alpine.mountaineersparka', 'legendary'),
  ('ev.alpine.elite', 'outfit.ev.alpine.retroskisuit', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.powderslope', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.chaletknit', 'epic'),
  ('ev.alpine.elite', 'flair.ev.alpine.edelweiss', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.summitridge', 'epic'),
  ('ev.alpine.elite', 'flair.ev.alpine.summitflag', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.cablecarjacket', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.cablecarvalley', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.sparobe', 'epic'),
  ('ev.alpine.elite', 'flair.ev.alpine.steamswirl', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.glaciercave', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.mountainguideshell', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.championsskijacket', 'legendary'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.chaletterrace', 'legendary'),
  ('ev.alpine.elite', 'outfit.ev.alpine.mountaineersparka', 'legendary'),
  ('ev.alpine.elite', 'flair.ev.alpine.gondolastar', 'legendary'),
  ('ev.alpine.elite', 'outfit.ev.alpine.alpinespacoat', 'legendary'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.aurorapeaks', 'legendary'),
  ('ev.lunar.basic', 'outfit.ev.lunar.lanternsilkjacket', 'epic'),
  ('ev.lunar.basic', 'outfit.ev.lunar.jadebuttontunic', 'epic'),
  ('ev.lunar.basic', 'backdrop.ev.lunar.luckyredcourtyard', 'epic'),
  ('ev.lunar.basic', 'outfit.ev.lunar.scalepatterncoat', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.lanternsilkjacket', 'epic'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.lanternstreet', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.jadebuttontunic', 'epic'),
  ('ev.lunar.premium', 'flair.ev.lunar.jadedisc', 'epic'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.luckyredcourtyard', 'epic'),
  ('ev.lunar.premium', 'flair.ev.lunar.luckyenvelope', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.scalepatterncoat', 'epic'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.pearlofthedragon', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.dragondancerobe', 'legendary'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.jadegarden', 'legendary'),
  ('ev.lunar.premium', 'outfit.ev.lunar.fortunebrocade', 'legendary'),
  ('ev.lunar.elite', 'outfit.ev.lunar.lanternsilkjacket', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.lanternstreet', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.jadebuttontunic', 'epic'),
  ('ev.lunar.elite', 'flair.ev.lunar.jadedisc', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.luckyredcourtyard', 'epic'),
  ('ev.lunar.elite', 'flair.ev.lunar.luckyenvelope', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.scalepatterncoat', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.pearlofthedragon', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.teamastersrobe', 'epic'),
  ('ev.lunar.elite', 'flair.ev.lunar.teasteam', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.templegate', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.fortunesilkshirt', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.dragondancerobe', 'legendary'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.jadegarden', 'legendary'),
  ('ev.lunar.elite', 'outfit.ev.lunar.fortunebrocade', 'legendary'),
  ('ev.lunar.elite', 'flair.ev.lunar.goldendragonsuit', 'legendary'),
  ('ev.lunar.elite', 'outfit.ev.lunar.teahousenight', 'legendary'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.dragonfestivalsky', 'legendary'),
  ('ev.hearts.basic', 'outfit.ev.hearts.roseredblazer', 'epic'),
  ('ev.hearts.basic', 'outfit.ev.hearts.letterwriterscardigan', 'epic'),
  ('ev.hearts.basic', 'backdrop.ev.hearts.chocolateshop', 'epic'),
  ('ev.hearts.basic', 'outfit.ev.hearts.cupidwingjacket', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.roseredblazer', 'epic'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.rosegardenarch', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.letterwriterscardigan', 'epic'),
  ('ev.hearts.premium', 'flair.ev.hearts.sealedletter', 'epic'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.chocolateshop', 'epic'),
  ('ev.hearts.premium', 'flair.ev.hearts.truffle', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.cupidwingjacket', 'epic'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.cupidsarrow', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.roseprincecoat', 'legendary'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.writingdesk', 'legendary'),
  ('ev.hearts.premium', 'outfit.ev.hearts.chocolatierscoat', 'legendary'),
  ('ev.hearts.elite', 'outfit.ev.hearts.roseredblazer', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.rosegardenarch', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.letterwriterscardigan', 'epic'),
  ('ev.hearts.elite', 'flair.ev.hearts.sealedletter', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.chocolateshop', 'epic'),
  ('ev.hearts.elite', 'flair.ev.hearts.truffle', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.cupidwingjacket', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.cupidsarrow', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.candlelightvelvet', 'epic'),
  ('ev.hearts.elite', 'flair.ev.hearts.candleflame', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.parisbalcony', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.locketwaistcoat', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.roseprincecoat', 'legendary'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.writingdesk', 'legendary'),
  ('ev.hearts.elite', 'outfit.ev.hearts.chocolatierscoat', 'legendary'),
  ('ev.hearts.elite', 'flair.ev.hearts.cloudnine', 'legendary'),
  ('ev.hearts.elite', 'outfit.ev.hearts.sweetheartgalasuit', 'legendary'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.starlitbridge', 'legendary'),
  ('ev.space.basic', 'outfit.ev.space.flightjumpsuit', 'epic'),
  ('ev.space.basic', 'outfit.ev.space.orbitbomber', 'epic'),
  ('ev.space.basic', 'backdrop.ev.space.moonbase', 'epic'),
  ('ev.space.basic', 'outfit.ev.space.roverengineerscoat', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.flightjumpsuit', 'epic'),
  ('ev.space.premium', 'backdrop.ev.space.launchpad', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.orbitbomber', 'epic'),
  ('ev.space.premium', 'flair.ev.space.ringedplanet', 'epic'),
  ('ev.space.premium', 'backdrop.ev.space.moonbase', 'epic'),
  ('ev.space.premium', 'flair.ev.space.moonrock', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.roverengineerscoat', 'epic'),
  ('ev.space.premium', 'backdrop.ev.space.redplanetdunes', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.commandersspacesuit', 'legendary'),
  ('ev.space.premium', 'backdrop.ev.space.earthrise', 'legendary'),
  ('ev.space.premium', 'outfit.ev.space.lunarwalkersuit', 'legendary'),
  ('ev.space.elite', 'outfit.ev.space.flightjumpsuit', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.launchpad', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.orbitbomber', 'epic'),
  ('ev.space.elite', 'flair.ev.space.ringedplanet', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.moonbase', 'epic'),
  ('ev.space.elite', 'flair.ev.space.moonrock', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.roverengineerscoat', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.redplanetdunes', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.nebulasilkshirt', 'epic'),
  ('ev.space.elite', 'flair.ev.space.shootingstar', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.missioncontrol', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.flightdirectorvest', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.commandersspacesuit', 'legendary'),
  ('ev.space.elite', 'backdrop.ev.space.earthrise', 'legendary'),
  ('ev.space.elite', 'outfit.ev.space.lunarwalkersuit', 'legendary'),
  ('ev.space.elite', 'flair.ev.space.satellite', 'legendary'),
  ('ev.space.elite', 'outfit.ev.space.galaxycaptaincoat', 'legendary'),
  ('ev.space.elite', 'backdrop.ev.space.deepspacewindow', 'legendary'),
  ('ev.carnival.basic', 'outfit.ev.carnival.masqueradejacket', 'epic'),
  ('ev.carnival.basic', 'outfit.ev.carnival.paradeshirt', 'epic'),
  ('ev.carnival.basic', 'backdrop.ev.carnival.featherplaza', 'epic'),
  ('ev.carnival.basic', 'outfit.ev.carnival.sambasequinjacket', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.masqueradejacket', 'epic'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.maskedballroom', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.paradeshirt', 'epic'),
  ('ev.carnival.premium', 'flair.ev.carnival.paradedrum', 'epic'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.featherplaza', 'epic'),
  ('ev.carnival.premium', 'flair.ev.carnival.peacockplume', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.sambasequinjacket', 'epic'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.beachparade', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.grandmasqueradecoat', 'legendary'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.paradeavenue', 'legendary'),
  ('ev.carnival.premium', 'outfit.ev.carnival.plumedshowmansuit', 'legendary'),
  ('ev.carnival.elite', 'outfit.ev.carnival.masqueradejacket', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.maskedballroom', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.paradeshirt', 'epic'),
  ('ev.carnival.elite', 'flair.ev.carnival.paradedrum', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.featherplaza', 'epic'),
  ('ev.carnival.elite', 'flair.ev.carnival.peacockplume', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.sambasequinjacket', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.beachparade', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.ringmastercoat', 'epic'),
  ('ev.carnival.elite', 'flair.ev.carnival.bigtopstar', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.canalcarnival', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.harlequinvest', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.grandmasqueradecoat', 'legendary'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.paradeavenue', 'legendary'),
  ('ev.carnival.elite', 'outfit.ev.carnival.plumedshowmansuit', 'legendary'),
  ('ev.carnival.elite', 'flair.ev.carnival.maracas', 'legendary'),
  ('ev.carnival.elite', 'outfit.ev.carnival.carnivalkingrobe', 'legendary'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.goldenmaskhall', 'legendary'),
  ('ev.jungle.basic', 'outfit.ev.jungle.explorersshirt', 'epic'),
  ('ev.jungle.basic', 'outfit.ev.jungle.templescoutjacket', 'epic'),
  ('ev.jungle.basic', 'backdrop.ev.jungle.parrotcanopy', 'epic'),
  ('ev.jungle.basic', 'outfit.ev.jungle.vinegreenutilityvest', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.explorersshirt', 'epic'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.rivercamp', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.templescoutjacket', 'epic'),
  ('ev.jungle.premium', 'flair.ev.jungle.carvedglyph', 'epic'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.parrotcanopy', 'epic'),
  ('ev.jungle.premium', 'flair.ev.jungle.macawfeather', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.vinegreenutilityvest', 'epic'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.ropebridge', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.expeditionleadercoat', 'legendary'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.losttemple', 'legendary'),
  ('ev.jungle.premium', 'outfit.ev.jungle.tropicalprintsuit', 'legendary'),
  ('ev.jungle.elite', 'outfit.ev.jungle.explorersshirt', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.rivercamp', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.templescoutjacket', 'epic'),
  ('ev.jungle.elite', 'flair.ev.jungle.carvedglyph', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.parrotcanopy', 'epic'),
  ('ev.jungle.elite', 'flair.ev.jungle.macawfeather', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.vinegreenutilityvest', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.ropebridge', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.idolhunterjacket', 'epic'),
  ('ev.jungle.elite', 'flair.ev.jungle.goldenidol', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.hiddenwaterfall', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.rainforestlinen', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.expeditionleadercoat', 'legendary'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.losttemple', 'legendary'),
  ('ev.jungle.elite', 'outfit.ev.jungle.tropicalprintsuit', 'legendary'),
  ('ev.jungle.elite', 'flair.ev.jungle.firefly', 'legendary'),
  ('ev.jungle.elite', 'outfit.ev.jungle.jadejaguarrobe', 'legendary'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.emeraldvalley', 'legendary'),
  ('ev.garden.basic', 'outfit.ev.garden.tulipblazer', 'epic'),
  ('ev.garden.basic', 'outfit.ev.garden.topiarygardenervest', 'epic'),
  ('ev.garden.basic', 'backdrop.ev.garden.palmhouse', 'epic'),
  ('ev.garden.basic', 'outfit.ev.garden.fountainbluesuit', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.tulipblazer', 'epic'),
  ('ev.garden.premium', 'backdrop.ev.garden.tuliprows', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.topiarygardenervest', 'epic'),
  ('ev.garden.premium', 'flair.ev.garden.topiaryswan', 'epic'),
  ('ev.garden.premium', 'backdrop.ev.garden.palmhouse', 'epic'),
  ('ev.garden.premium', 'flair.ev.garden.orchid', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.fountainbluesuit', 'epic'),
  ('ev.garden.premium', 'backdrop.ev.garden.fountaincourt', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.gardenprincecoat', 'legendary'),
  ('ev.garden.premium', 'backdrop.ev.garden.mazegarden', 'legendary'),
  ('ev.garden.premium', 'outfit.ev.garden.botanistscoat', 'legendary'),
  ('ev.garden.elite', 'outfit.ev.garden.tulipblazer', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.tuliprows', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.topiarygardenervest', 'epic'),
  ('ev.garden.elite', 'flair.ev.garden.topiaryswan', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.palmhouse', 'epic'),
  ('ev.garden.elite', 'flair.ev.garden.orchid', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.fountainbluesuit', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.fountaincourt', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.orangerylinen', 'epic'),
  ('ev.garden.elite', 'flair.ev.garden.orangeblossom', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.palacerosegarden', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.gardenpartyshirt', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.gardenprincecoat', 'legendary'),
  ('ev.garden.elite', 'backdrop.ev.garden.mazegarden', 'legendary'),
  ('ev.garden.elite', 'outfit.ev.garden.botanistscoat', 'legendary'),
  ('ev.garden.elite', 'flair.ev.garden.waterlily', 'legendary'),
  ('ev.garden.elite', 'outfit.ev.garden.royalgardenersrobe', 'legendary'),
  ('ev.garden.elite', 'backdrop.ev.garden.goldengategardens', 'legendary');

insert into private.store_seasons (season, theme, founder, starts) values
  (1, 'founder', true, '2026-09-28'),
  (2, 'spring', false, '2027-03-29'),
  (3, 'riviera', false, '2027-09-27');

insert into private.store_pass_rewards (season, track, tier, reward_id, kind, amount) values
  (1, 'f', 1, 'outfit.s1.pennant', 'outfit', 0),
  (1, 'f', 3, 'backdrop.ledger', 'backdrop', 0),
  (1, 'f', 6, 'card.p.slate', 'profileCard', 0),
  (1, 'f', 10, 'box.f10', 'box', 1),
  (1, 'p', 11, 'outfit.s1.cash', 'outfit', 0),
  (1, 'f', 13, 'outfit.s1.brass', 'outfit', 0),
  (1, 'f', 16, 'box.f16', 'box', 1),
  (1, 'p', 17, 'outfit.s1.dusk', 'outfit', 0),
  (1, 'f', 20, 'card.p.ember', 'profileCard', 0),
  (1, 'f', 26, 'box.f26', 'box', 1),
  (1, 'f', 30, 'outfit.s1.finisher', 'outfit', 0),
  (1, 'p', 1, 'outfit.s1.moss', 'outfit', 0),
  (1, 'p', 2, 'outfit.s1.walnut', 'outfit', 0),
  (1, 'p', 3, 'advisor.patience', 'advisorLine', 0),
  (1, 'p', 4, 'box.p4', 'box', 1),
  (1, 'p', 6, 'outfit.s1.plus', 'outfit', 0),
  (1, 'p', 7, 'gold.p7', 'gold', 4),
  (1, 'p', 8, 'card.c.brass', 'companyCard', 0),
  (1, 'p', 9, 'trade.engraved', 'tradePlate', 0),
  (1, 'p', 10, 'box.p10', 'box', 2),
  (1, 'p', 12, 'outfit.s1.rose', 'outfit', 0),
  (1, 'p', 13, 'gold.p13', 'gold', 6),
  (1, 'p', 14, 'card.p.gilt', 'profileCard', 0),
  (1, 'p', 15, 'flair.crest', 'richListFlair', 0),
  (1, 'p', 16, 'box.p16', 'box', 2),
  (1, 'p', 18, 'advisor.horizon', 'advisorLine', 0),
  (1, 'p', 19, 'gold.p19', 'gold', 8),
  (1, 'p', 20, 'slot.extra', 'saveSlot', 0),
  (1, 'p', 22, 'card.c.silver', 'companyCard', 0),
  (1, 'p', 24, 'backdrop.marble', 'backdrop', 0),
  (1, 'p', 25, 'box.p25', 'box', 2),
  (1, 'p', 26, 'card.p.aurora', 'profileCard', 0),
  (1, 'p', 27, 'outfit.s1.ocean', 'outfit', 0),
  (1, 'p', 28, 'trade.gilded', 'tradePlate', 0),
  (1, 'p', 29, 'gold.p29', 'gold', 10),
  (1, 'p', 30, 'outfit.s1.crown', 'outfit', 0),
  (1, 'p', 31, 'outfit.s1.ledgergreen', 'outfit', 0),
  (1, 'p', 32, 'box.s1.p32', 'box', 2),
  (1, 'p', 33, 'backdrop.s1.countinghouse', 'backdrop', 0),
  (1, 'p', 34, 'outfit.s1.foundry', 'outfit', 0),
  (1, 'p', 35, 'flair.s1.brassseal', 'richListFlair', 0),
  (1, 'p', 36, 'gold.s1.p36', 'gold', 12),
  (1, 'p', 37, 'outfit.s1.midnight', 'outfit', 0),
  (1, 'p', 38, 'box.s1.p38', 'box', 2),
  (1, 'p', 39, 'backdrop.s1.ledgervault', 'backdrop', 0),
  (1, 'p', 40, 'gold.s1.p40', 'gold', 14),
  (1, 'p', 41, 'outfit.s1.brassbtn', 'outfit', 0),
  (1, 'p', 42, 'flair.s1.founderstar', 'richListFlair', 0),
  (1, 'p', 43, 'box.s1.p43', 'box', 3),
  (1, 'p', 44, 'outfit.s1.inkgold', 'outfit', 0),
  (1, 'p', 45, 'backdrop.s1.foundershall', 'backdrop', 0),
  (1, 'p', 46, 'gold.s1.p46', 'gold', 16),
  (1, 'p', 47, 'outfit.s1.chairman', 'outfit', 0),
  (1, 'p', 48, 'flair.s1.inkcrest', 'richListFlair', 0),
  (1, 'p', 49, 'xp.s1.p49', 'xp', 200),
  (1, 'p', 50, 'outfit.s1.regalia', 'outfit', 0),
  (1, 'f', 33, 'outfit.s1.clerkvest', 'outfit', 0),
  (1, 'f', 36, 'box.s1.f36', 'box', 1),
  (1, 'f', 40, 'outfit.s1.dayone', 'outfit', 0),
  (1, 'f', 43, 'gold.s1.f43', 'gold', 12),
  (1, 'f', 46, 'backdrop.s1.quietoffice', 'backdrop', 0),
  (1, 'f', 50, 'outfit.s1.laurelcoat', 'outfit', 0),
  (1, 'p', 23, 'card.gilt', 'bankCard', 0),
  (1, 'p', 5, 'screen.dawn', 'screenBackground', 0),
  (1, 'f', 23, 'screen.sand', 'screenBackground', 0),
  (1, 'p', 21, 'screen.harbour', 'screenBackground', 0),
  (2, 'f', 1, 'outfit.s2.sprout', 'outfit', 0),
  (2, 'f', 2, 'xp.s2.f2', 'xp', 60),
  (2, 'f', 7, 'spring.egg', 'artifact', 0),
  (2, 'f', 10, 'box.s2.f10', 'box', 1),
  (2, 'p', 23, 'advisor.s2.spring', 'advisorLine', 0),
  (2, 'f', 16, 'box.s2.f16', 'box', 1),
  (2, 'p', 18, 'spring.blossom', 'artifact', 0),
  (2, 'f', 20, 'card.p.blossom', 'profileCard', 0),
  (2, 'f', 23, 'backdrop.orchard', 'backdrop', 0),
  (2, 'f', 26, 'box.s2.f26', 'box', 1),
  (2, 'f', 30, 'outfit.s2.fairday', 'outfit', 0),
  (2, 'p', 1, 'outfit.s2.mint', 'outfit', 0),
  (2, 'p', 2, 'outfit.s2.egg', 'outfit', 0),
  (2, 'p', 3, 'advisor.s2.market', 'advisorLine', 0),
  (2, 'p', 4, 'box.s2.p4', 'box', 2),
  (2, 'p', 5, 'backdrop.pastel', 'backdrop', 0),
  (2, 'p', 6, 'outfit.s2.plus', 'outfit', 0),
  (2, 'p', 7, 'gold.s2.p7', 'gold', 24),
  (2, 'p', 8, 'card.c.roadster', 'companyCard', 0),
  (2, 'p', 9, 'trade.market', 'tradePlate', 0),
  (2, 'p', 10, 'box.s2.p10', 'box', 2),
  (2, 'p', 11, 'spring.hare', 'artifact', 0),
  (2, 'p', 12, 'outfit.s2.lilac', 'outfit', 0),
  (2, 'p', 13, 'xp.s2.p13', 'xp', 200),
  (2, 'p', 14, 'card.p.pastel', 'profileCard', 0),
  (2, 'p', 15, 'flair.egg', 'richListFlair', 0),
  (2, 'p', 16, 'box.s2.p16', 'box', 2),
  (2, 'p', 17, 'advisor.s2.patience', 'advisorLine', 0),
  (2, 'p', 19, 'gold.s2.p19', 'gold', 36),
  (2, 'p', 20, 'spring.jewel', 'artifact', 0),
  (2, 'p', 21, 'backdrop.dawn.s2', 'backdrop', 0),
  (2, 'p', 22, 'card.c.yacht', 'companyCard', 0),
  (2, 'p', 24, 'backdrop.marble.s2', 'backdrop', 0),
  (2, 'p', 25, 'box.s2.p25', 'box', 3),
  (2, 'p', 26, 'card.p.dawn', 'profileCard', 0),
  (2, 'p', 27, 'xp.s2.p27', 'xp', 250),
  (2, 'p', 28, 'trade.gilded.s2', 'tradePlate', 0),
  (2, 'p', 29, 'gold.s2.p29', 'gold', 50),
  (2, 'p', 30, 'outfit.s2.crown', 'outfit', 0),
  (2, 'p', 31, 'outfit.s2.daffodil', 'outfit', 0),
  (2, 'p', 32, 'box.s2.p32', 'box', 2),
  (2, 'p', 33, 'backdrop.s2.tulipfield', 'backdrop', 0),
  (2, 'p', 34, 'outfit.s2.tulip', 'outfit', 0),
  (2, 'p', 35, 'flair.s2.daisychain', 'richListFlair', 0),
  (2, 'p', 36, 'gold.s2.p36', 'gold', 40),
  (2, 'p', 37, 'outfit.s2.blossombrocade', 'outfit', 0),
  (2, 'p', 38, 'box.s2.p38', 'box', 2),
  (2, 'p', 39, 'backdrop.s2.greenhouse', 'backdrop', 0),
  (2, 'p', 40, 'gold.s2.p40', 'gold', 45),
  (2, 'p', 41, 'outfit.s2.harestitch', 'outfit', 0),
  (2, 'p', 42, 'flair.s2.petals', 'richListFlair', 0),
  (2, 'p', 43, 'box.s2.p43', 'box', 3),
  (2, 'p', 44, 'outfit.s2.marketlinen', 'outfit', 0),
  (2, 'p', 45, 'backdrop.s2.blossomlane', 'backdrop', 0),
  (2, 'p', 46, 'gold.s2.p46', 'gold', 55),
  (2, 'p', 47, 'outfit.s2.orchardgala', 'outfit', 0),
  (2, 'p', 48, 'flair.s2.goldegg', 'richListFlair', 0),
  (2, 'p', 49, 'xp.s2.p49', 'xp', 250),
  (2, 'p', 50, 'outfit.s2.mantle', 'outfit', 0),
  (2, 'f', 33, 'outfit.s2.greenhousesmock', 'outfit', 0),
  (2, 'f', 36, 'box.s2.f36', 'box', 1),
  (2, 'f', 40, 'outfit.s2.meadowknit', 'outfit', 0),
  (2, 'f', 43, 'gold.s2.f43', 'gold', 40),
  (2, 'f', 46, 'backdrop.s2.meadow', 'backdrop', 0),
  (2, 'f', 50, 'outfit.s2.springfinish', 'outfit', 0),
  (2, 'f', 12, 'card.aurora', 'bankCard', 0),
  (3, 'f', 1, 'outfit.s3.deckpolo', 'outfit', 0),
  (3, 'f', 3, 'backdrop.s3.promenade', 'backdrop', 0),
  (3, 'f', 6, 'xp.s3.f6', 'xp', 250),
  (3, 'f', 10, 'box.s3.f10', 'box', 1),
  (3, 'f', 13, 'outfit.s3.terraceshirt', 'outfit', 0),
  (3, 'f', 16, 'box.s3.f16', 'box', 1),
  (3, 'f', 20, 'gold.s3.f20', 'gold', 12),
  (3, 'f', 23, 'backdrop.s3.marinamorning', 'backdrop', 0),
  (3, 'f', 26, 'box.s3.f26', 'box', 1),
  (3, 'f', 30, 'outfit.s3.finisher', 'outfit', 0),
  (3, 'p', 1, 'outfit.s3.azurelinen', 'outfit', 0),
  (3, 'p', 2, 'outfit.s3.sailorstripe', 'outfit', 0),
  (3, 'p', 3, 'xp.s3.p3', 'xp', 250),
  (3, 'p', 4, 'box.s3.p4', 'box', 2),
  (3, 'p', 5, 'backdrop.s3.azurebay', 'backdrop', 0),
  (3, 'p', 6, 'outfit.s3.coralblazer', 'outfit', 0),
  (3, 'p', 7, 'gold.s3.p7', 'gold', 12),
  (3, 'p', 8, 'flair.s3.seashell', 'richListFlair', 0),
  (3, 'p', 9, 'outfit.s3.harbourwind', 'outfit', 0),
  (3, 'p', 10, 'box.s3.p10', 'box', 2),
  (3, 'p', 11, 'outfit.s3.sunsetsilk', 'outfit', 0),
  (3, 'p', 12, 'outfit.s3.regatta', 'outfit', 0),
  (3, 'p', 13, 'gold.s3.p13', 'gold', 18),
  (3, 'p', 14, 'backdrop.s3.cabanabeach', 'backdrop', 0),
  (3, 'p', 15, 'flair.s3.sunglint', 'richListFlair', 0),
  (3, 'p', 16, 'box.s3.p16', 'box', 2),
  (3, 'p', 17, 'outfit.s3.marinaevening', 'outfit', 0),
  (3, 'p', 18, 'xp.s3.p18', 'xp', 250),
  (3, 'p', 19, 'gold.s3.p19', 'gold', 18),
  (3, 'p', 20, 'flair.s3.anchor', 'richListFlair', 0),
  (3, 'p', 21, 'backdrop.s3.yachtsunset', 'backdrop', 0),
  (3, 'p', 22, 'outfit.s3.terracotta', 'outfit', 0),
  (3, 'p', 23, 'gold.s3.p23', 'gold', 24),
  (3, 'p', 24, 'backdrop.s3.casinoterrace', 'backdrop', 0),
  (3, 'p', 25, 'box.s3.p25', 'box', 2),
  (3, 'p', 26, 'outfit.s3.yachtclub', 'outfit', 0),
  (3, 'p', 27, 'outfit.s3.casinotux', 'outfit', 0),
  (3, 'p', 28, 'flair.s3.champagne', 'richListFlair', 0),
  (3, 'p', 29, 'gold.s3.p29', 'gold', 24),
  (3, 'p', 30, 'outfit.s3.crown', 'outfit', 0),
  (3, 'p', 31, 'outfit.s3.seersucker', 'outfit', 0),
  (3, 'p', 32, 'box.s3.p32', 'box', 2),
  (3, 'p', 33, 'backdrop.s3.lemongrove', 'backdrop', 0),
  (3, 'p', 34, 'outfit.s3.cabana', 'outfit', 0),
  (3, 'p', 35, 'flair.s3.goldwave', 'richListFlair', 0),
  (3, 'p', 36, 'gold.s3.p36', 'gold', 12),
  (3, 'p', 37, 'outfit.s3.cannes', 'outfit', 0),
  (3, 'p', 38, 'box.s3.p38', 'box', 2),
  (3, 'p', 39, 'backdrop.s3.hillvilla', 'backdrop', 0),
  (3, 'p', 40, 'gold.s3.p40', 'gold', 18),
  (3, 'p', 41, 'outfit.s3.dunekaftan', 'outfit', 0),
  (3, 'p', 42, 'flair.s3.beam', 'richListFlair', 0),
  (3, 'p', 43, 'box.s3.p43', 'box', 3),
  (3, 'p', 44, 'outfit.s3.sapphire', 'outfit', 0),
  (3, 'p', 45, 'backdrop.s3.hotelpool', 'backdrop', 0),
  (3, 'p', 46, 'gold.s3.p46', 'gold', 24),
  (3, 'p', 47, 'outfit.s3.whitetux', 'outfit', 0),
  (3, 'p', 48, 'flair.s3.neonpalm', 'richListFlair', 0),
  (3, 'p', 50, 'outfit.s3.sunsetrobe', 'outfit', 0),
  (3, 'f', 33, 'outfit.s3.boattee', 'outfit', 0),
  (3, 'f', 36, 'box.s3.f36', 'box', 1),
  (3, 'f', 40, 'outfit.s3.resortshirt', 'outfit', 0),
  (3, 'f', 43, 'gold.s3.f43', 'gold', 12),
  (3, 'f', 46, 'backdrop.s3.palmboulevard', 'backdrop', 0),
  (3, 'f', 50, 'outfit.s3.seasoncoat', 'outfit', 0),
  (3, 'p', 49, 'screen.yachtsunset', 'screenBackground', 0);

insert into private.store_level_rewards (level, gold) values
  (2, 1),
  (3, 1),
  (4, 1),
  (5, 1),
  (6, 1),
  (7, 1),
  (8, 1),
  (9, 1),
  (10, 2),
  (11, 2),
  (12, 2),
  (13, 2),
  (14, 2),
  (15, 2),
  (16, 2),
  (17, 2),
  (18, 2),
  (19, 2),
  (20, 4),
  (21, 2),
  (22, 2),
  (23, 2),
  (24, 2),
  (25, 2),
  (26, 2),
  (27, 2),
  (28, 2),
  (29, 2),
  (30, 4),
  (31, 3),
  (32, 3),
  (33, 3),
  (34, 3),
  (35, 3),
  (36, 3),
  (37, 3),
  (38, 3),
  (39, 3),
  (40, 6),
  (41, 3),
  (42, 3),
  (43, 3),
  (44, 3),
  (45, 3),
  (46, 3),
  (47, 3),
  (48, 3),
  (49, 3),
  (50, 6),
  (51, 3),
  (52, 3),
  (53, 3),
  (54, 3),
  (55, 3),
  (56, 3),
  (57, 3),
  (58, 3),
  (59, 3),
  (60, 6),
  (61, 4),
  (62, 4),
  (63, 4),
  (64, 4),
  (65, 4),
  (66, 4),
  (67, 4),
  (68, 4),
  (69, 4),
  (70, 8),
  (71, 4),
  (72, 4),
  (73, 4),
  (74, 4),
  (75, 4),
  (76, 4),
  (77, 4),
  (78, 4),
  (79, 4),
  (80, 8),
  (81, 4),
  (82, 4),
  (83, 4),
  (84, 4),
  (85, 4),
  (86, 4),
  (87, 4),
  (88, 4),
  (89, 4),
  (90, 8),
  (91, 4),
  (92, 4),
  (93, 4),
  (94, 4),
  (95, 4),
  (96, 4),
  (97, 4),
  (98, 4),
  (99, 4),
  (100, 100);

insert into private.store_retired (id, gold) values
  ('gold.theme.sage', 15),
  ('gold.theme.amber', 35),
  ('gold.theme.indigo', 80),
  ('av.key', 15),
  ('av.paw', 15),
  ('av.tortoise', 15),
  ('av.summit', 15),
  ('av.sailboat', 35),
  ('av.workshop', 35),
  ('av.jet', 35),
  ('av.toast', 35),
  ('av.diamond', 80),
  ('av.goldstar', 80),
  ('av.sleight', 80),
  ('gold.plate.pewter', 15),
  ('gold.plate.ribbon', 15),
  ('gold.plate.chalk', 15),
  ('gold.plate.woodsign', 15),
  ('gold.plate.tape', 15),
  ('gold.plate.copper', 35),
  ('gold.plate.brassplaque', 35),
  ('gold.plate.enamel', 35),
  ('gold.plate.slate', 35),
  ('gold.plate.neonbar', 80),
  ('gold.plate.marbleslab', 80),
  ('gold.plate.carbon', 80),
  ('gold.plate.onyx', 80),
  ('face.8', 20),
  ('face.9', 20),
  ('face.10', 20),
  ('face.11', 60),
  ('face.12', 60),
  ('face.13', 60),
  ('face.14', 260),
  ('face.15', 260);

insert into private.store_gold_products (product_id, kind, gold, box_kind, box_count) values
  ('com.ledger.gold.pouch', 'gold', 20, null, 0),
  ('com.ledger.gold.purse', 'gold', 55, null, 0),
  ('com.ledger.gold.chest', 'gold', 120, null, 0),
  ('com.ledger.gold.vault', 'gold', 260, null, 0),
  ('com.ledger.gold.hoard', 'gold', 700, null, 0),
  ('com.ledger.season.bundle', 'pass', 10, 'cabinet', 1),
  ('com.ledger.season.levels', 'pass', 10, 'cabinet', 1),
  ('com.ledger.pro', 'perk', 250, null, 0),
  ('com.ledger.pro.yearly', 'perk', 250, null, 0),
  ('com.ledger.founder', 'perk', 600, null, 0),
  ('com.ledger.plus.monthly', 'plan', 0, null, 0),
  ('com.ledger.plus.yearly', 'plan', 0, null, 0);

insert into private.store_money_packs (id, gold, bonus_percent, free) values
  ('handful', 10, 0, false),
  ('bundle', 50, 5, false),
  ('case', 125, 10, false),
  ('safe', 250, 15, false),
  ('mountain', 530, 20, false),
  ('free', 2, 0, true);

insert into private.store_services (id, price) values
  ('companyNameSkip', 15),
  ('usernameChange', 20);

create or replace function private.store_setting(k text) returns int language sql immutable as $$
  select ('{"eventEpochDay": 739922, "eventRotationDays": 14, "founderLastSeason": 1, "founderPassTiers": 10, "freeMoneyPerDay": 2, "levelsTiers": 10, "moneyPackWeeklyGold": 1060, "seasonDays": 182}'::jsonb ->> k)::int;
$$;
-- store catalog end

$mig0081$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0081', 'pass_rewards');
    raise notice 'applied 0081';
  else
    raise notice 'already applied 0081';
  end if;
end $run0081$;

do $run0082$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0082') then
    execute $mig0082$
create or replace function public.send_chat(p_thread text, p_kind text, p_body text, p_data jsonb, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); m public.chat_messages; b text := btrim(coalesce(p_body, '')); mem uuid[]; u uuid;
begin
  if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into m from public.chat_messages where sender_id = uid and request_id = p_request;
  if found then return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at), 'replayed', true); end if;
  mem := private.chat_members(p_thread);
  if not (uid = any (mem)) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  if p_kind not in ('text', 'offer', 'figures', 'payTrack', 'vote') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and split_part(p_thread, ':', 1) <> 'friend' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'offer' and split_part(p_thread, ':', 1) = 'deal' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and (char_length(b) not between 1 and 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
  if (select count(*) from public.chat_messages where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into public.chat_messages (thread, sender_id, kind, body, data, request_id) values (p_thread, uid, p_kind, b, coalesce(p_data, '{}'::jsonb), p_request) returning * into m;
  foreach u in array mem loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat', p_thread); end if;
  end loop;
  return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at));
end $$;

$mig0082$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0082', 'deal_cards');
    raise notice 'applied 0082';
  else
    raise notice 'already applied 0082';
  end if;
end $run0082$;

do $run0083$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0083') then
    execute $mig0083$
create or replace function private.pass_tier_ceiling(uid uuid, n int, p_reported int) returns int language plpgsql security definer set search_path = '' as $$
declare lvl int; reported int := least(7000, greatest(0, coalesce(p_reported, 0))); kept int; xp int; bonus int;
        days int := greatest(1, (private.utc_today() - private.season_start(n)) + 1); paced int;
begin
  if private.is_admin(uid) then return 50; end if;
  select level into lvl from public.profiles where id = uid;
  if coalesce(lvl, 1) > 1 then reported := least(reported, private.level_xp_ceiling(lvl)); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (uid, n, reported)
    on conflict (user_id, season) do update set xp = greatest(public.pass_season_xp.xp, excluded.xp), updated_at = now();
  select s.xp into kept from public.pass_season_xp s where s.user_id = uid and s.season = n;
  bonus := coalesce((select bonus_tiers from public.pass_owners where user_id = uid and season = n), 0);
  paced := (days * 200 + ceil(days / 7.0)::int * 120 + ceil(days / 30.0)::int * 240) / 180;
  xp := coalesce(kept, 0) + bonus * 140;
  return least(50, xp / 140, paced + bonus);
end $$;
revoke all on function private.pass_tier_ceiling(uuid, int, int) from public, anon, authenticated;

drop policy if exists saves_own on public.save_blobs;
create policy saves_read_own on public.save_blobs for select to authenticated using (user_id = (select auth.uid()));
revoke insert, update, delete, truncate on public.save_blobs from anon, authenticated;

create index if not exists gift_codes_created_by_fk on private.gift_codes (created_by);
create index if not exists admin_audit_actor_id_fk on public.admin_audit (actor_id);
create index if not exists admin_code_attempts_user_id_fk on public.admin_code_attempts (user_id);
create index if not exists admin_codes_redeemed_by_fk on public.admin_codes (redeemed_by);
create index if not exists artifact_defs_collection_id_fk on public.artifact_defs (collection_id);
create index if not exists association_applications_applicant_id_fk on public.association_applications (applicant_id);
create index if not exists association_bans_club_id_fk on public.association_bans (club_id);
create index if not exists auction_notices_auction_id_fk on public.auction_notices (auction_id);
create index if not exists auctions_winner_id_fk on public.auctions (winner_id);
create index if not exists bot_companies_trade_id_fk on public.bot_companies (trade_id);
create index if not exists chat_reads_user_id_fk on public.chat_reads (user_id);
create index if not exists convictions_report_id_fk on public.convictions (report_id);
create index if not exists country_offices_holder_id_fk on public.country_offices (holder_id);
create index if not exists country_policy_updated_by_fk on public.country_policy (updated_by);
create index if not exists desk_requests_listing_id_fk on public.desk_requests (listing_id);
create index if not exists election_candidates_candidate_id_fk on public.election_candidates (candidate_id);
create index if not exists election_voters_voter_id_fk on public.election_voters (voter_id);
create index if not exists elections_winner_id_fk on public.elections (winner_id);
create index if not exists exchange_trades_buyer_id_fk on public.exchange_trades (buyer_id);
create index if not exists exchange_trades_seller_id_fk on public.exchange_trades (seller_id);
create index if not exists gold_purchases_pack_id_fk on public.gold_purchases (pack_id);
create index if not exists gold_purchases_user_id_fk on public.gold_purchases (user_id);
create index if not exists gov_confirmations_decided_by_fk on public.gov_confirmations (decided_by);
create index if not exists gov_confirmations_proposer_id_fk on public.gov_confirmations (proposer_id);
create index if not exists market_listings_buyer_id_fk on public.market_listings (buyer_id);
create index if not exists push_outbox_user_id_fk on public.push_outbox (user_id);
create index if not exists reports_reporter_id_fk on public.reports (reporter_id);
create index if not exists reports_target_id_fk on public.reports (target_id);
create index if not exists startup_holdings_owner_id_fk on public.startup_holdings (owner_id);
create index if not exists startup_offers_buyer_id_fk on public.startup_offers (buyer_id);
create index if not exists supply_listings_trade_id_line_id_fk on public.supply_listings (trade_id, line_id);
create index if not exists venture_buybacks_buyer_id_fk on public.venture_buybacks (buyer_id);
create index if not exists venture_buybacks_proposed_by_fk on public.venture_buybacks (proposed_by);
create index if not exists venture_invites_invitee_id_fk on public.venture_invites (invitee_id);
create index if not exists venture_items_proposed_by_fk on public.venture_items (proposed_by);
create index if not exists venture_meeting_shares_member_id_fk on public.venture_meeting_shares (member_id);
create index if not exists venture_meetings_called_by_fk on public.venture_meetings (called_by);
create index if not exists venture_votes_member_id_fk on public.venture_votes (member_id);
create index if not exists world_rules_updated_by_fk on public.world_rules (updated_by);

$mig0083$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0083', 'audit_fixes');
    raise notice 'applied 0083';
  else
    raise notice 'already applied 0083';
  end if;
end $run0083$;

do $run0084$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0084') then
    execute $mig0084$
create table private.store_testers (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  added_at timestamptz not null default now()
);
create table private.store_flags (
  key text primary key,
  enabled boolean not null default false
);
insert into private.store_flags (key, enabled) values ('sandbox_open', false);

create or replace function private.sandbox_allowed(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_admin(uid)
      or exists (select 1 from private.store_testers t where t.user_id = uid)
      or coalesce((select f.enabled from private.store_flags f where f.key = 'sandbox_open'), false);
$$;

create or replace function public.admin_set_store_tester(p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  if p_user is null or p_on is null or not exists (select 1 from public.profiles where id = p_user) then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if p_on then insert into private.store_testers (user_id) values (p_user) on conflict do nothing;
  else delete from private.store_testers where user_id = p_user; end if;
end $$;

create or replace function public.admin_set_sandbox_open(p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  if p_on is null then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  update private.store_flags set enabled = p_on where key = 'sandbox_open';
end $$;
revoke all on function private.sandbox_allowed(uuid), public.admin_set_store_tester(uuid, boolean), public.admin_set_sandbox_open(boolean) from public, anon, authenticated;
grant execute on function public.admin_set_store_tester(uuid, boolean), public.admin_set_sandbox_open(boolean) to authenticated;

CREATE OR REPLACE FUNCTION public.grant_purchase(p_user uuid, p_original_transaction_id text, p_product_id text, p_tx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare pr private.store_gold_products; w public.gold_wallets; owner uuid; total int := 0; v_season int := private.current_season();
        v_perk text; tiers int := 0; got int; token text;
begin
  perform private.check_transaction(p_original_transaction_id, p_product_id, p_tx);
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  token := nullif(lower(coalesce(p_tx ->> 'appAccountToken', '')), '');
  if token is not null and token <> p_user::text then raise exception 'wrong_account' using errcode = 'P0001'; end if;
  if nullif(p_tx ->> 'revocationDate', '') is not null then
    return private.revoke_transaction(p_original_transaction_id) || jsonb_build_object('granted', false, 'state', private.store_state_for(p_user));
  end if;
  if coalesce(p_tx ->> 'environment', '') <> 'Production' and not private.sandbox_allowed(p_user) then
    raise exception 'sandbox_purchase' using errcode = 'P0001';
  end if;
  select * into pr from private.store_gold_products where product_id = p_product_id;
  if not found then raise exception 'unknown_product' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || p_user::text));

  if pr.kind = 'plan' then
    insert into public.store_plans (original_transaction_id, user_id, product_id, expires_at)
      values (p_original_transaction_id, p_user, p_product_id, to_timestamp(nullif(p_tx ->> 'expiresDate', '')::numeric / 1000))
      on conflict (original_transaction_id, user_id) do update
        set expires_at = greatest(public.store_plans.expires_at, excluded.expires_at), product_id = excluded.product_id, updated_at = now();
    if (select count(*) from public.store_plans where original_transaction_id = p_original_transaction_id) > 3 then
      raise exception 'too_many_accounts' using errcode = 'P0001';
    end if;
    return jsonb_build_object('granted', true, 'kind', 'plan', 'gold', 0, 'state', private.store_state_for(p_user));
  end if;

  select user_id into owner from public.store_transactions where original_transaction_id = p_original_transaction_id;
  if owner is not null then
    return jsonb_build_object('granted', false, 'reason', case when owner = p_user then 'already' else 'other_account' end, 'gold', 0,
                              'state', private.store_state_for(p_user));
  end if;
  w := private.wallet(p_user);
  if pr.kind = 'gold' then
    total := pr.gold + case when w.first_purchase_done then 0 else pr.gold / 2 end;
    update public.gold_wallets set first_purchase_done = true where user_id = p_user;
  elsif pr.kind = 'pass' then
    total := pr.gold;
    if pr.box_kind is not null and pr.box_count > 0 then perform private.add_boxes(p_user, pr.box_kind, pr.box_count); end if;
    tiers := case when p_product_id = 'com.ledger.season.levels' then private.store_setting('levelsTiers') else 0 end;
    insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, v_season, p_product_id, tiers)
      on conflict (user_id, season) do update set bonus_tiers = greatest(public.pass_owners.bonus_tiers, excluded.bonus_tiers);
  elsif pr.kind = 'perk' then
    v_perk := case when p_product_id = 'com.ledger.founder' then 'founder' else 'pro' end;
    if not exists (select 1 from public.store_perks k where k.user_id = p_user and k.perk = v_perk) then
      total := pr.gold;
      insert into public.store_perks (user_id, perk, original_transaction_id, gold) values (p_user, v_perk, p_original_transaction_id, total);
    end if;
    if v_perk = 'founder' and v_season = 1 then
      insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, 1, 'founder', private.store_setting('founderPassTiers'))
        on conflict do nothing;
      get diagnostics got = row_count;
      if got > 0 then tiers := private.store_setting('founderPassTiers'); end if;
    end if;
  end if;
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id, environment, gold, box_kind, box_count, season)
    values (p_original_transaction_id, p_user, p_product_id, left(coalesce(p_tx ->> 'transactionId', p_original_transaction_id), 64),
            left(coalesce(p_tx ->> 'environment', ''), 20), total, pr.box_kind, pr.box_count, v_season);
  perform private.store_credit(p_user, total, 'purchase', p_original_transaction_id);
  return jsonb_build_object('granted', true, 'kind', pr.kind, 'gold', total, 'boxKind', pr.box_kind, 'boxes', pr.box_count,
                            'passTiers', tiers, 'season', v_season, 'state', private.store_state_for(p_user));
end $function$;

CREATE OR REPLACE FUNCTION private.board_const(k text)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case k when 'weeks_per_day' then 40 when 'week_slack' then 10 when 'start_nok' then 5000000 when 'curve' then 1.04
                when 'max_nok' then 200000000000 when 'step' then 1.08 when 'step_nok' then 2000000 when 'review_nok' then 10000000000 end::numeric;
$function$;

CREATE OR REPLACE FUNCTION public.read_leaderboards(p_scope text DEFAULT 'global'::text, p_limit integer DEFAULT 300)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[]; my_fx numeric;
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  my_fx := private.market_fx(private.country_currency(my_country));
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week,
             round(e.net_worth * private.market_fx(private.country_currency(p.country_code)) / my_fx, 2) as net_worth,
             round(e.trading_result * private.market_fx(private.country_currency(p.country_code)) / my_fx, 2) as trading_result
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and e.net_worth * private.market_fx(private.country_currency(p.country_code)) <= private.board_const('review_nok')
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result))
      from (select * from a union select * from b) x), '[]'::jsonb);
end $function$;

create table private.save_history (
  user_id uuid not null references public.profiles (id) on delete cascade,
  slot int not null,
  rev bigint not null,
  payload text not null,
  saved_at timestamptz not null,
  primary key (user_id, slot, rev)
);

CREATE OR REPLACE FUNCTION public.save_game(p_slot integer, p_payload text, p_expect bigint DEFAULT NULL::bigint, p_force boolean DEFAULT false, p_device text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); cur public.save_blobs;
begin
  if p_slot is null or p_slot not between 0 and 9 or p_payload is null or char_length(p_payload) > 8000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_lease(uid, p_device);
  select * into cur from public.save_blobs where user_id = uid and slot = p_slot for update;
  if not found then
    insert into public.save_blobs (user_id, slot, payload, version, updated_at, rev) values (uid, p_slot, p_payload, 1, now(), 1);
    return jsonb_build_object('rev', 1);
  end if;
  if not p_force and coalesce(p_expect, 0) <> cur.rev then raise exception 'save_conflict' using errcode = 'P0001'; end if;
  insert into private.save_history (user_id, slot, rev, payload, saved_at) values (uid, p_slot, cur.rev, cur.payload, cur.updated_at)
    on conflict do nothing;
  delete from private.save_history h where h.user_id = uid and h.slot = p_slot
     and h.rev not in (select x.rev from private.save_history x where x.user_id = uid and x.slot = p_slot order by x.rev desc limit 3);
  update public.save_blobs set payload = p_payload, updated_at = now(), rev = cur.rev + 1 where user_id = uid and slot = p_slot;
  return jsonb_build_object('rev', cur.rev + 1);
end $function$;

create or replace function public.save_backups(p_slot int) returns jsonb
language sql security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('rev', h.rev, 'savedAt', h.saved_at, 'bytes', octet_length(h.payload)) order by h.rev desc), '[]'::jsonb)
    from private.save_history h where h.user_id = private.require_player() and h.slot = p_slot;
$$;

create or replace function public.restore_save_backup(p_slot int, p_rev bigint, p_device text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h private.save_history;
begin
  perform private.require_lease(uid, p_device);
  select * into h from private.save_history where user_id = uid and slot = p_slot and rev = p_rev;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('rev', h.rev, 'savedAt', h.saved_at, 'payload', h.payload);
end $$;
revoke all on function public.save_backups(int), public.restore_save_backup(int, bigint, text) from public, anon;
grant execute on function public.save_backups(int), public.restore_save_backup(int, bigint, text) to authenticated;

CREATE OR REPLACE FUNCTION public.send_friend_gift(p_to uuid, p_def_id text, p_serial integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); gid uuid; got int;
begin
  if p_to is null or p_to = uid then raise exception 'cannot_target_self' using errcode = 'P0001'; end if;
  if p_def_id is null or char_length(p_def_id) not between 1 and 80 or p_serial is null or p_serial < 1 then raise exception 'invalid_gift' using errcode = 'P0001'; end if;
  if coalesce((select u.is_anonymous from auth.users u where u.id = uid), false) then raise exception 'link_account' using errcode = 'P0001'; end if;
  if not exists (select 1 from private.friend_ids(uid) f where f = p_to) then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  delete from public.store_cabinet k
   where k.user_id = uid and k.def_id = p_def_id and k.serial = p_serial and k.origin <> 'bought' and k.source <> 'import_late'
     and not coalesce((select i.bound from private.store_items i where i.id = p_def_id), true);
  get diagnostics got = row_count;
  if got = 0 then raise exception 'not_yours' using errcode = 'P0001'; end if;
  begin
    insert into public.friend_gifts (sender_id, recipient_id, sender_name, def_id, serial)
      values (uid, p_to, private.display_name(uid), p_def_id, p_serial) returning id into gid;
  exception when unique_violation then
    raise exception 'gift_limit' using errcode = 'P0001';
  end;
  return gid;
end $function$;

CREATE OR REPLACE FUNCTION private.run_due_jobs()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare j public.job_runs; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_claims text := current_setting('request.jwt.claims', true);
begin
  for j in select * from public.job_runs where last_run is null or last_run + every <= now() order by name for update skip locked loop
    update public.job_runs set last_run = now() where name = j.name;
    begin
      if j.name = 'auctions' then perform private.settle_due_auctions();
      elsif j.name = 'bots' then perform private.bot_tick();
      elsif j.name = 'orders' then perform private.expire_orders();
      elsif j.name = 'supply' then perform private.run_supply_week(date_trunc('week', now())::date - 7);
      elsif j.name = 'startups' then perform private.run_startup_expiry();
      elsif j.name = 'ventures' then perform private.run_venture_housekeeping();
      elsif j.name = 'news' then perform private.run_news_cleanup();
      elsif j.name = 'elections' then perform private.run_election_cycle();
      elsif j.name = 'market' then perform private.market_tick();
      elsif j.name = 'exchange' then perform private.exchange_tick();
      end if;
      n := n + 1;
    exception when others then
      raise warning 'job % failed: %', j.name, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claims', coalesce(was_claims, ''), true);
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.register_push_token(p_token text, p_environment text, p_categories text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if p_token is null or p_token !~ '^[0-9a-f]{64,200}$' or p_environment not in ('sandbox', 'production') then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  insert into public.device_tokens (token, user_id, environment, categories)
    values (p_token, uid, p_environment, coalesce(p_categories, '{}'::text[]))
    on conflict (token) do update set user_id = uid, environment = excluded.environment, categories = excluded.categories, updated_at = now();
end;
$function$;

$mig0084$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0084', 'server_trust');
    raise notice 'applied 0084';
  else
    raise notice 'already applied 0084';
  end if;
end $run0084$;

do $run0085$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0085') then
    execute $mig0085$
create table private.pass_settlements (
  user_id uuid not null references public.profiles (id) on delete cascade,
  season int not null,
  rewards int not null default 0,
  settled_at timestamptz not null default now(),
  primary key (user_id, season)
);
revoke all on private.pass_settlements from public, anon, authenticated;

create or replace function private.settle_pass_seasons(uid uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_now int := private.current_season(); n int; top int; prem boolean; rw private.store_pass_rewards; got int; s int; rar text; paid int; total int := 0;
begin
  for n in select x.season from public.pass_season_xp x
            where x.user_id = uid and x.season < v_now
              and not exists (select 1 from private.pass_settlements p where p.user_id = uid and p.season = x.season)
            order by x.season loop
    insert into private.pass_settlements (user_id, season) values (uid, n) on conflict do nothing;
    get diagnostics got = row_count;
    continue when got = 0;
    top := private.pass_tier_ceiling(uid, n, 0);
    prem := private.has_premium(uid, n);
    paid := 0;
    for rw in select * from private.store_pass_rewards r
               where r.season = private.pass_season_def(n) and r.tier <= top and (r.track = 'f' or prem)
               order by r.tier, r.track loop
      insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, n, rw.track, rw.tier, rw.reward_id) on conflict do nothing;
      get diagnostics got = row_count;
      continue when got = 0;
      paid := paid + 1;
      if rw.kind = 'gold' then
        perform private.store_credit(uid, rw.amount, 'pass_settled', n || rw.track || rw.tier);
        insert into public.grant_notices (user_id, gold) values (uid, rw.amount);
      elsif rw.kind = 'box' then
        perform private.add_boxes(uid, 'free', rw.amount);
        insert into public.grant_notices (user_id, box, boxes) values (uid, 'free', rw.amount);
      elsif rw.kind in ('profileCard', 'companyCard', 'artifact') then
        select i.rarity into rar from private.store_items i where i.id = rw.reward_id;
        s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
        perform private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
        insert into public.grant_notices (user_id, item) values (uid, rw.reward_id);
      elsif rw.kind <> 'xp' then
        insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
        insert into public.grant_notices (user_id, item) values (uid, rw.reward_id);
      end if;
    end loop;
    update private.pass_settlements set rewards = paid where user_id = uid and season = n;
    total := total + paid;
  end loop;
  return total;
end $$;
revoke all on function private.settle_pass_seasons(uuid) from public, anon, authenticated;

create or replace function public.claim_login_day() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w public.gold_wallets; v_today int := private.era_day(); n int; gold int; box int;
begin
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  perform private.settle_pass_seasons(uid);
  w := private.wallet(uid);
  if w.streak_day >= v_today then
    return jsonb_build_object('opened', false, 'count', w.streak_count, 'best', w.streak_best, 'gold', 0, 'boxes', 0, 'state', private.store_state_for(uid));
  end if;
  n := case when w.streak_day = 0 then 1 when v_today - w.streak_day <= 7 then w.streak_count + 1 else greatest(1, w.streak_count / 2) + 1 end;
  gold := least(3, 1 + n / 10);
  box := case when n % 7 = 0 then 1 else 0 end;
  update public.gold_wallets set streak_count = n, streak_best = greatest(streak_best, n), streak_day = v_today where user_id = uid;
  perform private.store_credit(uid, gold, 'login', v_today::text);
  if box > 0 then perform private.add_boxes(uid, 'free', box); end if;
  return jsonb_build_object('opened', true, 'count', n, 'best', greatest(w.streak_best, n), 'gold', gold, 'boxes', box, 'state', private.store_state_for(uid));
end $$;

$mig0085$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0085', 'progression');
    raise notice 'applied 0085';
  else
    raise notice 'already applied 0085';
  end if;
end $run0085$;
