import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Acceso corto al cliente de Supabase
SupabaseClient get supabase => Supabase.instance.client;

// ===== Dinero en pesos colombianos, sin decimales =====
// Como se escribe en Colombia: $10.000 (el signo adelante, punto de miles)
final NumberFormat _miles = NumberFormat.decimalPattern('es_CO');

String formatoPesos(num valor) {
  final entero = valor.round();
  final texto = '\$${_miles.format(entero.abs())}';
  return entero < 0 ? '-$texto' : texto;
}

// Lee un monto escrito por el usuario. Acepta "50000", "50.000", "50,000" o
// "$ 50.000": en pesos no se usan decimales, así que todo lo que no sea un
// dígito se ignora. Antes "50.000" se leía como 50.
int leerMonto(String texto) {
  final digitos = texto.replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(digitos) ?? 0;
}

// ===== Fechas =====
// Los tiempos de Supabase llegan en texto ISO (UTC). Hay que parsearlos
// y pasarlos a hora local antes de mostrarlos.
DateTime parseFecha(dynamic iso) => DateTime.parse(iso as String).toLocal();

// Hora corta: 03:45 p. m.
String horaCorta(DateTime d) => DateFormat('hh:mm a', 'es_CO').format(d);

// Día y hora: 20/11 03:45 p. m.
String fechaHoraCorta(DateTime d) =>
    DateFormat('dd/MM hh:mm a', 'es_CO').format(d);

// Día corto: 20/11
String diaCorto(DateTime d) => DateFormat('dd/MM', 'es_CO').format(d);

// Día largo: jueves, 20 de noviembre
String diaLargo(DateTime d) =>
    DateFormat("EEEE, d 'de' MMMM", 'es_CO').format(d);

// Mes y año: noviembre de 2026
String mesLargo(DateTime d) => DateFormat("MMMM 'de' yyyy", 'es_CO').format(d);

// Capitaliza la primera letra (para "Jueves...", "Noviembre...")
String capitalizar(String texto) =>
    texto.isEmpty ? texto : texto[0].toUpperCase() + texto.substring(1);