do $$
declare def text; r record;
begin
  for r in select * from (values
    ('public.goods_deal_offer(text, uuid, text, uuid, integer)',
     $a$'Weekly supply offered', 'A business offers to supply your company every week.'$a$,
     $b$'Supply offered', 'A business offers to supply your company every ' || private.city_num('dealDeliveryDays')::int || ' real days.'$b$),
    ('public.goods_deal_answer(uuid, boolean)',
     $a$'Offer declined', 'Your weekly supply offer was declined.'$a$,
     $b$'Offer declined', 'Your supply offer was declined.'$b$),
    ('public.goods_deal_answer(uuid, boolean)',
     $a$'Weekly supply agreed', 'Your supply offer was accepted. Keep the goods listed.'$a$,
     $b$'Supply agreed', 'Your supply offer was accepted. A delivery goes every ' || private.city_num('dealDeliveryDays')::int || ' real days, next on '
       || to_char((now() + make_interval(days => private.city_num('dealDeliveryDays')::int)) at time zone 'utc', 'FMDay FMDD FMMonth') || '. Keep the goods listed.'$b$),
    ('public.goods_deal_stop(uuid)',
     $a$'Weekly supply ending',
    'The other side ends the weekly supply after the next delivery.'$a$,
     $b$'Supply ending',
    'The other side ends the supply after the next delivery, on ' || to_char(d.next_due at time zone 'utc', 'FMDay FMDD FMMonth') || '.'$b$),
    ('private.goods_deal_tick()',
     $a$'Weekly supply ended', 'Deliveries failed several weeks in a row.'$a$,
     $b$'Supply ended', 'Deliveries failed several times in a row.'$b$)
  ) as x(fn, old, new) loop
    def := pg_get_functiondef(r.fn::regprocedure);
    if position(r.old in def) = 0 then raise exception '% changed', r.fn; end if;
    execute replace(def, r.old, r.new);
  end loop;
end $$;
