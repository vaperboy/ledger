create index if not exists trade_exports_origin on private.trade_exports (from_country);
create index if not exists trade_exports_good on private.trade_exports (good);
