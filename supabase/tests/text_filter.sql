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
