import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'utils.dart';

// Perfil del usuario conectado (nombre y rol)
class Perfil {
  final String nombre;
  final String rol; // 'admin' | 'mesero'
  Perfil(this.nombre, this.rol);
}

// Controla la sesión: detecta login/logout y carga el perfil (rol).
// Es un ChangeNotifier: la app se reconstruye sola cuando algo cambia.
class AuthController extends ChangeNotifier {
  Session? sesion;
  Perfil? perfil;
  bool cargando = true;

  StreamSubscription<AuthState>? _sub;

  AuthController() {
    sesion = supabase.auth.currentSession;
    if (sesion == null) {
      cargando = false;
    } else {
      _cargarPerfil(sesion!.user.id);
    }

    _sub = supabase.auth.onAuthStateChange.listen((data) {
      final nueva = data.session;
      sesion = nueva;
      if (nueva == null) {
        perfil = null;
        cargando = false;
        notifyListeners();
      } else {
        _cargarPerfil(nueva.user.id);
      }
    });
  }

  Future<void> _cargarPerfil(String userId) async {
    cargando = true;
    notifyListeners();
    try {
      final data = await supabase
          .from('perfiles')
          .select('nombre, rol')
          .eq('id', userId)
          .single();
      perfil = Perfil(
        (data['nombre'] ?? '') as String,
        (data['rol'] ?? '') as String,
      );
    } catch (_) {
      // Usuario sin perfil = sin permisos. Cerramos su sesión.
      perfil = null;
      await supabase.auth.signOut(scope: SignOutScope.local);
    }
    cargando = false;
    notifyListeners();
  }

  Future<String?> iniciarSesion(String correo, String clave) async {
    try {
      await supabase.auth.signInWithPassword(
        email: correo.trim(),
        password: clave,
      );
      return null; // sin error
    } catch (e) {
      // Mensaje genérico: no revelamos si falló el correo o la clave
      return 'Correo o contraseña incorrectos';
    }
  }

  Future<void> cerrarSesion() async {
    await supabase.auth.signOut(scope: SignOutScope.local);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

// Instancia única usada en toda la app
final auth = AuthController();
