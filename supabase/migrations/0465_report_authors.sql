CREATE OR REPLACE FUNCTION private.written_by(uid uuid, seen_by uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('kind', w.kind, 'ref', w.ref, 'text', w.body) order by w.sort, w.ref), '[]'::jsonb) from (
    select 1 as sort, 'name' as kind, p.id::text as ref, p.display_name as body from public.profiles p where p.id = uid and p.deleted_at is null
    union all (select 2, 'chat', m.id::text, m.body from public.chat_messages m
       where m.sender_id = uid and m.kind <> 'system' and m.body <> '' and m.thread like '%' || seen_by::text || '%' order by m.created_at desc limit 10)
    union all (select 3, 'note', n.id::text, n.body from public.home_notes n where n.author_id = uid order by n.created_at desc limit 5)
    union all (select 4, 'company', c.company_key, c.name from public.companies_public c where c.owner_id = uid order by c.updated_at desc limit 12)
    union all (select 5, 'listing', l.id::text, l.company_name from public.company_listings l where l.owner_id = uid and l.status = 'open' limit 12)
    union all (select 6, 'exchange', e.id::text, e.name from public.exchange_listings e where e.owner_id = uid and e.delisted_at is null limit 12)
    union all (select 7, 'venture', v.id::text, v.name from public.ventures v where v.chair_id = uid and v.dissolved_at is null limit 12)
    union all (select 8, 'manifesto', c.election_id::text, c.manifesto from public.election_candidates c where c.candidate_id = uid and c.manifesto <> '' order by c.nominated_at desc limit 3)
    union all (select 9, 'application', a.id::text, a.note from public.association_applications a where a.applicant_id = uid and a.note <> '' order by a.created_at desc limit 5)
    union all (select 10, 'commitment', g.id, g.name || ': ' || coalesce(g.commitment, '') from public.association_clubs g where g.owner_id = uid limit 5)
    union all (select 11, 'home', h.id::text, h.title from public.home_listings h where h.seller_id = uid and h.status in ('open', 'agreed') limit 5)
    union all (select 12, 'brand', f.owner_id::text || '/' || f.company_key, f.brand_name from public.franchise_listings f where f.owner_id = uid limit 12)
    union all (select 13, 'office', o.id::text, o.name from public.accountant_offices o where o.owner_id = uid limit 5)
    union all (select 14, 'centre', c.place_id, c.name from private.city_centres c join public.city_holds o on o.place_id = c.place_id where o.owner_id = uid limit 12)
    union all (select 16, 'supply', y.id::text, y.company_name from public.supply_listings y where y.owner_id = uid order by y.id limit 12)
    union all (select 17, 'loan', l.id::text, l.title from public.museum_loans l where l.lender_id = uid order by l.id limit 12)
  ) w;
$function$;

