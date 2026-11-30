import 'utils.dart';

// Convierte a int de forma segura (Supabase a veces manda num)
int _int(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

num _num(dynamic v, [num fallback = 0]) {
  if (v is num) return v;
  if (v is String) return num.tryParse(v) ?? fallback;
  return fallback;
}

class Producto {
  final int id;
  final String nombre;
  final String? descripcion;
  final String categoria;
  final int precio;
  final bool activo;

  Producto({
    required this.id,
    required this.nombre,
    this.descripcion,
    required this.categoria,
    required this.precio,
    this.activo = true,
  });

  factory Producto.fromMap(Map<String, dynamic> m) => Producto(
        id: _int(m['id']),
        nombre: (m['nombre'] ?? '') as String,
        descripcion: m['descripcion'] as String?,
        categoria: (m['categoria'] ?? '') as String,
        precio: _int(m['precio']),
        activo: (m['activo'] ?? true) as bool,
      );
}

class PedidoItem {
  final int id;
  final int cantidad;
  final String? nota;
  final num precioUnitario;
  final String? productoNombre;

  PedidoItem({
    required this.id,
    required this.cantidad,
    this.nota,
    required this.precioUnitario,
    this.productoNombre,
  });

  num get subtotal => cantidad * precioUnitario;

  factory PedidoItem.fromMap(Map<String, dynamic> m) {
    final prod = m['productos'];
    return PedidoItem(
      id: _int(m['id']),
      cantidad: _int(m['cantidad'], 1),
      nota: m['nota'] as String?,
      precioUnitario: _num(m['precio_unitario']),
      productoNombre: prod is Map ? prod['nombre'] as String? : null,
    );
  }
}

class Pedido {
  final int id;
  final int mesa;
  final String estado;
  final String? metodoPago;
  final DateTime creadoEn;
  final DateTime? pagadoEn;
  final List<PedidoItem> items;
  final String? creadorNombre;
  final String? cobradorNombre;

  Pedido({
    required this.id,
    required this.mesa,
    required this.estado,
    this.metodoPago,
    required this.creadoEn,
    this.pagadoEn,
    required this.items,
    this.creadorNombre,
    this.cobradorNombre,
  });

  num get total => items.fold(0, (s, i) => s + i.subtotal);

  // Fecha a mostrar: la del pago si existe, si no la de creación
  DateTime get fechaRef => pagadoEn ?? creadoEn;

  factory Pedido.fromMap(Map<String, dynamic> m) {
    final rawItems = (m['pedido_items'] as List?) ?? const [];
    final creador = m['creador'];
    final cobrador = m['cobrador'];
    return Pedido(
      id: _int(m['id']),
      mesa: _int(m['mesa']),
      estado: (m['estado'] ?? '') as String,
      metodoPago: m['metodo_pago'] as String?,
      creadoEn: parseFecha(m['creado_en']),
      pagadoEn: m['pagado_en'] != null ? parseFecha(m['pagado_en']) : null,
      items: rawItems
          .map((e) => PedidoItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      creadorNombre: creador is Map ? creador['nombre'] as String? : null,
      cobradorNombre: cobrador is Map ? cobrador['nombre'] as String? : null,
    );
  }
}

class Gasto {
  final int id;
  final String concepto;
  final int monto;
  final String metodo;
  final DateTime creadoEn;

  Gasto({
    required this.id,
    required this.concepto,
    required this.monto,
    required this.metodo,
    required this.creadoEn,
  });

  factory Gasto.fromMap(Map<String, dynamic> m) => Gasto(
        id: _int(m['id']),
        concepto: (m['concepto'] ?? '') as String,
        monto: _int(m['monto']),
        metodo: (m['metodo'] ?? '') as String,
        creadoEn: parseFecha(m['creado_en']),
      );
}

class Ahorro {
  final int id;
  final int monto;
  final DateTime creadoEn;

  Ahorro({required this.id, required this.monto, required this.creadoEn});

  factory Ahorro.fromMap(Map<String, dynamic> m) => Ahorro(
        id: _int(m['id']),
        monto: _int(m['monto']),
        creadoEn: parseFecha(m['creado_en']),
      );
}
