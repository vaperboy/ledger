-- Franchise offers between players, and one rule for shared companies. Safe to run again.
-- A franchisor lists a brand, other players apply, and the franchisor's answer travels back to the applicant. Nothing here moves money:
-- fees, royalties and setup help are agreed and booked inside each player's own game, so the server holds terms and answers only.

create table if not exists public.franchise_listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  brand_name text not null check (char_length(brand_name) between 1 and 40),
  trade text not null check (char_length(trade) between 1 and 40),
  country text not null default '' check (country = '' or country ~ '^[A-Z]{2}$'),
  base_fee numeric(18, 2) not null check (base_fee >= 0 and base_fee <= 1000000000),
  royalty numeric(5, 4) not null check (royalty between 0 and 0.3),
  marketing_fund numeric(5, 4) not null default 0.02 check (marketing_fund between 0 and 0.3),
  support int not null default 0 check (support between 0 and 2),
  term_years int not null check (term_years between 1 and 30),
  units int not null default 1 check (units between 1 and 5000),
  strength numeric(6, 2) not null check (strength between 0 and 100),
  standard numeric(6, 2) not null default 60 check (standard between 0 and 100),
  open boolean not null default true,
  active boolean not null default true,
  updated_at timestamptz not null default now(),
  unique (owner_id, company_key)
);
create index if not exists franchise_listings_open on public.franchise_listings (strength desc) where active and open;

create table if not exists public.franchise_applications (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.franchise_listings (id) on delete cascade,
  applicant_id uuid not null references public.profiles (id) on delete cascade,
  city text not null default '' check (char_length(city) <= 64),
  capital numeric(18, 2) not null check (capital > 0 and capital <= 1000000000),
  skill numeric(5, 2) not null check (skill between 20 and 95),
  experience int not null default 0 check (experience between 0 and 60),
  age int not null default 30 check (age between 18 and 90),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'expired')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  delivered_at timestamptz,
  seen_at timestamptz
);
create unique index if not exists franchise_application_open on public.franchise_applications (listing_id, applicant_id) where status = 'pending';
create index if not exists franchise_applications_applicant on public.franchise_applications (applicant_id, status);
create index if not exists franchise_applications_listing on public.franchise_applications (listing_id, status);

alter table public.franchise_listings enable row level security;
alter table public.franchise_applications enable row level security;
revoke all on public.franchise_listings, public.franchise_applications from anon, authenticated;
grant select on public.franchise_listings, public.franchise_applications to authenticated;

drop policy if exists franchise_listings_owner on public.franchise_listings;
create policy franchise_listings_owner on public.franchise_listings for select to authenticated using (owner_id = auth.uid());
drop policy if exists franchise_applications_party on public.franchise_applications;
create policy franchise_applications_party on public.franchise_applications for select to authenticated
  using (applicant_id = auth.uid() or exists (select 1 from public.franchise_listings l where l.id = listing_id and l.owner_id = auth.uid()));

-- An application nobody answered in two weeks lapses, so the applicant can try again or look elsewhere.
create or replace function private.franchise_expire() returns void language sql security definer set search_path = '' as $$
  update public.franchise_applications set status = 'expired', answered_at = now() where status = 'pending' and created_at < now() - interval '14 days';
$$;

-- The franchisor lists or updates a brand. Only the caller's own listing is touched; the figures are terms offered to applicants, not money.
create or replace function public.publish_franchise_listing(p_company_key text, p_brand text, p_trade text, p_country text, p_fee numeric, p_royalty numeric,
    p_marketing numeric, p_support int, p_term int, p_units int, p_strength numeric, p_standard numeric, p_open boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_brand is null or char_length(btrim(p_brand)) not between 1 and 40
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$'
     or p_fee is null or p_fee < 0 or p_fee > 1000000000 or p_royalty is null or p_royalty < 0 or p_royalty > 0.3
     or p_marketing is null or p_marketing < 0 or p_marketing > 0.3 or p_support is null or p_support not between 0 and 2
     or p_term is null or p_term not between 1 and 30 or p_units is null or p_units not between 1 and 5000
     or p_strength is null or p_strength not between 0 and 100 or p_standard is null or p_standard not between 0 and 100 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.franchise_listings where owner_id = uid and company_key = p_company_key)
     and (select count(*) from public.franchise_listings where owner_id = uid and active) >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  insert into public.franchise_listings (owner_id, company_key, brand_name, trade, country, base_fee, royalty, marketing_fund, support, term_years, units, strength, standard, open, active, updated_at)
    values (uid, p_company_key, btrim(p_brand), p_trade, coalesce(p_country, ''), round(p_fee, 2), p_royalty, p_marketing, p_support, p_term, p_units, round(p_strength, 2),
            round(p_standard, 2), coalesce(p_open, true), true, now())
  on conflict (owner_id, company_key) do update set brand_name = excluded.brand_name, trade = excluded.trade, country = excluded.country, base_fee = excluded.base_fee,
    royalty = excluded.royalty, marketing_fund = excluded.marketing_fund, support = excluded.support, term_years = excluded.term_years, units = excluded.units,
    strength = excluded.strength, standard = excluded.standard, open = excluded.open, active = true, updated_at = now();
