import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config.dart';
import '../models.dart';
import '../theme.dart';
import '../utils.dart';

const _metodos = {'efectivo': 'Efectivo', 'transferencia': 'Transferencia'};

class CierreCaja extends StatefulWidget {
  const CierreCaja({super.key});

  @override
  State<CierreCaja> createState() => _CierreCajaState();
}

class _CierreCajaState extends State<CierreCaja> {
  DateTime _fecha = DateTime.now();

  List<Pedido> _pedidosMes = [];
  List<Gasto> _gastos = [];
  List<Ahorro> _ahorros = [];

  bool _faltaTabla = false;
  bool _faltaTablaAhorros = false;
  String _error = '';
  String _mensaje = '';
  bool _cargando = true;

  int? _expandidoId;
  int? _gastoExpandidoId;

  // Formulario de gasto
  final _concepto = TextEditingController();
  final _monto = TextEditingController();
  String _metodoGasto = 'efectivo';
  bool _guardando = false;

  // Formulario de May
  final _montoAhorro = TextEditingController();
  bool _guardandoAhorro = false;

  RealtimeChannel? _canal;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _cargar();
    _canal = supabase
        .channel('caja-en-vivo-${DateTime.now().millisecondsSinceEpoch}')
      ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pedidos',
          callback: (_) => _recargarPronto())
      ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'gastos',
          callback: (_) => _recargarPronto())
      ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'ahorros',
          callback: (_) => _recargarPronto())
      ..subscribe();
  }

  @override
  void dispose() {
    _espera?.cancel();
    if (_canal != null) supabase.removeChannel(_canal!);
    _concepto.dispose();
    _monto.dispose();
    _montoAhorro.dispose();
    super.dispose();
  }

  void _recargarPronto() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), _cargar);
  }

  // Límites del mes de la fecha elegida
  DateTime get _inicioMes => DateTime(_fecha.year, _fecha.month, 1);
  DateTime get _finMes => DateTime(_fecha.year, _fecha.month + 1, 1);
  String get _inicioMesIso => _inicioMes.toUtc().toIso8601String();
  String get _finMesIso => _finMes.toUtc().toIso8601String();

  Future<List<dynamic>> _traerVentas(bool conPagado, bool conCobrador) {
    final cobrador =
        conCobrador ? ', cobrador:perfiles!pagado_por ( nombre )' : '';
    final pagado = conPagado ? ', pagado_en' : '';
    // Filtramos por creado_en (siempre tiene valor). pagado_en no se guarda al
    // cobrar, así que filtrar por esa columna daría 0 ventas.
    return supabase
        .from('pedidos')
        .select(
            'id, mesa, metodo_pago, creado_en$pagado$cobrador, pedido_items ( id, cantidad, nota, precio_unitario, productos ( nombre ) )')
        .eq('estado', 'pagado')
        .gte('creado_en', _inicioMesIso)
        .lt('creado_en', _finMesIso)
        .order('creado_en', ascending: true);
  }

  Future<void> _cargar() async {
    String msg = '';

    // ===== Ventas (pedidos pagados) del mes =====
    bool conPagado = true;
    bool conCobrador = true;
    try {
      List<dynamic> pedidos;
      try {
        pedidos = await _traerVentas(conPagado, conCobrador);
      } on PostgrestException catch (e) {
        if (e.code == 'PGRST200') {
          conCobrador = false;
          try {
            pedidos = await _traerVentas(conPagado, conCobrador);
          } on PostgrestException catch (e2) {
            if (e2.code == '42703' || e2.message.contains('pagado_en')) {
              conPagado = false;
              pedidos = await _traerVentas(conPagado, conCobrador);
            } else {
              rethrow;
            }
          }
        } else if (e.code == '42703' || e.message.contains('pagado_en')) {
          conPagado = false;
          pedidos = await _traerVentas(conPagado, conCobrador);
        } else {
          rethrow;
        }
      }
      _pedidosMes = pedidos
          .map((e) => Pedido.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      msg = 'No se pudieron cargar las ventas';
      _pedidosMes = [];
    }

    // ===== Gastos del mes =====
    try {
      final g = await supabase
          .from('gastos')
          .select('id, concepto, monto, metodo, creado_en')
          .gte('creado_en', _inicioMesIso)
          .lt('creado_en', _finMesIso)
          .order('creado_en', ascending: false);
      _faltaTabla = false;
      _gastos =
          (g as List).map((e) => Gasto.fromMap(Map<String, dynamic>.from(e))).toList();
    } on PostgrestException catch (e) {
      if (e.code == '42P01') {
        _faltaTabla = true;
        _gastos = [];
      } else {
        msg = msg.isEmpty ? 'No se pudieron cargar los gastos' : msg;
      }
    } catch (_) {
      msg = msg.isEmpty ? 'No se pudieron cargar los gastos' : msg;
    }

    // ===== Ahorros (May) del mes =====
    try {
      final a = await supabase
          .from('ahorros')
          .select('id, monto, creado_en')
          .gte('creado_en', _inicioMesIso)
          .lt('creado_en', _finMesIso)
          .order('creado_en', ascending: false);
      _faltaTablaAhorros = false;
      _ahorros =
          (a as List).map((e) => Ahorro.fromMap(Map<String, dynamic>.from(e))).toList();
    } on PostgrestException catch (e) {
      if (e.code == '42P01') {
        _faltaTablaAhorros = true;
        _ahorros = [];
      } else {
        msg = msg.isEmpty ? 'No se pudieron cargar los abonos de May' : msg;
      }
    } catch (_) {
      msg = msg.isEmpty ? 'No se pudieron cargar los abonos de May' : msg;
    }

    if (!mounted) return;
    setState(() {
      _error = msg;
      _cargando = false;
    });
  }

  String _explicarError(Object e, String accion) {
    if (e is PostgrestException) {
      if (e.code == '42P01') {
        return 'Falta crear una tabla en Supabase (ver nota al final).';
      }
      if (e.code == '42501' ||
          RegExp('row-level security|policy|permission', caseSensitive: false)
              .hasMatch(e.message)) {
        return 'La base de datos no permite guardar con este usuario. Falta habilitar el permiso en Supabase.';
      }
      return '$accion. Detalle: ${e.message} (código ${e.code})';
    }
    return accion;
  }

  Future<void> _agregarGasto() async {
    setState(() {
      _error = '';
      _mensaje = '';
    });
    final valor = num.tryParse(_monto.text) ?? 0;
    if (_concepto.text.trim().isEmpty) {
      return setState(() => _error = 'Escribe en qué fue el gasto');
    }
    if (valor <= 0) {
      return setState(() => _error = 'Escribe un monto válido');
    }
    setState(() => _guardando = true);
    try {
      await supabase.from('gastos').insert({
        'concepto': _concepto.text.trim(),
        'monto': valor.round(),
        'metodo': _metodoGasto,
      });
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _mensaje = 'Gasto registrado';
        _concepto.clear();
        _monto.clear();
        _metodoGasto = 'efectivo';
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = _explicarError(e, 'No se pudo guardar el gasto');
      });
    }
  }

  Future<void> _agregarAhorro() async {
    setState(() {
      _error = '';
      _mensaje = '';
    });
    final valor = num.tryParse(_montoAhorro.text) ?? 0;
    if (valor <= 0) {
      return setState(() => _error = 'Escribe un monto válido para May');
    }
    setState(() => _guardandoAhorro = true);
    try {
      await supabase.from('ahorros').insert({'monto': valor.round()});
      if (!mounted) return;
      setState(() {
        _guardandoAhorro = false;
        _mensaje = 'Dinero guardado en May';
        _montoAhorro.clear();
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guardandoAhorro = false;
        _error = _explicarError(e, 'No se pudo guardar el dinero en May');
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
        _gastoExpandidoId = null;
        _cargando = true;
      });
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // ===== Cuentas =====
    final inicioDiaSel = DateTime(_fecha.year, _fecha.month, _fecha.day);
    final finDiaSel = inicioDiaSel.add(const Duration(days: 1));
    final ahora = DateTime.now();
    final esHoy = inicioDiaSel ==
        DateTime(ahora.year, ahora.month, ahora.day);
    final esMesActual =
        _fecha.year == ahora.year && _fecha.month == ahora.month;

    num ventasDiaEfectivo = 0, ventasDiaTransferencia = 0;
    num ventasMesEfectivo = 0, ventasMesTransferencia = 0;
    final pedidosDelDia = <Pedido>[];

    for (final p in _pedidosMes) {
      final met = p.metodoPago;
      if (met != 'efectivo' && met != 'transferencia') continue;
      final total = p.total;
      if (met == 'efectivo') {
        ventasMesEfectivo += total;
      } else {
        ventasMesTransferencia += total;
      }
      final cuando = p.fechaRef;
      if (!cuando.isBefore(inicioDiaSel) && cuando.isBefore(finDiaSel)) {
        if (met == 'efectivo') {
          ventasDiaEfectivo += total;
        } else {
          ventasDiaTransferencia += total;
        }
        pedidosDelDia.add(p);
      }
    }

    final gastosDelDia = _gastos.where((g) {
      final c = g.creadoEn;
      return !c.isBefore(inicioDiaSel) && c.isBefore(finDiaSel);
    }).toList();

    // Corte a las 5pm (17:00, hora local). Los gastos registrados antes de las
    // 5pm se descuentan solo de las ventas generales del mes, NO del resultado
    // del día. Los de las 5pm en adelante sí se restan al día. El resumen del
    // mes sigue restando todos los gastos por igual.
    final gastosDiaNoche =
        gastosDelDia.where((g) => g.creadoEn.hour >= 17).toList();
    final gastosDiaManana =
        gastosDelDia.where((g) => g.creadoEn.hour < 17).toList();

    final gastoDiaTotal = gastosDiaNoche.fold<num>(0, (s, g) => s + g.monto);
    final gastoDiaEfectivo = gastosDiaNoche
        .where((g) => g.metodo == 'efectivo')
        .fold<num>(0, (s, g) => s + g.monto);
    final gastoDiaTransferencia = gastosDiaNoche
        .where((g) => g.metodo == 'transferencia')
        .fold<num>(0, (s, g) => s + g.monto);

    final ventasDiaEfectivoNeto = ventasDiaEfectivo - gastoDiaEfectivo;
    final ventasDiaTransferenciaNeto =
        ventasDiaTransferencia - gastoDiaTransferencia;

    final gastoMesEfectivo = _gastos
        .where((g) => g.metodo == 'efectivo')
        .fold<num>(0, (s, g) => s + g.monto);
    final gastoMesTransferencia = _gastos
        .where((g) => g.metodo == 'transferencia')
        .fold<num>(0, (s, g) => s + g.monto);
    final gastoMesTotal = gastoMesEfectivo + gastoMesTransferencia;

    final ventasDiaTotal = ventasDiaEfectivo + ventasDiaTransferencia;
    final resultadoDia = ventasDiaTotal - gastoDiaTotal;

    final mesSel =
        '${_fecha.year}-${_fecha.month.toString().padLeft(2, '0')}';
    final aplicaSaldo = mesSel == SaldoInicial.mes;
    final aperturaEfectivo = aplicaSaldo ? SaldoInicial.efectivo : 0;
    final aperturaTransferencia = aplicaSaldo ? SaldoInicial.transferencia : 0;
    final aperturaTotal = aperturaEfectivo + aperturaTransferencia;

    final ventasMesTotal = ventasMesEfectivo + ventasMesTransferencia;
    final aFavorEfectivo =
        aperturaEfectivo + ventasMesEfectivo - gastoMesEfectivo;
    final aFavorTransferencia =
        aperturaTransferencia + ventasMesTransferencia - gastoMesTransferencia;
    final aFavorMesTotal = aFavorEfectivo + aFavorTransferencia;

    final ahorroMesTotal = _ahorros.fold<num>(0, (s, a) => s + a.monto);

    final tituloDia = esHoy ? 'Hoy' : capitalizar(diaLargo(_fecha));
    final nombreMes = capitalizar(mesLargo(_fecha));

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Caja', style: Theme.of(context).textTheme.titleLarge),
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

          if (_error.isNotEmpty)
            Text(_error, style: TextStyle(color: scheme.error)),
          if (_mensaje.isNotEmpty)
            Text(_mensaje,
                style: const TextStyle(
                    color: Color(0xFF2E7D32), fontWeight: FontWeight.w600)),
          if (_cargando)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator())),

          // ===== Resumen del día =====
          _bloque([
            Text(tituloDia,
                style: Theme.of(context).textTheme.titleMedium),
            _filaResumen('Ventas en efectivo',
                formatoPesos(ventasDiaEfectivoNeto),
                negativo: ventasDiaEfectivoNeto < 0),
            _filaResumen('Ventas en transferencia',
                formatoPesos(ventasDiaTransferenciaNeto),
                negativo: ventasDiaTransferenciaNeto < 0),
            _filaResumen('Ventas del día', formatoPesos(ventasDiaTotal)),
            _filaResumen('Gastos del día', '− ${formatoPesos(gastoDiaTotal)}'),
            const Divider(),
            _filaResumen('Resultado del día', formatoPesos(resultadoDia),
                negritas: true, negativo: resultadoDia < 0),
            if (resultadoDia < 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Ese día no se vendió lo suficiente para cubrir los gastos. La diferencia se descuenta del dinero del mes.',
                  style: TextStyle(fontSize: 12, color: scheme.outline),
                ),
              ),
          ]),

          const SizedBox(height: 16),
          Text('Pedidos del día (${pedidosDelDia.length})',
              style: Theme.of(context).textTheme.titleMedium),
          if (pedidosDelDia.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('No hubo pedidos pagados ese día'),
            ),
          for (final p in pedidosDelDia) _filaPedido(p),

          const SizedBox(height: 16),

          // ===== Registrar gasto (solo mes actual) =====
          if (esMesActual) ...[
            Text('Registrar gasto',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _concepto,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'En qué fue el gasto',
                hintText: 'Ej: Sueldo trabajadores',
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _monto,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Monto', hintText: 'Ej: 50000'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _metodoGasto,
              decoration:
                  const InputDecoration(labelText: '¿De dónde sale el dinero?'),
              items: const [
                DropdownMenuItem(value: 'efectivo', child: Text('Efectivo')),
                DropdownMenuItem(
                    value: 'transferencia', child: Text('Transferencia')),
              ],
              onChanged: (v) => setState(() => _metodoGasto = v ?? 'efectivo'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _guardando ? null : _agregarGasto,
              child: Text(_guardando ? 'Guardando...' : 'Registrar gasto'),
            ),
          ] else
            Text('Estás viendo un mes anterior (solo lectura).',
                style: TextStyle(color: scheme.outline)),

          if (_faltaTabla)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Para registrar gastos primero hay que crear la tabla "gastos" en Supabase.',
                style: TextStyle(color: scheme.error),
              ),
            ),

          const SizedBox(height: 16),

          // ===== Gastos del día (desde las 5pm) =====
          Text('Gastos del día (${gastosDiaNoche.length})',
              style: Theme.of(context).textTheme.titleMedium),
          if (!_faltaTabla && gastosDiaNoche.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('No hubo gastos de la tarde/noche ese día'),
            ),
          for (final g in gastosDiaNoche) _filaGasto(g),

          // ===== Gastos de la mañana (van a generales) =====
          if (gastosDiaManana.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Gastos de la mañana → generales (${gastosDiaManana.length})',
                style: Theme.of(context).textTheme.titleMedium),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Text(
                'Registrados antes de las 5pm. Se descuentan del mes, no del resultado del día.',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ),
            for (final g in gastosDiaManana) _filaGasto(g),
          ],

          const SizedBox(height: 16),

          // ===== Resumen del mes =====
          _bloque([
            Text('Resumen de $nombreMes',
                style: Theme.of(context).textTheme.titleMedium),
            if (aperturaTotal > 0)
              _filaResumen('Saldo con el que inició el mes',
                  formatoPesos(aperturaTotal)),
            _filaResumen('Ventas del mes', formatoPesos(ventasMesTotal)),
            _filaResumen('Gastos del mes', '− ${formatoPesos(gastoMesTotal)}'),
            _filaResumen('A favor en efectivo', formatoPesos(aFavorEfectivo),
                negativo: aFavorEfectivo < 0),
            _filaResumen(
                'A favor en transferencia', formatoPesos(aFavorTransferencia),
                negativo: aFavorTransferencia < 0),
            const Divider(),
            _filaResumen('Dinero a favor del mes', formatoPesos(aFavorMesTotal),
                negritas: true, negativo: aFavorMesTotal < 0),
          ]),

          const SizedBox(height: 16),

          // ===== May =====
          _bloque([
            Text('May', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            if (esMesActual) ...[
              TextField(
                controller: _montoAhorro,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Poner dinero (efectivo)',
                    hintText: 'Ej: 20000'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _guardandoAhorro ? null : _agregarAhorro,
                child: Text(_guardandoAhorro ? 'Guardando...' : 'Poner dinero'),
              ),
            ] else
              Text('Estás viendo un mes anterior (solo lectura).',
                  style: TextStyle(color: scheme.outline)),
            if (_faltaTablaAhorros)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Para usar May primero hay que crear la tabla "ahorros" en Supabase.',
                  style: TextStyle(color: scheme.error),
                ),
              ),
            if (!_faltaTablaAhorros && _ahorros.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('No hay abonos este mes',
                    style: TextStyle(color: scheme.outline)),
              ),
            for (final a in _ahorros)
              _filaResumen(
                  DateFormat('dd/MM/yyyy').format(a.creadoEn),
                  formatoPesos(a.monto)),
            const Divider(),
            _filaResumen('Guardado en $nombreMes', formatoPesos(ahorroMesTotal),
                negritas: true),
          ]),
        ],
      ),
    );
  }

  Widget _bloque(List<Widget> hijos) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: hijos,
        ),
      ),
    );
  }

  Widget _filaResumen(String etiqueta, String valor,
      {bool negritas = false, bool negativo = false}) {
    final estilo = TextStyle(
      fontWeight: negritas ? FontWeight.bold : FontWeight.normal,
      color: negativo ? Theme.of(context).colorScheme.error : null,
      fontSize: negritas ? 16 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(etiqueta, style: estilo)),
          Text(valor, style: estilo),
        ],
      ),
    );
  }

  Widget _filaPedido(Pedido p) {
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
                      Text(horaCorta(p.fechaRef),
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
                    'Pedido #${p.id} · ${horaCorta(p.fechaRef)}'
                    '${p.cobradorNombre != null ? ' · Cobró: ${p.cobradorNombre}' : ''}',
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white70),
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

  Widget _filaGasto(Gasto g) {
    final abierto = _gastoExpandidoId == g.id;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(
                () => _gastoExpandidoId = abierto ? null : g.id),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(g.concepto,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(diaCorto(g.creadoEn),
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white70)),
                      const SizedBox(width: 8),
                      Text('− ${formatoPesos(g.monto)}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.error)),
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
                            color: colorEstado(g.metodo)),
                      ),
                      const SizedBox(width: 6),
                      Text(_metodos[g.metodo] ?? g.metodo,
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${capitalizar(diaLargo(g.creadoEn))} · ${_metodos[g.metodo] ?? g.metodo}',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