CREATE OR REPLACE FUNCTION private.hide_written(uid uuid, p_kind text, p_ref text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare was text;
begin
  select e ->> 'text' into was from jsonb_array_elements(private.written_by(uid, uid)) e where e ->> 'kind' = p_kind and e ->> 'ref' = p_ref limit 1;
  case p_kind
    when 'name' then update public.profiles set display_name = 'Player ' || substr(md5(uid::text), 1, 6) where id = uid and p_ref = uid::text;
    when 'chat' then
      select body into was from public.chat_messages where id::text = p_ref and sender_id = uid;
      update public.chat_messages set body = 'Removed by a moderator', data = '{}'::jsonb where id::text = p_ref and sender_id = uid;
    when 'note' then delete from public.home_notes where id::text = p_ref and author_id = uid;
    when 'company' then update public.companies_public set name = 'Company' where owner_id = uid and company_key = p_ref;
    when 'listing' then update public.company_listings set company_name = 'Company' where owner_id = uid and id::text = p_ref;
    when 'exchange' then update public.exchange_listings set name = 'Company' where owner_id = uid and id::text = p_ref;
    when 'venture' then update public.ventures set name = 'Company' where chair_id = uid and id::text = p_ref;
    when 'manifesto' then update public.election_candidates set manifesto = '' where candidate_id = uid and election_id::text = p_ref;
    when 'application' then update public.association_applications set note = '' where applicant_id = uid and id::text = p_ref;
    when 'commitment' then update public.association_clubs set name = 'Group', commitment = null where owner_id = uid and id = p_ref;
    when 'home' then update public.home_listings set title = 'Home' where seller_id = uid and id::text = p_ref;
    when 'brand' then update public.franchise_listings set brand_name = 'Brand' where owner_id = uid and owner_id::text || '/' || company_key = p_ref;
    when 'office' then update public.accountant_offices set name = 'Office' where owner_id = uid and id::text = p_ref;
    when 'centre' then update private.city_centres c set name = 'Centre' where c.place_id = p_ref
      and exists (select 1 from public.city_holds o where o.place_id = c.place_id and o.owner_id = uid);
    when 'supply' then update public.supply_listings set company_name = 'Company' where owner_id = uid and id::text = p_ref;
    when 'loan' then update public.museum_loans set title = 'Piece' where lender_id = uid and id::text = p_ref;
    else raise exception 'invalid_input' using errcode = 'P0001';
  end case;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return was;
end $function$;

create or replace function private.author_of(p_kind text, p_ref text, out author uuid, out body text) returns record language plpgsql stable security definer set search_path = '' as $$
declare v_place text := split_part(coalesce(p_ref, ''), '|', 1); v_unit text := split_part(coalesce(p_ref, ''), '|', 2);
begin
  case p_kind
    when 'player' then select p.id, p.display_name into author, body from public.profiles p where p.id::text = p_ref and p.deleted_at is null;
    when 'place' then select o.owner_id, coalesce(f.name, '') into author, body from public.city_holds o
      left join public.companies_public f on f.owner_id = o.owner_id and f.company_key = o.company_key where o.place_id = p_ref;
    when 'centre' then select o.owner_id, c.name into author, body from private.city_centres c join public.city_holds o on o.place_id = c.place_id where c.place_id = p_ref;
    when 'unit' then select u.tenant_id, coalesce(f.name, '') into author, body from private.city_centre_units u
      left join public.companies_public f on f.owner_id = u.tenant_id and f.company_key = u.company_key where u.place_id = v_place and u.unit::text = v_unit;
    when 'popup' then select x.owner_id, '' into author, body from private.city_popups x where x.id::text = p_ref;
    when 'funding' then select x.owner_id, '' into author, body from private.city_funding x where x.id::text = p_ref;
    when 'home' then select y.who, y.said into author, body from (
      select x.seller_id as who, x.title as said from public.home_listings x where x.id::text = p_ref
      union all select x.seller_id, '' from public.player_market_listings x where x.id::text = p_ref) y limit 1;
    when 'warehouse' then select x.owner_id, '' into author, body from public.warehouse_spaces x where x.id::text = p_ref;
    when 'venture' then select x.chair_id, x.name into author, body from public.ventures x where x.id::text = p_ref;
    when 'loan' then select x.lender_id, x.title into author, body from public.museum_loans x where x.id::text = p_ref;
    when 'group' then select x.owner_id, x.name into author, body from public.association_clubs x where x.id = p_ref;
    else raise exception 'invalid_input' using errcode = 'P0001';
  end case;
  if author is null then raise exception 'not_found' using errcode = 'P0001'; end if;
end $$;

create or replace function public.report_author(p_kind text, p_ref text, p_reason text, p_note text default '') returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a record; said text;
begin
  select * into a from private.author_of(p_kind, p_ref);
  if a.author = uid then raise exception 'cannot_target_self' using errcode = 'P0001'; end if;
  said := case when p_kind = 'player' or coalesce(a.body, '') = '' then '' else a.body || ': ' end;
  insert into public.reports (reporter_id, target_id, reason, note)
    values (uid, a.author, p_reason, left('[' || p_kind || '] ' || said || coalesce(p_note, ''), 500));
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.block_author(p_kind text, p_ref text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a record;
begin
  select * into a from private.author_of(p_kind, p_ref);
  if a.author = uid then raise exception 'cannot_target_self' using errcode = 'P0001'; end if;
  insert into public.blocks (blocker_id, blocked_id) values (uid, a.author) on conflict do nothing;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function private.author_of(text, text), private.written_by(uuid, uuid), private.hide_written(uuid, text, text) from public, anon, authenticated;
revoke execute on function public.report_author(text, text, text, text), public.block_author(text, text) from public, anon;
grant execute on function public.report_author(text, text, text, text), public.block_author(text, text) to authenticated;

create function private.check_loan_title() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if private.bad_text(new.title) then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  return new;
end $$;
revoke all on function private.check_loan_title() from public, anon, authenticated;
create trigger check_loan_title before insert on public.museum_loans for each row execute function private.check_loan_title();
