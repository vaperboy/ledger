-- Ledger reset, December 2026. Run by hand in the Supabase SQL editor; never from CI.
-- Keeps: the owner's Apple-linked account (made an administrator), every bot player, and all world and catalogue rows.
-- Deletes: every other account and everything that belongs to it.
-- Resets: the season pass to Season 1 on the schedule the app ships (season_1.json "starts"), seasons following one after another.
--
-- 1. Replace OWNER_EMAIL_HERE or OWNER_USER_ID_HERE below (one is enough) with the owner's sign-in email or auth user id.
-- 2. Select from the top down to the end of PART 1 and run the selection: read the preview.
-- 3. Run the whole file. It ends in ROLLBACK, so nothing changes; "Success" means every check passed.
-- 4. Change the last line from ROLLBACK to COMMIT and run the whole file again.

-- PART 1: PREVIEW (changes nothing)

drop table if exists pg_temp.reset_input, pg_temp.reset_owner, pg_temp.reset_keep, pg_temp.reset_doomed;

create temp table reset_input as
select lower(btrim('OWNER_EMAIL_HERE')) as owner_email,
       lower(btrim('OWNER_USER_ID_HERE')) as owner_id,
       date '2026-09-28' as season_one_starts;

create temp table reset_owner as
select u.id
  from auth.users u, reset_input i
 where exists (select 1 from auth.identities a where a.user_id = u.id and a.provider = 'apple')
   and (u.id::text = i.owner_id
        or lower(u.email) = i.owner_email
        or exists (select 1 from auth.identities a where a.user_id = u.id and a.provider = 'apple' and lower(a.identity_data ->> 'email') = i.owner_email));

create temp table reset_keep as
select id, 'owner'::text as why from reset_owner
union
select b.user_id, 'bot' from public.bots b where b.user_id not in (select id from reset_owner)
union
select p.id, 'bot' from public.profiles p where p.is_bot and p.id not in (select id from reset_owner);

create temp table reset_doomed as
select u.id from auth.users u where u.id not in (select id from reset_keep);

