-- X-ray boxes: where paid boxes cannot be sold as a gamble, a player scans a box for free, sees the one item it holds,
-- and may buy exactly that item at the box price. The roll is made once on the server and kept per account and box kind;
-- the next scan of that kind is possible only after the scanned item is bought.

create table public.xray_scans (
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  rarity text not null,
  guaranteed boolean not null default false,
  pick jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id, kind)
);
alter table public.xray_scans enable row level security;
revoke all on public.xray_scans from anon, authenticated;

-- What a box roll lands on, with the published odds and nothing paid or granted yet. The pick is a rarity and one thing:
-- gold or money amount, a cosmetic id, or an item def id (the serial is drawn when it is granted).
create or replace function private.box_pick(uid uuid, p_kind text, p_guaranteed boolean) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare total int; pick double precision; acc int := 0; r record; chosen record; item record; cos text; ev text; pool_kind text; content jsonb;
begin
  select coalesce(sum(weight), 0) into total from private.store_box_rows
   where kind = p_kind and (not p_guaranteed or (prize not in ('gold', 'money') and private.rarity_rank(rarity) >= 1));
  if total = 0 then raise exception 'unknown_item' using errcode = 'P0001'; end if;
  select * into chosen from private.store_box_rows
   where kind = p_kind and (not p_guaranteed or (prize not in ('gold', 'money') and private.rarity_rank(rarity) >= 1))
   order by pos desc limit 1;
  pick := random() * total;
  for r in select * from private.store_box_rows
            where kind = p_kind and (not p_guaranteed or (prize not in ('gold', 'money') and private.rarity_rank(rarity) >= 1)) order by pos loop
    acc := acc + r.weight;
    if pick < acc then chosen := r; exit; end if;
  end loop;

  if chosen.prize in ('gold', 'money') then
    content := jsonb_build_object('type', chosen.prize, 'amount', chosen.amount);
  else
    if chosen.prize = 'cosmetic' then
      if p_kind in ('eventBasic', 'eventPremium', 'eventElite') and private.rarity_rank(chosen.rarity) >= 2 then
        ev := private.event_box(p_kind);
        select i.item_id into cos from private.store_event_items i
         where i.box_id = ev and i.rarity = chosen.rarity
           and not exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = i.item_id)
         order by random() limit 1;
      else
        select c.id into cos from private.store_cosmetics c
         where c.rarity = chosen.rarity and c.kind <> 'saveSlot' and c.source in ('box', 'store') and private.theme_live(c.theme)
           and not exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = c.id)
         order by random() limit 1;
      end if;
      if cos is not null then content := jsonb_build_object('type', 'cosmetic', 'id', cos); end if;
    end if;
    if content is null then
      pool_kind := case chosen.prize when 'profileCard' then 'profileCard' when 'companyCard' then 'companyCard' else 'artifact' end;
      select i.id, i.rarity into item from private.store_items i
       where i.kind = pool_kind and i.rarity = chosen.rarity and private.theme_live(i.theme) order by random() limit 1;
      if item.id is null then
        select i.id, i.rarity into item from private.store_items i
         where i.kind = 'artifact' and i.rarity = chosen.rarity and private.theme_live(i.theme) order by random() limit 1;
      end if;
      if item.id is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
      content := jsonb_build_object('type', 'artifact', 'defID', item.id);
    end if;
  end if;
  return jsonb_build_object('rarity', chosen.rarity, 'content', content);
end $$;

-- Pays out a pick: gold, game money, the cosmetic or the piece with a fresh serial. Free boxes can still double gold.
create or replace function private.box_grant(uid uuid, p_pick jsonb, p_paid boolean, p_guaranteed boolean, p_claim text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare c jsonb := p_pick -> 'content'; doubled boolean; amount int; s int; done text[] := '{}'; def text; rar text := p_pick ->> 'rarity'; content jsonb;
begin
  if c ->> 'type' = 'gold' then
    doubled := not p_paid and random() < 0.01;
    amount := (c ->> 'amount')::int * case when doubled then 2 else 1 end;
    content := jsonb_build_object('type', 'gold', 'amount', amount, 'doubled', doubled);
    perform private.store_credit(uid, amount, 'box_gold', p_claim);
  elsif c ->> 'type' = 'money' then
    insert into public.money_claims (id, user_id, kind, amount, day) values (p_claim, uid, 'prize', (c ->> 'amount')::int, private.era_day());
    content := jsonb_build_object('type', 'money', 'amount', (c ->> 'amount')::int, 'claimID', p_claim);
  elsif c ->> 'type' = 'cosmetic' then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, c ->> 'id', 'box') on conflict do nothing;
    content := jsonb_build_object('type', 'cosmetic', 'id', c ->> 'id');
  else
    def := c ->> 'defID';
    s := private.pick_serial(uid, def, rar);
    done := private.cabinet_add(uid, def, s, 'found', 'box');
    content := jsonb_build_object('type', 'artifact', 'defID', def, 'serial', s);
  end if;
  return jsonb_build_object('rarity', rar, 'guaranteed', p_guaranteed, 'content', content, 'completed', to_jsonb(done));
