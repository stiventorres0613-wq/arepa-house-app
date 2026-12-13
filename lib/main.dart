import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// Sirve para saber si la app corre en el navegador
import 'package:flutter/foundation.dart';
// Sirve para activar la accesibilidad que usa Selenium
import 'package:flutter/semantics.dart';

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
    // Solo en web: activa la capa de accesibilidad para Selenium
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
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
        if (auth.perfil == null && auth.sinConexion) {
          return const _SinConexion();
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

// Hay sesión guardada pero no se pudo cargar el perfil (sin internet)
class _SinConexion extends StatelessWidget {
  const _SinConexion();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off, size: 56),
                const SizedBox(height: 12),
                const Text('Sin conexión',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text(
                  'No se pudo conectar con el servidor. Revisa el internet.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: auth.reintentar,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: auth.cerrarSesion,
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


