do $$
declare
  body text := pg_get_functiondef('public.world_economy()'::regprocedure);
  part text := '''stepsLeft'', v.ends_step - greatest(e.step, v.starts_step)';
begin
  if position(part in body) = 0 then raise exception 'world_economy has changed: the event length could not be added'; end if;
  execute replace(body, part, part || ', ''total'', v.ends_step - v.starts_step');
end $$;
