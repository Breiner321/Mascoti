import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import '../data/shop_providers.dart';
import '../kernel/mascoti_plugin.dart';
import '../kernel/plugin_registry.dart';
import '../notificaciones/presentation/notification_bell.dart';
import '../router/core_routes.dart';
import '../theme/app_theme.dart';
import 'brand_logo.dart';
import 'sos_button.dart';

/// Estructura común de la app con sesión: encabezado morado + barra inferior
/// armada con las pestañas que aportan los plugins del rol actual.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final registry = ref.watch(pluginRegistryProvider);
    final destinations = registry.destinationsFor(user.role);
    final selected = _selectedIndex(destinations);
    final isOwner = user.role == UserRole.dueno;

    return Scaffold(
      appBar: _ShellHeader(
        // Carrito y SOS solo para el dueño y solo si su plugin está activo.
        showCart: isOwner && registry.isEnabled('tienda'),
        showSos: isOwner && registry.isEnabled('sos'),
      ),
      body: SafeArea(child: child),
      // NavigationBar necesita al menos 2 pestañas.
      bottomNavigationBar: destinations.length < 2
          ? null
          : MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: _labelScaler(context, [for (final d in destinations) d.label]),
              ),
              child: NavigationBar(
                selectedIndex: selected < 0 ? 0 : selected,
                onDestinationSelected: (i) => context.go(destinations[i].path),
                destinations: [
                  for (final d in destinations)
                    NavigationDestination(
                      icon: _BadgedIcon(icon: d.icon, badge: d.badge),
                      selectedIcon: _BadgedIcon(icon: d.selectedIcon ?? d.icon, badge: d.badge),
                      label: d.label,
                    ),
                ],
              ),
            ),
    );
  }

  /// Tope de NavigationBar para el tamaño de sus etiquetas.
  static const _maxLabelScale = 1.3;

  /// Con 6 pestañas (clínica) en un teléfono angosto o con letra grande, una
  /// etiqueta larga ("Solicitudes") se partía en dos líneas y subía su ícono.
  /// Se reduce el tamaño de las etiquetas solo lo necesario para que todas
  /// quepan en una línea; si ya caben, no cambia nada.
  static TextScaler _labelScaler(BuildContext context, List<String> labels) {
    final media = MediaQuery.of(context);
    final userScale = media.textScaler.clamp(maxScaleFactor: _maxLabelScale).scale(100) / 100;
    final style = (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
        .copyWith(fontWeight: FontWeight.w700);
    var widest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    // Margen de 4 dp a cada lado de la etiqueta.
    final perTab = media.size.width / labels.length - 8;
    if (widest <= 0 || perTab <= 0) return TextScaler.linear(userScale);
    return TextScaler.linear(math.min(userScale, perTab / widest));
  }

  /// Pestaña cuya ruta coincide con la ubicación actual (la más específica).
  int _selectedIndex(List<PluginDestination> destinations) {
    var best = -1;
    var bestLength = -1;
    for (var i = 0; i < destinations.length; i++) {
      final path = destinations[i].path;
      if (PluginRegistry.isUnder(location, path) && path.length > bestLength) {
        best = i;
        bestLength = path.length;
      }
    }
    return best;
  }
}

/// Encabezado morado de los mockups: logo a la izquierda; carrito, SOS,
/// notificaciones (RF-13) y perfil a la derecha. El perfil no está en el mockup, pero es el único
/// camino a "Cerrar sesión" (RF-03).
class _ShellHeader extends StatelessWidget implements PreferredSizeWidget {
  const _ShellHeader({required this.showCart, required this.showSos});

  final bool showCart;
  final bool showSos;

  /// Altura para botones de 48 dp (Cambio 3).
  @override
  Size get preferredSize => const Size.fromHeight(76);

  /// El encabezado crece poco con el texto grande: es una barra de íconos y
  /// el logo; el resto de la app sí llega a 200 % (Cambio 3).
  static const _maxHeaderTextScale = 1.3;

  /// Por debajo de este ancho no caben el logo con la palabra "Mascoti" y
  /// los cuatro botones (teléfonos de 360–412 dp): se muestra solo la huella
  /// y el texto del encabezado no crece, para que "Perfil" no quede cortado.
  static const _compactBelowWidth = 430.0;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < _compactBelowWidth;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: compact ? 1.0 : _maxHeaderTextScale,
      child: _build(context, compact: compact),
    );
  }

  Widget _build(BuildContext context, {required bool compact}) {
    return Material(
      color: AppColors.primary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: preferredSize.height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            // Cambio 3: con lector de pantalla el SOS es lo primero que se
            // anuncia del encabezado (un solo gesto para llegar a él).
            child: Semantics(
              explicitChildNodes: true,
              child: Row(
                children: [
                  Semantics(
                    sortKey: const OrdinalSortKey(1),
                    child: compact ? const BrandLogo.mark(size: 40) : const BrandLogo.wordmark(),
                  ),
                  const Spacer(),
                  if (showCart)
                    Semantics(
                      sortKey: const OrdinalSortKey(2),
                      child: const _CartButton(),
                    ),
                  if (showSos)
                    Semantics(sortKey: const OrdinalSortKey(0), child: const SosButton()),
                  Semantics(sortKey: const OrdinalSortKey(3), child: const NotificationBell()),
                  Semantics(
                    sortKey: const OrdinalSortKey(4),
                    child: _HeaderButton(
                      tooltip: 'Perfil',
                      icon: Icons.account_circle_outlined,
                      onPressed: () => context.go(CoreRoutes.profile),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón cuadrado translúcido del encabezado (carrito, perfil).
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          backgroundColor: AppColors.onPrimaryTranslucent,
          foregroundColor: AppColors.onPrimary,
          // Cambio 3: área táctil mínima de 48×48 dp.
          fixedSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// Carrito del encabezado (RF-12) con el número de unidades. La ruta es la
/// del plugin tienda, escrita tal cual (el core no importa plugins).
class _CartButton extends ConsumerWidget {
  const _CartButton();

  static const cartRoute = '/tienda/carrito';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Sin conexión o con error, el carrito se ve sin número.
    final count = ref.watch(cartCountProvider);
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: IconButton(
        tooltip: count == 0 ? 'Carrito' : 'Carrito, $count ${count == 1 ? 'producto' : 'productos'}',
        onPressed: () => context.push(cartRoute),
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? '99+' : '$count'),
          child: const Icon(Icons.shopping_cart_outlined),
        ),
        style: IconButton.styleFrom(
          backgroundColor: AppColors.onPrimaryTranslucent,
          foregroundColor: AppColors.onPrimary,
          fixedSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// Ícono de una pestaña con el contador opcional del plugin.
class _BadgedIcon extends ConsumerWidget {
  const _BadgedIcon({required this.icon, required this.badge});

  final IconData icon;
  final ProviderListenable<int>? badge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = badge;
    final count = source == null ? 0 : ref.watch(source);
    return Badge(
      isLabelVisible: count > 0,
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon),
    );
  }
}
