import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../state/pos_controller.dart';
import '../state/business_settings_controller.dart';
import 'app_theme.dart';
import 'backup_screen.dart';
import 'business_settings_screen.dart';
import 'cash_screen.dart';
import 'history_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'reports_screen.dart';

/// Una sección de la barra lateral.
class _Destination {
  const _Destination(this.icon, this.selectedIcon, this.label);

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

const _destinations = <_Destination>[
  _Destination(LucideIcons.shoppingCart, LucideIcons.shoppingCart, 'Venta'),
  _Destination(LucideIcons.banknote, LucideIcons.banknote, 'Caja'),
  _Destination(LucideIcons.boxes, LucideIcons.boxes, 'Productos'),
  _Destination(LucideIcons.receiptText, LucideIcons.receiptText, 'Historial'),
  _Destination(LucideIcons.chartNoAxesCombined, LucideIcons.chartNoAxesCombined, 'Reportes'),
  _Destination(LucideIcons.archiveRestore, LucideIcons.archive, 'Respaldo'),
];

/// Ajustes vive separado, al pie de la barra lateral.
const _settings = _Destination(
  LucideIcons.settings,
  LucideIcons.settings,
  'Ajustes',
);
final _settingsIndex = _destinations.length;

/// Contenedor principal: barra lateral colapsable con las secciones.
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
  bool _extended = true;

  void _refreshAfterRestore() {
    context.read<PosController>().clearCart();
    setState(() => _screenRevision++);
  }

  Future<void> _showMoreSections() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final index in [4, 5, _settingsIndex])
              ListTile(
                leading: Icon(
                  index == 4
                      ? _destinations[index].icon
                      : index == 5
                      ? _destinations[index].icon
                      : _settings.icon,
                ),
                title: Text(
                  index == _settingsIndex
                      ? _settings.label
                      : _destinations[index].label,
                ),
                onTap: () => Navigator.pop(sheetContext, index),
              ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _index = selected);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<BusinessSettingsController>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 700;
        final pages = <Widget>[
          PosScreen(active: _index == 0),
          const CashScreen(),
          ProductsScreen(key: ValueKey('products_$_screenRevision')),
          HistoryScreen(key: ValueKey('history_$_screenRevision')),
          const ReportsScreen(),
          BackupScreen(onRestored: _refreshAfterRestore),
          const BusinessSettingsScreen(),
        ];
        return Scaffold(
          body: compact
              ? IndexedStack(index: _index, children: pages)
              : Row(
                  children: [
                    _Sidebar(
                      extended: _extended,
                      selectedIndex: _index,
                      onToggle: () => setState(() => _extended = !_extended),
                      onSelected: (value) => setState(() => _index = value),
                    ),
                    const VerticalDivider(width: 1, thickness: 1),
                    Expanded(
                      child: IndexedStack(index: _index, children: pages),
                    ),
                  ],
                ),
          bottomNavigationBar: compact
              ? NavigationBar(
                  selectedIndex: _index < 4 ? _index : 4,
                  onDestinationSelected: (value) {
                    if (value == 4) {
                      _showMoreSections();
                    } else {
                      setState(() => _index = value);
                    }
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(LucideIcons.shoppingCart),
                      selectedIcon: Icon(LucideIcons.shoppingCart),
                      label: 'Venta',
                    ),
                    NavigationDestination(
                      icon: Icon(LucideIcons.banknote),
                      selectedIcon: Icon(LucideIcons.banknote),
                      label: 'Caja',
                    ),
                    NavigationDestination(
                      icon: Icon(LucideIcons.boxes),
                      selectedIcon: Icon(LucideIcons.boxes),
                      label: 'Productos',
                    ),
                    NavigationDestination(
                      icon: Icon(LucideIcons.receiptText),
                      selectedIcon: Icon(LucideIcons.receiptText),
                      label: 'Historial',
                    ),
                    NavigationDestination(
                      icon: Icon(LucideIcons.ellipsis),
                      selectedIcon: Icon(LucideIcons.ellipsis),
                      label: 'Más',
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }
}

/// Barra lateral que puede mostrar solo iconos o iconos con nombre.
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.extended,
    required this.selectedIndex,
    required this.onToggle,
    required this.onSelected,
  });

  final bool extended;
  final int selectedIndex;
  final VoidCallback onToggle;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      width: extended ? 208 : 68,
      color: AppColors.background,
      // Los nombres se muestran solo cuando el ancho ya alcanza, para que la
      // animación no provoque desbordes mientras la barra se estira.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showLabels = constraints.maxWidth >= 150;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: onToggle,
                      icon: Icon(extended ? LucideIcons.panelLeftClose : LucideIcons.menu),
                      tooltip: extended ? 'Ocultar nombres' : 'Mostrar nombres',
                      color: AppColors.primary,
                    ),
                    if (showLabels)
                      Expanded(
                        child: Text(
                          'Menú',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              for (var i = 0; i < _destinations.length; i++)
                _SidebarTile(
                  destination: _destinations[i],
                  selected: selectedIndex == i,
                  showLabels: showLabels,
                  onTap: () => onSelected(i),
                ),
              const Spacer(),
              const Divider(height: 1),
              const SizedBox(height: 4),
              _SidebarTile(
                destination: _settings,
                selected: selectedIndex == _settingsIndex,
                showLabels: showLabels,
                onTap: () => onSelected(_settingsIndex),
              ),
              const SizedBox(height: 10),
            ],
          );
        },
      ),
    );
  }
}

/// Elemento de la barra lateral con icono y, si la barra está extendida, su
/// nombre.
class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.destination,
    required this.selected,
    required this.showLabels,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final bool showLabels;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected ? AppColors.primary : AppColors.muted;

    final tile = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.control),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.control),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              mainAxisAlignment: showLabels
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? destination.selectedIcon : destination.icon,
                  color: color,
                  size: 22,
                ),
                if (showLabels) ...[
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: color,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    // Sin nombres, el título aparece al pasar el puntero.
    return showLabels ? tile : Tooltip(message: destination.label, child: tile);
  }
}
