-- Mejoras de diciembre 2026. Pegar todo en Supabase → SQL Editor → Run.
-- Se puede correr más de una vez sin dañar nada.

begin;

-- 1. Guardar CUÁNDO y QUIÉN cobró cada pedido.
--    Hasta ahora pagado_en y pagado_por quedaban vacíos al cobrar.
alter table public.pedidos
  add column if not exists pagado_en timestamptz;
alter table public.pedidos
  add column if not exists pagado_por uuid references public.perfiles (id);

-- La base de datos los llena sola al cobrar (no depende de la app) y los
-- borra si se deshace el cobro.
create or replace function public.marcar_pago()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if new.estado = 'pagado'
     and (tg_op = 'INSERT' or old.estado is distinct from 'pagado') then
    new.pagado_en  := now();
    new.pagado_por := coalesce(auth.uid(), new.pagado_por);
  elsif new.estado is distinct from 'pagado' then
    new.pagado_en  := null;
    new.pagado_por := null;
  end if;
  return new;
end $$;

drop trigger if exists pedidos_marcar_pago on public.pedidos;
create trigger pedidos_marcar_pago
  before insert or update of estado on public.pedidos
  for each row execute function public.marcar_pago();

-- Los pedidos ya cobrados no tienen hora de pago: se usa la de creación,
-- que es como la app los venía contando. Así las cuentas no cambian.
update public.pedidos
   set pagado_en = creado_en
 where estado = 'pagado' and pagado_en is null;

-- 2. Sumas de la caja hechas en el servidor. La app antes descargaba TODOS
--    los pedidos desde noviembre cada vez que algo cambiaba; ahora pide
--    solo estos 4 números.
create or replace function public.resumen_caja(p_desde timestamptz, p_hasta timestamptz)
returns table (
  ventas_efectivo      bigint,
  ventas_transferencia bigint,
  gastos_efectivo      bigint,
  gastos_transferencia bigint
)
language sql
stable
security invoker   -- respeta las reglas (RLS) del usuario que pregunta
set search_path = public
as $$
  with v as (
    select p.metodo_pago, sum(i.cantidad * i.precio_unitario) as total
      from pedidos p
      join pedido_items i on i.pedido_id = p.id
     where p.estado = 'pagado'
       and coalesce(p.pagado_en, p.creado_en) >= p_desde
       and coalesce(p.pagado_en, p.creado_en) <  p_hasta
     group by p.metodo_pago
  ), g as (
    select metodo, sum(monto) as total
      from gastos
     where creado_en >= p_desde and creado_en < p_hasta
     group by metodo
  )
  select
    coalesce((select total from v where metodo_pago = 'efectivo'), 0)::bigint,
    coalesce((select total from v where metodo_pago = 'transferencia'), 0)::bigint,
    coalesce((select total from g where metodo = 'efectivo'), 0)::bigint,
    coalesce((select total from g where metodo = 'transferencia'), 0)::bigint
$$;

revoke all on function public.resumen_caja(timestamptz, timestamptz) from public, anon;
grant execute on function public.resumen_caja(timestamptz, timestamptz) to authenticated;

-- 3. El admin puede borrar gastos mal registrados (botón "Borrar" en Caja).
drop policy if exists "admin borra gastos" on public.gastos;
create policy "admin borra gastos" on public.gastos
  for delete to authenticated using ((select es_admin()));

-- 4. Menú en vivo: avisar a la app cuando cambia un producto.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public' and tablename = 'productos'
  ) then
    alter publication supabase_realtime add table public.productos;
  end if;
end $$;

commit;

-- Comprobación: deben salir 4 filas con "ok".
select 'columnas de pago' as que,
       case when count(*) = 2 then 'ok' else 'FALTA' end as estado
  from information_schema.columns
 where table_schema = 'public' and table_name = 'pedidos'
   and column_name in ('pagado_en', 'pagado_por')
union all
select 'vigilante de pago',
       case when count(*) = 1 then 'ok' else 'FALTA' end
  from pg_trigger where tgname = 'pedidos_marcar_pago'
union all
select 'suma de caja',
       case when count(*) = 1 then 'ok' else 'FALTA' end
  from pg_proc where proname = 'resumen_caja'
union all
select 'menú en vivo',
       case when count(*) = 1 then 'ok' else 'FALTA' end
  from pg_publication_tables
 where pubname = 'supabase_realtime' and tablename = 'productos';
