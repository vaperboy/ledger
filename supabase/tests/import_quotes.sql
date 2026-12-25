\ir fixtures/market.sql
do $$
declare
  u uuid := gen_random_uuid();
  r jsonb;
  g jsonb;
  quote record;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Ada', true, now() - interval '40 days');
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.import_quotes('UK');
  g := r #> '{goods,grain}';
  if g is null or jsonb_array_length(g) <> 3 then raise exception 'three places to buy grain: %', g; end if;
  if not (g -> 0) ?& array['from', 'price', 'freight', 'duty', 'days'] then raise exception 'a quote is incomplete: %', g -> 0; end if;
  if exists (select 1 from jsonb_array_elements(g) x where x ->> 'from' = 'UK') then raise exception 'home is not abroad: %', g; end if;
  if (g #>> '{0,price}')::numeric + (g #>> '{0,freight}')::numeric + (g #>> '{0,duty}')::numeric
     > (g #>> '{1,price}')::numeric + (g #>> '{1,freight}')::numeric + (g #>> '{1,duty}')::numeric then raise exception 'the cheapest is not first: %', g; end if;
  select * into quote from private.trade_quote('UK', g #>> '{0,from}', 'grain');
  if quote.price <> (g #>> '{0,price}')::numeric or quote.days <> (g #>> '{0,days}')::int then raise exception 'the read is not the server price: % %', quote, g -> 0; end if;
  if has_function_privilege('anon', 'public.import_quotes(text)', 'execute') then raise exception 'anyone can read prices'; end if;
end $$;
