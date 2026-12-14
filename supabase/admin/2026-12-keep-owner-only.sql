\set ON_ERROR_STOP 1
begin;

create temp table prune_keep on commit drop as
select p.id from public.profiles p
 where exists (select 1 from auth.identities a where a.user_id = p.id and a.provider = 'apple')
   and exists (select 1 from public.admins x where x.user_id = p.id);

do $$
begin
  if (select count(*) from prune_keep) <> 1 then
    raise exception 'stopped: expected exactly one Apple-linked administrator to keep, found %', (select count(*) from prune_keep);
  end if;
end $$;

select 'keeping ' || p.display_name || ' (made ' || to_char(p.created_at, 'YYYY-MM-DD') || ')' as keep from public.profiles p where p.id in (select id from prune_keep);

create temp table prune_doomed on commit drop as
select id from auth.users where id not in (select id from prune_keep)
union
select id from public.profiles where id not in (select id from prune_keep);

select 'accounts to delete: ' || count(*) as doomed from prune_doomed;
select 'of them administrators: ' || count(*) as admins from public.admins where user_id in (select id from prune_doomed);
select 'of them signed in with Apple: ' || count(distinct user_id) as apple from auth.identities where provider = 'apple' and user_id in (select id from prune_doomed);

do $$
declare r record; n bigint; total bigint := 0;
begin
  for r in
    select c.conrelid::regclass::text as child, a.attname as col, c.confrelid::regclass::text as parent
      from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
     where c.contype = 'f' and array_length(c.conkey, 1) = 1
       and c.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass)
       and c.confdeltype not in ('c', 'n', 'd')
       and c.conrelid::regclass::text not in ('public.profiles')
  loop
    execute format('delete from %s where %I in (select id from prune_doomed)', r.child, r.col);
    get diagnostics n = row_count;
    total := total + n;
    if n > 0 then raise notice 'removed % rows from % (blocks deleting from %)', n, r.child, r.parent; end if;
  end loop;
  raise notice 'rows removed ahead of the accounts: %', total;
end $$;

create temp table prune_logged on commit drop as
select distinct actor_id as id from public.admin_audit where actor_id in (select id from prune_doomed);
select 'sign-ins kept only as closed and banned, because the admin log names them: ' || count(*) as logged from prune_logged;
delete from public.profiles where id in (select id from prune_doomed);
delete from public.admins where user_id in (select id from prune_logged);
delete from auth.identities where user_id in (select id from prune_logged);
update auth.users set banned_until = 'infinity' where id in (select id from prune_logged);
delete from auth.users where id in (select id from prune_doomed) and id not in (select id from prune_logged);
delete from public.username_reservations where owner_id not in (select id from public.profiles);

do $$
begin
  if (select count(*) from public.profiles) <> 1 then raise exception 'check failed: % profiles left', (select count(*) from public.profiles); end if;
  if (select count(*) from auth.users where banned_until is distinct from 'infinity') <> 1 then raise exception 'check failed: % open sign-ins left', (select count(*) from auth.users where banned_until is distinct from 'infinity'); end if;
  if exists (select 1 from public.admins where user_id not in (select id from prune_keep)) then raise exception 'check failed: another administrator is left'; end if;
  if not exists (select 1 from public.profiles where id in (select id from prune_keep)) then raise exception 'check failed: the kept account is gone'; end if;
end $$;

select 'left: ' || count(*) || ' account' as result from public.profiles;
\if :commit
commit;
\echo 'COMMITTED'
\else
rollback;
\echo 'DRY RUN: rolled back, nothing changed'
\endif
