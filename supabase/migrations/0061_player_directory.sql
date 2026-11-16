-- An empty search lists the most recently active real players, so rivals and boards show real people.
create or replace function public.search_players(p_query text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); q text := trim(coalesce(p_query, '')); pat text; res jsonb;
begin
  if q = '' then
    select coalesce(jsonb_agg(private.profile_json(uid, x.id) order by x.seen desc nulls last), '[]'::jsonb) into res from (
      select p.id, p.last_seen_at as seen from public.profiles p
       where p.deleted_at is null and not p.is_bot and p.id <> uid and not private.is_blocked_between(uid, p.id)
       order by p.last_seen_at desc nulls last limit 30) x;
    return res;
  end if;
  if char_length(q) < 2 then return '[]'::jsonb; end if;
  pat := '%' || replace(replace(replace(lower(q), '\', '\\'), '%', '\%'), '_', '\_') || '%';
  select coalesce(jsonb_agg(private.profile_json(uid, x.id) order by x.display_name), '[]'::jsonb) into res from (
    select p.id, p.display_name from public.profiles p
     where p.deleted_at is null and not p.is_bot and p.id <> uid and not private.is_blocked_between(uid, p.id)
       and (lower(p.display_name) like pat or p.code = upper(q))
     order by p.display_name limit 20) x;
  return res;
end $$;

revoke execute on function public.search_players(text) from public, anon;
grant execute on function public.search_players(text) to authenticated;
