import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../consultas.dart';
import '../models.dart';
import '../utils.dart';
import 'tarjeta_pedido_pagado.dart';

class HistorialPedidos extends StatefulWidget {
  const HistorialPedidos({super.key});

  @override
  State<HistorialPedidos> createState() => _HistorialPedidosState();
}

class _HistorialPedidosState extends State<HistorialPedidos> {
  DateTime _fecha = DateTime.now();

  List<Pedido> _pedidos = [];
  String _error = '';
  String _mensaje = '';
  bool _cargando = true;
  bool _ocupado = false;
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

  DateTime get _inicioDia => DateTime(_fecha.year, _fecha.month, _fecha.day);

  bool get _esHoy {
    final ahora = DateTime.now();
    return _inicioDia == DateTime(ahora.year, ahora.month, ahora.day);
  }

  Future<void> _cargar() async {
    try {
      final fin = DateTime(_fecha.year, _fecha.month, _fecha.day + 1);
      final pedidos = await traerPedidosPagados(_inicioDia, fin);
      if (!mounted) return;
      setState(() {
        _error = '';
        _cargando = false;
        _pedidos = pedidos.reversed.toList(); // el más reciente primero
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

  Future<bool> _confirmar(String texto) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(texto),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sí')),
        ],
      ),
    );
    return ok == true;
  }

  // Corrige un pago mal registrado: cambia el método o lo deshace.
  Future<void> _corregir(Pedido p, Map<String, dynamic> cambios,
      String pregunta, String hecho) async {
    if (!await _confirmar(pregunta)) return;
    setState(() {
      _ocupado = true;
      _error = '';
      _mensaje = '';
    });
    try {
      await actualizarPedido(p.id, cambios, siEstaEn: ['pagado']);
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _mensaje = hecho;
        _expandidoId = null;
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _error = (e is PostgrestException && e.code == '42501')
            ? 'La base de datos no permite corregir este pago con tu usuario.'
            : 'No se pudo corregir el pago. Intenta de nuevo.';
      });
    }
  }

  Widget _acciones(Pedido p) {
    final otro = p.metodoPago == 'efectivo' ? 'transferencia' : 'efectivo';
    final nombreOtro = metodosPago[otro]!;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton(
          onPressed: _ocupado
              ? null
              : () => _corregir(
                    p,
                    {'metodo_pago': otro},
                    '¿Cambiar el pago de la mesa ${p.mesa} (${formatoPesos(p.total)}) a $nombreOtro?',
                    'Pago de la mesa ${p.mesa} cambiado a $nombreOtro',
                  ),
          child: Text('Fue $nombreOtro'),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error),
          onPressed: _ocupado
              ? null
              : () => _corregir(
                    p,
                    {
                      'estado': 'entregado',
                      'metodo_pago': null,
                      'pagado_en': null,
                      'pagado_por': null,
                    },
                    '¿Deshacer el cobro de la mesa ${p.mesa}? El pedido vuelve a "Abiertos" y sale de la caja.',
                    'Cobro de la mesa ${p.mesa} deshecho: el pedido volvió a Abiertos',
                  ),
          child: const Text('Deshacer cobro'),
        ),
      ],
    );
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
          if (_mensaje.isNotEmpty)
            Text(_mensaje,
                style: const TextStyle(
                    color: Color(0xFF2E7D32), fontWeight: FontWeight.w600)),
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
          for (final p in _pedidos)
            TarjetaPedidoPagado(
              pedido: p,
              conDia: true,
              abierto: _expandidoId == p.id,
              onTap: () => setState(
                  () => _expandidoId = _expandidoId == p.id ? null : p.id),
              acciones: _acciones(p),
            ),
        ],
      ),
    );
  }
}
