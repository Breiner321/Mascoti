import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/owner_vaccines_repository.dart';
import '../domain/owner_vaccine.dart';

final ownerVaccinesRepositoryProvider = Provider<OwnerVaccinesRepository>(
  (ref) => OwnerVaccinesRepository(),
);

/// Vacunas registradas por el dueño de una mascota (Cambio 8), en tiempo real.
final ownerVaccinesProvider = StreamProvider.autoDispose.family<List<OwnerVaccine>, String>(
  (ref, petId) => ref.watch(ownerVaccinesRepositoryProvider).watch(petId),
  retry: (_, __) => null,
);

/// "Hoy" para el estado de las dosis; se reemplaza en las pruebas.
final vaccinesClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
