insert into public.city_rules (key, value) values
  ('fundingComputerMaxPercent', 50), ('fundingComputerStepPercent', 2), ('fundingComputerDays', 7),
  ('badgeBronze', 10000), ('badgeSilver', 500000), ('badgeGold', 5000000)
on conflict (key) do nothing;

create function private.funding_computers() returns void language plpgsql security definer set search_path = '' as $$
declare r record; f private.city_funding; k private.funding_kinds; theirs bigint; remaining bigint; amount bigint; who uuid;
begin
  for r in select id from private.city_funding where status = 'open' and audience = 'open' and expires_at > now() order by id loop
    select * into f from private.city_funding where id = r.id for update skip locked;
    continue when not found or f.status <> 'open';
    continue when not exists (select 1 from private.city_pledges g where g.funding_id = f.id and g.refunded_at is null and g.funder_id is not null and not private.is_computer(g.funder_id));
    continue when exists (select 1 from private.city_pledges g where g.funding_id = f.id and g.refunded_at is null and private.is_computer(g.funder_id)
      and g.at > now() - private.game_days(private.city_num('fundingComputerDays')::int));
    select * into k from private.funding_kinds where kind = f.kind;
    select coalesce(sum(g.amount), 0) into theirs from private.city_pledges g where g.funding_id = f.id and g.refunded_at is null and private.is_computer(g.funder_id);
    remaining := f.target - private.funding_raised(f.id);
    amount := least(greatest(k.min_pledge, f.target * private.city_num('fundingComputerStepPercent')::int / 100),
      f.target * least(50, private.city_num('fundingComputerMaxPercent')::int) / 100 - theirs, remaining - k.min_pledge);
    continue when amount < k.min_pledge;
    select c.user_id into who from private.computer_players c join public.profiles u on u.id = c.user_id and u.deleted_at is null
     where c.country_code = f.country_code order by private.city_hash(f.id::text || c.user_id::text || theirs::text), c.user_id limit 1;
    continue when who is null;
    insert into private.city_pledges (funding_id, funder_id, amount) values (f.id, who, amount);
  end loop;
end $$;

create function public.funding_badge(p_player uuid default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); who uuid := coalesce(p_player, uid); given bigint := 0; projects int := 0;
begin
  if not private.is_blocked_between(uid, who) then
    select coalesce(sum(g.amount), 0), count(distinct g.funding_id) into given, projects
      from private.city_pledges g join private.city_funding f on f.id = g.funding_id
     where g.funder_id = who and g.refunded_at is null and f.status = 'funded' and not f.owned;
  end if;
  return jsonb_build_object('playerID', who, 'given', given, 'projects', projects,
    'tier', case when given >= private.city_num('badgeGold') then 'gold' when given >= private.city_num('badgeSilver') then 'silver' when given >= private.city_num('badgeBronze') then 'bronze' end);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('funding_badge', 60, 3000, false, false) on conflict (rpc) do nothing;

revoke all on function private.funding_computers() from public, anon, authenticated;
revoke execute on function public.funding_badge(uuid) from public, anon, authenticated;
grant execute on function public.funding_badge(uuid) to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-funding-computers', '7 */6 * * *', 'select private.funding_computers()');
  end if;
end $$;
