-- World without administrators: the server closes elections at their deadline, installs the winner, checks campaign promises
-- when they are made and applies rate changes at once. Nothing waits for a person to confirm.
-- The jobs already run from heartbeat() and, where the extension exists, from pg_cron (scheduled in 0017); this migration makes the
-- election job run every 15 minutes so a vote closes close to its deadline. No new pg_cron job is needed.

alter table public.election_candidates add column if not exists promises jsonb not null default '[]'::jsonb;
alter table public.country_offices add column if not exists promises jsonb not null default '[]'::jsonb;
update public.job_runs set every = interval '15 minutes' where name = 'elections';

-- ---------------------------------------------------------------------------------------------------------------------
-- Rules for promises and rate changes (limits come from world_rules, the same ones the admin app edits)

-- Null when the promise is realistic, otherwise the reason's key.
create or replace function private.promise_problem(cc text, p jsonb) returns text language plpgsql stable security definer set search_path = '' as $$
declare k text := p ->> 'kind'; v numeric; cur numeric; reach numeric;
begin
  if jsonb_typeof(p -> 'value') is distinct from 'number' then return 'promise_invalid'; end if;
  v := (p ->> 'value')::numeric;
  reach := private.rule_num('tax.step') * ((11 / greatest(1, private.rule_num('tax.gap_weeks')::int)) + 1);
  if k = 'transferTax' then
    cur := private.transfer_tax_rate(cc);
    if v not between 0 and private.rule_num('tax.transfer_max') then return 'outside_limits'; end if;
  elsif k = 'gainsTax' then
    cur := private.gains_tax_rate(cc);
    if v not between private.rule_num('tax.gains_min') and private.rule_num('tax.gains_max') then return 'outside_limits'; end if;
  else
    return 'promise_invalid';
  end if;
  if abs(v - cur) < 0.000001 then return 'promise_no_change'; end if;
  if abs(v - cur) > reach + 0.000001 then return 'change_too_large'; end if;
  return null;
end $$;

