import 'package:flutter/material.dart';

import '../auth.dart';
import '../widgets/nuevo_pedido.dart';
import '../widgets/lista_pedidos.dart';

class MeseroPage extends StatefulWidget {
  const MeseroPage({super.key});

  @override
  State<MeseroPage> createState() => _MeseroPageState();
}

class _MeseroPageState extends State<MeseroPage> {
  // Sube en 1 cada vez que se crea un pedido, para recargar la lista
  final ValueNotifier<int> _recargar = ValueNotifier(0);
  // Total y botón "Enviar" del pedido que se está armando (barra de abajo)
  final ValueNotifier<EstadoBarraPedido?> _barra = ValueNotifier(null);

  @override
  void dispose() {
    _recargar.dispose();
    _barra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nombre = auth.perfil?.nombre ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text('Hola, $nombre'),
        actions: [
          TextButton(
            onPressed: auth.cerrarSesion,
            child: Text(
              'Salir',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            NuevoPedido(onCreado: () => _recargar.value++, barra: _barra),
            const SizedBox(height: 24),
            ListaPedidos(recargar: _recargar),
          ],
        ),
      ),
      bottomNavigationBar: BarraPedido(estado: _barra),
    );
  }
}
