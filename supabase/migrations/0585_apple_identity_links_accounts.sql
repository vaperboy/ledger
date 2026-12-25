alter table public.account_signals drop constraint account_signals_kind_check;
alter table public.account_signals add constraint account_signals_kind_check check (kind in ('device', 'ip', 'apple'));

insert into public.account_signals (user_id, kind, hash)
  select i.user_id, 'apple', encode(extensions.digest('apple:' || coalesce(i.provider_id, i.identity_data ->> 'sub'), 'sha256'), 'hex')
    from auth.identities i join public.profiles p on p.id = i.user_id
   where i.provider = 'apple' and coalesce(i.provider_id, i.identity_data ->> 'sub') is not null
  on conflict do nothing;

create function private.apple_signal(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare h text; other uuid;
begin
  select encode(extensions.digest('apple:' || coalesce(provider_id, identity_data ->> 'sub'), 'sha256'), 'hex') into h
    from auth.identities where user_id = uid and provider = 'apple' limit 1;
  if h is not null then
    insert into public.account_signals (user_id, kind, hash) values (uid, 'apple', h)
      on conflict (user_id, kind, hash) do update set last_seen = now();
    for other in select s.user_id from public.account_signals s join public.profiles p on p.id = s.user_id and p.deleted_at is null
                  where s.kind = 'apple' and s.hash = h and s.user_id <> uid loop
      if not private.linked(uid, other) then perform private.link_accounts(uid, other); end if;
    end loop;
  end if;
  perform private.claim_departed_debt(uid);
end $$;
revoke all on function private.apple_signal(uuid) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.register_device(text)'::regprocedure);
  a := 'return jsonb_build_object(''linked'', linked_now);';
  if position(a in def) = 0 then raise exception 'register_device changed'; end if;
  execute replace(def, a, 'perform private.apple_signal(uid);
  ' || a);
end $$;
