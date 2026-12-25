create function private.company_listed(uid uuid, p_key text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.companies_public c where c.owner_id = uid and c.company_key in (p_key, 'own.' || p_key));
$$;

create function private.trim_unlisted_memberships(uid uuid, p_key text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if private.company_listed(uid, p_key) or (select count(*) from public.companies_public where owner_id = uid) >= 12 then return; end if;
  delete from public.association_members where owner_id = uid and company_key in (
    select m.company_key from public.association_members m
     where m.owner_id = uid and not private.company_listed(uid, m.company_key)
     order by m.joined_at desc, m.company_key desc offset 2);
end $$;
revoke all on function private.company_listed(uuid, text), private.trim_unlisted_memberships(uuid, text) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.join_club(text, text, text, text, text)'::regprocedure);
  a := 'insert into public.association_members (';
  if position(a in def) = 0 then raise exception 'join_club changed'; end if;
  execute replace(def, a, 'perform private.trim_unlisted_memberships(uid, p_company_key);
  ' || a);
end $$;