end $$;

-- The franchisor takes the brand off the market; applications still waiting lapse with it.
create or replace function public.withdraw_franchise_listing(p_company_key text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.franchise_applications a set status = 'expired', answered_at = now()
    from public.franchise_listings l where a.listing_id = l.id and l.owner_id = uid and l.company_key = p_company_key and a.status = 'pending';
  update public.franchise_listings set active = false, updated_at = now() where owner_id = uid and company_key = p_company_key and active;
end $$;

-- Everything the franchise market shows this player: open brands of other players, applications that reached their own brands, and answers to their applications.
create or replace function public.franchise_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.franchise_expire();
  return jsonb_build_object(
    'myLinkKey', coalesce((select link_key from public.profiles where id = uid), ''),
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'linkKey', coalesce(p.link_key, ''),
        'isFriend', private.are_friends(uid, l.owner_id), 'brandName', l.brand_name, 'tradeID', l.trade, 'countryCode', l.country, 'baseFee', l.base_fee,
        'royalty', l.royalty, 'marketingFund', l.marketing_fund, 'support', l.support, 'termYears', l.term_years, 'units', l.units, 'strength', l.strength,
        'standard', l.standard, 'applicationsOpen', l.open) order by l.strength desc, l.id)
      from public.franchise_listings l join public.profiles p on p.id = l.owner_id
     where l.active and l.open and l.owner_id <> uid and p.deleted_at is null and l.updated_at > now() - interval '21 days'
       and not private.is_blocked_between(uid, l.owner_id)), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'companyKey', l.company_key, 'name', p.display_name, 'profileCode', p.code, 'city', a.city, 'capital', a.capital, 'skill', a.skill,
        'experience', a.experience, 'age', a.age) order by a.created_at)
      from public.franchise_applications a join public.franchise_listings l on l.id = a.listing_id join public.profiles p on p.id = a.applicant_id
     where l.owner_id = uid and a.status = 'pending' and a.delivered_at is null), '[]'::jsonb),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'listingID', a.listing_id, 'status', a.status) order by a.answered_at)
      from public.franchise_applications a where a.applicant_id = uid and a.status <> 'pending' and a.seen_at is null), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(l.company_key) from public.franchise_listings l where l.owner_id = uid and l.active), '[]'::jsonb));
end $$;

-- A player applies for a unit of someone's brand. The profile figures only help the franchisor decide; they move no money.
create or replace function public.apply_to_franchise(p_listing uuid, p_city text, p_capital numeric, p_skill numeric, p_experience int, p_age int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.franchise_listings; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.franchise_expire();
  if p_capital is null or p_capital <= 0 or p_capital > 1000000000 or p_skill is null or p_skill < 20 or p_skill > 95
     or p_experience is null or p_experience not between 0 and 60 or p_age is null or p_age not between 18 and 90 or char_length(coalesce(p_city, '')) > 64 then
    raise exception 'invalid_application' using errcode = 'P0001';
  end if;
  select * into l from public.franchise_listings where id = p_listing and active and open for update;
  if not found then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if l.owner_id = uid then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, l.owner_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, l.owner_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if exists (select 1 from public.franchise_applications where listing_id = l.id and applicant_id = uid and status = 'pending') then
    raise exception 'already_applied' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.franchise_applications where listing_id = l.id and applicant_id = uid and status = 'declined' and answered_at > now() - interval '182 days') then
    raise exception 'application_lock' using errcode = 'P0001';
  end if;
  if (select count(*) from public.franchise_applications where listing_id = l.id and status = 'pending') >= 14 then raise exception 'applicants_full' using errcode = 'P0001'; end if;
  if (select count(*) from public.franchise_applications where applicant_id = uid and status = 'pending') >= 10 then raise exception 'too_many_applications' using errcode = 'P0001'; end if;
  insert into public.franchise_applications (listing_id, applicant_id, city, capital, skill, experience, age)
    values (l.id, uid, coalesce(p_city, ''), round(p_capital, 2), round(p_skill, 2), p_experience, p_age) returning id into made;
  return jsonb_build_object('id', made);
