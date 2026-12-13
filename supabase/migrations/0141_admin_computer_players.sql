alter table private.computer_players add column paused boolean not null default false;
alter table private.computer_players add column paused_at timestamptz;

create or replace function private.cp_run_all(p_force boolean default false) returns int language plpgsql security definer set search_path = '' as $$
declare c record; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_role text := current_setting('request.jwt.claim.role', true);
begin
  for c in select user_id from private.computer_players
            where not paused and (p_force or last_run_at is null or last_run_at < now() - interval '6 days 12 hours') order by cp_key loop
    begin
      perform private.cp_run(c.user_id);
      n := n + 1;
    exception when others then
      raise warning 'computer player % failed: %', c.user_id, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claim.role', coalesce(was_role, ''), true);
  return n;
end $$;
revoke all on function private.cp_run_all(boolean) from public, anon, authenticated;

drop function public.admin_bots();
drop function public.admin_bots_pause(boolean);
drop function public.admin_bots_count(int);

create function public.admin_computer_players() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  return jsonb_build_object(
    'count', (select count(*) from private.computer_players),
    'paused', (select count(*) from private.computer_players where paused),
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.user_id, 'key', c.cp_key, 'name', coalesce(p.display_name, c.cp_key), 'country', c.country_code,
        'cash', c.cash, 'runs', c.runs, 'lastRun', extract(epoch from c.last_run_at), 'paused', c.paused,
        'listings', (select count(*) from public.player_market_listings l where l.seller_id = c.user_id and l.status = 'live'),
        'assets', coalesce((select sum(a.value) from private.computer_player_assets a where a.user_id = c.user_id), 0)) order by c.cp_key)
        from private.computer_players c join public.profiles p on p.id = c.user_id), '[]'::jsonb));
end $$;

create function public.admin_computer_player_listings(p_user uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  if not exists (select 1 from private.computer_players where user_id = p_user) then raise exception 'unknown_computer_player' using errcode = 'P0001'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', l.id, 'kind', l.kind, 'good', l.good, 'quantity', l.quantity, 'unitPrice', l.unit_price,
                                        'currency', l.currency, 'expires', extract(epoch from l.expires_at)) order by l.created_at desc)
      from (select * from public.player_market_listings where seller_id = p_user and status = 'live' order by created_at desc limit 100) l), '[]'::jsonb);
end $$;

create function public.admin_computer_player_pause(p_user uuid, p_paused boolean, p_reason text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); why text := btrim(coalesce(p_reason, '')); before_v boolean;
begin
  if p_paused is null or char_length(why) < 3 or char_length(why) > 200 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select paused into before_v from private.computer_players where user_id = p_user for update;
  if not found then raise exception 'unknown_computer_player' using errcode = 'P0001'; end if;
  update private.computer_players set paused = p_paused, paused_at = case when p_paused then now() else null end where user_id = p_user;
  perform private.audit(uid, 'computer_player_pause', p_user::text, to_jsonb(before_v), to_jsonb(p_paused), why);
  return jsonb_build_object('ok', true, 'paused', p_paused);
end $$;

create function public.admin_computer_players_pause_all(p_paused boolean, p_reason text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); why text := btrim(coalesce(p_reason, '')); n int;
begin
  if p_paused is null or char_length(why) < 3 or char_length(why) > 200 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  update private.computer_players set paused = p_paused, paused_at = case when p_paused then now() else null end where paused is distinct from p_paused;
  get diagnostics n = row_count;
  perform private.audit(uid, 'computer_players_pause_all', 'all', null, jsonb_build_object('paused', p_paused, 'changed', n), why);
  return jsonb_build_object('ok', true, 'paused', p_paused, 'changed', n);
end $$;

revoke execute on function public.admin_computer_players(), public.admin_computer_player_listings(uuid),
  public.admin_computer_player_pause(uuid, boolean, text), public.admin_computer_players_pause_all(boolean, text) from public, anon;
grant execute on function public.admin_computer_players(), public.admin_computer_player_listings(uuid),
  public.admin_computer_player_pause(uuid, boolean, text), public.admin_computer_players_pause_all(boolean, text) to authenticated;
