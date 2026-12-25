\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cats text[] default array['sale', 'bid', 'property', 'city', 'money', 'rewards']) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now() - interval '1 day');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', cats);
  return u;
end $$;

create function pg_temp.got(u uuid) returns text[] language sql as $$
  select coalesce(array_agg(title || ' | ' || body || ' | ' || coalesce(page, '-') order by id), '{}') from public.push_outbox where user_id = u;
$$;

create function pg_temp.clear() returns void language sql as $$
  delete from public.push_outbox;
$$;

do $$
begin
  if private.push_safe('Corner Cafe', 'x') <> 'Corner Cafe' or private.push_safe('Shit Cafe', 'x') <> 'x' or private.push_safe('visit www.spam', 'x') <> 'x'
     or private.push_safe('spam.com', 'x') <> 'x' or private.push_safe('call 912 34 567', 'x') <> 'x' or private.push_safe('a@b', 'x') <> 'x'
     or private.push_safe(E'two\nlines', 'x') <> 'x' or private.push_safe(null, 'x') <> 'x' then
    raise exception 'unsafe names pass';
  end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Owner'); ben uuid := pg_temp.mk('Ben Buyer'); cat uuid := pg_temp.mk('Cat Buyer'); lid uuid; one uuid; two uuid;
begin
  insert into public.company_listings (owner_id, company_key, company_id, company_name, trade, country, currency, value, ask, snapshot, expires_at, share, ownership)
    values (ann, 'own.C1', 1, 'Corner Cafe', 'cafe', 'NO', 'NOK', 100000, 100000, '{}', now() + interval '7 days', 1, 1) returning id into lid;
  perform pg_temp.as_user(ben);
  insert into public.company_offers (listing_id, buyer_id, price, status, tax_paid, hold) values (lid, ben, 90000, 'pending', 0, 0) returning id into one;
  if pg_temp.got(ann) <> array['New bid for Corner Cafe | Open Marketplace to answer it. | mylistings'] or pg_temp.got(ben) <> '{}' then
    raise exception 'bid received: % %', pg_temp.got(ann), pg_temp.got(ben);
  end if;
  perform pg_temp.clear();

  perform pg_temp.as_user(ann);
  update public.company_offers set counter = 95000, counters = 1 where id = one;
  if pg_temp.got(ben) <> array['A new price for Corner Cafe | Open Marketplace to answer it. | marketplace'] then raise exception 'counter: %', pg_temp.got(ben); end if;
  perform pg_temp.clear();
  update public.company_offers set status = 'declined' where id = one;
  if pg_temp.got(ben) <> array['Bid refused for Corner Cafe | Your money is back. Open Marketplace to find another. | marketplace'] or pg_temp.got(ann) <> '{}' then
    raise exception 'refused: % %', pg_temp.got(ben), pg_temp.got(ann);
  end if;
  perform pg_temp.clear();

  perform pg_temp.as_user(cat);
  insert into public.company_offers (listing_id, buyer_id, price, status, tax_paid, hold) values (lid, cat, 99000, 'pending', 0, 0) returning id into two;
  update public.company_offers set status = 'accepted' where id = two;
  if pg_temp.got(cat) <> '{}' then raise exception 'told about own purchase: %', pg_temp.got(cat); end if;
  if pg_temp.got(ann) <> array['Sold: Corner Cafe | Open Marketplace to see the sale. | mylistings'] then raise exception 'seller not told once: %', pg_temp.got(ann); end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Offered'); ben uuid := pg_temp.mk('Ben Offers'); oid uuid;
begin
  insert into public.private_offers (buyer_id, seller_id, kind, target, title, currency, amount, expires_at)
    values (ben, ann, 'company', 'own.1', 'Corner Shop', 'NOK', 1000, now() + interval '7 days') returning id into oid;
  perform pg_temp.as_user(ben);
  perform private.offer_tell(ann, oid, 'new', 'New private offer', 'Ben Offers offers 1,000 kr for Corner Shop.', 'good');
  perform private.offer_tell(ben, oid, 'echo', 'Own action', 'You did it.', 'n');
  begin
    insert into public.private_offers (buyer_id, seller_id, kind, target, title, currency, amount, expires_at)
      values (ben, ann, 'company', 'own.2', 'www.spam.example', 'NOK', 1000, now() + interval '7 days');
    raise exception 'a link was taken as a title';
  exception when others then
    if sqlerrm <> 'text_not_allowed' then raise; end if;
  end;
  if pg_temp.got(ann) <> array['New private offer | Ben Offers offers 1,000 kr for Corner Shop. | offers'] or pg_temp.got(ben) <> '{}' then
    raise exception 'private offer: % %', pg_temp.got(ann), pg_temp.got(ben);
  end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Homes'); ben uuid := pg_temp.mk('Ben Visits'); lid uuid;
