create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create temp table cast_ids (k text primary key, id uuid);
do $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Bo Buyer', true, now() - interval '40 days');
  insert into cast_ids values ('p', u);
end $$;

do $$
begin
  if (select count(*) from private.store_cosmetics where id in (
        'screen.marblelobby', 'screen.clayarches', 'screen.steelpanels', 'screen.glassgallery', 'screen.lilacalcove', 'screen.skylinewindows',
        'screen.lampnook', 'screen.honeymarble', 'screen.shopstreet', 'screen.goldchamber',
        'screen.steelwarehouse', 'screen.bluerotunda', 'screen.sunsetterrace', 'screen.columnhall') and kind = 'screenBackground') <> 14 then
    raise exception 'the server does not know every new background';
  end if;
  if private.cosmetic_price('screen.marblelobby') <> private.rarity_price('common')
     or private.cosmetic_price('screen.glassgallery') <> private.rarity_price('rare')
     or private.cosmetic_price('screen.skylinewindows') <> private.rarity_price('epic') then
    raise exception 'a store background has the wrong price';
  end if;
  if exists (select 1 from private.store_cosmetics where id in ('screen.steelwarehouse', 'screen.bluerotunda', 'screen.sunsetterrace', 'screen.columnhall')
              and (price is not null or not bound)) then
    raise exception 'a level background is for sale or can be traded';
  end if;
  if not exists (select 1 from private.deal_pool() where id = 'screen.lampnook') or exists (select 1 from private.deal_pool() where id = 'screen.columnhall') then
    raise exception 'the deal pool holds the wrong backgrounds';
  end if;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;

create function pg_temp.expect_error(q text, code text) returns void language plpgsql as $$
begin
  execute q;
  raise exception 'expected % but the call worked: %', code, q;
exception when others then
  if sqlerrm not like code || '%' then raise; end if;
end $$;

create function pg_temp.off_shelf(p_kind text, p_source text) returns text language sql as $$
  select c.id from private.store_cosmetics c
   where c.kind = p_kind and c.source = p_source and c.rarity <> 'legendary' and private.theme_live(c.theme)
     and not exists (select 1 from private.store_shelf(private.era_day()) s where s.id = c.id)
     and not exists (select 1 from private.store_shelf(private.era_day() - 1) s where s.id = c.id)
   order by c.id limit 1
$$;

do $$
declare p uuid := (select id from cast_ids where k = 'p'); v_kind text; v_id text; v_price int; v_before int; n int := 0;
begin
  perform private.store_credit(p, 5000, 'test', '');
  perform pg_temp.as_user(p);
  foreach v_kind in array array['screenBackground', 'bankCard'] loop
    n := n + 1;
    v_id := pg_temp.off_shelf(v_kind, 'store');
    if v_id is null then raise exception 'every % is on the shelf', v_kind; end if;
    v_price := private.cosmetic_price(v_id);
    v_before := pg_temp.gold(p);
    perform public.store_buy('cosmetic', v_id, 'bg-buy-000' || n);
    perform public.store_buy('cosmetic', v_id, 'bg-buy-000' || n);
    if pg_temp.gold(p) <> v_before - v_price then raise exception '% cost % instead of %', v_id, v_before - pg_temp.gold(p), v_price; end if;
    if (select count(*) from public.cosmetic_grants where user_id = p and cosmetic_id = v_id) <> 1 then raise exception '% was not granted once', v_id; end if;
    perform pg_temp.expect_error(format('select public.store_buy(%L, %L, %L)', 'cosmetic', v_id, 'bg-again-000' || n), 'already_owned');
  end loop;
  v_before := pg_temp.gold(p);
  perform pg_temp.expect_error(format('select public.store_buy(%L, %L, %L)', 'cosmetic', pg_temp.off_shelf('screenBackground', 'box'), 'bg-box-0001'), 'unknown_item');
  perform pg_temp.expect_error(format('select public.store_buy(%L, %L, %L)', 'cosmetic', 'screen.columnhall', 'bg-level-0001'), 'unknown_item');
  perform pg_temp.expect_error(format('select public.store_buy(%L, %L, %L)', 'cosmetic', pg_temp.off_shelf('outfit', 'store'), 'bg-outfit-0001'), 'unknown_item');
  if pg_temp.gold(p) <> v_before then raise exception 'a refused purchase took gold'; end if;
end $$;
