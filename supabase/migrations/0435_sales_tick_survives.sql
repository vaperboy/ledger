do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.sale_close(text, uuid)'::regprocedure);
  a := 'if sqlerrm not in (''gone'', ''not_held'', ''outside_band'', ''insufficient_funds'', ''wrong_design'') then raise; end if;';
  if position(a in def) = 0 then raise exception 'sale_close changed'; end if;
  execute replace(def, a, 'if sqlstate <> ''P0001'' then raise; end if;');

  def := pg_get_functiondef('private.sales_tick()'::regprocedure);
  a := 'perform private.sale_close(r.kind, r.id);
    n := n + 1;';
  if position(a in def) = 0 then raise exception 'sales_tick changed'; end if;
  execute replace(def, a, 'begin
      perform private.sale_close(r.kind, r.id);
      n := n + 1;
    exception when others then
      raise warning ''sale % % did not close: %'', r.kind, r.id, sqlerrm;
    end;');
end $$;
