import 'models.dart';

// Cuentas de la caja, separadas de la pantalla para poder probarlas.

class ResumenCaja {
  // Día elegido
  final List<Pedido> pedidosDelDia;
  final List<Gasto> gastosDiaNoche; // desde la hora de corte: restan al día
  final List<Gasto> gastosDiaManana; // antes de la hora de corte: solo al mes
  final num ventasDiaEfectivo;
  final num ventasDiaTransferencia;
  final num gastoDiaEfectivo;
  final num gastoDiaTransferencia;

  // Mes elegido
  final num aperturaEfectivo;
  final num aperturaTransferencia;
  final num ventasMesEfectivo;
  final num ventasMesTransferencia;
  final num gastoMesEfectivo;
  final num gastoMesTransferencia;

  ResumenCaja({
    required this.pedidosDelDia,
    required this.gastosDiaNoche,
    required this.gastosDiaManana,
    required this.ventasDiaEfectivo,
    required this.ventasDiaTransferencia,
    required this.gastoDiaEfectivo,
    required this.gastoDiaTransferencia,
    required this.aperturaEfectivo,
    required this.aperturaTransferencia,
    required this.ventasMesEfectivo,
    required this.ventasMesTransferencia,
    required this.gastoMesEfectivo,
    required this.gastoMesTransferencia,
  });

  num get ventasDiaEfectivoNeto => ventasDiaEfectivo - gastoDiaEfectivo;
  num get ventasDiaTransferenciaNeto =>
      ventasDiaTransferencia - gastoDiaTransferencia;
  num get ventasDiaTotal => ventasDiaEfectivo + ventasDiaTransferencia;
  num get gastoDiaTotal => gastoDiaEfectivo + gastoDiaTransferencia;
  num get resultadoDia => ventasDiaTotal - gastoDiaTotal;

  num get aperturaTotal => aperturaEfectivo + aperturaTransferencia;
  num get ventasMesTotal => ventasMesEfectivo + ventasMesTransferencia;
  num get gastoMesTotal => gastoMesEfectivo + gastoMesTransferencia;
  num get aFavorEfectivo =>
      aperturaEfectivo + ventasMesEfectivo - gastoMesEfectivo;
  num get aFavorTransferencia =>
      aperturaTransferencia + ventasMesTransferencia - gastoMesTransferencia;
  num get aFavorMesTotal => aFavorEfectivo + aFavorTransferencia;
}

bool _mismoDia(DateTime d, DateTime inicio, DateTime fin) =>
    !d.isBefore(inicio) && d.isBefore(fin);

num _sumaGastos(Iterable<Gasto> gastos, String metodo) => gastos
    .where((g) => g.metodo == metodo)
    .fold<num>(0, (s, g) => s + g.monto);

ResumenCaja calcularResumen({
  required DateTime fecha,
  required List<Pedido> pedidosMes,
  required List<Gasto> gastosMes,
  required num aperturaEfectivo,
  required num aperturaTransferencia,
  required int horaCorte,
}) {
  final inicioDia = DateTime(fecha.year, fecha.month, fecha.day);
  final finDia = DateTime(fecha.year, fecha.month, fecha.day + 1);

  num diaEf = 0, diaTr = 0, mesEf = 0, mesTr = 0;
  final pedidosDelDia = <Pedido>[];
  for (final p in pedidosMes) {
    final met = p.metodoPago;
    if (met != 'efectivo' && met != 'transferencia') continue;
    final esEfectivo = met == 'efectivo';
    if (esEfectivo) {
      mesEf += p.total;
    } else {
      mesTr += p.total;
    }
    if (_mismoDia(p.fechaRef, inicioDia, finDia)) {
      if (esEfectivo) {
        diaEf += p.total;
      } else {
        diaTr += p.total;
      }
      pedidosDelDia.add(p);
    }
  }

  final gastosDelDia =
      gastosMes.where((g) => _mismoDia(g.creadoEn, inicioDia, finDia));
  final noche = gastosDelDia.where((g) => g.creadoEn.hour >= horaCorte).toList();
  final manana = gastosDelDia.where((g) => g.creadoEn.hour < horaCorte).toList();

  return ResumenCaja(
    pedidosDelDia: pedidosDelDia,
    gastosDiaNoche: noche,
    gastosDiaManana: manana,
    ventasDiaEfectivo: diaEf,
    ventasDiaTransferencia: diaTr,
    gastoDiaEfectivo: _sumaGastos(noche, 'efectivo'),
    gastoDiaTransferencia: _sumaGastos(noche, 'transferencia'),
    aperturaEfectivo: aperturaEfectivo,
    aperturaTransferencia: aperturaTransferencia,
    ventasMesEfectivo: mesEf,
    ventasMesTransferencia: mesTr,
    gastoMesEfectivo: _sumaGastos(gastosMes, 'efectivo'),
    gastoMesTransferencia: _sumaGastos(gastosMes, 'transferencia'),
  );
}
