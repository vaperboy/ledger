create function private.company_check_values(p_package jsonb) returns void language plpgsql immutable security definer set search_path = '' as $$
declare wage numeric := coalesce((p_package ->> 'wage')::numeric, 0);
begin
  if exists (select 1 from jsonb_array_elements(p_package -> 'loans') x where coalesce((x ->> 'bal')::numeric, 0) < -0.5)
     or exists (select 1 from jsonb_array_elements(p_package -> 'bills') x where coalesce((x ->> 'a')::numeric, 0) < -0.5)
     or exists (select 1 from jsonb_array_elements(p_package -> 'recv') x where coalesce((x ->> 'a')::numeric, 0) < -0.5)
     or coalesce((p_package -> 'company' ->> 'inv')::numeric, 0) < -0.5 or wage < -0.5 then
    raise exception 'company_invalid' using errcode = 'P0001';
  end if;
  if wage > 1 and not exists (select 1 from jsonb_array_elements(p_package -> 'bills') x where x ->> 'k' = 'wages' and (x ->> 'a')::numeric > 0) then
    raise exception 'hidden_debt' using errcode = 'P0001';
  end if;
end $$;

revoke all on function private.company_check_values(jsonb) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.company_check_package(uuid, jsonb, public.company_profit_records)'::regprocedure);
  a := 'if exists (select 1 from jsonb_array_elements(p_package -> ''contracts'') c where c ->> ''state'' = ''late'')';
  if position(a in def) = 0 then raise exception 'company_check_package changed'; end if;
  execute replace(def, a, 'perform private.company_check_values(p_package);
  ' || a);
end $$;
