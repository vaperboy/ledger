delete from private.gate_rules where rpc in ('land_read', 'land_mine', 'land_claim', 'land_confirm', 'land_release', 'land_relink', 'land_give_back', 'land_register');

drop function public.land_read(text), public.land_claim(uuid, text, text, text, int), public.land_confirm(uuid, bigint), public.land_release(uuid),
  public.land_relink(text, bigint, text, bigint), public.land_give_back(text, bigint), public.land_register(jsonb), public.land_mine();
drop function private.land_move(uuid, uuid, text, bigint, bigint), private.land_total(numeric), private.land_factor(bigint, bigint), private.land_country_json(public.land_countries),
  private.land_lock(text), private.land_expire(text), private.land_expire_all(text), private.land_user_lock(uuid), private.land_plot_json(public.land_plots);
