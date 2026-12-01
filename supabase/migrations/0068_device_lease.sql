create table public.device_leases (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  device_id text not null check (char_length(device_id) between 8 and 200),
  epoch bigint not null default 1,
  leased_at timestamptz not null default now(),
  renewed_at timestamptz not null default now()
);
alter table public.device_leases enable row level security;
revoke all on public.device_leases from anon, authenticated;

create function private.require_lease(uid uuid, p_device text) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.device_leases;
begin
  if p_device is null then return; end if;
  if char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into l from public.device_leases where user_id = uid for update;
  if not found then
    insert into public.device_leases (user_id, device_id) values (uid, p_device) on conflict (user_id) do nothing;
    return;
  end if;
  if l.device_id = p_device then
    if l.renewed_at < now() - interval '20 seconds' then update public.device_leases set renewed_at = now() where user_id = uid; end if;
    return;
  end if;
  if l.renewed_at > now() - interval '120 seconds' then raise exception 'other_device' using errcode = 'P0001'; end if;
  update public.device_leases set device_id = p_device, epoch = epoch + 1, leased_at = now(), renewed_at = now() where user_id = uid;
end $$;

create function public.claim_device(p_device text, p_takeover boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.device_leases;
begin
  if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into l from public.device_leases where user_id = uid for update;
  if not found then
    insert into public.device_leases (user_id, device_id) values (uid, p_device) returning * into l;
  elsif l.device_id <> p_device and (p_takeover or l.renewed_at <= now() - interval '120 seconds') then
    update public.device_leases set device_id = p_device, epoch = epoch + 1, leased_at = now(), renewed_at = now() where user_id = uid returning * into l;
  elsif l.device_id = p_device then
    update public.device_leases set renewed_at = now() where user_id = uid returning * into l;
  end if;
  return jsonb_build_object('holder', case when l.device_id = p_device then 'me' else 'other' end, 'epoch', l.epoch,
                            'since', extract(epoch from l.leased_at), 'idleSeconds', extract(epoch from (now() - l.renewed_at)), 'now', extract(epoch from now()));
end $$;

alter table public.save_blobs add column if not exists rev bigint not null default 0;

create function public.save_game(p_slot int, p_payload text, p_expect bigint default null, p_force boolean default false, p_device text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur public.save_blobs;
begin
  if p_slot is null or p_slot not between 0 and 9 or p_payload is null or char_length(p_payload) > 8000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_lease(uid, p_device);
  select * into cur from public.save_blobs where user_id = uid and slot = p_slot for update;
  if not found then
    insert into public.save_blobs (user_id, slot, payload, version, updated_at, rev) values (uid, p_slot, p_payload, 1, now(), 1);
    return jsonb_build_object('rev', 1);
  end if;
  if not p_force and coalesce(p_expect, 0) <> cur.rev then raise exception 'save_conflict' using errcode = 'P0001'; end if;
  update public.save_blobs set payload = p_payload, updated_at = now(), rev = cur.rev + 1 where user_id = uid and slot = p_slot;
  return jsonb_build_object('rev', cur.rev + 1);
end $$;
create function public.save_rev(p_slot int default 0) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce((select rev from public.save_blobs where user_id = private.require_player() and slot = p_slot), 0);
$$;

alter table public.settlements add column if not exists reserved_by text, add column if not exists reserved_until timestamptz;
create function public.reserve_settlements(p_device text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); rows jsonb;
begin
  if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  with picked as (
    select id from public.settlements where recipient_id = uid and claimed_at is null
       and (reserved_until is null or reserved_until < now() or reserved_by = p_device) order by created_at, id limit 200 for update skip locked),
  upd as (
    update public.settlements s set reserved_by = p_device, reserved_until = now() + interval '5 minutes' from picked where s.id = picked.id returning s.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'amount', u.amount, 'currency', u.currency, 'kind', u.kind, 'ref', u.ref, 'label', u.label,
           'meta', u.meta, 'createdAt', u.created_at) order by u.created_at, u.id), '[]'::jsonb) into rows from upd u;
  return rows;
end $$;
revoke execute on function public.claim_device(text, boolean), public.save_game(int, text, bigint, boolean, text), public.save_rev(int), public.reserve_settlements(text) from public, anon;
grant execute on function public.claim_device(text, boolean), public.save_game(int, text, bigint, boolean, text), public.save_rev(int), public.reserve_settlements(text) to authenticated;
