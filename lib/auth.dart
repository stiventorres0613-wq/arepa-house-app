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
  // Hay sesión pero no se pudo cargar el perfil por un problema de conexión
  bool sinConexion = false;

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
    sinConexion = false;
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
    } on PostgrestException catch (e) {
      perfil = null;
      // PGRST116 = no hay perfil para este usuario: no tiene permisos y se
      // cierra su sesión. Cualquier otro error de la base de datos no es
      // culpa del usuario: se deja la sesión abierta para reintentar.
      if (e.code == 'PGRST116') {
        await supabase.auth.signOut(scope: SignOutScope.local);
      } else {
        sinConexion = true;
      }
    } catch (_) {
      // Sin internet o el servidor no respondió: NO se cierra la sesión,
      // así el mesero no tiene que volver a escribir correo y contraseña.
      perfil = null;
      sinConexion = true;
    }
    cargando = false;
    notifyListeners();
  }

  // Vuelve a intentar cargar el perfil (botón "Reintentar")
  Future<void> reintentar() async {
    final id = sesion?.user.id ?? supabase.auth.currentUser?.id;
    if (id != null) await _cargarPerfil(id);
  }

  Future<String?> iniciarSesion(String correo, String clave) async {
    try {
      await supabase.auth.signInWithPassword(
        email: correo.trim(),
        password: clave,
      );
      return null; // sin error
    } on AuthRetryableFetchException {
      return 'No hay conexión a internet. Revisa la señal e intenta de nuevo';
    } on AuthApiException {
      // Mensaje genérico: no revelamos si falló el correo o la clave
      return 'Correo o contraseña incorrectos';
    } on AuthException {
      return 'Correo o contraseña incorrectos';
    } catch (_) {
      return 'No se pudo conectar. Revisa el internet e intenta de nuevo';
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
