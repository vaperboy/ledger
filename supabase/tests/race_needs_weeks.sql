do $$
begin
  if private.race_average(0.2, 0, 1) <> 0.05 then raise exception 'one played week kept its whole growth as the average: %', private.race_average(0.2, 0, 1); end if;
  if private.race_average(0.2, 0, 4) <> 0.05 then raise exception 'four weeks: %', private.race_average(0.2, 0, 4); end if;
  if private.race_average(0.5, 0, 10) <> 0.05 then raise exception 'ten weeks: %', private.race_average(0.5, 0, 10); end if;
  if private.race_average(0.5, 3, 3) <> 0 then raise exception 'no week played'; end if;
end $$;