end $$;

-- The franchisor answers the player with that profile code who applied to this company. Answering twice, or after the application lapsed, changes nothing.
create or replace function public.answer_franchise_applicant(p_company_key text, p_code text, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.franchise_applications a set status = case when p_accept then 'accepted' else 'declined' end, answered_at = now(), delivered_at = coalesce(a.delivered_at, now())
    from public.franchise_listings l, public.profiles p
   where a.listing_id = l.id and l.owner_id = uid and l.company_key = p_company_key and p.id = a.applicant_id and p.code = p_code and a.status = 'pending';
end $$;

-- Each device says which applications and answers it has taken, so none is shown twice.
create or replace function public.ack_franchise(p_incoming uuid[], p_answers uuid[]) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if coalesce(cardinality(p_incoming), 0) > 100 or coalesce(cardinality(p_answers), 0) > 100 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.franchise_applications a set delivered_at = coalesce(a.delivered_at, now())
    from public.franchise_listings l where a.listing_id = l.id and l.owner_id = uid and a.id = any (coalesce(p_incoming, '{}'));
  update public.franchise_applications set seen_at = coalesce(seen_at, now()) where applicant_id = uid and status <> 'pending' and id = any (coalesce(p_answers, '{}'));
end $$;

revoke execute on function public.publish_franchise_listing(text, text, text, text, numeric, numeric, numeric, int, int, int, numeric, numeric, boolean),
  public.withdraw_franchise_listing(text), public.franchise_market(), public.apply_to_franchise(uuid, text, numeric, numeric, int, int),
  public.answer_franchise_applicant(text, text, boolean), public.ack_franchise(uuid[], uuid[]) from public, anon;
grant execute on function public.publish_franchise_listing(text, text, text, text, numeric, numeric, numeric, int, int, int, numeric, numeric, boolean),
  public.withdraw_franchise_listing(text), public.franchise_market(), public.apply_to_franchise(uuid, text, numeric, numeric, int, int),
  public.answer_franchise_applicant(text, text, boolean), public.ack_franchise(uuid[], uuid[]) to authenticated;

-- Shared companies: the owner stays the largest holder, the same rule the game applies, so the chair on the server is the chair in the game.
create or replace function private.jv_invite_check(v public.ventures, inviter uuid, invitee uuid, pct numeric, price numeric) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare fair numeric; partners int; chair_after numeric;
begin
  if not exists (select 1 from public.profiles where id = invitee and deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not private.are_friends(inviter, invitee) then raise exception 'not_friends' using errcode = 'P0001'; end if;
  if private.is_blocked_between(inviter, invitee) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(inviter, invitee) or exists (select 1 from public.venture_partners p join public.profiles q on q.id = p.member_id
       join public.profiles r on r.id = invitee where p.venture_id = v.id and q.link_key = r.link_key) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.is_partner(v.id, invitee) then raise exception 'already_partner' using errcode = 'P0001'; end if;
  select count(*) - 1 into partners from public.venture_partners where venture_id = v.id;
  chair_after := coalesce(private.jv_chair_pct(v.id), 0) * (100 - pct) / 100;
  if partners >= 5 then raise exception 'too_many_partners' using errcode = 'P0001'; end if;
  if pct < 2 or pct > 49 or chair_after < 1 then raise exception 'invalid_stake' using errcode = 'P0001'; end if;
  if chair_after < pct then raise exception 'chair_must_lead' using errcode = 'P0001'; end if;
  fair := private.jv_fair_price(v.value, pct);
  if fair <= 0 then raise exception 'worthless' using errcode = 'P0001'; end if;
  if price < fair * private.rule_num('band.venture_low') - 0.005 or price > fair * private.rule_num('band.venture_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  return fair;
end $$;
