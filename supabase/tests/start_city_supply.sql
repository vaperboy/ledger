create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

insert into auth.users (id, aud, role) values
  ('00000000-0000-0000-0000-00000000fb01', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000000fb02', 'authenticated', 'authenticated');
insert into public.profiles (id, display_name, adult_confirmed, country_code) values
  ('00000000-0000-0000-0000-00000000fb01', 'Kari Nordmann', true, 'NO'),
  ('00000000-0000-0000-0000-00000000fb02', 'Ola Hansen', true, 'NO');
insert into public.companies_public (owner_id, company_key, name, trade, city, country, health) values
  ('00000000-0000-0000-0000-00000000fb02', '1', 'One', 'Café', 'Oslo', 'NO', 'new'),
  ('00000000-0000-0000-0000-00000000fb02', '2', 'Two', 'café', 'Oslo', 'NO', 'steady'),
  ('00000000-0000-0000-0000-00000000fb02', '3', 'Three', 'Handyman', 'Oslo', 'NO', 'new'),
  ('00000000-0000-0000-0000-00000000fb02', '4', 'Four', 'Café', 'Bergen', 'NO', 'new');

do $$
declare got jsonb;
begin
  perform pg_temp.as_user('00000000-0000-0000-0000-00000000fb02');
  perform public.hold_start_choices('NO', 'Oslo', array['Hair salon', 'Handyman']);
  perform pg_temp.as_user('00000000-0000-0000-0000-00000000fb01');
  got := public.start_city_supply('NO', 'Oslo');
  if not (got @> '[{"trade": "café", "open": 2, "held": 0}, {"trade": "handyman", "open": 1, "held": 1}, {"trade": "hair salon", "open": 0, "held": 1}]'::jsonb and jsonb_array_length(got) = 3) then
    raise exception 'supply: %', got;
  end if;
  perform pg_temp.as_user('00000000-0000-0000-0000-00000000fb02');
  got := public.start_city_supply('NO', 'Oslo');
  if exists (select 1 from jsonb_array_elements(got) e where (e ->> 'held')::int > 0) then raise exception 'own holds counted: %', got; end if;
  update private.start_holds set held_until = now() - interval '1 second';
  perform pg_temp.as_user('00000000-0000-0000-0000-00000000fb01');
  got := public.start_city_supply('NO', 'Oslo');
  if exists (select 1 from jsonb_array_elements(got) e where (e ->> 'held')::int > 0) then raise exception 'old holds counted: %', got; end if;
  begin
    perform public.hold_start_choices('NO', 'Oslo', array['a', 'b', 'c', 'd', 'e']);
    raise exception 'five accepted';
  exception when others then
    if sqlerrm <> 'invalid_request' then raise; end if;
  end;
end $$;
