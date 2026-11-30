import 'package:flutter/material.dart';

// ===== Paleta Arepa House (igual al software web desplegado en Vercel) =====
const Color _negro = Color(0xFF0D0D0D);
const Color _negroSuave = Color(0xFF1F1F1F);
const Color _gris = Color(0xFF5C5C5C);
const Color _amarillo = Color(0xFFFFD400);
const Color _rojoClaro = Color(0xFFFF6B6B); // rojo legible sobre fondo oscuro
const Color _verde = Color(0xFF1E7B34);
const Color _borde = Color(0xFF333333);

ThemeData construirTema() {
  final base = ColorScheme.fromSeed(
    seedColor: _amarillo,
    brightness: Brightness.dark,
  );
  final scheme = base.copyWith(
    primary: _amarillo,
    onPrimary: _negro,
    secondary: _amarillo,
    onSecondary: _negro,
    surface: _negro,
    onSurface: Colors.white,
    error: _rojoClaro,
    onError: _negro,
    outline: _gris,
    outlineVariant: _borde,
  );

  // Texto base claro, con los títulos en amarillo (como en la web).
  final tt = ThemeData(brightness: Brightness.dark).textTheme;
  final textTheme = tt.copyWith(
    headlineMedium:
        tt.headlineMedium?.copyWith(color: _amarillo, fontWeight: FontWeight.bold),
    titleLarge:
        tt.titleLarge?.copyWith(color: _amarillo, fontWeight: FontWeight.bold),
    titleMedium:
        tt.titleMedium?.copyWith(color: _amarillo, fontWeight: FontWeight.w700),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: _negro,
    appBarTheme: const AppBarTheme(
      backgroundColor: _negro,
      foregroundColor: _amarillo,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: _amarillo,
        fontSize: 22,
        fontWeight: FontWeight.bold,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _amarillo, width: 1),
      ),
      color: _negroSuave,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _negroSuave,
      labelStyle: const TextStyle(color: Colors.white70),
      hintStyle: const TextStyle(color: _gris),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _gris),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _gris),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _amarillo, width: 2),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _amarillo,
        foregroundColor: _negro,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _amarillo,
        side: const BorderSide(color: _amarillo),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: _amarillo),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: _negroSuave,
      indicatorColor: _amarillo,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
            color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const IconThemeData(color: _negro)
            : const IconThemeData(color: Colors.white70),
      ),
    ),
    dividerTheme: const DividerThemeData(color: _borde),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
    ),
  );
}

// Colores por método de pago / estado, para los "puntitos" (igual a la web)
Color colorEstado(String? clave) {
  switch (clave) {
    case 'efectivo':
      return _verde; // verde
    case 'transferencia':
      return _amarillo; // amarillo
    case 'sin_entregar':
      return _amarillo; // amarillo
    case 'entregado':
      return _verde; // verde
    case 'pagado':
      return _verde; // verde
    default:
      return _gris;
  }
}
