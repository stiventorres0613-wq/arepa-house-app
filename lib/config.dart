// Configuración general de la app.

// ===== Conexión con Supabase (la MISMA base de datos del app web) =====
// La llave es la pública (anon / publishable): está hecha para ir dentro
// de la app del cliente. NUNCA pongas aquí la secret ni la service_role.
const String supabaseUrl = 'https://zqgasuanybxraawczfyv.supabase.co';
const String supabaseAnonKey =
    'sb_publishable_Wb4fwMD4aLDga23lHF0wXA_DV4CgrtN';

// Número de mesas del local
const int numeroMesas = 5;

// Saldo con el que arrancó el sistema (formato año-mes).
// Existe porque el mes ya había comenzado cuando se empezó a usar la app.
// Los meses siguientes NO empiezan en 0: arrancan con lo que quedó a favor
// del mes anterior (este saldo + ventas − gastos acumulados desde este mes).
class SaldoInicial {
  static const String mes = '2026-11'; // año-mes al que aplica
  static const int efectivo = 45500;
  static const int transferencia = 19200;
}
