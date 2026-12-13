import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../consultas.dart';
import '../models.dart';
import '../theme.dart';
import '../utils.dart';
import 'editar_pedido.dart';

const _etiquetas = {
  'sin_entregar': 'Sin entregar',
  'entregado': 'Entregado',
};

const _campos =
    'id, mesa, estado, creado_en, pedido_items (id, cantidad, nota, precio_unitario, productos ( nombre ))';
const _camposConCreador =
    '$_campos, creador:perfiles!creado_por ( nombre )';

class ListaPedidos extends StatefulWidget {
  final Listenable? recargar;
  const ListaPedidos({super.key, this.recargar});

  @override
  State<ListaPedidos> createState() => _ListaPedidosState();
}

class _ListaPedidosState extends State<ListaPedidos> {
  List<Pedido> _pedidos = [];
  String _error = '';
  bool _cargando = true;

  int? _expandidoId;
  int? _editandoId;
  int? _cobrandoId;
  String? _metodoCobro; // null = aún no elige
  final TextEditingController _recibido = TextEditingController();

  RealtimeChannel? _canal;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _cargar();
    widget.recargar?.addListener(_cargar);

    _canal = supabase.channel(
        'pedidos-en-vivo-${DateTime.now().millisecondsSinceEpoch}')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'pedidos',
        callback: (_) => _recargarPronto(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'pedido_items',
        callback: (_) => _recargarPronto(),
      )
      ..subscribe();
  }

  @override
  void dispose() {
    widget.recargar?.removeListener(_cargar);
    _espera?.cancel();
    if (_canal != null) supabase.removeChannel(_canal!);
    _recibido.dispose();
    super.dispose();
  }

  void _recargarPronto() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), _cargar);
  }

  // Todos los pedidos sin cobrar, sin importar el día: antes solo se
  // mostraban los de hoy y uno abierto antes de medianoche desaparecía.
  Future<List<dynamic>> _consultar(String campos) {
    return supabase
        .from('pedidos')
        .select(campos)
        .inFilter('estado', ['sin_entregar', 'entregado'])
        .order('creado_en', ascending: true);
  }

  Future<void> _cargar() async {
    try {
      List<dynamic> data;
      try {
        data = await _consultar(_camposConCreador);
      } on PostgrestException catch (e) {
        // PGRST200 = la relación creado_por -> perfiles aún no existe
        if (e.code == 'PGRST200') {
          data = await _consultar(_campos);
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
        _error = 'No se pudieron cargar los pedidos';
      });
    }
  }

  void _reiniciarCobro() {
    _cobrandoId = null;
    _metodoCobro = null;
    _recibido.clear();
  }

  Future<void> _cambiarEstado(Pedido p, String estado) async {
    if (estado == 'cancelado') {
      final ok = await _confirmar('¿Seguro que quieres cancelar este pedido?');
      if (ok != true) return;
    }
    try {
      await actualizarPedido(p.id, {'estado': estado},
          siEstaEn: ['sin_entregar', 'entregado']);
      _cargar();
    } catch (e) {
      _cargar();
      if (mounted) {
        setState(() => _error =
            'No se pudo actualizar el pedido. Puede que alguien más ya lo haya cobrado o cancelado.');
      }
    }
  }

  Future<void> _cobrar(Pedido p, String metodo, {num recibido = 0}) async {
    String texto;
    if (metodo == 'efectivo') {
      final vuelto = recibido - p.total;
      texto = 'Mesa ${p.mesa} · Total ${formatoPesos(p.total)}\n'
          'Paga con ${formatoPesos(recibido)}\n'
          'Devolver: ${formatoPesos(vuelto)}\n\n¿Confirmas el pago?';
    } else {
      texto =
          '¿Confirmas el pago de la mesa ${p.mesa} por ${formatoPesos(p.total)} en $metodo?';
    }
    final ok = await _confirmar(texto);
    if (ok != true) return;

    try {
      // Se guarda cuándo y quién cobró. Solo se cobra si sigue abierto,
      // para que dos personas no cobren el mismo pedido.
      await actualizarPedido(
        p.id,
        {
          'estado': 'pagado',
          'metodo_pago': metodo,
          'pagado_en': DateTime.now().toUtc().toIso8601String(),
          'pagado_por': supabase.auth.currentUser?.id,
        },
        siEstaEn: ['sin_entregar', 'entregado'],
      );
      if (mounted) setState(_reiniciarCobro);
      _cargar();
    } catch (e) {
      _cargar();
      if (mounted) {
        setState(() => _error = (e is PostgrestException && e.code == '42501')
            ? 'No se registró el pago: el pedido ya no está abierto (quizás alguien más lo cobró).'
            : 'No se pudo registrar el pago. Revisa el internet e intenta de nuevo.');
      }
    }
  }

  Future<bool?> _confirmar(String texto) {
    return showDialog<bool>(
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
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pedidos abiertos',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (_error.isNotEmpty)
          Text(_error, style: TextStyle(color: scheme.error)),
        if (_cargando)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_pedidos.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No hay pedidos abiertos'),
          ),
        for (final p in _pedidos) _fila(p),
      ],
    );
  }

  Widget _fila(Pedido p) {
    final abierto = _expandidoId == p.id ||
        _editandoId == p.id ||
        _cobrandoId == p.id;
    final resumen = p.items
        .map((i) => '${i.cantidad} ${i.productoNombre ?? 'Producto'}')
        .join(', ');

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              if (abierto) {
                _expandidoId = null;
                _editandoId = null;
                _reiniciarCobro();
              } else {
                _expandidoId = p.id;
              }
            }),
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
                      Text(
                          _deOtroDia(p.creadoEn)
                              ? fechaHoraCorta(p.creadoEn)
                              : horaCorta(p.creadoEn),
                          style: TextStyle(
                              color: _deOtroDia(p.creadoEn)
                                  ? Theme.of(context).colorScheme.error
                                  : Colors.white70)),
                      const SizedBox(width: 10),
                      Text(formatoPesos(p.total),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Icon(abierto ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _punto(p.estado),
                      const SizedBox(width: 6),
                      Text(_etiquetas[p.estado] ?? p.estado,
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
              child: _editandoId == p.id
                  ? EditarPedido(
                      pedido: p,
                      onCerrar: () => setState(() => _editandoId = null),
                      alCambiar: _cargar,
                    )
                  : _detalle(p),
            ),
        ],
      ),
    );
  }

  Widget _detalle(Pedido p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        for (final i in p.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${i.cantidad} × ${i.productoNombre ?? 'Producto no disponible'}'
              '${i.nota != null && i.nota!.isNotEmpty ? ' — ${i.nota}' : ''}',
            ),
          ),
        const SizedBox(height: 6),
        Text(formatoPesos(p.total),
            style: const TextStyle(
                fontWeight: FontWeight.bold, fontSize: 16),
            textAlign: TextAlign.right),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (p.estado == 'sin_entregar')
              FilledButton.tonal(
                onPressed: () => _cambiarEstado(p, 'entregado'),
                child: const Text('Entregado'),
              )
            else
              FilledButton.tonal(
                onPressed: () => _cambiarEstado(p, 'sin_entregar'),
                child: const Text('Sin entregar'),
              ),
            OutlinedButton(
              onPressed: () => setState(() => _editandoId = p.id),
              child: const Text('Editar'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => _cambiarEstado(p, 'cancelado'),
              child: const Text('Cancelar'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_cobrandoId == p.id) _cobro(p) else _botonCobrar(p),
      ],
    );
  }

  Widget _botonCobrar(Pedido p) {
    return FilledButton.icon(
      onPressed: () => setState(() {
        _cobrandoId = p.id;
        _metodoCobro = null;
        _recibido.clear();
      }),
      icon: const Icon(Icons.payments),
      label: Text('Cobrar ${formatoPesos(p.total)}'),
    );
  }

  Widget _cobro(Pedido p) {
    if (_metodoCobro == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('¿Cómo pagó el cliente?'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => setState(() => _metodoCobro = 'efectivo'),
                  child: const Text('Efectivo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () => _cobrar(p, 'transferencia'),
                  child: const Text('Transferencia'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextButton(
              onPressed: () => setState(_reiniciarCobro),
              child: const Text('Volver')),
        ],
      );
    }

    // Pago en efectivo: pedir billete y mostrar vuelto
    final recibidoNum = leerMonto(_recibido.text);
    final valido = recibidoNum >= p.total;
    final vuelto = recibidoNum - p.total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pago en efectivo · Total ${formatoPesos(p.total)}'),
        const SizedBox(height: 8),
        TextField(
          controller: _recibido,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: '¿Con cuánto paga el cliente?',
            hintText: 'Ej: 50000',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final b in [5000, 10000, 20000, 50000, 100000])
              OutlinedButton(
                onPressed: () => setState(() {
                  _recibido.text = '$b';
                }),
                child: Text(formatoPesos(b)),
              ),
            OutlinedButton(
              onPressed: () => setState(() {
                _recibido.text = '${p.total.round()}';
              }),
              child: const Text('Exacto'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_recibido.text.isNotEmpty && !valido)
          Text('Falta ${formatoPesos(p.total - recibidoNum)}',
              style: TextStyle(color: Theme.of(context).colorScheme.error))
        else
          Text('Devolver: ${valido ? formatoPesos(vuelto) : '—'}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: valido
                    ? () => _cobrar(p, 'efectivo', recibido: recibidoNum)
                    : null,
                child: const Text('Confirmar pago'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => setState(() {
                _metodoCobro = null;
                _recibido.clear();
              }),
              child: const Text('Atrás'),
            ),
          ],
        ),
      ],
    );
  }

  // Pedido creado antes de hoy (quedó abierto de un día anterior)
  bool _deOtroDia(DateTime creado) {
    final ahora = DateTime.now();
    return creado.isBefore(DateTime(ahora.year, ahora.month, ahora.day));
  }

  Widget _punto(String? clave) => Container(
        width: 10,
        height: 10,
        decoration:
            BoxDecoration(shape: BoxShape.circle, color: colorEstado(clave)),
      );
}
