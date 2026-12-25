create or replace function private.storefront_allows(uid uuid, what text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select bool_and(case what when 'boxes' then r.paid_boxes else r.look_trade end)
                     from (select storefront from private.player_storefronts where user_id = uid
                            union all
                           select storefront from private.store_regions where user_id = uid and seen_at > now() - interval '90 days') s
                     join public.storefront_rules r on r.storefront = upper(s.storefront)), true);
$$;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.open_boxes(text, integer, text)'::regprocedure);
  a := 'paid := bk.price > 0;';
  if position(a in def) = 0 then raise exception 'open_boxes changed'; end if;
  execute replace(def, a, a || '
  if paid and not private.storefront_allows(uid, ''boxes'') then raise exception ''boxes_unavailable'' using errcode = ''P0001''; end if;');
end $$;
