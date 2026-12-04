-- Store price ladder, Elite box, event boxes in three tiers on a two-week rotation, live administrator prices and mission
-- loot (0038, 0041).
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.fund(u uuid, n int) returns void language sql as $$
  insert into public.gold_wallets (user_id, balance) values (u, n) on conflict (user_id) do update set balance = excluded.balance;
$$;

-- The share of a box's rolls that are epic or better, in weight out of 10000.
create function pg_temp.top_odds(k text) returns int language sql as $$
  select coalesce(sum(weight), 0)::int from private.store_box_rows where kind = k and rarity in ('epic', 'legendary');
$$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'admin', pg_temp.mk_player('Ada Ames');
insert into cast_ids select 'p', pg_temp.mk_player('Pia Player');
insert into cast_ids select 'q', pg_temp.mk_player('Quin Quick');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into public.admins (user_id) values (pg_temp.id('admin'));

-- The ladder: a guaranteed item costs clearly more than the box that may drop it; an Elite tier is the dearest of its
-- family with the best odds, an event box costs more than the usual box of its tier, and Elite has the dearest bundle.
do $$
declare premium int := private.box_price('grand'); epic int := private.rarity_price('epic'); legendary int := private.rarity_price('legendary');
        elite int := private.box_price('elite'); elite_bundle record;
begin
  if elite is null or elite <= greatest(private.box_price('cabinet'), private.box_price('grand')) then
    raise exception 'elite is not the dearest of the boxes: %', elite;
  end if;
  if private.box_price('cardElite') <= greatest(private.box_price('cardBasic'), private.box_price('cardPremium')) then
    raise exception 'the elite card pack is not the dearest pack';
  end if;
  if not (private.box_price('eventBasic') < private.box_price('eventPremium') and private.box_price('eventPremium') < private.box_price('eventElite')) then
    raise exception 'event box prices do not rise with the tier';
  end if;
  if private.box_price('eventBasic') <= private.box_price('cabinet') or private.box_price('eventPremium') <= private.box_price('grand')
     or private.box_price('eventElite') < elite then
    raise exception 'an event box is cheaper than the usual box of its tier';
  end if;
  if private.box_price('eventElite') <> (select max(private.box_price(kind)) from private.store_box_kinds) then
    raise exception 'the elite event box is not the dearest box';
  end if;
  if exists (select 1 from private.store_box_bundles where kind like 'event%') then raise exception 'an event box is sold in a bundle'; end if;
  if epic <= 3 * premium then raise exception 'a guaranteed epic (%) must cost more than three premium boxes (%)', epic, premium; end if;
  if legendary <= epic then raise exception 'legendary (%) must cost more than epic (%)', legendary, epic; end if;
  if private.rarity_price('rare') <= private.box_price('cabinet') then raise exception 'a guaranteed rare must cost more than a basic box'; end if;
  select * into elite_bundle from private.store_box_bundles where kind = 'elite';
  if not found then raise exception 'no elite bundle'; end if;
  if private.bundle_price(elite_bundle.id) >= elite_bundle.count * elite then raise exception 'the elite bundle saves nothing'; end if;
  if private.bundle_price(elite_bundle.id) <= (select max(private.bundle_price(id)) from private.store_box_bundles where kind <> 'elite') then
    raise exception 'the elite bundle is not the dearest bundle';
  end if;
  -- Every shelf price follows the ladder, and the shelf never sells a legendary.
  if exists (select 1 from private.store_shelf(private.era_day()) s join private.store_cosmetics c on c.id = s.id
              where s.price <> private.rarity_price(c.rarity) or c.rarity = 'legendary') then
    raise exception 'shelf price off the ladder';
  end if;
  if exists (select 1 from private.store_box_rows r where private.rarity_rank(r.rarity) >= 2 and r.prize in ('gold', 'money')) then
    raise exception 'cash or gold sits in an epic or legendary row';
  end if;
  if exists (select 1 from private.store_box_kinds k where not k.card_pack
              and (select prize from private.store_box_rows r where r.kind = k.kind order by pos desc limit 1) <> 'cosmetic') then
    raise exception 'the rarest row of a box is not a cosmetic';
  end if;
  if (select sum(weight) filter (where rarity = 'legendary') from private.store_box_rows where kind = 'elite')
     <= (select max(s) from (select sum(weight) filter (where rarity = 'legendary') s from private.store_box_rows
                                 where kind in ('free', 'cabinet', 'grand') group by kind) x) then
    raise exception 'elite does not have the best legendary odds of the boxes';
  end if;
  -- Event tiers: epic-and-better odds rise with the tier and are never below the usual box of the tier.
  if not (pg_temp.top_odds('eventBasic') < pg_temp.top_odds('eventPremium') and pg_temp.top_odds('eventPremium') < pg_temp.top_odds('eventElite')) then
    raise exception 'event odds do not rise with the tier';
  end if;
  if pg_temp.top_odds('eventBasic') < pg_temp.top_odds('cabinet') or pg_temp.top_odds('eventPremium') < pg_temp.top_odds('grand')
     or pg_temp.top_odds('eventElite') < pg_temp.top_odds('elite') then
    raise exception 'an event box has worse odds than the usual box of its tier';
  end if;
  if (select coalesce(sum(weight), 0) from private.store_box_rows where kind = 'eventElite' and rarity = 'legendary')
     < (select sum(weight) from private.store_box_rows where kind = 'elite' and rarity = 'legendary') then
    raise exception 'the elite event box has worse legendary odds than the elite box';
  end if;
  if (select sum(weight) from private.store_box_rows where kind = 'eventPremium' and rarity = 'legendary')
     >= (select sum(weight) from private.store_box_rows where kind = 'eventElite' and rarity = 'legendary') then
    raise exception 'the elite event box does not have the best legendary odds of its event';
  end if;
  if exists (select 1 from private.store_box_kinds where kind ~ '^event[1-6]$') or exists (select 1 from private.store_box_rows where kind ~ '^event[1-6]$')
     or (select count(*) from private.store_box_kinds where kind like 'event%') <> 3 then
    raise exception 'the event boxes are not exactly the three tiers';
  end if;
