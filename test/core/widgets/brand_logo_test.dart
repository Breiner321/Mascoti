import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mascoti/core/theme/app_theme.dart';
import 'package:mascoti/core/widgets/brand_logo.dart';

void main() {
  tearDown(() => AppTheme.light());

  String assetOf(WidgetTester tester) =>
      ((tester.widget<Image>(find.byType(Image)).image) as AssetImage).assetName;

  Future<void> pump(WidgetTester tester, Widget logo, {ThemeData? theme}) =>
      tester.pumpWidget(MaterialApp(theme: theme ?? AppTheme.light(), home: Scaffold(body: Center(child: logo))));

  testWidgets('logo completo: versión normal en claro y la clara en modo oscuro', (tester) async {
    await pump(tester, const BrandLogo.full());
    expect(assetOf(tester), BrandLogo.fullAsset);
    expect(find.bySemanticsLabel('Mascoti, Tu Veterinario Digital'), findsOneWidget);

    await pump(tester, const BrandLogo.full(), theme: AppTheme.of(AppPalette.dark));
    expect(assetOf(tester), BrandLogo.fullDarkAsset);
  });

  testWidgets('el símbolo va sin cuadro de fondo (transparente)', (tester) async {
    await pump(tester, const BrandLogo.mark(size: 40), theme: AppTheme.of(AppPalette.dark));
    expect(assetOf(tester), BrandLogo.symbolAsset);
    expect(find.byType(DecoratedBox), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Container && w.decoration != null), findsNothing);
    expect(find.bySemanticsLabel('Mascoti'), findsOneWidget);
  });
}
