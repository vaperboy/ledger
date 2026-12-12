create table public.feature_levels (
  feature text primary key check (feature ~ '^[A-Za-z]{2,32}$'),
  level int not null check (level between 1 and 100)
);

insert into public.feature_levels (feature, level) values
-- feature_levels:begin
  ('marketing', 2),
  ('store', 3),
  ('management', 4),
  ('phone', 5),
  ('insurance', 6),
  ('auctions', 7),
  ('rivals', 8),
  ('newCompany', 9),
  ('group', 10),
  ('rankings', 11),
  ('research', 12),
  ('marketplace', 13),
  ('weeklyPlan', 14),
  ('desk', 15),
  ('bigTrades', 16),
  ('chain', 17),
  ('franchise', 18),
  ('jointVentures', 19),
  ('airStay', 20),
  ('abroad', 21),
  ('luxury', 22)

-- feature_levels:end
;

alter table public.feature_levels enable row level security;
revoke all on public.feature_levels from anon, authenticated;
grant select on public.feature_levels to authenticated;
create policy feature_levels_read on public.feature_levels for select to authenticated using (true);

create function private.feature_gate(uid uuid, p_feature text) returns void
language plpgsql stable security definer set search_path = '' as $$
declare need int;
begin
  select level into need from public.feature_levels where feature = p_feature;
  if need is null then raise exception 'unknown_feature' using errcode = 'P0001'; end if;
  if private.is_admin(uid) or exists (select 1 from private.computer_players where user_id = uid) or coalesce((select is_bot from public.profiles where id = uid), false) then return; end if;
  if coalesce((select level from public.profiles where id = uid), 0) < need then
    raise exception 'feature_level' using errcode = 'P0001', detail = need::text;
  end if;
end $$;

create or replace function private.auction_gate(uid uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce((select level from public.profiles where id = uid), 0) < (select level from public.feature_levels where feature = 'auctions') and not private.is_admin(uid) then
    raise exception 'auction_level' using errcode = 'P0001';
  end if;
end $$;

create function private.feature_gate_trigger() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.feature_gate((to_jsonb(new) ->> tg_argv[1])::uuid, tg_argv[0]);
  return new;
end $$;

revoke all on function private.feature_gate(uuid, text), private.feature_gate_trigger() from public, anon, authenticated;

create trigger market_listings_feature_gate before insert on public.market_listings
  for each row execute function private.feature_gate_trigger('marketplace', 'seller_id');
create trigger market_offers_feature_gate before insert on public.market_offers
  for each row execute function private.feature_gate_trigger('marketplace', 'buyer_id');
create trigger franchise_listings_feature_gate before insert on public.franchise_listings
  for each row execute function private.feature_gate_trigger('franchise', 'owner_id');
create trigger ventures_feature_gate before insert on public.ventures
  for each row execute function private.feature_gate_trigger('jointVentures', 'chair_id');
