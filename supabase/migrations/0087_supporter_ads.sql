create or replace function private.store_extra(k text) returns int language sql immutable as $$
  select ('{"shelfSize": 6, "adsPerDay": 10, "adGold": 1, "supporterAdGold": 1, "adCooldown": 300, "supporterAdCooldown": 180,
            "supporterAds": 50, "betaGold": 500, "adminFloor": 1000000, "codeTriesPerHour": 10,
            "missionGold": 4, "missionGoldPerDay": 12, "missionGoldPerWeek": 40}'::jsonb ->> k)::int;
$$;
