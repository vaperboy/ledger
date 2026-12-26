create function private.fold_text(t text) returns text language plpgsql immutable set search_path = '' as $$
declare s text;
begin
  if t is null then return null; end if;
  s := regexp_replace(normalize(t, NFKC), '[\u00AD\u034F\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2064\uFEFF]', '', 'g');
  if s ~ '[A-Za-z]' then
    s := translate(s, 'аАеЕоОрРсСуУхХіІѕЅјЈкКМТВНοΟαΑεΕιΙκΚνρΡτΤυΒΗΜΝΧχ', 'aAeEoOpPcCyYxXiIsSjJkKMTBHoOaAeEiIkKvpPtTuBHMNXx');
  end if;
  return s;
end $$;
revoke all on function private.fold_text(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION private.bad_text(t text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare s text; parts text[]; spelled text; candidates text[]; w text;
begin
  if t is null or t = '' then return false; end if;
  s := lower(regexp_replace(private.fold_text(t), '([a-z])([A-Z])', '\1 \2', 'g'));
  s := translate(s, 'àáâãäåāăąçćčďèéêëēėęěìíîïīįłñńňòóôõöøōőŕřśšşťùúûüūůűųýÿźżž', 'aaaaaaaaacccdeeeeeeeeiiiiiilnnnoooooooorrssstuuuuuuuuyyzzz');
  s := replace(replace(replace(regexp_replace(s, '[\u0300-\u036f]', '', 'g'), 'ß', 'ss'), 'æ', 'ae'), 'œ', 'oe');
  s := translate(s, '0134578@$', 'oieastbas');
  parts := array_remove(regexp_split_to_array(s, '[^a-z]+'), '');
  if cardinality(parts) = 0 then return false; end if;
  spelled := ' ' || array_to_string(parts, ' ') || ' ';
  candidates := parts || array_to_string(parts, '')
    || array(select replace(m[1], ' ', '') from regexp_matches(spelled, '((?: [a-z](?= )){2,})', 'g') as m);
  foreach w in array candidates loop
    if w = any (array['shit','shits','shitty','shithead','shite','cunt','cunts','nazi','nazis','bitch','bitches','whore','whores','rape','raped','rapes','rapist','rapists','nigg','niggs','niggas','nigger','niggers','fagg','fags','fag','slut','sluts','wanker','wankers','twat','retard','retards','pussy','porn','fitte','fitta','kuk','hore','horer','horunge','javla','jaevla','rasshol','neger','knulla','luder','fisse','perker','scheisse','fotze','wichser','schlampe','missgeburt','kanker','hoer','kut','klootzak','putain','merde','salope','connard','encule','pute','nique','mierda','puta','puto','putas','pendejo','cabron','joder','verga','maricon','caralho','porra','buceta','cazzo','stronzo','puttana','vaffanculo','merda','kurwa','chuj','pizda','jebac','pierdole']) then return true; end if;
  end loop;
  foreach w in array array['fuck','nigga','faggot','bullshit','dipshit','asshole','arschloch','hurensohn','filhodaputa'] loop
    if exists (select 1 from unnest(candidates) c where position(w in c) > 0) then return true; end if;
  end loop;
  return false;
end $function$;

CREATE OR REPLACE FUNCTION private.name_problem(n text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare flat text; w text;
begin
  if private.bad_text(n) then return 'That name is not allowed.'; end if;
  flat := translate(lower(private.fold_text(n)), '0134578@$', 'oieastbas');
  flat := regexp_replace(flat, '[^a-z0-9]', '', 'g');
  foreach w in array array['admin','moderator','ledger','support','staff','official'] loop
    if position(w in flat) > 0 then return 'That name is reserved.'; end if;
  end loop;
  if position('http' in flat) > 0 or position('www' in flat) > 0 then return 'A name cannot be a web address.'; end if;
  return null;
end $function$;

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
    union all (select 11, 'home', h.id::text, h.title from public.home_listings h where h.seller_id = uid and h.status = 'live' limit 5)
    union all (select 12, 'brand', f.owner_id::text || '/' || f.company_key, f.brand_name from public.franchise_listings f where f.owner_id = uid limit 12)
    union all (select 13, 'office', o.id::text, o.name from public.accountant_offices o where o.owner_id = uid limit 5)
  ) w;
$function$;

create trigger check_written before insert or update on public.association_members
  for each row execute function private.check_written('trade_name','city');
create trigger check_written_trade before insert or update on public.association_applications
  for each row execute function private.check_written('trade_name');
create trigger check_written before insert or update on public.hosted_events
  for each row execute function private.check_written('place');
create trigger mask_written_more before insert or update on public.companies_public
  for each row execute function private.mask_written('city','trade');
