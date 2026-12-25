do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.bad_text(text)'::regprocedure);
  a := 'foreach w in array candidates loop';
  if position(a in def) = 0 then raise exception 'bad_text changed'; end if;
  execute overlay(def placing 'candidates := candidates
    || array(select regexp_replace(c, ''([a-z])\1{2,}'', ''\1'', ''g'') from unnest(candidates) c where c ~ ''([a-z])\1{2}'')
    || array(select regexp_replace(c, ''([a-z])\1{2,}'', ''\1\1'', ''g'') from unnest(candidates) c where c ~ ''([a-z])\1{2}'');
  ' || a from position(a in def) for length(a));
end $$;
