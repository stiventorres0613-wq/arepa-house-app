import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:arepa_house_app/caja_calculos.dart';
import 'package:arepa_house_app/models.dart';
import 'package:arepa_house_app/utils.dart';

// Pedido pagado con un solo producto, para las pruebas
Pedido _pedido(int id, String metodo, int total, DateTime cuando) => Pedido(
      id: id,
      mesa: 1,
      estado: 'pagado',
      metodoPago: metodo,
      creadoEn: cuando,
      pagadoEn: cuando,
      items: [PedidoItem(id: id, cantidad: 1, precioUnitario: total)],
    );

Gasto _gasto(int id, String metodo, int monto, DateTime cuando) => Gasto(
    id: id, concepto: 'g$id', monto: monto, metodo: metodo, creadoEn: cuando);

void main() {
  setUpAll(() => initializeDateFormatting('es_CO', null));

  group('formatoPesos', () {
    test('como se escribe en Colombia: \$12.000', () {
      expect(formatoPesos(12000), r'$12.000');
      expect(formatoPesos(0), r'$0');
      expect(formatoPesos(1250000), r'$1.250.000');
      expect(formatoPesos(-5000), r'-$5.000');
      expect(formatoPesos(4500.4), r'$4.500');
    });
  });

  group('leerMonto', () {
    test('lee el monto como lo escriben en Colombia', () {
      expect(leerMonto('50000'), 50000);
      expect(leerMonto('50.000'), 50000); // antes daba 50
      expect(leerMonto('50,000'), 50000); // antes daba error
      expect(leerMonto(r'$ 1.250.000'), 1250000);
      expect(leerMonto(' 20 000 '), 20000);
    });

    test('vacío o sin números da 0', () {
      expect(leerMonto(''), 0);
      expect(leerMonto('abc'), 0);
    });
  });

  group('calcularResumen', () {
    final dia = DateTime(2026, 12, 10);
    DateTime a(int hora, [int dia_ = 10]) => DateTime(2026, 12, dia_, hora);

    final r = calcularResumen(
      fecha: dia,
      pedidosMes: [
        _pedido(1, 'efectivo', 30000, a(12)),
        _pedido(2, 'transferencia', 20000, a(19)),
        _pedido(3, 'efectivo', 10000, a(12, 9)), // otro día del mes
      ],
      gastosMes: [
        _gasto(1, 'efectivo', 5000, a(10)), // mañana: solo al mes
        _gasto(2, 'efectivo', 8000, a(18)), // noche: al día y al mes
        _gasto(3, 'transferencia', 1000, a(20, 9)), // otro día
      ],
      aperturaEfectivo: 45500,
      aperturaTransferencia: 19200,
      horaCorte: 17,
    );

    test('el día solo cuenta sus pedidos', () {
      expect(r.pedidosDelDia.map((p) => p.id), [1, 2]);
      expect(r.ventasDiaTotal, 50000);
    });

    test('los gastos antes de la hora de corte no restan al día', () {
      expect(r.gastosDiaManana.map((g) => g.id), [1]);
      expect(r.gastosDiaNoche.map((g) => g.id), [2]);
      expect(r.gastoDiaTotal, 8000);
      expect(r.resultadoDia, 42000);
      expect(r.ventasDiaEfectivoNeto, 22000);
    });

    test('el mes suma el saldo inicial, todas las ventas y todos los gastos', () {
      expect(r.ventasMesTotal, 60000);
      expect(r.gastoMesTotal, 14000);
      expect(r.aFavorEfectivo, 45500 + 40000 - 13000);
      expect(r.aFavorTransferencia, 19200 + 20000 - 1000);
      expect(r.aFavorMesTotal, r.aFavorEfectivo + r.aFavorTransferencia);
    });
  });
}
