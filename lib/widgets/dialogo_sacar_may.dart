import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils.dart';

// Ventana para elegir cuánto dinero sacar de May. Devuelve el monto (o null).
class DialogoSacarMay extends StatefulWidget {
  final num disponible;
  const DialogoSacarMay({super.key, required this.disponible});

  @override
  State<DialogoSacarMay> createState() => _DialogoSacarMayState();
}

class _DialogoSacarMayState extends State<DialogoSacarMay> {
  final _monto = TextEditingController();
  String _error = '';

  @override
  void initState() {
    super.initState();
    _monto.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  void _confirmar() {
    final valor = leerMonto(_monto.text);
    if (valor <= 0) {
      return setState(() => _error = 'Escribe un monto válido');
    }
    if (valor > widget.disponible) {
      return setState(
          () => _error = 'En May solo hay ${formatoPesos(widget.disponible)}');
    }
    Navigator.of(context).pop(valor);
  }

  @override
  Widget build(BuildContext context) {
    final escrito = leerMonto(_monto.text);
    final quedaria = widget.disponible - escrito;
    return AlertDialog(
      title: const Text('Sacar dinero de May'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Disponible: ${formatoPesos(widget.disponible)}'),
          if (escrito > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Quedaría en May: ${formatoPesos(quedaria)}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: quedaria < 0
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _monto,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: '¿Cuánto vas a sacar?',
              hintText: 'Ej: 20000',
              errorText: _error.isEmpty ? null : _error,
            ),
            onSubmitted: (_) => _confirmar(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirmar,
          child: const Text('Sacar'),
        ),
      ],
    );
  }
}
