import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/data/offline_write.dart';
import '../domain/owner_vaccine.dart';
import 'pets_repository.dart';

/// Vacunas registradas por el dueño (Cambio 8).
///
/// - Vacuna: `pets/{petId}/vacunasDueno/{id}`.
/// - Si se repite, su recordatorio `vacunasProgramadas/dueno_{id}` va en el
///   mismo lote: la tarea diaria del servidor (RF-13) avisa unos días antes,
///   igual que con las vacunas que registra una clínica.
class OwnerVaccinesRepository {
  OwnerVaccinesRepository({
    FirebaseFirestore? firestore,
    Future<bool> Function(Future<void> write)? waitForWrite,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _waitForWrite = waitForWrite ?? awaitWrite;

  final FirebaseFirestore _firestore;

  /// true si el servidor confirmó; false si quedó en cola sin conexión.
  final Future<bool> Function(Future<void> write) _waitForWrite;

  CollectionReference<Map<String, dynamic>> _vaccines(String petId) =>
      _firestore.collection('pets').doc(petId).collection('vacunasDueno');

  static String scheduledId(String vaccineId) => 'dueno_$vaccineId';

  DocumentReference<Map<String, dynamic>> _scheduled(String vaccineId) =>
      _firestore.collection('vacunasProgramadas').doc(scheduledId(vaccineId));

  /// Vacunas de la mascota, la más reciente primero.
  Stream<List<OwnerVaccine>> watch(String petId) => _vaccines(petId)
      .orderBy('fechaAplicacion', descending: true)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) OwnerVaccine.fromMap(petId, d.id, d.data())]);

  /// Id para una vacuna nueva.
  String newId(String petId) => _vaccines(petId).doc().id;

  /// Crea (sin [previous]) o corrige la vacuna y ajusta su recordatorio.
  /// Devuelve false si quedó guardada en el teléfono sin conexión.
  ///
  /// El recordatorio solo se reescribe si cambió el nombre o la fecha (así
  /// no se vuelve a avisar de lo mismo) y solo se borra si existía: borrar
  /// uno que no existe haría fallar el lote en firestore.rules.
  Future<bool> save(OwnerVaccine vaccine, {OwnerVaccine? previous}) {
    final isNew = previous == null;
    final ref = _vaccines(vaccine.petId).doc(vaccine.id);
    final batch = _firestore.batch()
      ..set(ref, {
        ...vaccine.toMap(),
        if (isNew) 'createdAt': FieldValue.serverTimestamp(),
        if (!isNew) 'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: !isNew));
    final next = vaccine.fechaProximaDosis;
    final before = previous?.fechaProximaDosis;
    if (next == null) {
      if (before != null) batch.delete(_scheduled(vaccine.id));
    } else if (before != next || previous?.nombre.trim() != vaccine.nombre.trim()) {
      batch.set(_scheduled(vaccine.id), {
        'petId': vaccine.petId,
        'ownerUid': vaccine.ownerUid,
        'origen': 'dueno',
        'vacunaId': vaccine.id,
        'vacuna': vaccine.nombre.trim(),
        'fechaProximaDosis': Timestamp.fromDate(next),
        // Una fecha nueva vuelve a avisar.
        'notificado': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    return _commit(batch);
  }

  /// Borra la vacuna y, si tenía, su recordatorio.
  Future<bool> delete(OwnerVaccine vaccine) {
    final batch = _firestore.batch();
    if (vaccine.fechaProximaDosis != null) batch.delete(_scheduled(vaccine.id));
    batch.delete(_vaccines(vaccine.petId).doc(vaccine.id));
    return _commit(batch);
  }

  Future<bool> _commit(WriteBatch batch) async {
    try {
      return await _waitForWrite(batch.commit());
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw const PetPermissionDenied();
      rethrow;
    }
  }
}
