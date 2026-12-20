update public.company_offers set status = 'expired', answered_at = now() where status = 'pending';
update public.company_listings set status = 'withdrawn', updated_at = now() where status = 'open';

revoke execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, integer, jsonb, numeric) from public, anon, authenticated;
revoke execute on function public.make_company_offer(uuid, numeric, numeric) from public, anon, authenticated;
