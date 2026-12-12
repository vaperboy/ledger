select private.bot_tick();
select private.bot_tick();
do $$
declare u uuid := gen_random_uuid();
begin
  if (select count(*) from public.bots where not supplier and not startup and not collector) < 8 then raise exception 'rehearsal needs fake players before the upgrade'; end if;
  if not exists (select 1 from public.leaderboard_entries e join public.profiles p on p.id = e.user_id where p.is_bot) then raise exception 'rehearsal needs ranked bots'; end if;
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, is_bot, country_code, created_at) values (u, 'Auction Collector', true, true, 'NO', now() - interval '90 days');
  insert into public.bots (user_id, slot, active, collector) values (u, 9001, false, true);
  insert into public.world_flags (key, value) values ('rehearsal_collector', to_jsonb(u::text));
end $$;
