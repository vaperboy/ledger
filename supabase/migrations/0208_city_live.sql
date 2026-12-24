create function private.push_city(cc text, p_city text, p_kind text, p_ref text default '') returns void language sql security definer set search_path = '' as $$
  select private.pulse('city:' || cc || '.' || p_city, p_kind, p_ref);
$$;

create function private.city_live_hold() returns trigger language plpgsql security definer set search_path = '' as $$
declare place text := case when tg_op = 'DELETE' then old.place_id else new.place_id end;
begin
  if tg_op = 'UPDATE' and (to_jsonb(new) - array['arrears', 'missed', 'billed_until', 'empty_since', 'paid', 'deposit', 'monthly_rent', 'company_since'])
      = (to_jsonb(old) - array['arrears', 'missed', 'billed_until', 'empty_since', 'paid', 'deposit', 'monthly_rent', 'company_since']) then
    return null;
  end if;
  perform private.push_city(p.country_code, p.city_id, 'place', place) from public.city_places p where p.id = place;
  return null;
end $$;
create trigger city_holds_live after insert or update or delete on public.city_holds for each row execute function private.city_live_hold();

create function private.city_live_area() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and new.blocks is not distinct from old.blocks then return null; end if;
  perform private.push_city(new.country_code, new.city_id, 'town', new.area::text);
  return null;
end $$;
create trigger city_areas_live after insert or update on public.city_areas for each row execute function private.city_live_area();

create function private.city_live_opened() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_city(new.country_code, new.city_id, 'town', 'open');
  return null;
end $$;
create trigger city_opened_live after insert on public.city_opened for each row execute function private.city_live_opened();

create function private.city_live_company() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.name is not distinct from old.name and new.trade is not distinct from old.trade then return null; end if;
  perform private.push_city(p.country_code, p.city_id, 'place', p.id) from public.city_holds h join public.city_places p on p.id = h.place_id
    where h.owner_id = new.owner_id and h.company_key = new.company_key;
  return null;
end $$;
create trigger companies_public_city_live after update on public.companies_public for each row execute function private.city_live_company();

drop policy live_feed_read on public.live_feed;
create policy live_feed_read on public.live_feed for select to authenticated using (
  topic in ('auctions', 'market', 'exchange', 'startups', 'news', 'world')
  or topic like 'exchange:%'
  or topic like 'city:%'
  or topic = 'u:' || auth.uid()::text);

create or replace function public.live_since(p_after bigint default null, p_topics text[] default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); want text[]; rows jsonb; last bigint; oldest bigint;
begin
  select coalesce(array_agg(t), '{}') into want from unnest(coalesce(p_topics, array['auctions', 'market', 'exchange', 'startups', 'news', 'world'])) t
   where t in ('auctions', 'market', 'exchange', 'startups', 'news', 'world') or t like 'exchange:%' or t like 'city:%';
  want := want || array['u:' || uid::text];
  if p_after is null then
    return jsonb_build_object('cursor', coalesce((select max(id) from public.live_feed), 0), 'events', '[]'::jsonb, 'reset', false, 'now', extract(epoch from now()));
  end if;
  select min(id) into oldest from public.live_feed;
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'topic', f.topic, 'kind', f.kind, 'ref', f.ref) order by f.id), '[]'::jsonb), coalesce(max(f.id), p_after)
    into rows, last from (select * from public.live_feed where id > p_after and topic = any (want) order by id limit 200) f;
  return jsonb_build_object('cursor', last, 'events', rows, 'reset', oldest is not null and p_after < oldest - 1 and p_after > 0, 'now', extract(epoch from now()));
end $$;

revoke all on function private.push_city(text, text, text, text), private.city_live_hold(), private.city_live_area(), private.city_live_opened(), private.city_live_company()
  from public, anon, authenticated;
