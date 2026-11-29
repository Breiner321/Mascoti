import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mascoti/core/auth/auth_providers.dart';
import 'package:mascoti/core/auth/domain/app_user.dart';
import 'package:mascoti/core/data/shop_providers.dart';
import 'package:mascoti/core/domain/cart_item.dart';
import 'package:mascoti/core/kernel/mascoti_plugin.dart';
import 'package:mascoti/core/kernel/plugin_registry.dart';
import 'package:mascoti/core/theme/app_theme.dart';
import 'package:mascoti/core/widgets/app_shell.dart';

import '../a11y.dart';
import 'fake_plugins.dart';

void main() {
  const owner = AppUser(
    uid: 'u1',
    email: 'ana@correo.co',
    displayName: 'Ana',
    role: UserRole.dueno,
  );
  const clinic = AppUser(
    uid: 'v1',
    email: 'vet@correo.co',
    displayName: 'Vet',
    role: UserRole.clinica,
  );

  Future<void> pumpShell(
    WidgetTester tester, {
    required AppUser user,
    required List<String> plugins,
    List<CartItem> cart = const [],
  }) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWithValue(user),
            cartProvider.overrideWith((ref) => Stream.value(cart)),
            pluginRegistryProvider.overrideWithValue(PluginRegistry([
              for (final id in plugins)
                FakePlugin(id, roles: {UserRole.dueno, UserRole.clinica}),
            ])),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AppShell(location: '/mascotas', child: SizedBox()),
          ),
        ),
      );

  final cart = find.byTooltip('Carrito');
  final sos = find.text('SOS');

  testWidgets('siempre muestra el logo y el acceso al perfil', (tester) async {
    await pumpShell(tester, user: owner, plugins: ['mascotas']);
    expect(find.text('Mascoti'), findsOneWidget);
    expect(find.byTooltip('Perfil'), findsOneWidget);
  });

  testWidgets('teléfono angosto con letra grande: el perfil se ve completo, sin desbordes',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    useLargeText(tester);
    final handle = tester.ensureSemantics();
    await pumpShell(tester, user: owner, plugins: ['mascotas', 'tienda', 'sos']);

    expectNoOverflow(tester);
    final profile = tester.getRect(find.byTooltip('Perfil'));
    expect(profile.right, lessThanOrEqualTo(360));
    expect(find.byTooltip('Carrito'), findsOneWidget);
    expect(find.text('SOS'), findsOneWidget);
    // El logo sigue anunciándose aunque se vea solo la huella.
    expect(find.bySemanticsLabel('Mascoti'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('clínica con 6 pestañas en teléfono angosto: cada etiqueta en una línea',
      (tester) async {
    // Error del APK 1.0.0: "Solicitudes" se partía en dos líneas y su ícono
    // quedaba más arriba que los demás.
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    useLargeText(tester, scale: 1.3);
    const labels = ['Agenda', 'Pacientes', 'Solicitudes', 'Servicios', 'Inventario', 'Mensajes'];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(clinic),
          cartProvider.overrideWith((ref) => Stream.value(const <CartItem>[])),
          pluginRegistryProvider.overrideWithValue(PluginRegistry([
            FakePlugin('clinica', roles: {UserRole.clinica}, tabs: [
              for (var i = 0; i < labels.length; i++)
                PluginDestination(label: labels[i], icon: Icons.circle, path: '/t$i', order: i),
            ]),
          ])),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AppShell(location: '/t0', child: SizedBox()),
        ),
      ),
    );

    expectNoOverflow(tester);
    final oneLine = tester.getSize(find.text('Agenda')).height;
    final iconY = tester.getCenter(find.byIcon(Icons.circle).first).dy;
    for (final label in labels) {
      expect(tester.getSize(find.text(label)).height, oneLine, reason: label);
    }
    for (final icon in tester.widgetList(find.byIcon(Icons.circle))) {
      expect(tester.getCenter(find.byWidget(icon)).dy, iconY);
    }
  });

  testWidgets('sin tienda ni sos no hay carrito ni SOS', (tester) async {
    await pumpShell(tester, user: owner, plugins: ['mascotas']);
    expect(cart, findsNothing);
    expect(sos, findsNothing);
  });

  testWidgets('el dueño ve carrito y SOS si sus plugins están activos',
      (tester) async {
    await pumpShell(tester, user: owner, plugins: ['mascotas', 'tienda', 'sos']);
    expect(cart, findsOneWidget);
    expect(sos, findsOneWidget);
  });

  testWidgets('el SOS se anuncia "Emergencia, botón" (RF-10)', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpShell(tester, user: owner, plugins: ['mascotas', 'sos']);
    final node = tester.getSemantics(find.bySemanticsLabel('Emergencia'));
    expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('la clínica nunca ve carrito ni SOS', (tester) async {
    await pumpShell(tester, user: clinic, plugins: ['clinica', 'tienda', 'sos']);
    expect(cart, findsNothing);
    expect(sos, findsNothing);
  });

  testWidgets('el carrito muestra cuántas unidades tiene (RF-12)', (tester) async {
    const item = CartItem(productId: 'p1', clinicId: 'c1', nombre: 'Collar', precio: 1000, cantidad: 2);
    await pumpShell(
      tester,
      user: owner,
      plugins: ['mascotas', 'tienda'],
      cart: [item, item.copyWith(cantidad: 1)],
    );
    await tester.pump();
    expect(find.byTooltip('Carrito, 3 productos'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });
}
