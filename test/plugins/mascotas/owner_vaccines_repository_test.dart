import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mascoti/plugins/mascotas/data/owner_vaccines_repository.dart';
import 'package:mascoti/plugins/mascotas/domain/owner_vaccine.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late OwnerVaccinesRepository repo;

  OwnerVaccine rabia({int? cada = 12, String nombre = 'Rabia'}) => OwnerVaccine(
        id: 'v1',
        petId: 'p1',
        ownerUid: 'ana',
        nombre: nombre,
        fechaAplicacion: DateTime(2026, 3, 10),
        frecuenciaMeses: cada,
      );

  Future<Map<String, dynamic>?> scheduled() async =>
      (await firestore.doc('vacunasProgramadas/dueno_v1').get()).data();

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repo = OwnerVaccinesRepository(firestore: firestore, waitForWrite: (w) => w.then((_) => true));
  });

  group('addMonths', () {
    test('suma meses sin pasarse del último día', () {
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(addMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
      expect(addMonths(DateTime(2026, 11, 15), 3), DateTime(2027, 2, 15));
      expect(addMonths(DateTime(2026, 3, 10), 36), DateTime(2029, 3, 10));
    });
  });

  test('crear con frecuencia guarda la vacuna y su recordatorio', () async {
    expect(await repo.save(rabia()), isTrue);

    final doc = (await firestore.doc('pets/p1/vacunasDueno/v1').get()).data()!;
    expect(doc['nombre'], 'Rabia');
    expect(doc['frecuenciaMeses'], 12);
    expect((doc['fechaProximaDosis'] as Timestamp).toDate(), DateTime(2027, 3, 10));
    expect(doc['createdAt'], isNotNull);

    final r = (await scheduled())!;
    expect(r['origen'], 'dueno');
    expect(r['vacunaId'], 'v1');
    expect(r['vacuna'], 'Rabia');
    expect(r['notificado'], isFalse);
    expect((r['fechaProximaDosis'] as Timestamp).toDate(), DateTime(2027, 3, 10));
  });

  test('sin frecuencia no hay recordatorio', () async {
    await repo.save(rabia(cada: null));
    expect((await firestore.doc('pets/p1/vacunasDueno/v1').get()).data()!['fechaProximaDosis'], isNull);
    expect(await scheduled(), isNull);
  });

  test('corregir: cambia la fecha del recordatorio y lo quita si ya no se repite', () async {
    await repo.save(rabia());
    await firestore.doc('vacunasProgramadas/dueno_v1').update({'notificado': true});

    await repo.save(rabia(cada: 6), previous: rabia());
    final r = (await scheduled())!;
    expect((r['fechaProximaDosis'] as Timestamp).toDate(), DateTime(2026, 9, 10));
    expect(r['notificado'], isFalse);
    expect((await firestore.doc('pets/p1/vacunasDueno/v1').get()).data()!['updatedAt'], isNotNull);

    await repo.save(rabia(cada: null), previous: rabia(cada: 6));
    expect(await scheduled(), isNull);
  });

  test('corregir solo las notas no vuelve a avisar', () async {
    await repo.save(rabia());
    await firestore.doc('vacunasProgramadas/dueno_v1').update({'notificado': true});
    await repo.save(rabia().copyWith(notas: () => 'Refuerzo en la vet'), previous: rabia());
    expect((await scheduled())!['notificado'], isTrue);
  });

  test('borrar quita la vacuna y su recordatorio', () async {
    await repo.save(rabia());
    await repo.delete(rabia());
    expect((await firestore.doc('pets/p1/vacunasDueno/v1').get()).exists, isFalse);
    expect(await scheduled(), isNull);
  });

  test('la lista llega de la más reciente a la más antigua', () async {
    await repo.save(rabia());
    await repo.save(OwnerVaccine(
      id: 'v2',
      petId: 'p1',
      ownerUid: 'ana',
      nombre: 'Moquillo',
      fechaAplicacion: DateTime(2026, 8, 1),
    ));
    final list = await repo.watch('p1').first;
    expect([for (final v in list) v.nombre], ['Moquillo', 'Rabia']);
  });

  group('validaciones', () {
    test('nombre, notas y fecha', () {
      expect(OwnerVaccineRules.validateNombre(''), 'Escribe el nombre de la vacuna');
      expect(OwnerVaccineRules.validateNombre('R'), isNotNull);
      expect(OwnerVaccineRules.validateNombre('Rabia'), isNull);
      expect(OwnerVaccineRules.validateNotas('x' * 201), 'Máximo 200 caracteres');
      final today = DateTime(2026, 11, 29, 15);
      expect(OwnerVaccineRules.validateFecha(null, today), isNotNull);
      expect(OwnerVaccineRules.validateFecha(DateTime(2026, 11, 30), today),
          'La fecha de aplicación no puede ser futura');
      expect(OwnerVaccineRules.validateFecha(DateTime(2026, 11, 29), today), isNull);
    });

    test('estado de la próxima dosis', () {
      final today = DateTime(2026, 11, 29);
      expect(VaccineStatus.of(null, today), VaccineStatus.sinRefuerzo);
      expect(VaccineStatus.of(DateTime(2026, 11, 28), today), VaccineStatus.vencida);
      expect(VaccineStatus.of(DateTime(2026, 12, 20), today), VaccineStatus.pronto);
      expect(VaccineStatus.of(DateTime(2027, 6, 1), today), VaccineStatus.alDia);
    });
  });
}
