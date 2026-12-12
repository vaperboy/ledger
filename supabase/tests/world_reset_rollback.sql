insert into auth.users (id, aud, role) values ('00000000-0000-0000-0000-00000000f001', 'authenticated', 'authenticated');
insert into public.profiles (id, display_name, adult_confirmed, country_code, level, game_week) values ('00000000-0000-0000-0000-00000000f001', 'Keep Me', true, 'NO', 9, 50);
insert into public.save_blobs (user_id, slot, payload, version) values ('00000000-0000-0000-0000-00000000f001', 0, 'save', 1);
commit;
\ir ../admin/2026-12-world-reset.sql
do $$
begin
  if not exists (select 1 from public.save_blobs where user_id = '00000000-0000-0000-0000-00000000f001') then raise exception 'a reset without the commit switch changed the save'; end if;
  if (select level from public.profiles where id = '00000000-0000-0000-0000-00000000f001') <> 9 then raise exception 'a reset without the commit switch changed progress'; end if;
  if exists (select 1 from private.computer_players) then raise exception 'a reset without the commit switch seeded computer players'; end if;
end $$;
