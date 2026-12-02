create function private.same_person(a uuid, b uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select a is not null and b is not null and (a = b or exists (
    select 1 from auth.identities x join auth.identities y
      on y.provider = x.provider and coalesce(y.provider_id, y.identity_data ->> 'sub') = coalesce(x.provider_id, x.identity_data ->> 'sub')
    where x.user_id = a and y.user_id = b and x.provider in ('apple', 'google')
      and coalesce(x.provider_id, x.identity_data ->> 'sub') is not null));
$$;

create function private.bot_release_name(bot uuid) returns void language plpgsql security definer set search_path = '' as $$
declare nm text; k int := 0;
begin
  loop
    nm := 'Player ' || upper(substr(md5(bot::text || ':' || k::text || clock_timestamp()::text), 1, 4));
    k := k + 1;
    exit when private.bot_name_free(nm) or k > 40;
  end loop;
  delete from public.username_reservations where owner_id = bot;
  update public.profiles set username = null, display_name = nm where id = bot and is_bot;
end $$;

create or replace function private.username_state(uid uuid, n text) returns text language plpgsql stable security definer set search_path = '' as $$
declare k text := lower(coalesce(n, ''));
begin
  if not private.username_ok(n) then return 'invalid'; end if;
  if exists (
    select 1 from public.username_reservations r
      join public.profiles p on p.id = r.owner_id and p.deleted_at is null and not p.is_bot
     where r.name_key = k and not private.same_person(uid, r.owner_id)
  ) then return 'taken'; end if;
  if exists (
    select 1 from public.profiles p
     where p.deleted_at is null and not p.is_bot and p.id <> uid
       and (lower(p.display_name) = k or lower(p.username) = k)
       and not private.same_person(uid, p.id)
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
      if not private.same_person(uid, held) and exists (select 1 from public.profiles where id = held and deleted_at is null and not is_bot) then
        return 'taken';
      end if;
      update public.profiles set username = null where id = held and lower(username) = k;
      delete from public.username_reservations where name_key = k and owner_id = held;
    end if;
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

do $$
declare b record;
begin
  for b in select distinct bp.id from public.profiles bp
            where bp.is_bot and exists (
              select 1 from public.profiles rp
               where rp.id <> bp.id and rp.deleted_at is null and not rp.is_bot
                 and (lower(rp.display_name) in (lower(bp.display_name), lower(coalesce(bp.username, '')))
                      or lower(rp.username) in (lower(bp.display_name), lower(coalesce(bp.username, '')))))
  loop
    perform private.bot_release_name(b.id);
  end loop;
end $$;

revoke execute on function private.same_person(uuid, uuid), private.bot_release_name(uuid) from public, anon, authenticated;
