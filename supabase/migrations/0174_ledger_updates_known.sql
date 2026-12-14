create table if not exists private.ledger_updates (
  name text primary key,
  at timestamptz not null default now()
);
alter table private.ledger_updates enable row level security;
revoke all on private.ledger_updates from public, anon, authenticated;
