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

do $$
declare p uuid := (select id from cast_ids where k = 'p');
begin
  delete from private.store_cosmetics where id not in ('screen.marblelobby', 'screen.columnhall');
  perform private.store_credit(p, 500, 'test', '');
  perform pg_temp.as_user(p);
  perform public.store_buy('cosmetic', 'screen.marblelobby', 'bg-buy-0001');
  if not exists (select 1 from public.cosmetic_grants where user_id = p and cosmetic_id = 'screen.marblelobby') then raise exception 'the background was not granted'; end if;
  begin
    perform public.store_buy('cosmetic', 'screen.columnhall', 'bg-buy-0002');
    raise exception 'a level background was sold';
  exception when others then
    if sqlerrm not like 'unknown_item%' then raise; end if;
  end;
end $$;
