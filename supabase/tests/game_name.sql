-- The game is called Magnate (0362): no server message shows the old name.
do $$
declare bad text;
begin
  select string_agg(n.nspname || '.' || p.proname, ', ') into bad from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname in ('public', 'private') and p.prosrc ~ 'Open Ledger|helping build Ledger|New Ledger feedback';
  if bad is not null then raise exception 'old name in: %', bad; end if;
  if not exists (select 1 from pg_proc p where p.prosrc like '%Open Magnate%') then raise exception 'no push text'; end if;
end $$;
