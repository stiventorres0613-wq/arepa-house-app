import 'package:flutter/material.dart';
import '../config.dart';
import '../models.dart';
import '../utils.dart';

class EditarPedido extends StatefulWidget {
  final Pedido pedido;
  final VoidCallback onCerrar;
  final Future<void> Function() alCambiar;

  const EditarPedido({
    super.key,
    required this.pedido,
    required this.onCerrar,
    required this.alCambiar,
  });

  @override
  State<EditarPedido> createState() => _EditarPedidoState();
}

class _EditarPedidoState extends State<EditarPedido> {
  List<Producto> _productos = [];
  int? _nuevoProducto;
  final TextEditingController _nuevaNota = TextEditingController();
  String _error = '';
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargarProductos();
  }

  @override
  void dispose() {
    _nuevaNota.dispose();
    super.dispose();
  }

  Future<void> _cargarProductos() async {
    try {
      final data = await supabase
          .from('productos')
          .select('id, nombre, categoria, precio')
          .eq('activo', true)
          .order('nombre');
      if (!mounted) return;
      setState(() => _productos = (data as List)
          .map((e) => Producto.fromMap(Map<String, dynamic>.from(e)))
          .toList());
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo cargar el menú');
    }
  }

  // Ejecuta un cambio; si falla muestra el error, si no, recarga la lista.
  Future<bool> _ejecutar(Future<void> accion, String mensajeError) async {
    setState(() {
      _error = '';
      _ocupado = true;
    });
    try {
      await accion;
      await widget.alCambiar();
      if (mounted) setState(() => _ocupado = false);
      return true;
    } catch (_) {
      if (mounted) {
        setState(() {
          _ocupado = false;
          _error = mensajeError;
        });
      }
      return false;
    }
  }

  void _cambiarMesa(int mesa) {
    _ejecutar(
      supabase.from('pedidos').update({'mesa': mesa}).eq('id', widget.pedido.id),
      'No se pudo cambiar la mesa',
    );
  }

  void _cambiarCantidad(PedidoItem item, int cambio) {
    final nueva = item.cantidad + cambio;
    if (nueva < 1 || nueva > 50) return;
    _ejecutar(
      supabase.from('pedido_items').update({'cantidad': nueva}).eq('id', item.id),
      'No se pudo cambiar la cantidad',
    );
  }

  void _guardarNota(PedidoItem item, String texto) {
    final limpio = texto.trim();
    final nota = limpio.isEmpty
        ? null
        : (limpio.length > 200 ? limpio.substring(0, 200) : limpio);
    if (nota == item.nota) return;
    _ejecutar(
      supabase.from('pedido_items').update({'nota': nota}).eq('id', item.id),
      'No se pudo guardar la nota',
    );
  }

  Future<void> _quitar(PedidoItem item) async {
    if (widget.pedido.items.length == 1) {
      setState(() => _error =
          'Es el último producto. Si el cliente no quiere nada, cancela el pedido');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(
            '¿Quitar ${item.cantidad} × ${item.productoNombre ?? 'producto'} del pedido?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Quitar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _ejecutar(
      supabase.from('pedido_items').delete().eq('id', item.id),
      'No se pudo quitar el producto',
    );
  }

  Future<void> _agregar() async {
    if (_nuevoProducto == null) {
      setState(() => _error = 'Elige un producto');
      return;
    }
    final nota = _nuevaNota.text.trim();
    final ok = await _ejecutar(
      supabase.from('pedido_items').insert({
        'pedido_id': widget.pedido.id,
        'producto_id': _nuevoProducto,
        'cantidad': 1,
        'nota': nota.isEmpty ? null : (nota.length > 200 ? nota.substring(0, 200) : nota),
        'precio_unitario': 0, // el vigilante lo reemplaza por el precio real
      }),
      'No se pudo agregar el producto',
    );
    if (ok && mounted) {
      setState(() {
        _nuevoProducto = null;
        _nuevaNota.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = widget.pedido;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Editando pedido #${p.id}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              FilledButton(onPressed: widget.onCerrar, child: const Text('Listo')),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: p.mesa,
            decoration: const InputDecoration(labelText: 'Mesa'),
            items: [
              for (var n = 1; n <= numeroMesas; n++)
                DropdownMenuItem(value: n, child: Text('Mesa $n')),
            ],
            onChanged: _ocupado ? null : (v) => v != null ? _cambiarMesa(v) : null,
          ),
          const SizedBox(height: 8),
          for (final item in p.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(item.productoNombre ?? 'Producto',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(formatoPesos(item.subtotal)),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        onPressed: _ocupado ? null : () => _cambiarCantidad(item, -1),
                        icon: const Icon(Icons.remove),
                        visualDensity: VisualDensity.compact,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text('${item.cantidad}'),
                      ),
                      IconButton.filledTonal(
                        onPressed: _ocupado ? null : () => _cambiarCantidad(item, 1),
                        icon: const Icon(Icons.add),
                        visualDensity: VisualDensity.compact,
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _ocupado ? null : () => _quitar(item),
                        style: TextButton.styleFrom(foregroundColor: scheme.error),
                        child: const Text('Quitar'),
                      ),
                    ],
                  ),
                  _NotaField(
                    key: ValueKey('nota-${item.id}'),
                    inicial: item.nota ?? '',
                    onGuardar: (texto) => _guardarNota(item, texto),
                  ),
                ],
              ),
            ),
          const Divider(),
          Text('Agregar producto',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          DropdownButtonFormField<int>(
            initialValue: _nuevoProducto,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Elige un producto...'),
            items: _itemsProductos(),
            onChanged: (v) => setState(() => _nuevoProducto = v),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nuevaNota,
            maxLength: 200,
            decoration: const InputDecoration(
              hintText: 'Nota (opcional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _ocupado ? null : _agregar,
            child: const Text('Agregar al pedido'),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_error, style: TextStyle(color: scheme.error)),
          ],
        ],
      ),
    );
  }

  List<DropdownMenuItem<int>> _itemsProductos() {
    final items = <DropdownMenuItem<int>>[];
    for (final cat in categoriasMenu) {
      final enCat = _productos.where((p) => p.categoria == cat).toList();
      if (enCat.isEmpty) continue;
      items.add(DropdownMenuItem<int>(
        enabled: false,
        value: null,
        child: Text(cat,
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: Colors.white70)),
      ));
      for (final p in enCat) {
        items.add(DropdownMenuItem<int>(
          value: p.id,
          child: Text('${p.nombre} — ${formatoPesos(p.precio)}',
              overflow: TextOverflow.ellipsis),
        ));
      }
    }
    return items;
  }
}

// Campo de nota que guarda al perder el foco (como el "onBlur" del web)
class _NotaField extends StatefulWidget {
  final String inicial;
  final void Function(String) onGuardar;
  const _NotaField({super.key, required this.inicial, required this.onGuardar});

  @override
  State<_NotaField> createState() => _NotaFieldState();
}

class _NotaFieldState extends State<_NotaField> {
  late final TextEditingController _c;
  late final FocusNode _foco;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.inicial);
    _foco = FocusNode();
    _foco.addListener(() {
      if (!_foco.hasFocus) widget.onGuardar(_c.text);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      focusNode: _foco,
      maxLength: 200,
      decoration: const InputDecoration(
        hintText: 'Nota (ej: sin queso)',
        counterText: '',
        isDense: true,
      ),
      onSubmitted: (texto) => widget.onGuardar(texto),
    );
  }
}
