-- Player text filter (0360): one rule for every written field, whole words only.
create function pg_temp.check_all() returns void language plpgsql as $$
declare t text;
begin
  foreach t in array array['Grape House','Scunthorpe Steel','Shitake Farm','Therapist & Co','Ashkenazi Bakery','Snigger Toys','Skunk Works','Peacock Hotel','Essex Motors','Grapes','Analyst Desk','Penistone Mills','Cumberland','Raper Sons','Kuko Coffee','Putaway Storage','Hello World','A B C Trading','Fagerborg Frisør','Hora Clocks','Dickson','Mercado Central'] loop
    if private.bad_text(t) then raise exception 'refused a clean text: %', t; end if;
  end loop;
  foreach t in array array['what a b1tch','Sh1t House','F U C K','s.h.i.t','BigBitch Ltd','Motherfuckers','n1gger','Grapist rape','Das ist Scheiße','Puta Madre','Horunge AS','Kurwa','Vaffanculo','Jævla butikk','Enculé','MERDE','caralho','klootzak bv','Fitta','asshole bank'] loop
    if not private.bad_text(t) then raise exception 'let through: %', t; end if;
  end loop;
  if private.name_problem('Grape House') is not null then raise exception 'Grape House is a fine name'; end if;
  if private.name_problem('Shit House') is distinct from 'That name is not allowed.' then raise exception 'rude name'; end if;
  if private.name_problem('The Admin') is distinct from 'That name is reserved.' then raise exception 'reserved name'; end if;
  if private.message_problem('I sell grapes') is not null or private.message_problem('you bitch') is null then raise exception 'chat rule'; end if;
end $$;
select pg_temp.check_all();

do $$
declare u uuid := gen_random_uuid(); refused boolean := false; lid uuid;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code) values (u, 'Filter Owner', true, 'NO');
  begin
    insert into public.company_listings (owner_id, company_key, company_id, company_name, trade, country, currency, value, ask, snapshot, expires_at, share, ownership)
      values (u, 'own.F1', 1, 'Shit Cafe', 'cafe', 'NO', 'NOK', 100000, 100000, '{}', now() + interval '7 days', 1, 1);
  exception when others then
    if sqlerrm <> 'text_not_allowed' then raise; end if;
    refused := true;
  end;
  if not refused then raise exception 'a rude company name was listed'; end if;
  insert into public.company_listings (owner_id, company_key, company_id, company_name, trade, country, currency, value, ask, snapshot, expires_at, share, ownership)
    values (u, 'own.F2', 2, 'Corner Cafe', 'cafe', 'NO', 'NOK', 100000, 100000, '{}', now() + interval '7 days', 1, 1) returning id into lid;
  if lid is null then raise exception 'a clean company name was refused'; end if;
end $$;
