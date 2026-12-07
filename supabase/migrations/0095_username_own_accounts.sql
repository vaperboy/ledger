create function private.own_account(uid uuid, other uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.same_person(uid, other) or (
    uid is not null and other is not null and uid <> other
    and coalesce((select u.is_anonymous from auth.users u where u.id = other), false)
    and exists (select 1 from public.device_leases a join public.device_leases b on b.device_id = a.device_id
                 where a.user_id = uid and b.user_id = other));
$$;

create or replace function private.username_state(uid uuid, n text) returns text language plpgsql stable security definer set search_path = '' as $$
declare k text := lower(coalesce(n, ''));
begin
  if not private.username_ok(n) then return 'invalid'; end if;
  if exists (
    select 1 from public.username_reservations r
      join public.profiles p on p.id = r.owner_id and p.deleted_at is null and not p.is_bot
     where r.name_key = k and r.owner_id <> uid and not private.own_account(uid, r.owner_id)
  ) then return 'taken'; end if;
  if exists (
    select 1 from public.profiles p
     where p.deleted_at is null and not p.is_bot and p.id <> uid
       and (lower(p.display_name) = k or lower(p.username) = k)
       and not private.own_account(uid, p.id)
  ) then return 'taken'; end if;
  return 'ok';
end $$;

create or replace function public.claim_username(p_username text) returns text language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n text := btrim(p_username); k text; st text; b record; held uuid;
begin
  st := private.username_state(uid, n);
  if st <> 'ok' then return st; end if;
  k := lower(n);
  begin
    for b in select id from public.profiles
              where is_bot and (lower(display_name) = k or lower(username) = k
                                or id in (select owner_id from public.username_reservations where name_key = k))
              order by id for update loop
      perform private.bot_release_name(b.id);
    end loop;
    select owner_id into held from public.username_reservations where name_key = k for update;
    if found and held <> uid then
      if not private.own_account(uid, held) and exists (select 1 from public.profiles where id = held and deleted_at is null and not is_bot) then
        return 'taken';
      end if;
      update public.profiles set username = null where id = held and lower(username) = k;
      delete from public.username_reservations where name_key = k and owner_id = held;
    end if;
    update public.profiles set username = null
     where id <> uid and lower(username) = k and deleted_at is null and not is_bot and private.own_account(uid, id);
    insert into public.username_reservations (name_key, owner_id) values (k, uid) on conflict (name_key) do nothing;
    if not exists (select 1 from public.username_reservations where name_key = k and owner_id = uid) then
      return 'taken';
    end if;
    update public.profiles set username = n, display_name = n where id = uid and deleted_at is null;
  exception when unique_violation then
    return 'taken';
  end;
  return 'ok';
end $$;

revoke execute on function private.own_account(uuid, uuid) from public, anon, authenticated;