end $$;

-- Event loot: each event has 12 epic and 6 legendary items of its own, split over three tiers, and they appear nowhere else.
do $$
declare d int; p uuid := pg_temp.id('p'); r jsonb; got text; i int; ev text; k text; n int;
begin
  if (select count(*) from private.store_event_sets) < 12 then raise exception 'fewer than 12 event sets'; end if;
  if (select count(distinct i.item_id) from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id
       where c.kind not in ('bankCard', 'screenBackground')) <> 216 then raise exception 'not 216 event items'; end if;
  if (select array_agg(distinct i.item_id order by i.item_id) from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id
       where c.kind in ('bankCard', 'screenBackground')) is distinct from array['card.alpine', 'screen.aurorapeaks', 'screen.velvetvault'] then
    raise exception 'the event skins are not the alpine card and the alpine and heist screens';
  end if;
  if exists (select 1 from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id join private.store_event_boxes b on b.id = i.box_id
              where c.kind in ('bankCard', 'screenBackground') and b.tier = 'basic') then
    raise exception 'a basic event box holds a skin';
  end if;
  if exists (select 1 from private.store_event_sets s
              where (select array_agg(b.tier order by b.kind) from private.store_event_boxes b where b.set_id = s.id) is distinct from array['basic', 'elite', 'premium']) then
    raise exception 'a set without its three tiers';
  end if;
  if exists (select 1 from private.store_event_boxes b where b.kind <> 'event' || initcap(b.tier)) then raise exception 'a tier with the wrong box kind'; end if;
  -- An item belongs to one event only, and a tier only holds items of its event.
  if exists (select 1 from private.store_event_items i join private.store_event_boxes b on b.id = i.box_id
              group by i.item_id having count(distinct b.set_id) > 1) then
    raise exception 'an event item sits in two events';
  end if;
  if exists (select 1 from private.store_event_items i where not exists (select 1 from private.store_event_boxes b where b.id = i.box_id)) then
    raise exception 'an event item without a box';
  end if;
  -- Elite holds all 12 epics and 6 legendaries; Premium fewer of each; Basic a few epics and no legendary; each tier holds the one below.
  if exists (select 1 from private.store_event_boxes b where b.tier = 'elite'
              and ((select count(*) from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id where i.box_id = b.id and i.rarity = 'epic' and c.kind not in ('bankCard', 'screenBackground')) <> 12
                or (select count(*) from private.store_event_items i where i.box_id = b.id and i.rarity = 'legendary') <> 6)) then
    raise exception 'an elite event box lacks an item of its event';
  end if;
  if exists (select 1 from private.store_event_boxes b where b.tier = 'premium'
              and ((select count(*) from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id where i.box_id = b.id and i.rarity = 'epic' and c.kind not in ('bankCard', 'screenBackground')) not between 5 and 11
                or (select count(*) from private.store_event_items i where i.box_id = b.id and i.rarity = 'legendary') not between 1 and 5)) then
    raise exception 'a premium event box has the wrong loot';
  end if;
  if exists (select 1 from private.store_event_boxes b where b.tier = 'basic'
              and ((select count(*) from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id where i.box_id = b.id and i.rarity = 'epic' and c.kind not in ('bankCard', 'screenBackground')) not between 2 and 6
                or exists (select 1 from private.store_event_items i where i.box_id = b.id and i.rarity <> 'epic'))) then
    raise exception 'a basic event box has the wrong loot';
  end if;
  if exists (select 1 from private.store_event_boxes lo join private.store_event_boxes hi on hi.set_id = lo.set_id
               and ((lo.tier = 'basic' and hi.tier = 'premium') or (lo.tier = 'premium' and hi.tier = 'elite'))
              join private.store_event_items i on i.box_id = lo.id
              where not exists (select 1 from private.store_event_items j where j.box_id = hi.id and j.item_id = i.item_id)) then
    raise exception 'a tier lacks an item of the tier below';
  end if;
  if exists (select 1 from private.store_box_rows where kind = 'eventBasic' and rarity = 'legendary') then raise exception 'the basic event box promises a legendary'; end if;
  if exists (select 1 from private.store_event_items i join private.store_cosmetics c on c.id = i.item_id where c.source <> 'event' or c.rarity <> i.rarity)
     or exists (select 1 from private.store_event_items i where not exists (select 1 from private.store_cosmetics c where c.id = i.item_id))
     or exists (select 1 from private.store_cosmetics c where c.source = 'event' and not exists (select 1 from private.store_event_items i where i.item_id = c.id)) then
    raise exception 'an event item is not an event-only cosmetic';
  end if;
  if exists (select 1 from private.store_event_items i join private.store_pass_rewards r on r.reward_id = i.item_id) then
    raise exception 'an event item is a pass reward';
  end if;
  for d in private.era_day() .. private.era_day() + 400 loop
    if exists (select 1 from private.store_shelf(d) s join private.store_event_items i on i.item_id = s.id) then raise exception 'event item on the shelf on day %', d; end if;
  end loop;
  begin
    perform private.gift_check(array[(select item_id from private.store_event_items limit 1)], '{}'::jsonb);
    raise exception 'an event item fits in a gift code';
  exception when others then
    if sqlerrm not like 'invalid_gift_item%' then raise; end if;
  end;

  -- Regular boxes never roll an event item; an event box's epic and legendary cosmetics come from its own tier.
  perform pg_temp.fund(p, 0);
  for i in 1..300 loop
    perform private.roll_box(p, case i % 3 when 0 then 'grand' when 1 then 'elite' else 'cabinet' end, true, 0, 'regular-roll-' || i);
  end loop;
  if exists (select 1 from public.cosmetic_grants g join private.store_event_items e on e.item_id = g.cosmetic_id where g.user_id = p) then
    raise exception 'a regular box rolled an event item';
  end if;
  foreach k in array array['eventBasic', 'eventPremium', 'eventElite'] loop
    ev := private.event_box(k);
    if ev is null then raise exception 'no % box today', k; end if;
    delete from public.cosmetic_grants g where g.user_id = p and exists (select 1 from private.store_event_items e where e.item_id = g.cosmetic_id);
    n := 0;
    for i in 1..200 loop
      r := private.roll_box(p, k, true, 0, k || '-roll-' || i);
      got := r -> 'content' ->> 'id';
      if r -> 'content' ->> 'type' = 'cosmetic' and private.rarity_rank(r ->> 'rarity') >= 2 then
        if not exists (select 1 from private.store_event_items e where e.item_id = got and e.box_id = ev and e.rarity = r ->> 'rarity') then
          raise exception '% gave % at %', k, got, r ->> 'rarity';
        end if;
        n := n + 1;
      elsif r -> 'content' ->> 'type' = 'cosmetic' and exists (select 1 from private.store_event_items e where e.item_id = got) then
        raise exception '% gave the event item % at %', k, got, r ->> 'rarity';
      end if;
      if k = 'eventBasic' and r ->> 'rarity' = 'legendary' then raise exception 'a basic event box rolled a legendary'; end if;
    end loop;
    if n = 0 then raise exception 'two hundred % boxes gave none of their exclusives', k; end if;
    if exists (select 1 from public.cosmetic_grants g join private.store_event_items e on e.item_id = g.cosmetic_id
                where g.user_id = p and not exists (select 1 from private.store_event_items m where m.box_id = ev and m.item_id = g.cosmetic_id)) then
      raise exception '% gave an item outside its tier', k;
    end if;
  end loop;
  -- The removed boxes cannot be opened or priced.
  begin
    perform private.roll_box(p, 'event3', true, 0, 'old-roll');
    raise exception 'a removed event box still rolls';
  exception when others then
    if sqlerrm <> 'unknown_item' then raise; end if;
  end;