begin
  insert into public.home_listings (seller_id, request_id, building_id, design, class, country_code, city, title, currency, value, price, package, expires_at)
    values (ann, gen_random_uuid(), 11, 'nordic.4', 'house', 'NO', 'oslo', 'Blue house', 'NOK', 6000000, 6000000, '{}', now() + interval '7 days') returning id into lid;
  perform pg_temp.as_user(ben);
  update public.home_listings set status = 'sold', buyer_id = ben, sold_at = now() where id = lid;
  if pg_temp.got(ann) <> array['Sold: Blue house | Open My home to see the sale. | homes'] or pg_temp.got(ben) <> '{}' then raise exception 'home sale: %', pg_temp.got(ann); end if;
  perform pg_temp.clear();

  insert into public.friendships (requester_id, addressee_id, status) values (ben, ann, 'accepted');
  perform pg_temp.clear();
  insert into public.home_shows (owner_id, home_key, visit) values (ann, 'b11', '{"title":"Blue house"}');
  perform public.home_visit(ann);
  perform public.home_like(ann, 'b11', 'kitchen');
  perform public.home_note(gen_random_uuid(), ann, 'b11', 'a private message');
  if pg_temp.got(ann) <> array['A friend visited your home | Open My home to see your guest book. | homes'] or pg_temp.got(ben) <> '{}' then
    raise exception 'visit not told once without text: %', pg_temp.got(ann);
  end if;
  perform pg_temp.clear();
  perform pg_temp.as_user(ann);
  perform public.home_visit(ann);
  if pg_temp.got(ann) <> '{}' then raise exception 'own visit told'; end if;
end $$;

do $$
declare ann uuid := pg_temp.mk('Ann City'); ben uuid := pg_temp.mk('Ben Silent', array['sale']); cc text; town text; named text; claimed jsonb;
begin
  select country_code, city_id, name into cc, town, named from public.city_cities order by 1, 2 limit 1;
  perform pg_temp.as_user(null);
  perform private.push_city(ann, 'outbid', cc, town, 'lot1');
  perform private.push_city(ann, 'outbid', cc, town, 'lot1');
  perform private.push_city(ben, 'town_open', cc, town, town);
  if pg_temp.got(ann) <> array['Outbid in ' || named || ' | Open Map to bid again. | map'] or pg_temp.got(ben) <> '{}' then raise exception 'city: %', pg_temp.got(ann); end if;
  perform pg_temp.clear();
  perform private.push_city(ann, 'won', cc, town, 'lot1');
  perform private.push_city(ann, 'lost', cc, town, 'lot2');
  perform private.push_city(ann, 'ending', cc, town, 'lot3');
  perform private.push_city(ann, 'town_open', cc, town, town);
  if cardinality(pg_temp.got(ann)) <> 4 then raise exception 'city kinds: %', pg_temp.got(ann); end if;
  begin
    perform private.push_city(ann, 'gossip', cc, town, 'x');
    raise exception 'unknown city event accepted';
  exception when others then
    if sqlerrm <> 'invalid_value' then raise; end if;
  end;
  update public.push_outbox set released_at = now();
  claimed := public.claim_push_batch(10);
  if claimed -> 0 ->> 'page' <> 'map' or claimed -> 0 ->> 'category' <> 'city' then raise exception 'page not claimed: %', claimed; end if;
end $$;

do $$
declare ann uuid := pg_temp.mk('Ann Planner'); at double precision := extract(epoch from now() + interval '1 day');
begin
  perform pg_temp.as_user(ann);
  perform public.push_plan('UTC', 18, jsonb_build_array(jsonb_build_object('category', 'money', 'at', at), jsonb_build_object('category', 'property', 'at', at + 60),
    jsonb_build_object('category', 'rewards', 'at', at + 120)));
  if (select count(*) from private.push_local where user_id = ann) <> 3 then raise exception 'new local kinds refused'; end if;
end $$;

do $$
declare f text;
begin
  foreach f in array array['private.push_safe(text, text)', 'private.push_to(uuid, text, text, text, text, text)', 'private.push_city(uuid, text, text, text, text)',
      'private.push_home_visit(uuid, uuid)', 'private.push_on_home_sale()', 'private.push_on_home_reaction()'] loop
    if has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute') then raise exception 'open to players: %', f; end if;
  end loop;
end $$;
