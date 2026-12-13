create function pg_temp.pack(w int, tag text default 'a') returns text language sql as $$
  select 'ledger-save-1' || E'\n' || jsonb_build_object('week', w, 'title', tag, 'updatedAt', '2026-12-12T10:00:00Z')::text || E'\n'
         || replace(encode(convert_to(tag || '-padding-padding', 'utf8'), 'base64'), E'\n', '');
$$;
