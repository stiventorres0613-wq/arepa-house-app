import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth.dart';
import 'config.dart';
import 'pages/login_page.dart';
import 'pages/mesero_page.dart';
import 'pages/admin_page.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Datos de idioma para fechas en español (Colombia)
  await initializeDateFormatting('es_CO', null);

  await Supabase.initialize(
    url: supabaseUrl,
    // La llave es la "publishable" (sb_publishable_...), pensada para el cliente
    publishableKey: supabaseAnonKey,
  );

  runApp(const ArepaApp());
}

class ArepaApp extends StatelessWidget {
  const ArepaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Arepa House',
      debugShowCheckedModeBanner: false,
      theme: construirTema(),
      locale: const Locale('es'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es'), Locale('en')],
      home: const Raiz(),
    );
  }
}

// Decide qué pantalla mostrar según la sesión y el rol
class Raiz extends StatelessWidget {
  const Raiz({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        if (auth.cargando) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (auth.perfil == null) {
          return const LoginPage();
        }
        return auth.perfil!.rol == 'admin'
            ? const AdminPage()
            : const MeseroPage();
      },
    );
  }
}