end $$;

-- Rotation: the same three boxes for 14 days, a new set every 14 days, 12 rotations before a set comes back.
do $$
declare e int := private.store_setting('eventEpochDay'); n int := private.store_setting('eventRotationDays'); k int; sets text[] := '{}'; st jsonb;
begin
  if n <> 14 then raise exception 'rotation is % days', n; end if;
  for k in 0..11 loop
    if private.event_set(e + k * n) <> private.event_set(e + k * n + n - 1) then raise exception 'set changed inside rotation %', k; end if;
    if private.event_set(e + k * n) = private.event_set(e + (k + 1) * n) then raise exception 'set did not change after rotation %', k; end if;
    if private.event_box('eventBasic', e + k * n) = private.event_box('eventBasic', e + (k + 1) * n) then raise exception 'the basic box kept its loot'; end if;
    sets := sets || private.event_set(e + k * n);
  end loop;
  if (select count(distinct x) from unnest(sets) x) <> 12 then raise exception 'twelve rotations repeat a set: %', sets; end if;
  if private.event_set(e - 1) is null or private.event_box('eventElite', e - 20) is null then raise exception 'no set before the epoch'; end if;
  perform pg_temp.as_user(pg_temp.id('q'));
  st := public.store_state();
  if jsonb_array_length(st -> 'events' -> 'boxes') <> 3 or (st -> 'events' ->> 'set') <> private.event_set() then raise exception 'state lacks the event boxes'; end if;
  if (select array_agg(b ->> 'kind' order by (b ->> 'slot')::int) from jsonb_array_elements(st -> 'events' -> 'boxes') b)
     <> array['eventBasic', 'eventPremium', 'eventElite'] then
    raise exception 'event boxes out of tier order: %', st -> 'events' -> 'boxes';
  end if;
  if (st -> 'events' ->> 'title') is distinct from (select title from private.store_event_sets where id = private.event_set()) then
    raise exception 'state lacks the event name';
  end if;
  if (st -> 'prices' -> 'boxes' ->> 'elite')::int <> private.box_price('elite') then raise exception 'state lacks the prices'; end if;
  if (st -> 'prices' -> 'boxes' ->> 'eventBasic')::int <> private.box_price('eventBasic') or (st -> 'prices' -> 'boxes') ? 'event1' then
    raise exception 'state prices are not the three event tiers: %', st -> 'prices' -> 'boxes';
  end if;
  reset role;
