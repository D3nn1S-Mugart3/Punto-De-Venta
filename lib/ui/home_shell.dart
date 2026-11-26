import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/pos_controller.dart';
import '../state/business_settings_controller.dart';
import 'backup_screen.dart';
import 'business_settings_screen.dart';
import 'cash_screen.dart';
import 'history_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';

/// Contenedor principal: barra de navegación lateral con las secciones.
/// Usa [IndexedStack] para que la venta activa no se pierda al cambiar de
/// sección.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int _screenRevision = 0;

  void _refreshAfterRestore() {
    context.read<PosController>().clearCart();
    setState(() => _screenRevision++);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<BusinessSettingsController>();
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: true,
            selectedIndex: _index,
            onDestinationSelected: (value) => setState(() => _index = value),
            // Se eliminó 'labelType' ya que genera conflicto con 'extended: true'
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.point_of_sale_outlined),
                selectedIcon: Icon(Icons.point_of_sale),
                label: Text('Venta'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments),
                label: Text('Caja'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: Text('Productos'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: Text('Historial'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.backup_outlined),
                selectedIcon: Icon(Icons.backup),
                label: Text('Respaldo'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: Text('Configuración'),
              ),
              // NavigationRailDestination(
              //   icon: Icon(Icons.settings_outlined),
              //   selectedIcon: Icon(Icons.settings),
              //   label: Text('Configuración'),
              // ),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                PosScreen(active: _index == 0),
                const CashScreen(),
                ProductsScreen(key: ValueKey('products_$_screenRevision')),
                HistoryScreen(key: ValueKey('history_$_screenRevision')),
                BackupScreen(onRestored: _refreshAfterRestore),
                const BusinessSettingsScreen(),
                const BusinessSettingsScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
