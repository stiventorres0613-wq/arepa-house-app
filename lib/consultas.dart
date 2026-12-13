import 'package:supabase_flutter/supabase_flutter.dart';
import 'models.dart';
import 'utils.dart';

// Consultas que comparten varios módulos (Pagados y Caja).

const camposItems =
    'pedido_items ( id, cantidad, nota, precio_unitario, productos ( nombre ) )';
const _camposPagado = 'id, mesa, estado, metodo_pago, creado_en, pagado_en';
const _cobrador = 'cobrador:perfiles!pagado_por ( nombre )';

// Filtro de PostgREST: el pedido cuenta en el momento en que se pagó
// (pagado_en). Los pedidos viejos que no tienen esa hora se cuentan por
// la hora en que se crearon, igual que antes.
String _filtroPagadoEntre(DateTime desde, DateTime hasta) {
  final d = '"${desde.toUtc().toIso8601String()}"';
  final h = '"${hasta.toUtc().toIso8601String()}"';
  return 'and(pagado_en.gte.$d,pagado_en.lt.$h),'
      'and(pagado_en.is.null,creado_en.gte.$d,creado_en.lt.$h)';
}

// Consulta de pedidos pagados entre dos fechas, lista para paginar.
PostgrestTransformBuilder<List<Map<String, dynamic>>> consultaPagados(
    String campos, DateTime desde, DateTime hasta) {
  return supabase
      .from('pedidos')
      .select(campos)
      .eq('estado', 'pagado')
      .or(_filtroPagadoEntre(desde, hasta))
      .order('id', ascending: true);
}

// Pedidos pagados entre dos fechas, con sus productos y quién cobró.
// Si en Supabase aún no existe la relación "pagado_por", los trae sin
// el nombre de quien cobró. Quedan ordenados del más viejo al más nuevo.
Future<List<Pedido>> traerPedidosPagados(DateTime desde, DateTime hasta) async {
  List<dynamic> filas;
  try {
    filas = await consultaPagados(
        '$_camposPagado, $_cobrador, $camposItems', desde, hasta);
  } on PostgrestException catch (e) {
    if (e.code != 'PGRST200') rethrow; // PGRST200 = falta la relación
    filas = await consultaPagados('$_camposPagado, $camposItems', desde, hasta);
  }
  final pedidos = filas
      .map((e) => Pedido.fromMap(Map<String, dynamic>.from(e)))
      .toList()
    ..sort((a, b) => a.fechaRef.compareTo(b.fechaRef));
  return pedidos;
}

// Actualiza un pedido solo si está en uno de los estados permitidos.
// Lanza un error 42501 si no se cambió nada (sin permiso, o ya cambió de
// estado, por ejemplo otro mesero ya lo cobró). Si en Supabase todavía no
// existen las columnas pagado_en / pagado_por, guarda el resto igual.
Future<void> actualizarPedido(int id, Map<String, dynamic> cambios,
    {required List<String> siEstaEn}) async {
  Future<List<Map<String, dynamic>>> intentar(Map<String, dynamic> datos) =>
      supabase
          .from('pedidos')
          .update(datos)
          .eq('id', id)
          .inFilter('estado', siEstaEn)
          .select('id');

  List<Map<String, dynamic>> filas;
  try {
    filas = await intentar(cambios);
  } on PostgrestException catch (e) {
    // PGRST204 = la columna no existe en la tabla
    if (e.code != 'PGRST204') rethrow;
    filas = await intentar(Map.of(cambios)
      ..remove('pagado_en')
      ..remove('pagado_por'));
  }
  if (filas.isEmpty) {
    throw const PostgrestException(
        message: 'permission: no se actualizó ninguna fila', code: '42501');
  }
}

// Borra una fila y avisa si la base de datos no dejó borrarla. Con RLS un
// borrado sin permiso no da error: simplemente no borra nada.
Future<void> borrarFila(String tabla, int id) async {
  final borradas =
      await supabase.from(tabla).delete().eq('id', id).select('id');
  if (borradas.isEmpty) {
    throw const PostgrestException(
        message: 'permission: no se borró ninguna fila', code: '42501');
  }
}
