create or replace function private.check_written() returns trigger language plpgsql security definer set search_path = '' as $$
declare col text; now_row jsonb := to_jsonb(new); was_row jsonb;
begin
  if tg_op = 'UPDATE' then was_row := to_jsonb(old); end if;
  foreach col in array tg_argv loop
    if was_row is not null and (now_row ->> col) is not distinct from (was_row ->> col) then continue; end if;
    if private.bad_text(now_row ->> col) or (now_row ->> col) ~* '(https?://|\mwww\.[a-z0-9])' then
      raise exception 'text_not_allowed' using errcode = 'P0001';
    end if;
  end loop;
  return new;
end $$;
