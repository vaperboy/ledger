create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed) values (u, nm, true);
  return u;
end $$;

do $$
declare boss uuid := pg_temp.mk_player('Boss'); other uuid := pg_temp.mk_player('Other'); before int; seen text;
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.as_user(boss);
  before := (public.admin_today() ->> 'trades')::int;
  insert into public.player_market_trades (kind, country_code, subject, quantity, unit_price, total, fee, created_at) values
    ('goods', 'NO', 'flour', 1, 10, 10, 0, now()),
    ('goods', 'NO', 'flour', 1, 10, 10, 0, now() - interval '2 days');
  if (public.admin_today() ->> 'trades')::int <> before + 1 then raise exception 'only the trades of today count'; end if;
  perform pg_temp.as_user(other);
  begin
    perform public.admin_today();
    seen := 'allowed';
  exception when others then seen := 'refused';
  end;
  if seen <> 'refused' then raise exception 'a player who is not an administrator saw the trades'; end if;
end $$;