with links as (
  select c.conrelid::regclass::text as tbl, a.attname as col, c.confdeltype as action
    from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
   where c.contype = 'f' and cardinality(c.conkey) = 1 and c.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass)
     and c.conrelid::regclass::text not in ('profiles', 'public.profiles')
),
explicit(tbl, col) as (values
  ('chat_messages', 'sender_id'), ('reports', 'reporter_id'), ('reports', 'target_id'), ('auction_bids', 'bidder_id'),
  ('exchange_trades', 'buyer_id'), ('exchange_trades', 'seller_id'), ('startup_offers', 'buyer_id'), ('market_listings', 'buyer_id'),
  ('link_reward_claims', 'user_id'), ('association_clubs', 'owner_id')
)
select * from (
  select 1 as part, 'owner accounts matched (must be 1)' as what, (select count(*) from reset_owner) as n
  union all select 1, 'owner is already an administrator', (select count(*) from public.admins where user_id in (select id from reset_owner))
  union all select 1, 'owner has a profile (must be 1)', (select count(*) from public.profiles where id in (select id from reset_owner))
  union all select 2, 'accounts kept: owner', (select count(*) from reset_keep where why = 'owner')
  union all select 2, 'accounts kept: bots', (select count(*) from reset_keep where why = 'bot')
  union all select 3, 'accounts deleted', (select count(*) from reset_doomed)
  union all select 3, 'accounts deleted: anonymous', (select count(*) from auth.users where id in (select id from reset_doomed) and coalesce(is_anonymous, false))
  union all select 3, 'accounts deleted: administrators', (select count(*) from public.admins where user_id in (select id from reset_doomed))
  union all select 3, 'profiles deleted', (select count(*) from public.profiles where id in (select id from reset_doomed))
  union all
  select 4, case when l.action = 'c' then 'rows deleted with the account: '
                 when exists (select 1 from explicit e where l.tbl in (e.tbl, 'public.' || e.tbl) and e.col = l.col) then 'rows deleted by this script: '
                 else 'rows kept, player link cleared: ' end || l.tbl || '.' || l.col,
         (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from %s where %I in (select id from pg_temp.reset_doomed)', l.tbl, l.col), false, true, '')))[1]::text::bigint
    from links l
  union all select 5, 'rows deleted by this script: username_reservations', (select count(*) from public.username_reservations where owner_id in (select id from reset_doomed) or owner_id not in (select id from public.profiles))
  union all select 5, 'rows deleted by this script: private.redeem_attempts', (select count(*) from private.redeem_attempts where user_id in (select id from reset_doomed))
  union all select 6, 'season now (becomes 1)', private.current_season()
  union all select 6, 'season rows whose start date changes', (select count(*) from private.store_seasons s, reset_input i
                                                                 where s.starts <> i.season_one_starts + (s.season - 1) * private.store_setting('seasonDays'))
  union all select 6, 'season pass rows reset: pass_season_xp', (select count(*) from public.pass_season_xp)
  union all select 6, 'season pass rows reset: pass_claims', (select count(*) from public.pass_claims)
  union all select 6, 'season pass rows reset: pass_settlements', (select count(*) from private.pass_settlements)
  union all select 6, 'season pass rows reset: pass_bonus_claims', (select count(*) from public.pass_bonus_claims)
) preview
where n > 0 or part in (1, 2, 3, 6)
order by part, what;

-- PART 2: CHANGES (one transaction)

begin;

do $$
begin
  if (select count(*) from reset_owner) <> 1 then
    raise exception 'reset stopped: % Apple-linked accounts match the owner placeholders (need exactly 1)', (select count(*) from reset_owner);
  end if;
  if not exists (select 1 from public.profiles where id = (select id from reset_owner) and deleted_at is null) then
    raise exception 'reset stopped: the owner account has no live profile; open the app signed in with Apple first';
  end if;
  if exists (select 1 from reset_keep k join reset_doomed d on d.id = k.id) then
    raise exception 'reset stopped: an account is both kept and deleted';
  end if;
end $$;

insert into public.admins (user_id) select id from reset_owner on conflict do nothing;

do $$
declare uid uuid := (select id from reset_owner);
begin
  perform private.admin_grant_all(uid);
  perform private.audit(uid, 'admin_granted', uid::text, null, jsonb_build_object('script', '2026-12-reset'), 'reset script run by hand');
  perform private.refresh_supporter(uid);
end $$;

delete from public.chat_messages where sender_id in (select id from reset_doomed);
delete from public.reports where reporter_id in (select id from reset_doomed) or target_id in (select id from reset_doomed);
delete from public.auction_bids where bidder_id in (select id from reset_doomed);
delete from public.exchange_trades where buyer_id in (select id from reset_doomed) or seller_id in (select id from reset_doomed);
delete from public.startup_offers where buyer_id in (select id from reset_doomed);
delete from public.market_listings where buyer_id in (select id from reset_doomed);
delete from public.link_reward_claims where user_id in (select id from reset_doomed);
delete from public.association_clubs where owner_id in (select id from reset_doomed);
delete from public.username_reservations where owner_id in (select id from reset_doomed);
delete from private.redeem_attempts where user_id in (select id from reset_doomed);

delete from auth.users where id in (select id from reset_doomed);

delete from public.username_reservations where owner_id not in (select id from public.profiles);
update public.artifact_pieces set in_auction = null where in_auction is not null and in_auction not in (select id from public.auctions);

update private.store_seasons s
   set starts = i.season_one_starts + (s.season - 1) * private.store_setting('seasonDays')
  from reset_input i
 where s.starts <> i.season_one_starts + (s.season - 1) * private.store_setting('seasonDays');

delete from public.pass_claims;
delete from public.pass_bonus_claims;
delete from public.pass_season_xp;
delete from private.pass_settlements;

do $$
declare owner uuid := (select id from reset_owner);
begin
  if not private.is_admin(owner) then raise exception 'check failed: the owner is not an administrator'; end if;
  if not exists (select 1 from auth.users where id = owner) then raise exception 'check failed: the owner account is gone'; end if;
  if exists (select 1 from auth.users u where u.id not in (select id from reset_keep)) then raise exception 'check failed: other accounts remain'; end if;
  if exists (select 1 from public.profiles p where p.id <> owner and not p.is_bot and p.id not in (select user_id from public.bots)) then
    raise exception 'check failed: a player profile other than the owner remains';
  end if;
  if (select count(*) from public.profiles where id in (select id from reset_keep where why = 'bot')) <> (select count(*) from reset_keep where why = 'bot') then
    raise exception 'check failed: a bot was deleted';
  end if;
  if exists (select 1 from public.admins where user_id <> owner) then raise exception 'check failed: another administrator remains'; end if;
  if private.current_season() <> 1 then raise exception 'check failed: the current season is %, not 1', private.current_season(); end if;
  if exists (select 1 from private.store_seasons s
              where s.starts <> (select starts from private.store_seasons where season = 1) + (s.season - 1) * private.store_setting('seasonDays')) then
    raise exception 'check failed: seasons do not follow one another';
  end if;
  if exists (select 1 from public.pass_claims) or exists (select 1 from public.pass_season_xp) or exists (select 1 from private.pass_settlements)
     or exists (select 1 from public.pass_bonus_claims) then
    raise exception 'check failed: season pass progress remains';
  end if;
end $$;

-- Switch ROLLBACK to COMMIT on the next line to apply the reset.
rollback;
