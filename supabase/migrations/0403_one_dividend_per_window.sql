CREATE OR REPLACE FUNCTION public.pay_venture_dividend(p_venture uuid, p_amount numeric, p_ref text)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); v public.ventures; r record; tot numeric; part numeric; paid numeric := 0;
begin
  perform private.require_free(uid, 'trade');
  select * into v from public.ventures where id = p_venture and chair_id = uid and dissolved_at is null for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_ref is null or char_length(p_ref) not between 1 and 40 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  if exists (select 1 from public.venture_payouts where venture_id = v.id and ref = p_ref) then return 0; end if;
  if v.dividend_policy = 'none' or p_amount is null or p_amount <= 0 or p_amount > v.value * 0.2 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  if exists (select 1 from public.venture_payouts where venture_id = v.id and created_at > now() - interval '12 days') then
    raise exception 'too_soon' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.venture_items i join public.venture_meetings m on m.id = i.meeting_id
              where m.venture_id = v.id and i.kind::text = 'dividend' and i.outcome = 'passed'
                and (m.closed_at is null or m.closed_at > now() - make_interval(days => private.jv_const('payout_gap_days')::int))) then
    raise exception 'too_soon' using errcode = 'P0001';
  end if;
  tot := private.jv_total_shares(v.id);
  if tot <= 0 then raise exception 'not_found' using errcode = 'P0001'; end if;
  for r in select member_id, shares from public.venture_partners where venture_id = v.id and member_id <> v.chair_id loop
    part := round(p_amount * r.shares / tot, 2);
    continue when part <= 0;
    perform private.settle_local(r.member_id, part, v.currency, 'venture_dividend', v.id::text, 'Dividend: ' || v.name, jsonb_build_object('ventureID', v.id));
    paid := paid + part;
  end loop;
  insert into public.venture_payouts (venture_id, ref, amount, paid) values (v.id, p_ref, round(p_amount, 2), paid);
  if paid > 0 then
    perform private.settle_company(v.chair_id, -paid, v.currency, 'venture_company_payout', v.id::text, 'Dividend paid to partners',
      jsonb_build_object('ventureID', v.id, 'companyKey', v.company_key));
  end if;
  return paid;
end $function$
;

create or replace function private.settle_company(uid uuid, amount numeric, currency text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if amount < 0 then
    perform private.settle_local(uid, round(amount, 2), currency, kind, ref, label, meta);
  else
    perform private.settle_raw(uid, round(amount, 2), currency, kind, ref, label, meta);
  end if;
end $$;
