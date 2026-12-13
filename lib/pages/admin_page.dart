import 'package:flutter/material.dart';

import '../auth.dart';
import '../widgets/nuevo_pedido.dart';
import '../widgets/lista_pedidos.dart';
import '../widgets/historial_pedidos.dart';
import '../widgets/cierre_caja.dart';
import '../widgets/gestion_menu.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _vista = 0; // 0 abiertos, 1 pagados, 2 caja, 3 menú
  final ValueNotifier<int> _recargar = ValueNotifier(0);
  // Total y botón "Enviar" del pedido que se está armando (barra de abajo)
  final ValueNotifier<EstadoBarraPedido?> _barra = ValueNotifier(null);

  @override
  void dispose() {
    _recargar.dispose();
    _barra.dispose();
    super.dispose();
  }

  Widget _contenido() {
    switch (_vista) {
      case 0:
        return ListView(
          key: const ValueKey('abiertos'),
          padding: const EdgeInsets.all(16),
          children: [
            // Primero los pedidos abiertos: es lo que más mira el admin
            ListaPedidos(recargar: _recargar),
            const SizedBox(height: 24),
            NuevoPedido(onCreado: () => _recargar.value++, barra: _barra),
          ],
        );
      case 1:
        return const HistorialPedidos(key: ValueKey('pagados'));
      case 2:
        return const CierreCaja(key: ValueKey('caja'));
      default:
        return const GestionMenu(key: ValueKey('menu'));
    }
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
      body: SafeArea(child: _contenido()),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_vista == 0) BarraPedido(estado: _barra),
          _navegacion(),
        ],
      ),
    );
  }

  Widget _navegacion() {
    return NavigationBar(
      selectedIndex: _vista,
      onDestinationSelected: (i) => setState(() => _vista = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long),
          label: 'Abiertos',
        ),
        NavigationDestination(
          icon: Icon(Icons.paid_outlined),
          selectedIcon: Icon(Icons.paid),
          label: 'Pagados',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: Icon(Icons.account_balance_wallet),
          label: 'Caja',
        ),
        NavigationDestination(
          icon: Icon(Icons.restaurant_menu_outlined),
          selectedIcon: Icon(Icons.restaurant_menu),
          label: 'Menú',
        ),
      ],
    );
  }
}
