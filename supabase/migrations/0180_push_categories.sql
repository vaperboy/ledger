create table private.push_categories (
  id text primary key,
  serious boolean not null default false,
  phone boolean not null default false,
  word text not null
);
insert into private.push_categories (id, serious, phone, word) values
  ('events', true, true, 'decisions'),
  ('daily', false, true, 'reminders'),
  ('board', true, true, 'board votes'),
  ('sale', false, false, 'sales'),
  ('bid', false, false, 'offers'),
  ('auction', false, false, 'auctions'),
  ('shares', false, false, 'share trades'),
  ('supplier', false, false, 'supply requests'),
  ('delivery', false, false, 'deliveries'),
  ('contracts', false, false, 'contracts'),
  ('franchise', false, false, 'franchise news'),
  ('gift', false, false, 'gifts'),
  ('friends', false, false, 'friend requests'),
  ('messages', false, false, 'messages'),
  ('rank', false, false, 'rankings'),
  ('race', false, false, 'the friend race'),
  ('summary', false, false, 'updates');

create table private.push_players (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  timezone text not null default 'UTC',
  reminder_hour int not null default 18 check (reminder_hour between 0 and 23),
  updated_at timestamptz not null default now()
);

create table private.push_local (
  user_id uuid not null references public.profiles (id) on delete cascade,
  category text not null references private.push_categories (id),
  fire_at timestamptz not null,
  primary key (user_id, fire_at, category)
);

alter table public.push_outbox drop constraint if exists push_outbox_category_check;
alter table public.push_outbox add constraint push_outbox_category_fk foreign key (category) references private.push_categories (id);
alter table public.push_outbox add column dedupe_key text;
alter table public.push_outbox add column released_at timestamptz;
alter table public.push_outbox add column bundled_into bigint;
create index push_outbox_category_fk on public.push_outbox (category);
create index push_local_category_fk on private.push_local (category);
create unique index push_outbox_once on public.push_outbox (user_id, dedupe_key) where dedupe_key is not null;
create index push_outbox_day on public.push_outbox (user_id, released_at) where released_at is not null;
update public.push_outbox set released_at = created_at where sent_at is null;

drop function private.queue_push(uuid, text, text, text);
create function private.queue_push(p_user uuid, p_category text, p_title text, p_body text, p_key text default null) returns void language sql security definer set search_path = '' as $$
  insert into public.push_outbox (user_id, category, title, body, dedupe_key)
  select p_user, p_category, left(p_title, 120), left(p_body, 240), p_key
   where exists (select 1 from public.device_tokens d where d.user_id = p_user and p_category = any (d.categories))
     and not exists (select 1 from public.push_outbox o where p_key is null and o.user_id = p_user and o.sent_at is null
                        and o.category = p_category and o.title = left(p_title, 120) and o.body = left(p_body, 240))
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
$$;

create function private.push_zone(p_user uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select p.timezone from private.push_players p where p.user_id = p_user), 'UTC');
$$;

create function private.push_release_player(p_user uuid, p_now timestamptz) returns void language plpgsql security definer set search_path = '' as $$
declare
  zone text := private.push_zone(p_user);
  local_now timestamp := p_now at time zone private.push_zone(p_user);
  seen timestamptz;
  slots int;
  waiting bigint[];
  words text;
  made bigint;
  got bigint;
