create function public.sponsor_company(p_key uuid, p_owner uuid, p_company_key text, p_amount bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('owner', p_owner, 'company', p_company_key, 'amount', p_amount);
        company text; made uuid; month timestamptz := now() - interval '30 days'; pts int;
begin
  perform private.require_free(uid, 'trade');
  done := private.late_replay(uid, p_key, 'sponsor', args);
  if done is not null then return done; end if;
  if p_owner is null or p_owner = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sponsored:' || p_owner::text, 0));
  if private.linked(uid, p_owner) or private.same_device(uid, p_owner) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, p_owner) then raise exception 'blocked' using errcode = 'P0001'; end if;
  select c.name into company from public.companies_public c join public.profiles p on p.id = c.owner_id and p.deleted_at is null
   where c.owner_id = p_owner and c.company_key = p_company_key;
  if company is null then raise exception 'invalid_company' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount < private.late_num('sp.min') or p_amount > private.late_num('sp.max') then raise exception 'bad_amount' using errcode = 'P0001'; end if;
  if exists (select 1 from public.sponsorships s where s.sponsor_id = p_owner and s.recipient_id = uid
              and s.created_at > now() - make_interval(days => private.late_num('sp.returnDays')::int)) then
    raise exception 'money_back' using errcode = 'P0001';
  end if;
  if p_amount + coalesce((select sum(s.amount) from public.sponsorships s where s.sponsor_id = uid and s.recipient_id = p_owner and s.created_at > month), 0)
     > private.late_num('sp.pairMonth') then raise exception 'pair_limit' using errcode = 'P0001'; end if;
  if p_amount + coalesce((select sum(s.amount) from public.sponsorships s where s.recipient_id = p_owner and s.created_at > month), 0)
     > private.late_num(case when private.is_new_player(p_owner) then 'sp.newReceiveMonth' else 'sp.receiveMonth' end) then
    raise exception 'recipient_limit' using errcode = 'P0001';
  end if;
  insert into public.sponsorships (sponsor_id, recipient_id, company_key, company_name, amount) values (uid, p_owner, p_company_key, company, p_amount) returning id into made;
  perform private.late_money(uid, -p_amount, 'sponsor_paid', made::text, 'Sponsorship of ' || company);
  perform private.late_money(p_owner, p_amount, 'sponsor_received', made::text, private.display_name(uid) || ' sponsors ' || company);
  pts := private.help_award(uid, p_owner, 'sponsor', made::text);
  return private.late_remember(uid, p_key, 'sponsor', args, jsonb_build_object('id', made, 'charged', p_amount, 'points', pts));
end $$;

create function public.my_sponsorships() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object(
    'given', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'owner', s.recipient_id, 'company', s.company_name, 'amount', s.amount, 'at', s.created_at) order by s.created_at desc)
      from (select * from public.sponsorships where sponsor_id = uid order by created_at desc limit 50) s), '[]'::jsonb),
    'received', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'sponsor', private.display_name(s.sponsor_id), 'company', s.company_name, 'companyKey', s.company_key, 'amount', s.amount, 'at', s.created_at) order by s.created_at desc)
      from (select * from public.sponsorships where recipient_id = uid order by created_at desc limit 50) s), '[]'::jsonb));
end $$;

revoke execute on function public.sponsor_company(uuid, uuid, text, bigint), public.my_sponsorships() from public, anon, authenticated;
grant execute on function public.sponsor_company(uuid, uuid, text, bigint), public.my_sponsorships() to authenticated;
