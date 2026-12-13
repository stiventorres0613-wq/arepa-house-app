import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import '../utils.dart';

const metodosPago = {'efectivo': 'Efectivo', 'transferencia': 'Transferencia'};

// Tarjeta de un pedido pagado (la usan Pagados y Caja). Se abre al tocarla
// para mostrar los productos; "acciones" va al final cuando está abierta.
class TarjetaPedidoPagado extends StatelessWidget {
  final Pedido pedido;
  final bool abierto;
  final VoidCallback onTap;
  final bool conDia; // true: "20/11 03:45 p. m."; false: solo la hora
  final Widget? acciones;

  const TarjetaPedidoPagado({
    super.key,
    required this.pedido,
    required this.abierto,
    required this.onTap,
    this.conDia = false,
    this.acciones,
  });

  @override
  Widget build(BuildContext context) {
    final p = pedido;
    final cuando = conDia ? fechaHoraCorta(p.fechaRef) : horaCorta(p.fechaRef);
    final resumen = p.items
        .map((i) => '${i.cantidad} ${i.productoNombre ?? 'Producto'}')
        .join(', ');
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Mesa ${p.mesa}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                      Text(cuando,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white70)),
                      const SizedBox(width: 8),
                      Text(formatoPesos(p.total),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Icon(abierto ? Icons.expand_less : Icons.expand_more),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colorEstado(p.metodoPago)),
                      ),
                      const SizedBox(width: 6),
                      Text(
                          metodosPago[p.metodoPago] ??
                              p.metodoPago ??
                              'Sin método',
                          style: const TextStyle(fontSize: 12)),
                      if (!abierto) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(resumen,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white70)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(),
                  Text(
                    'Pedido #${p.id} · ${p.pagadoEn != null ? 'Pagado' : 'Creado'} ${fechaHoraCorta(p.fechaRef)}'
                    '${p.cobradorNombre != null ? ' · Cobró: ${p.cobradorNombre}' : ''}',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  for (final i in p.items)
                    Text(
                      '${i.cantidad} × ${i.productoNombre ?? 'Producto no disponible'}'
                      '${i.nota != null && i.nota!.isNotEmpty ? ' — ${i.nota}' : ''}',
                    ),
                  const SizedBox(height: 6),
                  Text(formatoPesos(p.total),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  if (acciones != null) ...[
                    const SizedBox(height: 8),
                    acciones!,
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
