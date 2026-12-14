alter table public.settlements add column applied boolean not null default false;

create function private.settle_applied(uid uuid, amount numeric, currency text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.settlements (recipient_id, amount, currency, kind, ref, label, meta, applied)
  select uid, round(amount, 2), currency, kind, coalesce(ref, ''), coalesce(label, ''), coalesce(meta, '{}'::jsonb), true
   where not exists (select 1 from public.profiles where id = uid and is_bot);
$$;

create function private.forced_debit_kind(k text) returns boolean language sql immutable set search_path = '' as $$
  select k in ('conviction_fine');
$$;

create or replace function private.settle(uid uuid, amount numeric, currency text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare amt numeric := round(amount, 2); have numeric; take numeric; note jsonb := coalesce(meta, '{}'::jsonb); entry text := gen_random_uuid()::text; k text := 'st_' || left(kind, 36);
        trail jsonb := jsonb_build_object('kind', kind, 'ref', left(coalesce(ref, ''), 80));
begin
  if amt = 0 or private.is_computer(uid) or exists (select 1 from public.profiles where id = uid and is_bot) then
    perform private.settle_raw(uid, amt, currency, kind, ref, label, note);
    return;
  end if;
  if amt > 0 then
    perform private.credit_player(uid, amt, currency, k, entry, null, trail);
    perform private.settle_applied(uid, amt, currency, kind, ref, label, note);
    return;
  end if;
  if private.forced_debit_kind(kind) then
    have := floor(private.fx_convert(private.money_balance(uid), private.wallet_currency(uid), currency) * 100) / 100;
    take := least(-amt, greatest(0, have));
    if take > 0 then
      perform private.debit_player(uid, take, currency, k, entry, trail);
      perform private.settle_applied(uid, -take, currency, kind, ref, label, note);
    end if;
    if -amt - take > 0 then perform private.settle_raw(uid, -(-amt - take), currency, kind, ref, label, note); end if;
    return;
  end if;
  perform private.debit_player(uid, -amt, currency, k, entry, trail);
  perform private.settle_applied(uid, amt, currency, kind, ref, label, note);
end $$;

create or replace function public.pending_settlements() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'amount', case when s.applied then 0 else s.amount end, 'accountAmount', case when s.applied then s.amount else 0 end,
           'currency', s.currency, 'kind', s.kind, 'ref', s.ref, 'label', s.label, 'meta', s.meta, 'createdAt', s.created_at) order by s.created_at, s.id)
      from (select * from public.settlements where recipient_id = uid and claimed_at is null order by created_at, id limit 200) s), '[]'::jsonb);
end $$;

create or replace function public.reserve_settlements(p_device text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); rows jsonb;
begin
  if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  with picked as (
    select id from public.settlements where recipient_id = uid and claimed_at is null
       and (reserved_until is null or reserved_until < now() or reserved_by = p_device) order by created_at, id limit 200 for update skip locked),
  upd as (
    update public.settlements s set reserved_by = p_device, reserved_until = now() + interval '5 minutes' from picked where s.id = picked.id returning s.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'amount', case when u.applied then 0 else u.amount end, 'accountAmount', case when u.applied then u.amount else 0 end,
           'currency', u.currency, 'kind', u.kind, 'ref', u.ref, 'label', u.label, 'meta', u.meta, 'createdAt', u.created_at) order by u.created_at, u.id), '[]'::jsonb) into rows from upd u;
  return rows;
end $$;

revoke all on function private.settle_applied(uuid, numeric, text, text, text, text, jsonb), private.forced_debit_kind(text) from public, anon, authenticated;
