insert into private.push_categories (id, serious, phone, word) values
  ('money', false, true, 'money'),
  ('property', false, true, 'property'),
  ('rewards', false, true, 'rewards'),
  ('city', false, false, 'the city')
on conflict (id) do nothing;

alter table public.push_outbox add column if not exists page text check (page is null or char_length(page) between 1 and 24);

create function private.push_safe(p_text text, p_fallback text) returns text language sql immutable set search_path = '' as $$
  select case when p_text is not null and p_text ~ '^[[:alpha:][:digit:] .,&''_-]{1,40}$' and private.name_problem(p_text) is null
                   and p_text !~ '[0-9][0-9 .-]{5,}' and p_text !~* '[[:alpha:]]\.(com|net|org|io|no|gg|ly)($|[^[:alpha:]])'
              then p_text else p_fallback end;
$$;

create function private.push_to(p_user uuid, p_category text, p_title text, p_body text, p_key text, p_page text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.queue_push(p_user, p_category, p_title, p_body, p_key);
  update public.push_outbox set page = p_page where user_id = p_user and dedupe_key = p_key and page is null;
end $$;

create or replace function private.push_on_company_sale() returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid; raw text; theirs text; mine text;
begin
  if exists (select 1 from public.private_offers x where x.buyer_id = new.buyer_id and md5(x.id::text)::uuid = new.request_id) then return new; end if;
  select owner_id, company_name into owner, raw from public.company_listings where id = new.listing_id;
  theirs := private.push_safe(raw, 'a business');
  mine := private.push_safe(raw, 'your business');
  if tg_op = 'INSERT' then
    if new.status = 'pending' and owner is distinct from auth.uid() then
      perform private.push_to(owner, 'sale', 'New bid for ' || mine, 'Open Marketplace to answer it.', 'company:' || new.id, 'mylistings');
    end if;
    return new;
  end if;
  if new.status = 'pending' and new.counters > old.counters and not private.is_computer(new.buyer_id) and new.buyer_id is distinct from auth.uid() then
    perform private.push_to(new.buyer_id, 'sale', 'A new price for ' || theirs, 'Open Marketplace to answer it.', 'company:' || new.id || ':c' || new.counters, 'marketplace');
  end if;
  if old.status <> 'pending' or new.status not in ('accepted', 'declined', 'outbid', 'expired') then return new; end if;
  if new.status = 'accepted' and owner is distinct from auth.uid() then
    delete from public.push_outbox where user_id = owner and dedupe_key = 'company:' || new.id and sent_at is null;
    perform private.push_to(owner, 'sale', 'Sold: ' || mine, 'Open Marketplace to see the sale.', 'company:' || new.id || ':sold', 'mylistings');
  end if;
  if not private.is_computer(new.buyer_id) and new.buyer_id is distinct from auth.uid() then
    perform private.push_to(new.buyer_id, 'sale',
      case new.status when 'accepted' then 'You bought ' || theirs when 'outbid' then 'Outbid on ' || theirs when 'declined' then 'Bid refused for ' || theirs else 'Your bid for ' || theirs || ' ended' end,
      case new.status when 'accepted' then 'Open Marketplace to see it.' when 'outbid' then 'Your money is back. Open Marketplace to bid again.' else 'Your money is back. Open Marketplace to find another.' end,
      'company:' || new.id || ':' || new.status, 'marketplace');
  end if;
  return new;
end $$;

create or replace function private.offer_tell(p_user uuid, p_offer uuid, p_event text, p_title text, p_body text, p_tone text) returns void
language plpgsql security definer set search_path = '' as $$
declare raw text; said text := p_body;
begin
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then return; end if;
  perform private.pm_note(p_user, 0, private.wallet_currency(p_user), 'offer_note', p_offer::text || ':' || p_event, p_body,
    jsonb_build_object('title', p_title, 'tone', p_tone, 'offerID', p_offer));
  if p_user is not distinct from auth.uid() then return; end if;
  select title into raw from public.private_offers where id = p_offer;
  if raw is not null and private.push_safe(raw, '') <> raw then said := replace(said, raw, 'a business'); end if;
  perform private.push_to(p_user, 'bid', p_title, said, 'offer:' || p_offer::text || ':' || p_event, 'offers');
end $$;

create function private.push_on_home_sale() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.status <> 'sold' and new.status = 'sold' and new.seller_id is distinct from auth.uid() then
    perform private.push_to(new.seller_id, 'property', 'Sold: ' || private.push_safe(new.title, 'your home'), 'Open My home to see the sale.', 'homesale:' || new.id, 'homes');
  end if;
  return new;
end $$;
create trigger push_on_home_sale after update on public.home_listings for each row execute function private.push_on_home_sale();

create function private.push_home_visit(p_owner uuid, p_visitor uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_owner is null or p_owner = p_visitor or not exists (select 1 from public.home_shows where owner_id = p_owner) then return; end if;
  perform private.push_to(p_owner, 'property', 'A friend visited your home', 'Open My home to see your guest book.',
    'homevisit:' || (now() at time zone 'utc')::date, 'homes');
end $$;

create function private.push_on_home_reaction() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  who := coalesce((to_jsonb(new) ->> 'visitor_id')::uuid, (to_jsonb(new) ->> 'author_id')::uuid);
  perform private.push_home_visit(new.owner_id, who);
  return new;
end $$;
create trigger push_on_home_like after insert on public.home_likes for each row execute function private.push_on_home_reaction();
create trigger push_on_home_note after insert on public.home_notes for each row execute function private.push_on_home_reaction();

do $$
declare
  def text := pg_get_functiondef('public.home_visit(uuid)'::regprocedure);
  marker text := $a$if not private.home_may_visit(uid, p_owner) then raise exception 'not_found' using errcode = 'P0001'; end if;$a$;
begin
  if position(marker in def) = 0 then raise exception 'home_visit has changed: the visit check was not found'; end if;
  execute replace(def, marker, marker || E'\n  perform private.push_home_visit(p_owner, uid);');
end $$;

create function private.push_city(p_user uuid, p_event text, p_country text, p_city text, p_ref text) returns void language plpgsql security definer set search_path = '' as $$
declare town text; head text; line text;
begin
  select name into town from public.city_cities where country_code = p_country and city_id = p_city;
  if p_event is null or p_event not in ('outbid', 'won', 'lost', 'ending', 'town_open') or p_ref is null or town is null then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  if p_user is null or (p_event in ('outbid', 'ending') and p_user is not distinct from auth.uid()) then return; end if;
  head := case p_event when 'outbid' then 'Outbid in ' || town when 'won' then 'You won a place in ' || town when 'lost' then 'The auction in ' || town || ' ended'
                       when 'ending' then 'Your auction in ' || town || ' ends soon' else 'A new town is open: ' || town end;
  line := case p_event when 'outbid' then 'Open Map to bid again.' when 'won' then 'Open Map to use it.' when 'lost' then 'Open Map to find another place.'
                       when 'ending' then 'Open Map to check your bid.' else 'Open Map to see its places.' end;
  perform private.push_to(p_user, 'city', head, line, 'city:' || p_event || ':' || p_ref, 'map');
end $$;

create or replace function public.claim_push_batch(p_limit int default 100) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n int := least(greatest(coalesce(p_limit, 100), 1), 500); out jsonb;
begin
  perform private.push_release(now());
  with picked as (
    select o.id from public.push_outbox o
     where o.sent_at is null and o.released_at > now() - interval '1 day' and o.attempts < 3
       and (o.claimed_at is null or o.claimed_at < now() - interval '5 minutes')
     order by o.id limit n for update skip locked),
  marked as (
    update public.push_outbox o set claimed_at = now(), attempts = o.attempts + 1
      from picked where o.id = picked.id
    returning o.id, o.user_id, o.category, o.title, o.body, o.page)
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'user_id', m.user_id, 'category', m.category, 'title', m.title, 'body', m.body, 'page', m.page) order by m.id), '[]'::jsonb)
    into out from marked m;
  return out;
end $$;

revoke all on function private.push_safe(text, text), private.push_to(uuid, text, text, text, text, text), private.push_on_company_sale(),
  private.offer_tell(uuid, uuid, text, text, text, text), private.push_on_home_sale(), private.push_home_visit(uuid, uuid), private.push_on_home_reaction(),
  private.push_city(uuid, text, text, text, text) from public, anon, authenticated;
