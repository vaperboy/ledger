create table private.purchase_accounts (
  user_id uuid not null references public.profiles (id) on delete cascade,
  account_hash text not null check (account_hash ~ '^[0-9a-f]{64}$'),
  primary key (user_id, account_hash)
);

create table private.departed_debts (
  id bigint generated always as identity primary key,
  original_transaction_id text unique,
  debt int not null check (debt > 0),
  keys text[] not null,
  due boolean not null,
  claimed_by uuid,
  parked_at timestamptz not null default now()
);
create index departed_debts_keys on private.departed_debts using gin (keys);

alter table private.purchase_accounts enable row level security;
alter table private.departed_debts enable row level security;
revoke all on private.purchase_accounts, private.departed_debts from public, anon, authenticated;

create function private.note_purchase_account(uid uuid, p_tx jsonb) returns void language sql security definer set search_path = '' as $$
  insert into private.purchase_accounts (user_id, account_hash)
  select uid, encode(extensions.digest('apptx:' || (p_tx ->> 'appTransactionId'), 'sha256'), 'hex')
   where nullif(p_tx ->> 'appTransactionId', '') is not null and exists (select 1 from public.profiles where id = uid)
  on conflict do nothing;
$$;

create function private.purchaser_keys(uid uuid) returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct k), '{}') from (
    select account_hash as k from private.purchase_accounts where user_id = uid
    union all select subject_hash from private.apple_links where user_id = uid
    union all select encode(extensions.digest('apple:' || coalesce(provider_id, identity_data ->> 'sub'), 'sha256'), 'hex')
                from auth.identities where user_id = uid and provider = 'apple'
  ) x where k is not null;
$$;

create function private.park_departed_debt(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare w public.gold_wallets; t record; k text[] := private.purchaser_keys(uid); owed int; unspent int; part int;
begin
  select * into w from public.gold_wallets where user_id = uid for update;
  if not found or cardinality(k) = 0 then return; end if;
  owed := w.debt;
  for t in select original_transaction_id, debt_added from public.store_transactions
            where user_id = uid and revoked_at is not null and debt_added > 0 order by granted_at desc, original_transaction_id loop
    part := least(t.debt_added, owed);
    continue when part <= 0;
    insert into private.departed_debts (original_transaction_id, debt, keys, due) values (t.original_transaction_id, part, k, true) on conflict do nothing;
    owed := owed - part;
  end loop;
  if owed > 0 then insert into private.departed_debts (debt, keys, due) values (owed, k, true); end if;
  update public.gold_wallets set debt = 0 where user_id = uid and debt > 0;
  unspent := w.balance;
  for t in select s.original_transaction_id, s.gold,
                  greatest(0, s.box_count - coalesce((select b.count from public.gold_box_stock b where b.user_id = uid and b.kind = s.box_kind), 0))
                    * coalesce((select b.price from private.store_box_kinds b where b.kind = s.box_kind), 0) as opened
             from public.store_transactions s where s.user_id = uid and s.revoked_at is null order by s.granted_at desc, s.original_transaction_id loop
    part := least(t.gold, unspent);
    unspent := unspent - part;
    if t.gold - part + t.opened > 0 then
      insert into private.departed_debts (original_transaction_id, debt, keys, due) values (t.original_transaction_id, t.gold - part + t.opened, k, false) on conflict do nothing;
    end if;
  end loop;
end $$;

create function private.claim_departed_debt(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare k text[]; total int;
begin
  if not exists (select 1 from public.profiles where id = uid and deleted_at is null) then return; end if;
  k := private.purchaser_keys(uid);
  if cardinality(k) = 0 then return; end if;
  with taken as (
    update private.departed_debts set claimed_by = uid where due and claimed_by is null and keys && k returning debt
  ) select coalesce(sum(debt), 0) into total from taken;
  if total > 0 then
    perform private.wallet(uid);
    update public.gold_wallets set debt = debt + total where user_id = uid;
  end if;
end $$;

create function private.departed_refund(p_original text, p_tx jsonb) returns void language sql security definer set search_path = '' as $$
  select private.note_purchase_account(s.user_id, p_tx) from public.store_transactions s where s.original_transaction_id = p_original;
  update private.departed_debts set due = true,
         keys = case when nullif(p_tx ->> 'appTransactionId', '') is null then keys
                     else keys || encode(extensions.digest('apptx:' || (p_tx ->> 'appTransactionId'), 'sha256'), 'hex') end
   where original_transaction_id = p_original and not due;
$$;

create function private.departed_refund_reversed(p_original text) returns void language plpgsql security definer set search_path = '' as $$
declare d private.departed_debts; forgiven int;
begin
  select * into d from private.departed_debts where original_transaction_id = p_original and due for update;
  if not found then return; end if;
  update private.departed_debts set due = false, claimed_by = null where id = d.id;
  if d.claimed_by is not null and exists (select 1 from public.profiles where id = d.claimed_by and deleted_at is null) then
    select least(debt, d.debt) into forgiven from public.gold_wallets where user_id = d.claimed_by for update;
    update public.gold_wallets set debt = debt - coalesce(forgiven, 0) where user_id = d.claimed_by;
    perform private.store_credit(d.claimed_by, d.debt - coalesce(forgiven, 0), 'refund_reversed', left(p_original, 80));
  end if;
end $$;

create function private.departing_profile() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.park_departed_debt(old.id);
  if tg_op = 'DELETE' then return old; end if;
  return null;
end $$;

create trigger departing_debt after update of deleted_at on public.profiles
  for each row when (old.deleted_at is null and new.deleted_at is not null) execute function private.departing_profile();
create trigger departing_debt_removed before delete on public.profiles
  for each row when (old.deleted_at is null) execute function private.departing_profile();

revoke all on function private.note_purchase_account(uuid, jsonb), private.purchaser_keys(uuid), private.park_departed_debt(uuid),
  private.claim_departed_debt(uuid), private.departed_refund(text, jsonb), private.departed_refund_reversed(text), private.departing_profile()
  from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.grant_purchase(uuid, text, text, jsonb)'::regprocedure);
  a := 'moved := claim.claimed_at is not null and claim.user_id is null;';
  if position(a in def) = 0 then raise exception 'grant_purchase changed'; end if;
  execute replace(def, a, 'perform private.note_purchase_account(p_user, p_tx);
  perform private.claim_departed_debt(p_user);
  ' || a);

  def := pg_get_functiondef('private.take_back(text, jsonb)'::regprocedure);
  a := 'declare res jsonb := private.revoke_transaction(p_original);';
  if position(a in def) = 0 or position('return res;' in def) = 0 then raise exception 'take_back changed'; end if;
  execute replace(def, 'return res;', 'perform private.departed_refund(p_original, p_tx);
  return res;');

  def := pg_get_functiondef('private.restore_transaction(text)'::regprocedure);
  a := 'restored := n > 0;';
  if position(a in def) = 0 then raise exception 'restore_transaction changed'; end if;
  execute overlay(def placing a || '
  perform private.departed_refund_reversed(p_original);' from position(a in def) for length(a));
end $$;
