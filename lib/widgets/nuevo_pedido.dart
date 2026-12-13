import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config.dart';
import '../models.dart';
import '../utils.dart';

const _conAdiciones = ['Arepa'];
const _sinNota = ['Bebida'];
const _ordenAdiciones = [
  'queso', 'carne', 'pollo', 'chicharrón', 'chicharron', 'maduro'
];
const _maximo = 50;

String nombreCortoAdicion(String nombre) =>
    nombre.replaceFirst(RegExp(r'^adici[oó]n\s+', caseSensitive: false), '').trim();

class _Adicion {
  final Producto producto;
  int cantidad;
  _Adicion(this.producto, this.cantidad);
}

class _Linea {
  static int _siguiente = 0;
  final int clave = _siguiente++; // identifica la línea aunque el producto se repita
  final Producto producto;
  int cantidad = 1;
  String nota = '';
  List<_Adicion> adiciones = [];
  _Linea(this.producto);

  num get total {
    final base = producto.precio * cantidad;
    final extra = adiciones.fold<num>(0, (s, a) => s + a.producto.precio * a.cantidad);
    return base + extra;
  }
}

class NuevoPedido extends StatefulWidget {
  final VoidCallback? onCreado;
  const NuevoPedido({super.key, this.onCreado});

  @override
  State<NuevoPedido> createState() => _NuevoPedidoState();
}

class _NuevoPedidoState extends State<NuevoPedido> {
  List<Producto> _productos = [];
  int? _mesa;
  final List<_Linea> _carrito = [];
  final Set<String> _abiertas = {};
  String _error = '';
  String _mensaje = '';
  bool _guardando = false;

