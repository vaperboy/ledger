do $$
declare f oid;
begin
  for f in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('public', 'private') and p.prosrc ~ 'Open Ledger|helping build Ledger|New Ledger feedback' loop
    execute replace(replace(replace(pg_get_functiondef(f), 'Open Ledger', 'Open Magnate'), 'helping build Ledger', 'helping build Magnate'), 'New Ledger feedback', 'New Magnate feedback');
  end loop;
end $$;