begin
  if extract(hour from local_now) >= 22 or extract(hour from local_now) < 8 then return; end if;
  select last_seen_at into seen from public.profiles where id = p_user;
  update public.push_outbox o set sent_at = p_now
   where o.user_id = p_user and o.sent_at is null and o.released_at is null
     and (o.created_at <= seen
          or not exists (select 1 from public.device_tokens d where d.user_id = p_user and o.category = any (d.categories)));
  if seen > p_now - interval '2 minutes' then return; end if;

  select 3
       - (select count(*) from public.push_outbox o where o.user_id = p_user and o.released_at is not null and (o.released_at at time zone zone)::date = local_now::date)
       - (select count(*) from private.push_local l where l.user_id = p_user and (l.fire_at at time zone zone)::date = local_now::date)
    into slots;

  for got in
    select o.id from public.push_outbox o join private.push_categories c on c.id = o.category
     where o.user_id = p_user and o.sent_at is null and o.released_at is null and o.created_at > p_now - interval '36 hours' and c.serious
     order by o.id
  loop
    update public.push_outbox set released_at = p_now where id = got;
    slots := slots - 1;
  end loop;

  select array_agg(o.id order by o.id) into waiting
    from public.push_outbox o
   where o.user_id = p_user and o.sent_at is null and o.released_at is null and o.created_at > p_now - interval '36 hours';
  if waiting is null or slots <= 0 then return; end if;

  if cardinality(waiting) <= slots - 1 then
    update public.push_outbox set released_at = p_now where id = any (waiting);
    return;
  end if;

  if slots = 1 and extract(hour from local_now) < 18 then return; end if;

  if cardinality(waiting) = 1 then
    update public.push_outbox set released_at = p_now where id = waiting[1];
  else
    select string_agg(x.word, ', ' order by x.first_id) into words
      from (select c.word, min(o.id) as first_id from public.push_outbox o join private.push_categories c on c.id = o.category
             where o.id = any (waiting) group by c.word) x;
    insert into public.push_outbox (user_id, category, title, body, created_at, released_at)
      values (p_user, 'summary', 'While you were away', left(cardinality(waiting) || ' updates: ' || words || '.', 240), p_now, p_now)
      returning id into made;
    update public.push_outbox set sent_at = p_now, bundled_into = made where id = any (waiting);
  end if;
end $$;

create function private.push_race(p_now timestamptz) returns void language plpgsql security definer set search_path = '' as $$
declare closed int := ((((p_now at time zone 'utc')::date) - date '0001-01-01') + 1) / 7 - 1;
begin
  perform private.queue_push(s.user_id, 'race', 'The friend race is over', 'See where you finished among your friends.', 'race:' || closed)
    from public.friend_race_scores s
   where s.week = closed
     and exists (select 1 from public.friend_race_scores o where o.week = closed and o.user_id <> s.user_id and private.are_friends(s.user_id, o.user_id));
end $$;

create function private.push_release(p_now timestamptz default now()) returns void language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  if not pg_try_advisory_xact_lock(hashtextextended('push_release', 0)) then return; end if;
  for who in select distinct o.user_id from public.push_outbox o
              where o.sent_at is null and o.released_at is null and o.created_at > p_now - interval '36 hours'
  loop
    perform private.push_release_player(who, p_now);
  end loop;
end $$;

create or replace function private.prune_push() returns int language plpgsql security definer set search_path = '' as $$
declare got int;
begin
  delete from public.push_outbox o
   where o.sent_at < now() - interval '7 days'
      or (o.sent_at is null and (o.released_at < now() - interval '1 day'
                                 or (o.released_at is null and o.created_at < now() - interval '36 hours')
                                 or (o.attempts >= 3 and o.claimed_at < now() - interval '5 minutes')));
  get diagnostics got = row_count;
  delete from private.push_local where fire_at < now() - interval '3 days';
  return got;
end $$;

create or replace function private.run_push_job() returns text language plpgsql security definer set search_path = '' as $$
declare e record;
begin
  perform private.prune_push();
  perform private.push_race(now());
  perform private.push_release(now());
  if not exists (select 1 from public.push_outbox o
                  where o.sent_at is null and o.released_at is not null and o.attempts < 3
                    and (o.claimed_at is null or o.claimed_at < now() - interval '5 minutes')) then
    return 'idle';
  end if;
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then return 'no_http'; end if;
  select * into e from private.push_endpoint();
  if e.url is null or e.token is null then return 'not_configured'; end if;
  execute 'select net.http_post(url := $1, body := ''{}''::jsonb, headers := $2)'
    using e.url, jsonb_build_object('Authorization', 'Bearer ' || e.token, 'Content-Type', 'application/json');
  return 'called';
