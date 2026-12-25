create function private.bad_text(t text) returns boolean language plpgsql immutable set search_path = '' as $$
declare s text; parts text[]; spelled text; candidates text[]; w text;
begin
  if t is null or t = '' then return false; end if;
  s := lower(regexp_replace(t, '([a-z])([A-Z])', '\1 \2', 'g'));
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
end $$;
revoke all on function private.bad_text(text) from public, anon, authenticated;

create or replace function private.name_problem(n text) returns text language plpgsql immutable set search_path = '' as $$
declare flat text; w text;
begin
  if private.bad_text(n) then return 'That name is not allowed.'; end if;
  flat := translate(lower(n), '0134578@$', 'oieastbas');
  flat := regexp_replace(flat, '[^a-z0-9]', '', 'g');
  foreach w in array array['admin','moderator','ledger','support','staff','official'] loop
    if position(w in flat) > 0 then return 'That name is reserved.'; end if;
  end loop;
  if position('http' in flat) > 0 or position('www' in flat) > 0 then return 'A name cannot be a web address.'; end if;
  return null;
end $$;

create or replace function private.message_problem(t text) returns text language plpgsql immutable set search_path = '' as $$
begin
  if t ~ '[[:cntrl:]]' or private.bad_text(t) then return 'bad'; end if;
  return null;
end $$;

create function private.check_written() returns trigger language plpgsql security definer set search_path = '' as $$
declare col text; now_row jsonb := to_jsonb(new); was_row jsonb;
begin
  if tg_op = 'UPDATE' then was_row := to_jsonb(old); end if;
  foreach col in array tg_argv loop
    if was_row is not null and (now_row ->> col) is not distinct from (was_row ->> col) then continue; end if;
    if private.bad_text(now_row ->> col) then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  end loop;
  return new;
end $$;

create function private.mask_written() returns trigger language plpgsql security definer set search_path = '' as $$
declare col text; row_now jsonb := to_jsonb(new);
begin
  foreach col in array tg_argv loop
    if private.bad_text(row_now ->> col) then new := jsonb_populate_record(new, jsonb_build_object(col, 'Company')); end if;
  end loop;
  return new;
end $$;
revoke all on function private.check_written(), private.mask_written() from public, anon, authenticated;

create trigger check_written before insert or update on public.company_listings
  for each row execute function private.check_written('company_name');
create trigger check_written before insert or update on public.exchange_listings
  for each row execute function private.check_written('name');
create trigger check_written before insert or update on public.ventures
  for each row execute function private.check_written('name');
create trigger check_written before insert or update on public.association_applications
  for each row execute function private.check_written('company_name','note');
create trigger check_written before insert or update on public.association_clubs
  for each row execute function private.check_written('name','trade_name','commitment');
create trigger check_written before insert or update on public.election_candidates
  for each row execute function private.check_written('manifesto');
create trigger check_written before insert or update on public.franchise_listings
  for each row execute function private.check_written('brand_name');
create trigger check_written before insert or update on public.market_listings
  for each row execute function private.check_written('title');
create trigger check_written before insert or update on public.private_offers
  for each row execute function private.check_written('title');
create trigger check_written before insert or update on public.agency_briefs
  for each row execute function private.check_written('company_name');
create trigger mask_written before insert or update on public.companies_public
  for each row execute function private.mask_written('name');
create trigger mask_written before insert or update on public.agencies
  for each row execute function private.mask_written('name');
create trigger mask_written before insert or update on public.supply_listings
  for each row execute function private.mask_written('company_name');
create trigger mask_written before insert or update on public.supply_wants
  for each row execute function private.mask_written('buyer_name');
create trigger mask_written before insert or update on public.desk_requests
  for each row execute function private.mask_written('buyer_name');
