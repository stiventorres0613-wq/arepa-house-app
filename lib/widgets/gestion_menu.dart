import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config.dart';
import '../models.dart';
import '../utils.dart';

class GestionMenu extends StatefulWidget {
  const GestionMenu({super.key});

  @override
  State<GestionMenu> createState() => _GestionMenuState();
}

class _GestionMenuState extends State<GestionMenu> {
  List<Producto> _productos = [];
  bool _cargando = true;
  String _error = '';
  String _mensaje = '';
  bool _guardando = false;

  // Crear
  final _nombre = TextEditingController();
  final _descripcion = TextEditingController();
  String _categoria = 'Arepa';
  final _precio = TextEditingController();

  // Editar
  int? _editandoId;
  final _editNombre = TextEditingController();
  final _editDescripcion = TextEditingController();
  String _editCategoria = 'Arepa';
  final _editPrecio = TextEditingController();

  RealtimeChannel? _canal;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _cargar();
    // Se actualiza solo si otro admin cambia el menú
    _canal = supabase
        .channel('menu-admin-${DateTime.now().millisecondsSinceEpoch}')
      ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'productos',
          callback: (_) {
            _espera?.cancel();
            _espera = Timer(const Duration(milliseconds: 300), _cargar);
          })
      ..subscribe();
  }

  @override
  void dispose() {
    _espera?.cancel();
    if (_canal != null) supabase.removeChannel(_canal!);
    _nombre.dispose();
    _descripcion.dispose();
    _precio.dispose();
    _editNombre.dispose();
    _editDescripcion.dispose();
    _editPrecio.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final data = await supabase
          .from('productos')
          .select('id, nombre, descripcion, categoria, precio, activo')
          .inFilter('categoria', categoriasMenu)
          .order('categoria')
          .order('nombre');
      if (!mounted) return;
      setState(() {
        _error = '';
        _cargando = false;
        _productos = (data as List)
            .map((e) => Producto.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudo cargar el menú';
      });
    }
  }

  String _explicar(Object e, String accion, String categoria) {
    if (e is PostgrestException) {
      if (e.code == '42501' ||
          RegExp('row-level security|policy|permission', caseSensitive: false)
              .hasMatch(e.message)) {
        return 'La base de datos no permite guardar productos con este usuario. Hay que habilitar el permiso en Supabase.';
      }
      if (e.code == '23514' || e.code == '22P02') {
        return 'La base de datos no acepta la categoría "$categoria". Hay que permitirla en Supabase.';
      }
      return '$accion. Detalle: ${e.message} (código ${e.code})';
    }
    return accion;
  }

  Future<void> _crear() async {
    setState(() {
      _error = '';
      _mensaje = '';
    });
    final valor = leerMonto(_precio.text);
    if (_nombre.text.trim().isEmpty) {
      return setState(() => _error = 'Escribe el nombre del producto');
    }
    if (valor <= 0) {
      return setState(() => _error = 'Escribe un precio válido');
    }
    setState(() => _guardando = true);
    try {
      await supabase.from('productos').insert({
        'nombre': _nombre.text.trim(),
        'descripcion':
            _descripcion.text.trim().isEmpty ? null : _descripcion.text.trim(),
        'categoria': _categoria,
        'precio': valor,
        'activo': true,
      });
      if (!mounted) return;
      final nom = _nombre.text.trim();
      setState(() {
        _guardando = false;
        _mensaje = '"$nom" agregado al menú';
        _nombre.clear();
        _descripcion.clear();
        _precio.clear();
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = _explicar(e, 'No se pudo crear el producto', _categoria);
      });
    }
  }

  void _empezarEdicion(Producto p) {
    setState(() {
      _error = '';
      _mensaje = '';
      _editandoId = p.id;
      _editNombre.text = p.nombre;
      _editDescripcion.text = p.descripcion ?? '';
      _editCategoria = p.categoria;
      _editPrecio.text = '${p.precio}';
    });
  }

  Future<void> _guardarEdicion(Producto p) async {
    setState(() {
      _error = '';
      _mensaje = '';
    });
    final valor = leerMonto(_editPrecio.text);
    if (_editNombre.text.trim().isEmpty) {
      return setState(() => _error = 'Escribe el nombre del producto');
    }
    if (valor <= 0) {
      return setState(() => _error = 'Escribe un precio válido');
    }
    try {
      await supabase.from('productos').update({
        'nombre': _editNombre.text.trim(),
        'descripcion': _editDescripcion.text.trim().isEmpty
            ? null
            : _editDescripcion.text.trim(),
        'categoria': _editCategoria,
        'precio': valor,
      }).eq('id', p.id);
      if (!mounted) return;
      final nom = _editNombre.text.trim();
      setState(() {
        _mensaje = '"$nom" actualizado';
        _editandoId = null;
      });
      _cargar();
    } catch (e) {
      if (!mounted) return;
      setState(
          () => _error = _explicar(e, 'No se pudo guardar el producto', _editCategoria));
    }
  }

  Future<void> _alternarActivo(Producto p) async {
    setState(() {
      _error = '';
      _mensaje = '';
    });
    try {
      await supabase
          .from('productos')
          .update({'activo': !p.activo}).eq('id', p.id);
      _cargar();
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = _explicar(e, 'No se pudo actualizar el producto', p.categoria));
      }
    }
  }

  Future<void> _eliminar(Producto p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('¿Eliminar "${p.nombre}" del menú?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _error = '';
      _mensaje = '';
    });
    try {
      await supabase.from('productos').delete().eq('id', p.id);
      if (!mounted) return;
      setState(() => _mensaje = 'Producto eliminado');
      _cargar();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          'No se pudo eliminar. Si el producto ya se usó en algún pedido, mejor desactívalo en vez de borrarlo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Menú', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_error.isNotEmpty)
            Text(_error, style: TextStyle(color: scheme.error)),
          if (_mensaje.isNotEmpty)
            Text(_mensaje,
                style: const TextStyle(
                    color: Color(0xFF2E7D32), fontWeight: FontWeight.w600)),

          // Formulario crear
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Agregar producto',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nombre,
                    maxLength: 80,
                    decoration: const InputDecoration(
                        labelText: 'Nombre',
                        hintText: 'Ej: Arepa de pollo',
                        counterText: ''),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _descripcion,
                    maxLength: 200,
                    decoration: const InputDecoration(
                        labelText: 'Descripción (opcional)',
                        hintText: 'Ej: con queso y aguacate',
                        counterText: ''),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _categoria,
                    decoration: const InputDecoration(labelText: 'Categoría'),
                    items: [
                      for (final c in categoriasMenu)
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) => setState(() => _categoria = v ?? 'Arepa'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _precio,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                        labelText: 'Precio', hintText: 'Ej: 12000'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: _guardando ? null : _crear,
                    child: Text(_guardando ? 'Guardando...' : 'Agregar al menú'),
                  ),
                ],
              ),
            ),
          ),

          if (_cargando)
            const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator())),

          if (!_cargando)
            for (final cat in categoriasMenu) ..._seccion(cat),

          const SizedBox(height: 10),
          Text(
            'Los productos activos aparecen en "Nuevo pedido", dentro de su categoría.',
            style: TextStyle(fontSize: 12, color: scheme.outline),
          ),
        ],
      ),
    );
  }

  List<Widget> _seccion(String cat) {
    final items = _productos.where((p) => p.categoria == cat).toList();
    return [
      const SizedBox(height: 12),
      Text(cat, style: Theme.of(context).textTheme.titleMedium),
      if (items.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text('No hay productos en esta categoría'),
        ),
      for (final p in items) _filaProducto(p),
    ];
  }

  Widget _filaProducto(Producto p) {
    final scheme = Theme.of(context).colorScheme;
    if (_editandoId == p.id) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _editNombre,
                maxLength: 80,
                decoration: const InputDecoration(
                    labelText: 'Nombre', counterText: ''),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _editDescripcion,
                maxLength: 200,
                decoration: const InputDecoration(
                    labelText: 'Descripción', counterText: ''),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _editCategoria,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final c in categoriasMenu)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) => setState(() => _editCategoria = v ?? 'Arepa'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _editPrecio,
                keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Precio'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _guardarEdicion(p),
                      child: const Text('Guardar'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => setState(() => _editandoId = null),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.nombre,
                          style:
                              const TextStyle(fontWeight: FontWeight.w700)),
                      if (p.descripcion != null && p.descripcion!.isNotEmpty)
                        Text(p.descripcion!,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white70)),
                      if (!p.activo)
                        Text('Oculto en el menú',
                            style:
                                TextStyle(fontSize: 12, color: scheme.error)),
                    ],
                  ),
                ),
                Text(formatoPesos(p.precio),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                    onPressed: () => _empezarEdicion(p),
                    child: const Text('Editar')),
                OutlinedButton(
                    onPressed: () => _alternarActivo(p),
                    child: Text(p.activo ? 'Desactivar' : 'Activar')),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                  onPressed: () => _eliminar(p),
                  child: const Text('Eliminar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