exception when others then
  raise warning 'push job failed: %', sqlerrm;
  return 'failed';
end $$;

create or replace function public.claim_push_batch(p_limit int default 100) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n int := least(greatest(coalesce(p_limit, 100), 1), 500); out jsonb;
begin
  perform private.push_release(now());
  with picked as (
    select o.id from public.push_outbox o
     where o.sent_at is null and o.released_at > now() - interval '1 day' and o.attempts < 3
       and (o.claimed_at is null or o.claimed_at < now() - interval '5 minutes')
     order by o.id limit n for update skip locked),
  marked as (
    update public.push_outbox o set claimed_at = now(), attempts = o.attempts + 1
      from picked where o.id = picked.id
    returning o.id, o.user_id, o.category, o.title, o.body)
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'user_id', m.user_id, 'category', m.category, 'title', m.title, 'body', m.body) order by m.id), '[]'::jsonb)
    into out from marked m;
  return out;
end $$;

create function public.push_plan(p_timezone text, p_reminder_hour int, p_local jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); zone text; day date;
begin
  if p_reminder_hour is null or p_reminder_hour not between 0 and 23 or p_local is null or jsonb_typeof(p_local) <> 'array' or jsonb_array_length(p_local) > 16
     or exists (select 1 from jsonb_array_elements(p_local) x
                 where jsonb_typeof(x) <> 'object' or jsonb_typeof(x -> 'at') is distinct from 'number'
                    or not exists (select 1 from private.push_categories c where c.id = x ->> 'category' and c.phone)) then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  select name into zone from pg_timezone_names where name = p_timezone;
  insert into private.push_players (user_id, timezone, reminder_hour) values (uid, coalesce(zone, 'UTC'), p_reminder_hour)
    on conflict (user_id) do update set timezone = coalesce(zone, private.push_players.timezone), reminder_hour = excluded.reminder_hour, updated_at = now();
  delete from private.push_local where user_id = uid and fire_at > now();
  insert into private.push_local (user_id, category, fire_at)
    select uid, x ->> 'category', to_timestamp((x ->> 'at')::double precision)
      from jsonb_array_elements(p_local) x
     where (x ->> 'at')::double precision between extract(epoch from now()) and extract(epoch from now() + interval '8 days')
    on conflict do nothing;
  zone := private.push_zone(uid);
  day := (now() at time zone zone)::date;
  return jsonb_build_object('sent', (select count(*) from public.push_outbox o
    where o.user_id = uid and o.released_at is not null and (o.released_at at time zone zone)::date = day));
end $$;

create function private.push_name(uid uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select display_name from public.profiles where id = uid), 'A player');
$$;

create function private.push_on_market_trade() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.seller_id is null or new.seller_id is not distinct from new.buyer_id then return new; end if;
  if new.kind = 'buildingForRent' then
    perform private.queue_push(new.seller_id, 'contracts', 'Your building was rented out', 'A player signed the lease.', 'trade:' || new.id);
  else
    perform private.queue_push(new.seller_id, 'sale', 'Sale on the Marketplace', 'Something you listed was bought.', 'trade:' || new.id);
  end if;
  return new;
end $$;
create trigger push_on_market_trade after insert on public.player_market_trades for each row execute function private.push_on_market_trade();

create function private.push_on_company_sale() returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid;
begin
  if new.status <> 'accepted' then return new; end if;
  select owner_id into owner from public.company_listings where id = new.listing_id;
  perform private.queue_push(owner, 'sale', 'Your business was bought', 'Open Ledger to see the sale.', 'company:' || new.id);
  return new;
