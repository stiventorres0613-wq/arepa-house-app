-- Permite sacar dinero de May.
-- Un retiro se guarda en "ahorros" como un monto negativo, pero la tabla tenía
-- una restricción (check) que solo aceptaba montos mayores a 0 (error 23514).
-- Esto quita esa restricción y deja una nueva que solo prohíbe el 0.
-- Pegar todo en Supabase → SQL Editor → Run.

begin;

-- 1. Quitar cualquier restricción check de "ahorros" que mire la columna monto
do $$
declare
  r record;
begin
  for r in
    select conname
      from pg_constraint
     where conrelid = 'public.ahorros'::regclass
       and contype = 'c'
       and pg_get_constraintdef(oid) ilike '%monto%'
  loop
    execute format('alter table public.ahorros drop constraint %I', r.conname);
    raise notice 'Restricción quitada: %', r.conname;
  end loop;
end $$;

-- 2. Nueva regla: se permiten abonos (+) y retiros (−), pero no movimientos de 0
alter table public.ahorros
  add constraint ahorros_monto_distinto_de_cero check (monto <> 0);

commit;

-- Comprobación: debe salir solo "ahorros_monto_distinto_de_cero"
select conname as restriccion, pg_get_constraintdef(oid) as regla
  from pg_constraint
 where conrelid = 'public.ahorros'::regclass and contype = 'c';
