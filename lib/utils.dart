import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Acceso corto al cliente de Supabase
SupabaseClient get supabase => Supabase.instance.client;

// ===== Dinero en pesos colombianos, sin decimales =====
final NumberFormat _pesos =
    NumberFormat.currency(locale: 'es_CO', symbol: r'$', decimalDigits: 0);

String formatoPesos(num valor) => _pesos.format(valor);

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

// Medianoche de hoy (hora local), en texto ISO UTC, para filtrar "solo hoy"
String inicioDeHoyIso() {
  final ahora = DateTime.now();
  final inicio = DateTime(ahora.year, ahora.month, ahora.day);
  return inicio.toUtc().toIso8601String();
}
