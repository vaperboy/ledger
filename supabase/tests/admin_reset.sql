create table reset_fixture (k text primary key, id uuid);

create function mk_account(k text, nm text, anon boolean, apple_email text, bot boolean) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  if apple_email is not null then
    insert into auth.identities (user_id, provider, provider_id, identity_data) values (u, 'apple', 'sub-' || k, jsonb_build_object('email', apple_email));
  end if;
  if nm is not null then
    insert into public.profiles (id, display_name, adult_confirmed, country_code, is_bot) values (u, nm, true, 'NO', bot);
  end if;
  if bot then insert into public.bots (user_id, slot) values (u, 900000 + (select count(*) from public.bots)::int); end if;
  insert into reset_fixture values (k, u);
  return u;
end $$;

create function fx(k text) returns uuid language sql as $$ select id from reset_fixture where k = $1 $$;

select mk_account('owner', 'Matas', false, 'Owner@PrivateRelay.AppleID.com', false);
select mk_account('ownerOld', 'Matas old', true, null, false);
select mk_account('player', 'Odd Brun', false, 'odd@example.com', false);
select mk_account('guest', 'Lena Ask', true, null, false);
select mk_account('noProfile', null, true, null, false);
select mk_account('otherAdmin', 'Kari Dahl', false, 'kari@example.com', false);
select mk_account('bot', 'Bot Bakke', false, null, true);

insert into public.admins (user_id) values (fx('otherAdmin'));
insert into public.save_blobs (user_id, slot, payload, version) values (fx('owner'), 0, 'owner-save', 1), (fx('player'), 0, 'player-save', 1), (fx('guest'), 0, 'guest-save', 1);
insert into public.friendships (requester_id, addressee_id, status) values (fx('owner'), fx('player'), 'accepted'), (fx('owner'), fx('bot'), 'accepted');
insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values (fx('owner'), 10, 0, 1), (fx('player'), 20, 0, 1), (fx('bot'), 30, 0, 1);
insert into public.chat_messages (thread, sender_id, kind, body, data) values ('world:general', fx('player'), 'text', 'hi', '{}'), ('world:general', fx('owner'), 'text', 'hello', '{}');
insert into public.username_reservations (name_key, owner_id) values ('matas', fx('owner')), ('odd', fx('player')), ('ghost', gen_random_uuid());
insert into private.redeem_attempts (user_id) values (fx('player'));
insert into public.pass_season_xp (user_id, season, xp) values (fx('owner'), 1, 500), (fx('player'), 1, 900);
insert into public.pass_claims (user_id, season, track, tier, reward_id) values (fx('owner'), 1, 'f', 1, 'outfit.s1.pennant');
insert into public.pass_bonus_claims (user_id, season, step, premium, gold) values (fx('owner'), 1, 1, false, 10), (fx('player'), 1, 1, false, 10);
update private.store_seasons set starts = starts - 400;

create table reset_before as select (select count(*) from auth.users) as users, (select count(*) from public.profiles) as profiles,
  (select count(*) from public.save_blobs) as saves, (select count(*) from public.admins) as admins, private.current_season() as season;

commit;

\! sed -e 's/OWNER_EMAIL_HERE/owner@privaterelay.appleid.com/' supabase/admin/2026-12-reset.sql > /tmp/ledger-reset-dry.sql
\i /tmp/ledger-reset-dry.sql

do $$
declare b reset_before := (select r from reset_before r);
begin
  if (select count(*) from auth.users) <> b.users or (select count(*) from public.profiles) <> b.profiles or (select count(*) from public.save_blobs) <> b.saves
     or (select count(*) from public.admins) <> b.admins or private.current_season() <> b.season then
    raise exception 'the default run changed data: it must end in ROLLBACK';
  end if;
  if private.current_season() = 1 then raise exception 'fixture did not move the season'; end if;
  if private.is_admin(fx('owner')) then raise exception 'the default run made the owner an administrator'; end if;
end $$;

\! sed -e 's/OWNER_EMAIL_HERE/owner@privaterelay.appleid.com/' -e 's/^rollback;$/commit;/' supabase/admin/2026-12-reset.sql > /tmp/ledger-reset-apply.sql
\i /tmp/ledger-reset-apply.sql

do $$
begin
  if not private.is_admin(fx('owner')) then raise exception 'owner is not an administrator'; end if;
  if (select count(*) from public.admins) <> 1 then raise exception 'other administrators remain'; end if;
  if exists (select 1 from auth.users where id in (fx('ownerOld'), fx('player'), fx('guest'), fx('noProfile'), fx('otherAdmin'))) then
    raise exception 'another account survived';
  end if;
  if not exists (select 1 from auth.users where id = fx('owner')) or not exists (select 1 from public.profiles where id = fx('owner')) then raise exception 'owner deleted'; end if;
  if not exists (select 1 from public.profiles where id = fx('bot')) or not exists (select 1 from public.bots where user_id = fx('bot')) then raise exception 'bot deleted'; end if;
  if (select payload from public.save_blobs where user_id = fx('owner')) <> 'owner-save' then raise exception 'owner save lost'; end if;
  if (select count(*) from public.save_blobs) <> 1 then raise exception 'other saves remain'; end if;
  if (select count(*) from public.friendships) <> 1 then raise exception 'friendships with deleted players remain or the bot friendship went'; end if;
  if (select count(*) from public.leaderboard_entries) <> 2 then raise exception 'leaderboard not cleaned'; end if;
  if exists (select 1 from public.chat_messages where sender_id is null) then raise exception 'deleted players'' chat lines remain'; end if;
  if not exists (select 1 from public.chat_messages where sender_id = fx('owner')) then raise exception 'owner chat lost'; end if;
  if (select array_agg(name_key order by name_key) from public.username_reservations) <> array['matas'] then raise exception 'username reservations not cleaned'; end if;
  if exists (select 1 from private.redeem_attempts) then raise exception 'redeem attempts remain'; end if;
  if exists (select 1 from public.pass_season_xp) or exists (select 1 from public.pass_claims) or exists (select 1 from public.pass_bonus_claims) then raise exception 'pass progress remains'; end if;
  if private.current_season() <> 1 then raise exception 'season is %', private.current_season(); end if;
  if (select starts from private.store_seasons where season = 1) <> date '2026-09-28' then raise exception 'season 1 start not restored'; end if;
  if (select starts from private.store_seasons where season = 2) <> date '2026-09-28' + 182 then raise exception 'season 2 does not follow season 1'; end if;
  if (select starts from private.store_seasons where season = 3) <> date '2026-09-28' + 364 then raise exception 'season 3 does not follow season 2'; end if;
  if not exists (select 1 from public.cosmetic_grants where user_id = fx('owner') and source = 'admin') then raise exception 'owner did not get the administrator grants'; end if;
end $$;