end $$;
create trigger push_on_company_sale after insert on public.company_offers for each row execute function private.push_on_company_sale();

create function private.push_on_share_trade() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  foreach who in array array[new.buyer_id, new.seller_id] loop
    continue when who is null or who is not distinct from auth.uid() or new.buyer_id is not distinct from new.seller_id;
    perform private.queue_push(who, 'shares', 'Your share order traded', 'An order you placed on the exchange was filled.',
                               'shares:' || new.listing_id || ':' || (new.traded_at at time zone 'utc')::date);
  end loop;
  return new;
end $$;
create trigger push_on_share_trade after insert on public.exchange_trades for each row execute function private.push_on_share_trade();

create function private.push_on_market_offer() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform private.queue_push(new.seller_id, 'bid', 'New offer on your listing', 'A player wants to buy from you.', 'bid:' || new.id);
  elsif new.status is distinct from old.status and new.status in ('accepted', 'declined', 'discussing') then
    if new.buyer_id is distinct from auth.uid() then
      perform private.queue_push(new.buyer_id, 'bid', 'Your offer was answered', 'Open Ledger to see the answer.', 'bid:' || new.id || ':' || new.status);
    end if;
    if new.status = 'accepted' and new.seller_id is distinct from auth.uid() then
      perform private.queue_push(new.seller_id, 'sale', 'Sale on the Marketplace', 'A player closed the deal with you.', 'deal:' || new.id);
    end if;
  end if;
  return new;
end $$;
create trigger push_on_market_offer after insert or update on public.market_offers for each row execute function private.push_on_market_offer();

create function private.push_on_chat() returns trigger language plpgsql security definer set search_path = '' as $$
declare kind text := split_part(new.thread, ':', 1); who uuid; deal text := split_part(new.thread, ':', 2);
begin
  if new.sender_id is null then return new; end if;
  foreach who in array private.chat_members(new.thread) loop
    continue when who = new.sender_id or private.is_blocked_between(who, new.sender_id);
    if kind = 'friend' then
      perform private.queue_push(who, 'messages', 'Message from ' || private.push_name(new.sender_id), 'Open Ledger to read it.',
                                 'chat:' || new.thread || ':' || to_char(new.created_at at time zone 'utc', 'YYYYMMDDHH24'));
    elsif kind = 'deal' and new.kind = 'system' then
      perform private.queue_push(who, 'bid', 'Your offer was answered', 'Open Ledger to see the answer.', 'bid:' || deal || ':answer');
    elsif kind = 'deal' then
      perform private.queue_push(who, 'bid', 'News on your deal', 'A player sent you an offer.', 'bid:' || deal);
    elsif kind = 'venture' and new.kind <> 'system' then
      perform private.queue_push(who, 'board', 'Word from a business partner', 'Open Ledger to see it.',
                                 'chat:' || new.thread || ':' || to_char(new.created_at at time zone 'utc', 'YYYYMMDDHH24'));
    end if;
  end loop;
  return new;
end $$;
create trigger push_on_chat after insert on public.chat_messages for each row execute function private.push_on_chat();

create function private.push_on_friendship() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    perform private.queue_push(new.addressee_id, 'friends', 'Friend request from ' || private.push_name(new.requester_id), 'Open Ledger to answer.', 'friend:' || new.requester_id);
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'accepted' then
    perform private.queue_push(new.requester_id, 'friends', private.push_name(new.addressee_id) || ' accepted your request', 'You are now friends.', 'friend:' || new.addressee_id || ':accepted');
  end if;
  return new;
end $$;
create trigger push_on_friendship after insert or update on public.friendships for each row execute function private.push_on_friendship();

create function private.push_on_passed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.queue_push(new.recipient_id, 'rank', 'A rival overtook you', new.text,
                             'rank:' || new.sender_id || ':' || to_char(new.created_at at time zone 'utc', 'IYYYIW'));
  return new;
