create or replace function public.city_service_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object(
    'now', extract(epoch from now()),
    'lapsed', coalesce((select jsonb_agg(private.city_service_job_json(j) order by j.opened_at, j.id) from public.city_service_jobs j
                        where j.owner_id = uid and j.stage in ('waiting', 'called', 'advertised', 'left', 'expired') and j.expires_at <= now()
                          and j.expires_at > now() - interval '30 days'), '[]'::jsonb),
    'jobs', coalesce((select jsonb_agg(private.city_service_job_json(j) order by j.opened_at, j.id) from public.city_service_jobs j
                        where j.owner_id = uid and j.stage in ('waiting', 'called', 'advertised', 'left') and j.expires_at > now()), '[]'::jsonb),
    'toAnswer', coalesce((select jsonb_agg(private.city_service_offer_json(o) order by o.created_at, o.id) from public.city_service_offers o
                        where o.to_id = uid and o.status in ('open', 'approved') and o.expires_at > now()), '[]'::jsonb),
    'sent', coalesce((select jsonb_agg(private.city_service_offer_json(o) order by o.created_at desc, o.id) from public.city_service_offers o
                        where o.from_id = uid and o.created_at > now() - interval '7 days'), '[]'::jsonb),
    'muted', coalesce((select jsonb_agg(jsonb_build_object('fromID', muted_id, 'company', muted_company)) from public.city_service_mutes where owner_id = uid), '[]'::jsonb),
    'authority', coalesce((select jsonb_object_agg(company_key, price_limit) from public.city_service_authority where owner_id = uid), '{}'::jsonb));
end $$;
