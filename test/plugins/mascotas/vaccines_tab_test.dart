import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mascoti/core/auth/auth_providers.dart';
import 'package:mascoti/core/auth/domain/app_user.dart';
import 'package:mascoti/core/data/medical_records_providers.dart';
import 'package:mascoti/core/domain/medical_record.dart';
import 'package:mascoti/core/theme/app_theme.dart';
import 'package:mascoti/plugins/mascotas/data/owner_vaccines_repository.dart';
import 'package:mascoti/plugins/mascotas/domain/owner_vaccine.dart';
import 'package:mascoti/plugins/mascotas/presentation/owner_vaccines_providers.dart';
import 'package:mascoti/plugins/mascotas/presentation/vaccines_tab.dart';
import 'package:mascoti/plugins/mascotas/presentation/widgets/owner_vaccine_form_sheet.dart';

import '../../a11y.dart';

void main() {
  late FakeFirebaseFirestore firestore;

  final today = DateTime(2026, 11, 29, 10);

  tearDown(() => AppTheme.light());

  MedicalRecord record() => MedicalRecord(
        id: 'r1',
        petId: 'p1',
        clinicId: 'c1',
        clinicNombre: 'Vet Norte',
        fecha: DateTime(2026, 6, 1),
        diagnostico: 'Control',
        vacunas: [
          Vaccine(
            nombre: 'Moquillo',
            lote: 'L1',
            fechaAplicacion: DateTime(2026, 6, 1),
            fechaProximaDosis: DateTime(2026, 12, 10),
          ),
        ],
      );

  Future<void> pump(WidgetTester tester,
      {List<MedicalRecord> records = const [], ThemeData? theme}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    firestore = FakeFirebaseFirestore();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(const AppUser(
            uid: 'ana', email: 'ana@example.com', displayName: 'Ana', role: UserRole.dueno)),
        ownerVaccinesRepositoryProvider.overrideWithValue(OwnerVaccinesRepository(
            firestore: firestore, waitForWrite: (w) => w.then((_) => true))),
        medicalRecordsProvider('p1').overrideWith((ref) => Stream.value(records)),
        vaccinesClockProvider.overrideWithValue(() => today),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: const Scaffold(body: VaccinesTab(petId: 'p1')),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> addRabia(WidgetTester tester, {required String frequency}) async {
    await tester.tap(find.text(VaccinesTab.addLabel));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Nombre de la vacuna'), 'Rabia');
    await tester.tap(find.text('Elegir fecha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('No se repite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(frequency).last);
    await tester.pumpAndSettle();
  }

  testWidgets('sin vacunas: explica y deja agregar la primera', (tester) async {
    await pump(tester);
    expect(find.text(VaccinesTab.emptyTitle), findsOneWidget);
    expect(find.text(VaccinesTab.addLabel), findsOneWidget);
  });

  testWidgets('agregar una vacuna que se repite cada año: muestra la próxima dosis y la guarda',
      (tester) async {
    await pump(tester);
    await addRabia(tester, frequency: 'Cada año');
    // Aplicada hoy (29 nov 2026) → próxima dosis el 29 nov 2027.
    expect(find.textContaining('Próxima dosis:'), findsOneWidget);

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text(OwnerVaccineFormSheet.saved), findsOneWidget);

    final saved = await firestore.collection('pets/p1/vacunasDueno').get();
    expect(saved.docs.single.data()['frecuenciaMeses'], 12);
    expect((await firestore.collection('vacunasProgramadas').get()).docs.single.id,
        startsWith('dueno_'));
    expect(find.text('Rabia'), findsOneWidget);
    expect(find.text('Registrada por ti'), findsOneWidget);
    expect(find.text(VaccineStatus.alDia.label), findsOneWidget);
  });

  testWidgets('el formulario no guarda sin nombre ni fecha', (tester) async {
    await pump(tester);
    await tester.tap(find.text(VaccinesTab.addLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el nombre de la vacuna'), findsOneWidget);
    expect(find.text('Elige la fecha en que se aplicó'), findsOneWidget);
    expect((await firestore.collection('pets/p1/vacunasDueno').get()).docs, isEmpty);
  });

  testWidgets('las vacunas de la clínica se ven (sin editar) con su estado', (tester) async {
    await pump(tester, records: [record()]);
    expect(find.text('Moquillo'), findsOneWidget);
    expect(find.text('Aplicada en Vet Norte'), findsOneWidget);
    // 10 dic está a menos de 30 días.
    expect(find.text(VaccineStatus.pronto.label), findsOneWidget);
    await tester.tap(find.text('Moquillo'));
    await tester.pumpAndSettle();
    expect(find.text('Editar vacuna'), findsNothing);
  });

  testWidgets('editar y eliminar una vacuna propia', (tester) async {
    await pump(tester);
    await OwnerVaccinesRepository(firestore: firestore, waitForWrite: (w) => w.then((_) => true))
        .save(OwnerVaccine(
      id: 'v1',
      petId: 'p1',
      ownerUid: 'ana',
      nombre: 'Rabia',
      fechaAplicacion: DateTime(2025, 1, 10),
      frecuenciaMeses: 12,
    ));
    await tester.pumpAndSettle();
    // Próxima dosis el 10 ene 2026: ya pasó.
    expect(find.text(VaccineStatus.vencida.label), findsOneWidget);

    await tester.tap(find.text('Rabia'));
    await tester.pumpAndSettle();
    expect(find.text('Editar vacuna'), findsOneWidget);
    await tester.tap(find.text('Eliminar vacuna'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text(OwnerVaccineFormSheet.deleted), findsOneWidget);
    expect((await firestore.collection('pets/p1/vacunasDueno').get()).docs, isEmpty);
    expect((await firestore.collection('vacunasProgramadas').get()).docs, isEmpty);
  });

  testWidgets('accesible, al 200 % y en modo oscuro', (tester) async {
    useLargeText(tester);
    await pump(tester, records: [record()], theme: AppTheme.of(AppPalette.dark));
    expectNoOverflow(tester);
    await expectAccessible(tester);
    await tester.tap(find.text(VaccinesTab.addLabel));
    await tester.pumpAndSettle();
    expectNoOverflow(tester);
    await expectAccessible(tester);
  });
}
