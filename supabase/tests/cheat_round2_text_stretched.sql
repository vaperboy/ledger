do $$
declare w text;
begin
  foreach w in array array['shiiit', 'fuuuuck you', 'Caaafe cuuunt', 'f u u u c k', 'niiigger', 'niggger', 'puuussy shop', 'BULLLLSHIT'] loop
    if not private.bad_text(w) then raise exception 'stretched spelling passed: %', w; end if;
  end loop;
  foreach w in array array['Coffee shop', 'Balloon Room', 'Schifffahrt Nordsee', 'Brrr Ice', 'Mmm Bakery', 'Zzz Hotel', 'Aaaa Plumbing', 'Glass Class', 'Kuusamo Gear', 'Sooo Good Sushi', 'Cooool Cuts'] loop
    if private.bad_text(w) then raise exception 'honest name refused: %', w; end if;
  end loop;
end $$;
