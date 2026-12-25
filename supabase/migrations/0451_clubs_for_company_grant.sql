insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('clubs_for_company', 10, 100, true, true)
on conflict (rpc) do nothing;

grant execute on function public.clubs_for_company(text, text) to authenticated;
