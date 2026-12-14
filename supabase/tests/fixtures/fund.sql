create function pg_temp.fund_all(p_amount numeric default 1000000000) returns void language plpgsql as $$
declare p record;
begin
  for p in select id from public.profiles where not is_bot and not exists (select 1 from private.computer_players c where c.user_id = id) loop
    perform pg_temp.fund(p.id, p_amount);
  end loop;
end $$;