  RealtimeChannel? _canal;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _cargarMenu();
    // Si el admin cambia el menú (precio, agotado, producto nuevo), se ve
    // aquí sin tener que cerrar y abrir la app.
    _canal = supabase
        .channel('menu-pedido-${DateTime.now().millisecondsSinceEpoch}')
      ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'productos',
          callback: (_) {
            _espera?.cancel();
            _espera = Timer(const Duration(milliseconds: 300), _cargarMenu);
          })
      ..subscribe();
  }

  @override
  void dispose() {
    _espera?.cancel();
    if (_canal != null) supabase.removeChannel(_canal!);
    super.dispose();
  }

  Future<void> _cargarMenu() async {
    try {
      final data = await supabase
          .from('productos')
          .select('id, nombre, descripcion, categoria, precio')
          .eq('activo', true)
          .order('nombre');
      if (!mounted) return;
      setState(() {
        _productos = (data as List)
            .map((e) => Producto.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo cargar el menú');
    }
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(texto),
        duration: const Duration(seconds: 2),
      ));
  }

  List<Producto> get _adicionesDisponibles {
    final lista =
        _productos.where((p) => p.categoria == categoriaAdicion).toList();
    int orden(Producto p) {
      final i = _ordenAdiciones
          .indexOf(nombreCortoAdicion(p.nombre).toLowerCase());
      return i == -1 ? 99 : i;
    }

    lista.sort((a, b) => orden(a).compareTo(orden(b)));
    return lista;
  }

  num get _total => _carrito.fold<num>(0, (s, l) => s + l.total);

  void _agregar(Producto producto) {
    setState(() {
      _mensaje = '';
      final existente =
          _carrito.where((l) => l.producto.id == producto.id).firstOrNull;
      final actual = existente?.cantidad ?? 0;
      if (actual >= _maximo) {
        _aviso('Máximo $_maximo de ${producto.nombre}');
        return;
      }
      if (existente != null) {
        existente.cantidad++;
      } else {
        _carrito.add(_Linea(producto));
      }
      final nueva = actual + 1;
      _aviso(nueva == 1
          ? 'Se agregó ${producto.nombre} al pedido'
          : 'Se agregó ${producto.nombre} al pedido ($nueva en total)');
    });
  }

  void _cambiarCantidad(_Linea linea, int cambio) {
    setState(() {
      linea.cantidad = (linea.cantidad + cambio).clamp(1, _maximo);
    });
  }

  void _quitar(_Linea linea) {
    setState(() => _carrito.remove(linea));
  }

  // Agrega otra línea del mismo producto, para ponerle nota o adiciones
  // distintas (ej: una arepa de pollo sin queso y otra normal).
  void _agregarAparte(_Linea linea) {
    setState(() {
      final i = _carrito.indexOf(linea);
      _carrito.insert(i + 1, _Linea(linea.producto));
    });
    _aviso('Se agregó otra ${linea.producto.nombre} aparte');
  }

  void _agregarAdicion(_Linea linea, Producto adicion) {
    setState(() {
      final ya =
          linea.adiciones.where((a) => a.producto.id == adicion.id).firstOrNull;
      if (ya != null) {
        ya.cantidad = (ya.cantidad + 1).clamp(1, _maximo);
      } else {
        linea.adiciones.add(_Adicion(adicion, 1));
      }
    });
    _aviso('Se agregó ${nombreCortoAdicion(adicion.nombre)}');
  }

  void _cambiarAdicion(_Linea linea, _Adicion a, int cambio) {
    setState(() {
      a.cantidad += cambio;
      if (a.cantidad <= 0) {
        linea.adiciones.remove(a);
      } else if (a.cantidad > _maximo) {
        a.cantidad = _maximo;
      }
    });
  }

  Future<void> _guardar() async {
    setState(() {
      _error = '';
      _mensaje = '';
    });
    if (_mesa == null) {
      setState(() => _error = 'Selecciona la mesa');
      return;
    }
    if (_carrito.isEmpty) {
      setState(() => _error = 'Agrega al menos un producto');
      return;
    }

    setState(() => _guardando = true);

    // Cada producto va como un ítem; sus adiciones van como ítems aparte,
    // con el nombre del producto en la nota para que la cocina sepa a cuál van.
    // Si la línea tiene nota, va también en la adición, para distinguir
    // a cuál de dos arepas iguales pertenece.
    final items = <Map<String, dynamic>>[];
    for (final l in _carrito) {
      final nota = l.nota.trim();
      items.add({
        'producto_id': l.producto.id,
        'cantidad': l.cantidad,
        'nota': nota,
      });
      final notaAdicion =
          nota.isEmpty ? l.producto.nombre : '${l.producto.nombre} ($nota)';
      for (final a in l.adiciones) {
        items.add({
          'producto_id': a.producto.id,
          'cantidad': a.cantidad,
          'nota': notaAdicion.length > 200
              ? notaAdicion.substring(0, 200)
              : notaAdicion,
        });
      }
    }

    try {
      await supabase.rpc('crear_pedido', params: {
        'p_mesa': _mesa,
        'p_items': items,
      });
      if (!mounted) return;
      final mesa = _mesa;
      setState(() {
        _guardando = false;
        _mensaje = 'Pedido de la mesa $mesa enviado';
        _mesa = null;
        _carrito.clear();
      });
      widget.onCreado?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = 'No se pudo guardar el pedido. Intente de nuevo';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Nuevo pedido',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _mesa,
          decoration: const InputDecoration(labelText: 'Mesa'),
          hint: const Text('Selecciona...'),
          items: [
            for (var n = 1; n <= numeroMesas; n++)
              DropdownMenuItem(value: n, child: Text('Mesa $n')),
          ],
          onChanged: (v) => setState(() => _mesa = v),
        ),
        const SizedBox(height: 12),

        // Categorías del menú
        for (final cat in categoriasPedido) _categoria(cat),

        const SizedBox(height: 20),
        Text('Pedido', style: Theme.of(context).textTheme.titleMedium),
        if (_carrito.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Toca un producto para agregarlo'),
          ),
        for (final linea in _carrito) _lineaCarrito(linea),

        const SizedBox(height: 12),
        Text('Total: ${formatoPesos(_total)}',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.bold)),

        if (_error.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_error, style: TextStyle(color: scheme.error)),
        ],
        if (_mensaje.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_mensaje,
              style: const TextStyle(
                  color: Color(0xFF2E7D32), fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _guardando ? null : _guardar,
          icon: const Icon(Icons.send),
          label: Text(_guardando ? 'Enviando...' : 'Enviar pedido'),
        ),
      ],
    );
  }

  Widget _categoria(String cat) {
    final disponibles =
        _productos.where((p) => p.categoria == cat).toList();
    final abierta = _abiertas.contains(cat);
    return Card(
      child: Column(
        children: [
          ListTile(
            title: Text(cat,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor:
                      Theme.of(context).colorScheme.secondaryContainer,
                  child: Text('${disponibles.length}',
                      style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Icon(abierta ? Icons.expand_less : Icons.expand_more),
              ],
            ),
            onTap: () => setState(() {
              if (abierta) {
                _abiertas.remove(cat);
              } else {
                _abiertas.add(cat);
              }
            }),
          ),
          if (abierta)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: disponibles.isEmpty
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('No hay productos disponibles'))
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in disponibles) _botonProducto(p),
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  Widget _botonProducto(Producto p) {
    return SizedBox(
      width: 150,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        onPressed: () => _agregar(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(p.nombre,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (p.descripcion != null && p.descripcion!.isNotEmpty)
              Text(p.descripcion!,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(formatoPesos(p.precio),
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _lineaCarrito(_Linea linea) {
    final esArepa = _conAdiciones.contains(linea.producto.categoria);
    final adis = _adicionesDisponibles;
    return Card(
      key: ValueKey('carrito-${linea.clave}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(linea.producto.nombre,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(formatoPesos(linea.producto.precio * linea.cantidad),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _botonRedondo(Icons.remove,
                    () => _cambiarCantidad(linea, -1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('${linea.cantidad}',
                      style: const TextStyle(fontSize: 16)),
                ),
                _botonRedondo(Icons.add, () => _cambiarCantidad(linea, 1)),
                const Spacer(),
                if (!_sinNota.contains(linea.producto.categoria))
                  IconButton(
                    tooltip: 'Otra aparte (con nota distinta)',
                    onPressed: () => _agregarAparte(linea),
                    icon: const Icon(Icons.call_split, size: 20),
                  ),
                TextButton.icon(
                  onPressed: () => _quitar(linea),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Quitar'),
                  style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error),
                ),
              ],
            ),
            if (!_sinNota.contains(linea.producto.categoria))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextFormField(
                  initialValue: linea.nota,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    hintText: 'Nota (ej: sin queso)',
                    counterText: '',
                    isDense: true,
                  ),
                  onChanged: (v) => linea.nota = v,
                ),
              ),
            if (esArepa && adis.isNotEmpty) ...[
              const SizedBox(height: 8),
              // Adiciones ya elegidas
              for (final a in linea.adiciones)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                          child: Text(
                              '+ ${nombreCortoAdicion(a.producto.nombre)}')),
                      _botonRedondo(Icons.remove,
                          () => _cambiarAdicion(linea, a, -1), pequeno: true),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text('${a.cantidad}'),
                      ),
                      _botonRedondo(Icons.add,
                          () => _cambiarAdicion(linea, a, 1), pequeno: true),
                      const SizedBox(width: 8),
                      Text(formatoPesos(a.producto.precio * a.cantidad)),
                    ],
                  ),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in adis)
                    ActionChip(
                      label: Text(
                          '+ ${nombreCortoAdicion(a.nombre)} ${formatoPesos(a.precio)}',
                          style: const TextStyle(fontSize: 12)),
                      onPressed: () => _agregarAdicion(linea, a),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _botonRedondo(IconData icono, VoidCallback onTap,
      {bool pequeno = false}) {
    final size = pequeno ? 32.0 : 38.0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Theme.of(context).colorScheme.secondaryContainer,
        ),
        child: Icon(icono, size: pequeno ? 16 : 20),
      ),
    );
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
