create function public.funding_friend_towns() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_object_agg(t.owner_id, t.city) from (
    select distinct on (c.owner_id) c.owner_id, c.city from public.companies_public c
     where c.city <> '' and private.are_friends(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
     order by c.owner_id, c.updated_at desc, c.company_key) t), '{}'::jsonb);
end $$;
revoke execute on function public.funding_friend_towns() from public, anon;
grant execute on function public.funding_friend_towns() to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('funding_friend_towns', 30, 2000, false, false)
on conflict (rpc) do nothing;