end $$;
create trigger push_on_passed after insert on public.friend_notices for each row execute function private.push_on_passed();

create function private.push_on_delivery() returns trigger language plpgsql security definer set search_path = '' as $$
declare supplier uuid;
begin
  if new.units_delivered <= 0 then return new; end if;
  select supplier_id into supplier from public.supply_contracts where id = new.contract_id;
  if supplier is distinct from auth.uid() then
    perform private.queue_push(supplier, 'delivery', 'Supply delivered', 'A buyer received goods from your supply line.', 'delivery:' || new.week);
  end if;
  return new;
end $$;
create trigger push_on_delivery after insert on public.supply_orders for each row execute function private.push_on_delivery();

create function private.push_on_contract_end() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  if old.ended_at is not null or new.ended_at is null then return new; end if;
  foreach who in array array[new.buyer_id, new.supplier_id] loop
    continue when who is null or who is not distinct from auth.uid();
    perform private.queue_push(who, 'contracts', 'A supply contract ended', 'Open Ledger to see your supply.', 'supply_end:' || new.id);
  end loop;
  return new;
end $$;
create trigger push_on_contract_end after update on public.supply_contracts for each row execute function private.push_on_contract_end();

create function private.push_on_lease() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid; ended boolean := old.status = 'active' and new.status = 'ended'; noticed boolean := old.notice_given_by is null and new.notice_given_by is not null;
begin
  if not (ended or noticed) then return new; end if;
  foreach who in array array[new.landlord_id, new.tenant_id] loop
    continue when who is not distinct from auth.uid();
    continue when not ended and who = case new.notice_given_by when 'landlord' then new.landlord_id else new.tenant_id end;
    perform private.queue_push(who, 'contracts', case when ended then 'A lease ended' else 'Notice was given on a lease' end,
                               'Open Ledger to see your property.', 'lease:' || new.id || case when ended then ':ended' else ':notice' end);
  end loop;
  return new;
end $$;
create trigger push_on_lease after update on public.player_market_leases for each row execute function private.push_on_lease();

create function private.push_on_franchise() returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid;
begin
  if tg_op = 'INSERT' then
    select owner_id into owner from public.franchise_listings where id = new.listing_id;
    perform private.queue_push(owner, 'franchise', 'New franchise application', 'Someone wants to open under your brand.', 'franchise:' || new.id);
  elsif old.status = 'pending' and new.status in ('accepted', 'declined') then
    perform private.queue_push(new.applicant_id, 'franchise', 'Your franchise application was answered', 'Open Ledger to see the answer.', 'franchise:' || new.id || ':answer');
  end if;
  return new;
end $$;
create trigger push_on_franchise after insert or update on public.franchise_applications for each row execute function private.push_on_franchise();

create function private.push_forget() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.push_outbox where user_id = old.id;
  delete from private.push_local where user_id = old.id;
  delete from private.push_players where user_id = old.id;
  return old;
end $$;
create trigger push_forget after delete on auth.users for each row execute function private.push_forget();

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('push_plan', 12, 500, false, false) on conflict (rpc) do nothing;

revoke all on private.push_categories, private.push_players, private.push_local from public, anon, authenticated;
revoke all on function private.queue_push(uuid, text, text, text, text), private.push_zone(uuid), private.push_release_player(uuid, timestamptz),
  private.push_race(timestamptz), private.push_release(timestamptz), private.push_name(uuid), private.push_on_market_trade(), private.push_on_company_sale(),
  private.push_on_share_trade(), private.push_on_market_offer(), private.push_on_chat(), private.push_on_friendship(), private.push_on_passed(),
  private.push_on_delivery(), private.push_on_contract_end(), private.push_on_lease(), private.push_on_franchise(), private.push_forget() from public, anon, authenticated;
revoke all on function public.push_plan(text, int, jsonb) from public, anon;
grant execute on function public.push_plan(text, int, jsonb) to authenticated;
