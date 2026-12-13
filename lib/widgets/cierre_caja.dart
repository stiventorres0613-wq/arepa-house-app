import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../caja_calculos.dart';
import '../config.dart';
import '../consultas.dart';
import '../models.dart';
import '../theme.dart';
import '../utils.dart';
import 'dialogo_sacar_may.dart';
import 'tarjeta_pedido_pagado.dart';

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
  // Total que hay en May hasta el final del mes elegido (abonos − retiros)
  num _totalMay = 0;

  // Saldo con el que arranca el mes elegido (lo que quedó a favor antes)
  num _aperturaEfectivo = 0;
  num _aperturaTransferencia = 0;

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
    _espera = Timer(const Duration(milliseconds: 500), _cargar);
  }

  // Límites del mes de la fecha elegida
  DateTime get _inicioMes => DateTime(_fecha.year, _fecha.month, 1);
  DateTime get _finMes => DateTime(_fecha.year, _fecha.month + 1, 1);
  String get _inicioMesIso => _inicioMes.toUtc().toIso8601String();
  String get _finMesIso => _finMes.toUtc().toIso8601String();

  bool get _esMesActual {
    final ahora = DateTime.now();
    return _fecha.year == ahora.year && _fecha.month == ahora.month;
  }

  Future<void> _cargar() async {
    String msg = '';

    // ===== Ventas (pedidos pagados) del mes =====
    try {
      _pedidosMes = await traerPedidosPagados(_inicioMes, _finMes);
    } catch (_) {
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
      _gastos = g.map((e) => Gasto.fromMap(Map<String, dynamic>.from(e))).toList();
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

    // ===== May: movimientos del mes y total acumulado =====
    try {
      final a = await supabase
          .from('ahorros')
          .select('id, monto, creado_en')
          .gte('creado_en', _inicioMesIso)
          .lt('creado_en', _finMesIso)
          .order('creado_en', ascending: false);
      _faltaTablaAhorros = false;
      _ahorros =
          a.map((e) => Ahorro.fromMap(Map<String, dynamic>.from(e))).toList();
      final todos = await _traerTodo(() => supabase
          .from('ahorros')
          .select('id, monto')
          .lt('creado_en', _finMesIso)
          .order('id', ascending: true));
      _totalMay = todos.fold<num>(
          0, (s, e) => s + (e['monto'] as num? ?? 0));
    } on PostgrestException catch (e) {
      if (e.code == '42P01') {
        _faltaTablaAhorros = true;
        _ahorros = [];
      } else {
        msg = msg.isEmpty ? 'No se pudieron cargar los movimientos de May' : msg;
      }
    } catch (_) {
      msg = msg.isEmpty ? 'No se pudieron cargar los movimientos de May' : msg;
    }

    // ===== Saldo con el que arranca el mes (arrastre de meses anteriores) =====
    try {
      await _calcularApertura();
    } catch (_) {
      msg = msg.isEmpty ? 'No se pudo calcular el saldo del mes anterior' : msg;
    }

    if (!mounted) return;
    setState(() {
      _error = msg;
      _cargando = false;
    });
  }

  // Trae todas las filas de una consulta, de 1000 en 1000 (límite de Supabase).
  Future<List<Map<String, dynamic>>> _traerTodo(
      PostgrestTransformBuilder<List<Map<String, dynamic>>> Function()
          consulta) async {
    const lote = 1000;
    final todo = <Map<String, dynamic>>[];
    var desde = 0;
    while (true) {
      final filas = await consulta().range(desde, desde + lote - 1);
      todo.addAll(filas);
      if (filas.length < lote) break;
      desde += lote;
    }
    return todo;
  }

  // El mes elegido arranca con: SaldoInicial + ventas − gastos de todos los
  // meses desde que se empezó a usar el sistema hasta el mes anterior.
  Future<void> _calcularApertura() async {
    final partes = SaldoInicial.mes.split('-');
    final inicioSistema =
        DateTime(int.parse(partes[0]), int.parse(partes[1]), 1);

    if (_inicioMes.isBefore(inicioSistema)) {
      _aperturaEfectivo = 0;
      _aperturaTransferencia = 0;
      return;
    }

    num efectivo = SaldoInicial.efectivo;
    num transferencia = SaldoInicial.transferencia;

    if (_inicioMes.isAfter(inicioSistema)) {
      final t = await _totalesEntre(inicioSistema, _inicioMes);
      efectivo += t.ventasEfectivo - t.gastosEfectivo;
      transferencia += t.ventasTransferencia - t.gastosTransferencia;
    }

    _aperturaEfectivo = efectivo;
    _aperturaTransferencia = transferencia;
  }

  // Suma ventas y gastos entre dos fechas. Lo ideal es que la suma la haga
  // Supabase (función resumen_caja): llega un solo renglón. Si esa función
  // aún no existe, se descargan los pedidos y se suman aquí, como antes.
  Future<_Totales> _totalesEntre(DateTime desde, DateTime hasta) async {
    try {
      final r = await supabase.rpc('resumen_caja', params: {
        'p_desde': desde.toUtc().toIso8601String(),
        'p_hasta': hasta.toUtc().toIso8601String(),
      });
      final fila = Map<String, dynamic>.from((r as List).first as Map);
      num n(String k) => (fila[k] as num?) ?? 0;
      return _Totales(n('ventas_efectivo'), n('ventas_transferencia'),
          n('gastos_efectivo'), n('gastos_transferencia'));
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow; // PGRST202 = la función no existe
    }

    num vEf = 0, vTr = 0, gEf = 0, gTr = 0;
    final ventas = await _traerTodo(() => consultaPagados(
        'id, metodo_pago, creado_en, pedido_items ( id, cantidad, precio_unitario )',
        desde,
        hasta));
    for (final v in ventas) {
      final p = Pedido.fromMap(v);
      if (p.metodoPago == 'efectivo') vEf += p.total;
      if (p.metodoPago == 'transferencia') vTr += p.total;
    }
    try {
      final gastos = await _traerTodo(() => supabase
          .from('gastos')
          .select('id, metodo, monto')
          .gte('creado_en', desde.toUtc().toIso8601String())
          .lt('creado_en', hasta.toUtc().toIso8601String())
          .order('id', ascending: true));
      for (final g in gastos) {
        final monto = (g['monto'] as num?) ?? 0;
        if (g['metodo'] == 'efectivo') gEf += monto;
        if (g['metodo'] == 'transferencia') gTr += monto;
      }
    } on PostgrestException catch (e) {
      if (e.code != '42P01') rethrow; // sin tabla de gastos = sin gastos
    }
    return _Totales(vEf, vTr, gEf, gTr);
  }

  String _explicarError(Object e, String accion) {
    if (e is PostgrestException) {
      if (e.code == '42P01') {
        return 'Falta crear una tabla en Supabase (ver nota al final).';
      }
      if (e.code == '42501' ||
          RegExp('row-level security|policy|permission', caseSensitive: false)
              .hasMatch(e.message)) {
        return 'La base de datos no permite hacer esto con este usuario. Falta habilitar el permiso en Supabase.';
      }
      return '$accion. Detalle: ${e.message} (código ${e.code})';
    }
    return accion;
  }

  void _limpiarAvisos() => setState(() {
        _error = '';
        _mensaje = '';
      });

  Future<bool> _confirmar(String texto, String boton) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(texto),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(boton)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _agregarGasto() async {
    _limpiarAvisos();
    final valor = leerMonto(_monto.text);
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
        'monto': valor,
        'metodo': _metodoGasto,
      });
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _mensaje = 'Gasto de ${formatoPesos(valor)} registrado';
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

  Future<void> _borrarGasto(Gasto g) async {
    _limpiarAvisos();
    final ok = await _confirmar(
        '¿Borrar el gasto "${g.concepto}" de ${formatoPesos(g.monto)}?',
        'Borrar');
    if (!ok) return;
    try {
      await borrarFila('gastos', g.id);
      if (!mounted) return;
      setState(() {
        _gastoExpandidoId = null;
        _mensaje = 'Gasto "${g.concepto}" borrado';
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _explicarError(e, 'No se pudo borrar el gasto'));
    }
  }

  Future<void> _agregarAhorro() async {
    _limpiarAvisos();
    final valor = leerMonto(_montoAhorro.text);
    if (valor <= 0) {
      return setState(() => _error = 'Escribe un monto válido para May');
    }
    setState(() => _guardandoAhorro = true);
    try {
      await supabase.from('ahorros').insert({'monto': valor});
      if (!mounted) return;
      setState(() {
        _guardandoAhorro = false;
        _mensaje = 'Se guardaron ${formatoPesos(valor)} en May';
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

  Future<void> _sacarDeMay() async {
    _limpiarAvisos();
    final valor = await showDialog<int>(
      context: context,
      builder: (_) => DialogoSacarMay(disponible: _totalMay),
    );
    if (valor == null || !mounted) return;
    setState(() => _guardandoAhorro = true);
    try {
      // Un retiro se guarda como un movimiento negativo en "ahorros"
      final fila = await supabase
          .from('ahorros')
          .insert({'monto': -valor})
          .select('id, monto, creado_en')
          .single();
      if (!mounted) return;
      // Se resta del saldo de May en el momento, sin esperar a recargar
      setState(() {
        _guardandoAhorro = false;
        _totalMay -= valor;
        _ahorros.insert(0, Ahorro.fromMap(fila));
        _mensaje =
            'Se sacaron ${formatoPesos(valor)} de May. Quedan ${formatoPesos(_totalMay)}';
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guardandoAhorro = false;
        _error = (e is PostgrestException && e.code == '23514')
            ? 'La tabla "ahorros" en Supabase no acepta montos negativos. Hay que quitar esa restricción para poder sacar dinero.'
            : _explicarError(e, 'No se pudo sacar el dinero de May');
      });
    }
  }

  Future<void> _borrarAhorro(Ahorro a) async {
    _limpiarAvisos();
    final que = a.monto < 0
        ? 'el retiro de ${formatoPesos(-a.monto)}'
        : 'el abono de ${formatoPesos(a.monto)}';
    final ok = await _confirmar(
        '¿Borrar $que del ${DateFormat('dd/MM/yyyy').format(a.creadoEn)} en May?',
        'Borrar');
    if (!ok) return;
    try {
      await borrarFila('ahorros', a.id);
      if (!mounted) return;
      setState(() => _mensaje = 'Movimiento de May borrado');
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _explicarError(e, 'No se pudo borrar el movimiento'));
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
    final r = calcularResumen(
      fecha: _fecha,
      pedidosMes: _pedidosMes,
      gastosMes: _gastos,
      aperturaEfectivo: _aperturaEfectivo,
      aperturaTransferencia: _aperturaTransferencia,
      horaCorte: horaCorteGastos,
    );

    final ahora = DateTime.now();
    final esHoy = _fecha.year == ahora.year &&
        _fecha.month == ahora.month &&
        _fecha.day == ahora.day;
    final esMesActual = _esMesActual;
    final ahorroMesTotal = _ahorros.fold<num>(0, (s, a) => s + a.monto);
    final tituloDia = esHoy ? 'Hoy' : capitalizar(diaLargo(_fecha));
    final nombreMes = capitalizar(mesLargo(_fecha));
    final horaCorte = horaCorta(DateTime(2000, 1, 1, horaCorteGastos));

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
            Text(tituloDia, style: Theme.of(context).textTheme.titleMedium),
            _filaResumen('Ventas en efectivo',
                formatoPesos(r.ventasDiaEfectivoNeto),
                negativo: r.ventasDiaEfectivoNeto < 0),
            _filaResumen('Ventas en transferencia',
                formatoPesos(r.ventasDiaTransferenciaNeto),
                negativo: r.ventasDiaTransferenciaNeto < 0),
            _filaResumen('Ventas del día', formatoPesos(r.ventasDiaTotal)),
            _filaResumen('Gastos del día', '− ${formatoPesos(r.gastoDiaTotal)}'),
            const Divider(),
            _filaResumen('Resultado del día', formatoPesos(r.resultadoDia),
                negritas: true, negativo: r.resultadoDia < 0),
            if (r.resultadoDia < 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Ese día no se vendió lo suficiente para cubrir los gastos. La diferencia se descuenta del dinero del mes.',
                  style: TextStyle(fontSize: 12, color: scheme.outline),
                ),
              ),
          ]),

          const SizedBox(height: 16),
          Text('Pedidos del día (${r.pedidosDelDia.length})',
              style: Theme.of(context).textTheme.titleMedium),
          if (r.pedidosDelDia.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('No hubo pedidos pagados ese día'),
            ),
          for (final p in r.pedidosDelDia)
            TarjetaPedidoPagado(
              pedido: p,
              abierto: _expandidoId == p.id,
              onTap: () => setState(
                  () => _expandidoId = _expandidoId == p.id ? null : p.id),
            ),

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
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                  labelText: 'Monto', hintText: 'Ej: 50000'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _metodoGasto,
              decoration:
                  const InputDecoration(labelText: '¿De dónde sale el dinero?'),
              items: [
                for (final m in metodosPago.entries)
                  DropdownMenuItem(value: m.key, child: Text(m.value)),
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

          // ===== Gastos del día (desde la hora de corte) =====
          Text('Gastos del día (${r.gastosDiaNoche.length})',
              style: Theme.of(context).textTheme.titleMedium),
          if (!_faltaTabla && r.gastosDiaNoche.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('No hubo gastos de la tarde/noche ese día'),
            ),
          for (final g in r.gastosDiaNoche) _filaGasto(g, esMesActual),

          // ===== Gastos de la mañana (van a generales) =====
          if (r.gastosDiaManana.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Gastos de la mañana → generales (${r.gastosDiaManana.length})',
                style: Theme.of(context).textTheme.titleMedium),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Text(
                'Registrados antes de las $horaCorte. Se descuentan del mes, no del resultado del día.',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ),
            for (final g in r.gastosDiaManana) _filaGasto(g, esMesActual),
          ],

          const SizedBox(height: 16),

          // ===== Resumen del mes =====
          _bloque([
            Text('Resumen de $nombreMes',
                style: Theme.of(context).textTheme.titleMedium),
            if (r.aperturaTotal != 0)
              _filaResumen('Saldo con el que inició el mes',
                  formatoPesos(r.aperturaTotal),
                  negativo: r.aperturaTotal < 0),
            _filaResumen('Ventas del mes', formatoPesos(r.ventasMesTotal)),
            _filaResumen('Gastos del mes', '− ${formatoPesos(r.gastoMesTotal)}'),
            _filaResumen('A favor en efectivo', formatoPesos(r.aFavorEfectivo),
                negativo: r.aFavorEfectivo < 0),
            _filaResumen(
                'A favor en transferencia', formatoPesos(r.aFavorTransferencia),
                negativo: r.aFavorTransferencia < 0),
            const Divider(),
            _filaResumen('Dinero a favor del mes', formatoPesos(r.aFavorMesTotal),
                negritas: true, negativo: r.aFavorMesTotal < 0),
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
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                    labelText: 'Poner dinero (efectivo)',
                    hintText: 'Ej: 20000'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _guardandoAhorro ? null : _agregarAhorro,
                      child: Text(
                          _guardandoAhorro ? 'Guardando...' : 'Poner dinero'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _guardandoAhorro || _totalMay <= 0
                          ? null
                          : _sacarDeMay,
                      child: const Text('Sacar'),
                    ),
                  ),
                ],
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
                child: Text('No hay movimientos este mes',
                    style: TextStyle(color: scheme.outline)),
              ),
            for (final a in _ahorros) _filaAhorro(a, esMesActual),
            const Divider(),
            _filaResumen('Movimiento de $nombreMes', formatoPesos(ahorroMesTotal),
                negativo: ahorroMesTotal < 0),
            _filaResumen('Total en May', formatoPesos(_totalMay),
                negritas: true, negativo: _totalMay < 0),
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

  Widget _filaAhorro(Ahorro a, bool editable) {
    final fecha = DateFormat('dd/MM/yyyy').format(a.creadoEn);
    final fila = a.monto < 0
        ? _filaResumen('$fecha · Sacado', '− ${formatoPesos(-a.monto)}',
            negativo: true)
        : _filaResumen(fecha, formatoPesos(a.monto));
    if (!editable) return fila;
    return Row(
      children: [
        Expanded(child: fila),
        IconButton(
          tooltip: 'Borrar movimiento',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_outline, size: 18),
          onPressed: _guardandoAhorro ? null : () => _borrarAhorro(a),
        ),
      ],
    );
  }

  Widget _filaGasto(Gasto g, bool editable) {
    final abierto = _gastoExpandidoId == g.id;
    final metodo = metodosPago[g.metodo] ?? g.metodo;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () =>
                setState(() => _gastoExpandidoId = abierto ? null : g.id),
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
                      Text(metodo, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${capitalizar(diaLargo(g.creadoEn))} · ${horaCorta(g.creadoEn)} · $metodo',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ),
                  if (editable)
                    TextButton.icon(
                      onPressed: () => _borrarGasto(g),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Borrar'),
                      style: TextButton.styleFrom(
                          foregroundColor:
                              Theme.of(context).colorScheme.error),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Totales {
  final num ventasEfectivo;
  final num ventasTransferencia;
  final num gastosEfectivo;
  final num gastosTransferencia;
  _Totales(this.ventasEfectivo, this.ventasTransferencia, this.gastosEfectivo,
      this.gastosTransferencia);
}