end $$;

-- Prices an administrator sets apply to everyone at once; anyone else is refused.
do $$
declare a uuid := pg_temp.id('admin'); q uuid := pg_temp.id('q'); r jsonb; before int; st jsonb; b text := (select id from private.store_box_bundles order by price limit 1);
begin
  perform pg_temp.as_user(q);
  begin
    perform public.admin_set_price('box', 'grand', 1);
    raise exception 'a player changed a price';
  exception when others then
    if sqlerrm <> 'not_admin' then raise; end if;
  end;
  if private.box_price('grand') <> 75 then raise exception 'the refused change took effect'; end if;

  perform pg_temp.as_user(a);
  r := public.admin_set_price('box', 'grand', 90);
  if (r -> 'state' -> 'prices' -> 'boxes' ->> 'grand')::int <> 90 then raise exception 'admin answer lacks the new price'; end if;
  r := public.admin_set_price('bundle', b, 77);
  r := public.admin_set_price('rarity', 'epic', 300);
  begin
    perform public.admin_set_price('box', 'free', 5);
    raise exception 'the season box got a price';
  exception when others then
    if sqlerrm <> 'unknown_item' then raise; end if;
  end;
  begin
    perform public.admin_set_price('item', (select reward_id from private.store_pass_rewards where kind = 'outfit' limit 1), 5);
    raise exception 'a pass item got a price';
  exception when others then
    if sqlerrm <> 'unknown_item' then raise; end if;
  end;
  if not exists (select 1 from public.admin_audit where actor_id = a and action = 'store_price') then raise exception 'price change not audited'; end if;

  perform pg_temp.as_user(q);
  st := public.store_state();
  if (st -> 'prices' -> 'boxes' ->> 'grand')::int <> 90 or (st -> 'prices' -> 'bundles' ->> b)::int <> 77 or (st -> 'prices' -> 'rarity' ->> 'epic')::int <> 300 then
    raise exception 'another player does not see the new prices: %', st -> 'prices';
  end if;
  perform pg_temp.fund(q, 1000);
  before := pg_temp.gold(q);
  r := public.open_boxes('grand', 1, 'price-open-1');
  if before - pg_temp.gold(q) <> 90 - coalesce((select sum(delta) from public.gold_ledger where user_id = q and kind = 'box_gold' and ref = 'price-open-1:1'), 0) then
    raise exception 'a box was not charged the new price: %', before - pg_temp.gold(q);
  end if;
  before := pg_temp.gold(q);
  r := public.store_buy('bundle', b, 'price-bundle-1');
  if before - pg_temp.gold(q) <> 77 then raise exception 'a bundle was not charged the new price'; end if;

  perform pg_temp.as_user(a);
  r := public.admin_set_price('box', 'grand', null);
  if private.box_price('grand') <> 75 then raise exception 'clearing the price did not restore the catalogue'; end if;
  reset role;
