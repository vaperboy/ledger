create function private.company_team_stays() returns trigger language plpgsql set search_path = '' as $$
begin
  new.keep_team := true;
  return new;
end $$;

revoke all on function private.company_team_stays() from public, anon, authenticated;

create trigger company_offers_team_stays before insert or update on public.company_offers
  for each row execute function private.company_team_stays();

alter table public.company_offers alter column keep_team set default true;

update public.company_offers set keep_team = true where status = 'pending' and not keep_team;