end $$;

-- One box roll: the pick and its payout in one step, as before. The tenth paid box in a row without a rare or better
-- roll can only roll a rare or better item.
create or replace function private.roll_box(uid uuid, p_kind text, p_paid boolean, p_pity int, p_claim text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare guaranteed boolean := p_paid and p_pity >= 9;
begin
  return private.box_grant(uid, private.box_pick(uid, p_kind, guaranteed), p_paid, guaranteed, p_claim);
end $$;

-- The scanned item of one box kind: the stored one, or a new roll that is stored before it is shown.
create or replace function public.xray_scan(p_kind text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); sc public.xray_scans; w public.gold_wallets; g boolean; p jsonb;
begin
  perform private.require_free(uid, 'gold');
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  if coalesce(private.box_price(p_kind), 0) <= 0 then raise exception 'unknown_item' using errcode = 'P0001'; end if;
  select * into sc from public.xray_scans where user_id = uid and kind = p_kind;
  if not found then
    w := private.wallet(uid);
    g := w.pity >= 9;
    p := private.box_pick(uid, p_kind, g);
    insert into public.xray_scans (user_id, kind, rarity, guaranteed, pick) values (uid, p_kind, p ->> 'rarity', g, p) returning * into sc;
  end if;
  return jsonb_build_object('kind', sc.kind, 'rarity', sc.rarity, 'guaranteed', sc.guaranteed, 'content', sc.pick -> 'content',
                            'price', private.box_price(sc.kind));
end $$;

-- Every scan waiting to be bought, by box kind, so a new phone or a reinstall shows the same items.
create or replace function public.xray_pending() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_object_agg(s.kind, jsonb_build_object('kind', s.kind, 'rarity', s.rarity, 'guaranteed', s.guaranteed,
                                                                      'content', s.pick -> 'content', 'price', private.box_price(s.kind)))
                     from public.xray_scans s where s.user_id = uid), '{}'::jsonb);
end $$;

-- Buys the scanned item at the box price and grants exactly it; the answer has the shape of open_boxes. A cosmetic the
-- account has gained some other way since the scan can no longer be granted: that scan is dropped, nothing is charged and the box can be scanned again.
create or replace function public.xray_buy(p_kind text, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; sc public.xray_scans; w public.gold_wallets; v_pity int; one jsonb; out jsonb;
begin
  perform private.require_free(uid, 'gold');
  prev := private.store_request(uid, p_request, 'open', 30, 500);
  if prev is not null then return prev || jsonb_build_object('state', private.store_state_for(uid)); end if;
  select * into sc from public.xray_scans where user_id = uid and kind = p_kind for update;
  if not found then raise exception 'no_scan' using errcode = 'P0001'; end if;
  if sc.pick -> 'content' ->> 'type' = 'cosmetic'
     and exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = sc.pick -> 'content' ->> 'id') then
    delete from public.xray_scans where user_id = uid and kind = p_kind;
    return jsonb_build_object('kind', p_kind, 'stale', true, 'results', '[]'::jsonb, 'completed', '[]'::jsonb, 'state', private.store_state_for(uid));
  end if;
  perform private.store_spend(uid, private.box_price(p_kind), 'box', p_kind || ':xray:' || p_request);
  delete from public.xray_scans where user_id = uid and kind = p_kind;
  w := private.wallet(uid);
  one := private.box_grant(uid, jsonb_build_object('rarity', sc.rarity, 'content', sc.pick -> 'content'), true, sc.guaranteed, p_request || ':1');
  v_pity := case when private.rarity_rank(sc.rarity) >= 1 and (sc.pick -> 'content' ->> 'type') not in ('gold', 'money') then 0 else least(100, w.pity + 1) end;
  update public.gold_wallets set pity = v_pity, boxes_opened = boxes_opened + 1 where user_id = uid;
  out := jsonb_build_object('kind', p_kind, 'results', jsonb_build_array(one - 'completed'), 'completed', one -> 'completed');
  perform private.store_done(uid, p_request, 'open', out);
  return out || jsonb_build_object('state', private.store_state_for(uid));
end $$;

revoke execute on function private.box_pick(uuid, text, boolean), private.box_grant(uuid, jsonb, boolean, boolean, text),
  private.roll_box(uuid, text, boolean, int, text) from public, anon, authenticated;
revoke execute on function public.xray_scan(text), public.xray_pending(), public.xray_buy(text, text) from public, anon;
grant execute on function public.xray_scan(text), public.xray_pending(), public.xray_buy(text, text) to authenticated;