end $$;

-- Buying and pricing the tiers: each opens at its own price, an administrator can price all three, the removed six are unknown.
do $$
declare a uuid := pg_temp.id('admin'); q uuid := pg_temp.id('q'); r jsonb; before int; won int; k text;
begin
  perform pg_temp.as_user(q);
  perform pg_temp.fund(q, 5000);
  foreach k in array array['eventBasic', 'eventPremium', 'eventElite'] loop
    before := pg_temp.gold(q);
    r := public.open_boxes(k, 1, 'tier-open-' || k);
    won := coalesce((select sum(delta) from public.gold_ledger where user_id = q and kind = 'box_gold' and ref = 'tier-open-' || k || ':1'), 0);
    if before - pg_temp.gold(q) + won <> private.box_price(k) then raise exception '% was charged %', k, before - pg_temp.gold(q) + won; end if;
  end loop;
  begin
    perform public.open_boxes('event2', 1, 'tier-open-old');
    raise exception 'a removed event box was sold';
  exception when others then
    if sqlerrm <> 'unknown_item' then raise; end if;
  end;
  perform pg_temp.as_user(a);
  foreach k in array array['eventBasic', 'eventPremium', 'eventElite'] loop
    r := public.admin_set_price('box', k, 333);
    if private.box_price(k) <> 333 or (r -> 'state' -> 'prices' -> 'boxes' ->> k)::int <> 333 then raise exception 'no admin price for %', k; end if;
    r := public.admin_set_price('box', k, null);
  end loop;
  if private.box_price('eventBasic') <> 40 or private.box_price('eventPremium') <> 110 or private.box_price('eventElite') <> 260 then
    raise exception 'event catalogue prices are off';
  end if;
  begin
    perform public.admin_set_price('box', 'event1', 50);
    raise exception 'a removed event box got a price';
  exception when others then
    if sqlerrm <> 'unknown_item' then raise; end if;
  end;
  reset role;
end $$;

-- Starter clothes: a few stay free, the rest are mission loot that old accounts keep and missions now and then give.
do $$
declare p uuid := pg_temp.id('p'); q uuid := pg_temp.id('q'); i int; r jsonb; n int;
begin
  if (select count(*) from private.store_cosmetics where source = 'mission') < 6 then raise exception 'too few mission items'; end if;
  if (select count(*) from private.store_cosmetics where source = 'free' and kind in ('outfit', 'hair')) > 10 then raise exception 'too many free clothes'; end if;
  delete from public.cosmetic_grants where user_id = p and source = 'legacy_free';
  perform private.grant_legacy_free();
  if (select count(*) from public.cosmetic_grants where user_id = p and source = 'legacy_free') <> (select count(*) from private.store_cosmetics where source = 'mission') then
    raise exception 'existing accounts did not keep their clothes';
  end if;
  delete from public.cosmetic_grants where user_id = q and source = 'legacy_free';
  perform pg_temp.as_user(q);
  for i in 1..40 loop r := public.claim_mission_gold('m' || i, 'daily:1', 1); end loop;
  n := (select count(*) from public.mission_drops where user_id = q);
  if n <> 1 then raise exception 'mission loot on one day: % items', n; end if;
  if not exists (select 1 from public.cosmetic_grants g join private.store_cosmetics c on c.id = g.cosmetic_id
                  where g.user_id = q and g.source = 'mission' and c.source = 'mission' and c.rarity = 'common') then
    raise exception 'mission loot is not a common clothing item';
  end if;
  reset role;
end $$;
