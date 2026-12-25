create table private.review_window (id boolean primary key default true check (id), open_until timestamptz);
insert into private.review_window (id) values (true);
create table private.test_grants (
  user_id uuid not null references public.profiles (id) on delete cascade,
  original_transaction_id text not null,
  granted_at timestamptz not null default now(),
  primary key (user_id, original_transaction_id)
);
revoke all on private.review_window, private.test_grants from public, anon, authenticated;

create function private.review_open() returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select open_until > now() from private.review_window), false);
$$;

create function private.test_since(uid uuid) returns timestamptz language sql stable security definer set search_path = '' as $$
  select min(granted_at) from private.test_grants where user_id = uid;
$$;
revoke all on function private.review_open(), private.test_since(uuid) from public, anon, authenticated;

create function public.admin_set_review_window(p_open boolean) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); was timestamptz; until timestamptz;
begin
  if p_open is null then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  select open_until into was from private.review_window;
  update private.review_window set open_until = case when p_open then now() + interval '72 hours' end where id returning open_until into until;
  perform private.audit(me, 'review_window', 'store', to_jsonb(was), to_jsonb(until), '');
  return until;
end $$;
revoke all on function public.admin_set_review_window(boolean) from public, anon, authenticated;
grant execute on function public.admin_set_review_window(boolean) to authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.grant_purchase(uuid, text, text, jsonb)'::regprocedure);
  a := 'and not private.sandbox_allowed(p_user) then';
  if position(a in def) = 0 then raise exception 'grant_purchase changed: sandbox'; end if;
  def := replace(def, a, 'and not private.sandbox_allowed(p_user) and not private.review_open() then');
  a := 'if pr.kind = ''plan'' then';
  if position(a in def) = 0 then raise exception 'grant_purchase changed: plan'; end if;
  execute replace(def, a, 'if coalesce(p_tx ->> ''environment'', '''') <> ''Production'' and private.review_open() then
    insert into private.test_grants (user_id, original_transaction_id) values (p_user, p_original_transaction_id) on conflict do nothing;
  end if;

  ' || a);
end $$;

create or replace function private.cabinet_held(uid uuid, p_source text, p_acquired timestamptz) returns boolean language sql stable security definer set search_path = '' as $$
  select p_source in ('box', 'pass') and (coalesce(private.test_since(uid) <= p_acquired, false) or exists (
    select 1 from public.store_transactions t
     where t.user_id = uid and t.revoked_at is null and (t.gold > 0 or t.box_count > 0) and t.granted_at <= p_acquired
    having max(t.granted_at) + make_interval(days => private.pm_num('look.hold_days')::int) > now()));
$$;

create or replace function private.bought_money_held(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(private.claim_value(c)), 0) from public.money_claims c
   where c.user_id = uid and (
     (c.kind in ('pack', 'prize') and coalesce(c.created_at >= private.test_since(uid), false))
     or (c.kind = 'pack' and c.created_at > now() - make_interval(days => private.pm_num('look.hold_days')::int)
       and exists (select 1 from public.store_transactions t where t.user_id = uid and t.revoked_at is null and (t.gold > 0 or t.box_count > 0)
            and t.granted_at <= c.created_at and t.granted_at > c.created_at - make_interval(days => private.pm_num('look.hold_days')::int))));
$$;

create or replace function private.look_held_until(g public.cosmetic_grants) returns timestamptz language sql stable security definer set search_path = '' as $$
  select case when (g.source in ('store', 'box', 'pass') or g.source like 'collection%') and coalesce(private.test_since(g.user_id) <= g.granted_at, false)
    then now() + interval '100 years'
    else (select max(t.granted_at) + make_interval(days => private.pm_num('look.hold_days')::int)
            from public.store_transactions t
           where g.source in ('store', 'box') and t.user_id = g.user_id and t.granted_at <= g.granted_at and (t.gold > 0 or t.box_count > 0)
          having max(t.granted_at) + make_interval(days => private.pm_num('look.hold_days')::int) > now())
  end;
$$;

create or replace function private.look_free_gold(uid uuid) returns int language sql stable security definer set search_path = '' as $$
  select case when private.test_since(uid) is not null then 0 else
    coalesce((select greatest(0, w.balance - w.held - coalesce((select sum(t.gold) from public.store_transactions t
           where t.user_id = uid and t.revoked_at is null and t.granted_at > now() - make_interval(days => private.pm_num('look.hold_days')::int)), 0))
      from public.gold_wallets w where w.user_id = uid), 0)::int end;
$$;
