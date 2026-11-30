// Prueba simple de la utilidad de formato de dinero.
import 'package:flutter_test/flutter_test.dart';
import 'package:arepa_house_app/utils.dart';

void main() {
  test('formatoPesos sin decimales', () {
    final texto = formatoPesos(12000);
    expect(texto.contains('12.000'), isTrue);
  });
}
