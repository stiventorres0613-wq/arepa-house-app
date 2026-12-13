import 'package:flutter/material.dart';

import '../theme.dart';

// Aviso flotante abajo de la pantalla. Se ve siempre, sin importar dónde
// esté el usuario en la lista (antes los mensajes salían arriba de todo y
// quedaban fuera de la vista).
void avisar(BuildContext context, String texto, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              color: error ? scheme.onError : Colors.black,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                texto,
                style: TextStyle(
                  color: error ? scheme.onError : Colors.black,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: error ? scheme.error : colorExito,
        duration: Duration(seconds: error ? 5 : 3),
      ),
    );
}

// Etiqueta de color con texto (estado del pedido o método de pago).
// Se lee aunque no se distinga el color.
class Etiqueta extends StatelessWidget {
  final String texto;
  final Color color;
  const Etiqueta(this.texto, this.color, {super.key});

  // Etiqueta para un estado o método de pago conocido
  factory Etiqueta.de(String? clave, {Key? key}) {
    const nombres = {
      'efectivo': 'Efectivo',
      'transferencia': 'Transferencia',
      'sin_entregar': 'Sin entregar',
      'entregado': 'Entregado',
      'pagado': 'Pagado',
    };
    return Etiqueta(
      nombres[clave] ?? clave ?? 'Sin método',
      colorEstado(clave),
      key: key,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
