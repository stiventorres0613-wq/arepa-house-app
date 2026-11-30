import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../theme.dart';
import '../utils.dart';

const _metodos = {'efectivo': 'Efectivo', 'transferencia': 'Transferencia'};
const _items =
    'pedido_items (id, cantidad, nota, precio_unitario, productos ( nombre ))';
const _cobrador = 'cobrador:perfiles!pagado_por ( nombre )';

String _campos(bool conPagado, bool conCobrador) {
  return [
    'id, mesa, estado, metodo_pago, creado_en',
    if (conPagado) 'pagado_en',
    if (conCobrador) _cobrador,
    _items,
  ].join(', ');
}

class HistorialPedidos extends StatefulWidget {
  const HistorialPedidos({super.key});

  @override
  State<HistorialPedidos> createState() => _HistorialPedidosState();
}

class _HistorialPedidosState extends State<HistorialPedidos> {
  DateTime _fecha = DateTime.now();

  List<Pedido> _pedidos = [];
  String _error = '';
  bool _cargando = true;
  bool _sinHoraPago = false;
  int? _expandidoId;

  RealtimeChannel? _canal;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _cargar();
    _canal = supabase.channel(
        'pagados-en-vivo-${DateTime.now().millisecondsSinceEpoch}')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'pedidos',
        callback: (_) => _recargarPronto(),
      )
      ..subscribe();
  }

  @override
  void dispose() {
    _espera?.cancel();
    if (_canal != null) supabase.removeChannel(_canal!);
    super.dispose();
  }

  void _recargarPronto() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), _cargar);
  }

  // Límites del día elegido (hora local), en texto ISO UTC
  DateTime get _inicioDia => DateTime(_fecha.year, _fecha.month, _fecha.day);
  DateTime get _finDia => _inicioDia.add(const Duration(days: 1));
  String get _inicioDiaIso => _inicioDia.toUtc().toIso8601String();
  String get _finDiaIso => _finDia.toUtc().toIso8601String();

  bool get _esHoy {
    final ahora = DateTime.now();
    return _inicioDia == DateTime(ahora.year, ahora.month, ahora.day);
  }

  // Filtramos por creado_en (siempre tiene valor). pagado_en no se guarda al
  // cobrar, así que filtrar por esa columna dejaría todo en 0.
  Future<List<dynamic>> _consultar(String campos) {
    return supabase
        .from('pedidos')
        .select(campos)
        .eq('estado', 'pagado')
        .gte('creado_en', _inicioDiaIso)
        .lt('creado_en', _finDiaIso)
        .order('creado_en', ascending: false);
  }

  Future<void> _cargar() async {
    try {
      bool conPagado = true;
      bool conCobrador = true;
      List<dynamic> data;
      try {
        data = await _consultar(_campos(conPagado, conCobrador));
      } on PostgrestException catch (e) {
        if (e.code == 'PGRST200') {
          conCobrador = false;
          try {
            data = await _consultar(_campos(conPagado, conCobrador));
          } on PostgrestException catch (e2) {
            if (e2.code == '42703' ||
                (e2.message.contains('pagado_en'))) {
              conPagado = false;
              _sinHoraPago = true;
              data = await _consultar(_campos(conPagado, conCobrador));
            } else {
              rethrow;
            }
          }
        } else if (e.code == '42703' || e.message.contains('pagado_en')) {
          conPagado = false;
          _sinHoraPago = true;
          data = await _consultar(_campos(conPagado, conCobrador));
        } else {
          rethrow;
        }
      }
      if (!mounted) return;
      setState(() {
        _error = '';
        _cargando = false;
        _pedidos = data
            .map((e) => Pedido.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudieron cargar los pedidos pagados';
      });
    }
  }

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime.now(),
      locale: const Locale('es'),
    );
    if (elegida != null) {
      setState(() {
        _fecha = elegida;
        _expandidoId = null;
        _cargando = true;
      });
      _cargar();
    }
  }

  num get _totalGeneral => _pedidos.fold<num>(0, (s, p) => s + p.total);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tituloDia = _esHoy ? 'Hoy' : capitalizar(diaLargo(_fecha));
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Pedidos pagados',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),

          // Selector de día
          Row(
            children: [
              const Text('Ver el día'),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _elegirFecha,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(DateFormat('dd/MM/yyyy').format(_fecha)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          Text(tituloDia, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),

          if (_error.isNotEmpty)
            Text(_error, style: TextStyle(color: scheme.error)),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!_cargando && _pedidos.isEmpty)
            Text(_esHoy
                ? 'Todavía no hay pedidos pagados hoy'
                : 'No hubo pedidos pagados ese día'),
          if (_pedidos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Total cobrado: ${formatoPesos(_totalGeneral)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          for (final p in _pedidos) _fila(p),
          if (_sinHoraPago && _pedidos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '* Se muestra la hora de creación porque la hora exacta del pago no está disponible.',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fila(Pedido p) {
    final abierto = _expandidoId == p.id;
    final resumen = p.items
        .map((i) => '${i.cantidad} ${i.productoNombre ?? 'Producto'}')
        .join(', ');
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () =>
                setState(() => _expandidoId = abierto ? null : p.id),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Mesa ${p.mesa}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                      Text(fechaHoraCorta(p.fechaRef),
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white70)),
                      const SizedBox(width: 8),
                      Text(formatoPesos(p.total),
                          style:
                              const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Icon(abierto ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colorEstado(p.metodoPago)),
                      ),
                      const SizedBox(width: 6),
                      Text(_metodos[p.metodoPago] ?? p.metodoPago ?? 'Sin método',
                          style: const TextStyle(fontSize: 12)),
                      if (!abierto) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(resumen,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white70)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(),
                  Text(
                    'Pedido #${p.id} · ${fechaHoraCorta(p.fechaRef)}'
                    '${p.cobradorNombre != null ? ' · Cobró: ${p.cobradorNombre}' : ''}',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  for (final i in p.items)
                    Text(
                      '${i.cantidad} × ${i.productoNombre ?? 'Producto no disponible'}'
                      '${i.nota != null && i.nota!.isNotEmpty ? ' — ${i.nota}' : ''}',
                    ),
                  const SizedBox(height: 6),
                  Text(formatoPesos(p.total),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