create or replace function private.promises_clean(cc text, p jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e jsonb; out jsonb := '[]'::jsonb; why text; kinds text[] := '{}';
begin
  if p is null or jsonb_typeof(p) <> 'array' then raise exception 'promise_invalid' using errcode = 'P0001'; end if;
  if jsonb_array_length(p) > 3 then raise exception 'too_many_promises' using errcode = 'P0001'; end if;
  for e in select * from jsonb_array_elements(p) loop
    why := private.promise_problem(cc, e);
    if why is not null then raise exception using message = why, errcode = 'P0001'; end if;
    if (e ->> 'kind') = any (kinds) then raise exception 'promise_invalid' using errcode = 'P0001'; end if;
    kinds := kinds || (e ->> 'kind');
    out := out || jsonb_build_array(jsonb_build_object('kind', e ->> 'kind', 'value', (e ->> 'value')::numeric, 'kept', false));
  end loop;
  return out;
end $$;

-- Null when the holder may set these rates now, otherwise the reason's key.
create or replace function private.policy_problem(cc text, holder uuid, t numeric, g numeric) returns text language plpgsql stable security definer set search_path = '' as $$
declare cur public.country_policy; t0 numeric := private.transfer_tax_rate(cc); g0 numeric := private.gains_tax_rate(cc);
begin
  if not private.holds_office(holder, cc) then return 'not_in_office'; end if;
  select * into cur from public.country_policy where country_code = cc;
  if cur.updated_at is not null and now() - cur.updated_at < private.weeks(private.rule_num('tax.gap_weeks')::int) then return 'too_soon'; end if;
  if t not between 0 and private.rule_num('tax.transfer_max') or g not between private.rule_num('tax.gains_min') and private.rule_num('tax.gains_max') then return 'outside_limits'; end if;
  if abs(t - t0) > private.rule_num('tax.step') + 1e-9 or abs(g - g0) > private.rule_num('tax.step') + 1e-9 then return 'change_too_large'; end if;
  return null;
end $$;

-- Marks the sitting president's promises as kept when the country's rates now match them.
create or replace function private.keep_promises(cc text) returns void language plpgsql security definer set search_path = '' as $$
declare tr numeric := private.transfer_tax_rate(cc); gr numeric := private.gains_tax_rate(cc);
begin
  update public.country_offices o set promises = coalesce((
      select jsonb_agg(case when ((t.e ->> 'kind') = 'transferTax' and abs((t.e ->> 'value')::numeric - tr) < 0.000001)
                              or ((t.e ->> 'kind') = 'gainsTax' and abs((t.e ->> 'value')::numeric - gr) < 0.000001)
                            then jsonb_set(t.e, '{kept}', 'true'::jsonb) else t.e end order by t.ord)
        from jsonb_array_elements(o.promises) with ordinality as t(e, ord)), '[]'::jsonb)
   where o.country_code = cc and o.office = 'president';
end $$;

create or replace function private.install_president(cc text, win uuid, promises jsonb) returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.country_offices (country_code, office, holder_id, term_start, term_end, promises)
    values (cc, 'president', win, now(), now() + private.weeks(12), coalesce(promises, '[]'::jsonb))
    on conflict (country_code, office) do update set holder_id = excluded.holder_id, term_start = excluded.term_start, term_end = excluded.term_end, promises = excluded.promises;
  perform private.keep_promises(cc);
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- The election cycle: the count installs the winner at once

create or replace function private.run_election_cycle() returns int language plpgsql security definer set search_path = '' as $$
declare e public.elections; cc record; n int := 0; win uuid;
begin
  for e in select * from public.elections where status <> 'closed' for update loop
    if e.status = 'nomination' and now() >= e.nominate_until then
      if (select count(*) from public.election_candidates where election_id = e.id) = 0 then
        update public.elections set status = 'closed' where id = e.id;
      else
        update public.elections set status = 'voting' where id = e.id;
      end if;
      n := n + 1;
    elsif e.status = 'voting' and now() >= e.voting_until then
      select c.candidate_id into win from public.election_candidates c
       where c.election_id = e.id and private.may_stand(c.candidate_id, e.country_code)
       order by (select count(*) from public.election_ballots b where b.election_id = e.id and b.candidate_id = c.candidate_id) desc, c.nominated_at limit 1;
      if win is not null and (select count(*) from public.election_ballots where election_id = e.id) = 0 then win := null; end if;
      update public.elections set status = 'closed', winner_id = win where id = e.id;
      if win is not null then
        perform private.install_president(e.country_code, win, (select promises from public.election_candidates where election_id = e.id and candidate_id = win));
      end if;
      n := n + 1;
    end if;
  end loop;
  for cc in select distinct p.country_code from public.profiles p where p.deleted_at is null and p.adult_confirmed loop
    continue when exists (select 1 from public.elections where country_code = cc.country_code and status <> 'closed');
    continue when exists (select 1 from public.country_offices where country_code = cc.country_code and term_end > now() and holder_id is not null);
    continue when exists (select 1 from public.elections where country_code = cc.country_code and status = 'closed' and created_at > now() - private.weeks(2));
    insert into public.elections (country_code, nominate_until, voting_until) values (cc.country_code, now() + private.weeks(7), now() + private.weeks(14));
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Calls for players

drop function if exists public.stand_for_election(uuid, text);
create function public.stand_for_election(p_election uuid, p_manifesto text default '', p_promises jsonb default '[]'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); e public.elections; clean jsonb;
begin
  select * into e from public.elections where id = p_election for update;
  if not found or e.status <> 'nomination' or now() >= e.nominate_until then raise exception 'not_open' using errcode = 'P0001'; end if;
  if not private.may_stand(uid, e.country_code) then raise exception 'not_eligible' using errcode = 'P0001'; end if;
  clean := private.promises_clean(e.country_code, coalesce(p_promises, '[]'::jsonb));
  insert into public.election_candidates (election_id, candidate_id, manifesto, promises) values (e.id, uid, left(coalesce(p_manifesto, ''), 300), clean)
    on conflict (election_id, candidate_id) do update set manifesto = excluded.manifesto, promises = excluded.promises;
end $$;

create or replace function public.set_country_policy(p_country text, p_transfer_tax numeric, p_gains_tax numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); why text;
begin
  if p_country !~ '^[A-Z]{2}$' or (select country_code from public.profiles where id = uid) <> p_country then raise exception 'not_in_office' using errcode = 'P0001'; end if;
  perform 1 from public.country_offices where country_code = p_country and office = 'president' for update;
  why := private.policy_problem(p_country, uid, p_transfer_tax, p_gains_tax);
  if why is not null then raise exception using message = why, errcode = 'P0001'; end if;
  insert into public.country_policy (country_code, transfer_tax, gains_tax, updated_by) values (p_country, p_transfer_tax, p_gains_tax, uid)
    on conflict (country_code) do update set transfer_tax = excluded.transfer_tax, gains_tax = excluded.gains_tax, updated_at = now(), updated_by = uid;
  perform private.keep_promises(p_country);
  return jsonb_build_object('status', 'applied', 'transferTax', p_transfer_tax, 'gainsTax', p_gains_tax);
end $$;

create or replace function public.election_state(p_country text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cc text := coalesce(p_country, (select country_code from public.profiles where id = uid)); e public.elections; o public.country_offices;
        pres jsonb;
begin
  select * into o from public.country_offices where country_code = cc and office = 'president' and term_end > now() and holder_id is not null;
  pres := case when o.holder_id is null then null else jsonb_build_object('id', o.holder_id, 'name', private.display_name(o.holder_id), 'termEnd', o.term_end, 'promises', o.promises) end;
  select * into e from public.elections where country_code = cc order by created_at desc limit 1;
  if not found then return jsonb_build_object('country', cc, 'election', null, 'president', pres); end if;
  return jsonb_build_object('country', cc, 'president', pres,
    'election', jsonb_build_object('id', e.id, 'office', e.office, 'status', e.status, 'nominateUntil', e.nominate_until,
    'votingUntil', e.voting_until, 'winnerID', e.winner_id, 'winnerName', case when e.winner_id is null then null else private.display_name(e.winner_id) end,
    'turnout', case when e.status = 'closed' then (select count(*) from public.election_ballots where election_id = e.id) else null end,
    'iVoted', exists (select 1 from public.election_voters where election_id = e.id and voter_id = uid),
    'canVote', e.status = 'voting' and private.may_vote(uid, e.country_code),
    'canStand', e.status = 'nomination' and private.may_stand(uid, e.country_code),
    'candidates', coalesce((select jsonb_agg(jsonb_build_object('id', c.candidate_id, 'name', private.display_name(c.candidate_id), 'manifesto', c.manifesto, 'promises', c.promises,
        'level', (select level from public.profiles where id = c.candidate_id), 'convictions', private.conviction_count(c.candidate_id), 'votes', case when e.status = 'closed' then
            (select count(*) from public.election_ballots b where b.election_id = e.id and b.candidate_id = c.candidate_id) else null end) order by c.nominated_at)
       from public.election_candidates c where c.election_id = e.id and not private.is_blocked_between(uid, c.candidate_id)), '[]'::jsonb)));
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Items that were waiting for an administrator are settled by the same rules.

do $$
declare c public.gov_confirmations; w uuid; t numeric; g numeric; why text; verdict text;
begin
  for c in select * from public.gov_confirmations where status = 'open' order by created_at for update loop
    verdict := 'rejected';
    if c.kind = 'election_result' then
      w := (c.payload ->> 'winner')::uuid;
      if private.may_stand(w, c.country_code) then
        update public.elections set winner_id = w where id = (c.payload ->> 'election')::uuid;
        perform private.install_president(c.country_code, w,
          (select promises from public.election_candidates where election_id = (c.payload ->> 'election')::uuid and candidate_id = w));
        verdict := 'confirmed';
      end if;
    elsif c.kind = 'policy' then
      t := (c.payload ->> 'transferTax')::numeric; g := (c.payload ->> 'gainsTax')::numeric;
      why := private.policy_problem(c.country_code, c.proposer_id, t, g);
      if why is null then
        insert into public.country_policy (country_code, transfer_tax, gains_tax, updated_by) values (c.country_code, t, g, c.proposer_id)
          on conflict (country_code) do update set transfer_tax = excluded.transfer_tax, gains_tax = excluded.gains_tax, updated_at = now(), updated_by = excluded.updated_by;
        perform private.keep_promises(c.country_code);
        verdict := 'confirmed';
      end if;
    end if;
    update public.gov_confirmations set status = verdict::public.confirmation_status, decided_at = now(), decision_note = 'Settled by the rules' where id = c.id;
  end loop;
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.election_state(text), public.stand_for_election(uuid, text, jsonb), public.withdraw_candidacy(uuid), public.cast_ballot(uuid, uuid),
  public.country_overview(text), public.set_country_policy(text, numeric, numeric) to authenticated;
