import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Vacuna registrada por el dueño (Cambio 8): control personal de las
/// vacunas que la mascota ya tenía o que le pusieron fuera de Mascoti, con
/// recordatorio de la próxima dosis. `pets/{petId}/vacunasDueno/{id}`.
@immutable
class OwnerVaccine {
  const OwnerVaccine({
    required this.id,
    required this.petId,
    required this.ownerUid,
    required this.nombre,
    required this.fechaAplicacion,
    this.frecuenciaMeses,
    this.notas,
  });

  factory OwnerVaccine.fromMap(String petId, String id, Map<String, dynamic> map) {
    final notas = (map['notas'] as String?)?.trim();
    return OwnerVaccine(
      id: id,
      petId: petId,
      ownerUid: map['ownerUid'] as String? ?? '',
      nombre: map['nombre'] as String? ?? '',
      fechaAplicacion: (map['fechaAplicacion'] as Timestamp?)?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      frecuenciaMeses: (map['frecuenciaMeses'] as num?)?.toInt(),
      notas: notas == null || notas.isEmpty ? null : notas,
    );
  }

  final String id;
  final String petId;
  final String ownerUid;
  final String nombre;
  final DateTime fechaAplicacion;

  /// Cada cuántos meses se repite; null = no se repite.
  final int? frecuenciaMeses;
  final String? notas;

  /// Fecha de aplicación + la frecuencia (null si no se repite).
  DateTime? get fechaProximaDosis {
    final months = frecuenciaMeses;
    return months == null ? null : addMonths(fechaAplicacion, months);
  }

  Map<String, dynamic> toMap() {
    final next = fechaProximaDosis;
    return {
      'ownerUid': ownerUid,
      'nombre': nombre.trim(),
      'fechaAplicacion': Timestamp.fromDate(fechaAplicacion),
      'frecuenciaMeses': frecuenciaMeses,
      'fechaProximaDosis': next == null ? null : Timestamp.fromDate(next),
      'notas': (notas?.trim().isEmpty ?? true) ? null : notas!.trim(),
    };
  }

  OwnerVaccine copyWith({
    String? id,
    String? nombre,
    DateTime? fechaAplicacion,
    int? Function()? frecuenciaMeses,
    String? Function()? notas,
  }) =>
      OwnerVaccine(
        id: id ?? this.id,
        petId: petId,
        ownerUid: ownerUid,
        nombre: nombre ?? this.nombre,
        fechaAplicacion: fechaAplicacion ?? this.fechaAplicacion,
        frecuenciaMeses: frecuenciaMeses == null ? this.frecuenciaMeses : frecuenciaMeses(),
        notas: notas == null ? this.notas : notas(),
      );

  @override
  bool operator ==(Object other) =>
      other is OwnerVaccine &&
      other.id == id &&
      other.petId == petId &&
      other.ownerUid == ownerUid &&
      other.nombre == nombre &&
      other.fechaAplicacion == fechaAplicacion &&
      other.frecuenciaMeses == frecuenciaMeses &&
      other.notas == notas;

  @override
  int get hashCode =>
      Object.hash(id, petId, ownerUid, nombre, fechaAplicacion, frecuenciaMeses, notas);
}

/// [date] + [months] sin pasarse de mes: 31 ene + 1 mes = 28 (o 29) feb.
DateTime addMonths(DateTime date, int months) {
  final total = date.month - 1 + months;
  final year = date.year + total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, date.day > lastDay ? lastDay : date.day);
}

/// Opciones de "¿Cada cuánto se repite?" (iguales a firestore.rules).
abstract final class VaccineFrequency {
  static const options = [1, 2, 3, 6, 12, 24, 36];

  static String label(int? months) => switch (months) {
        null => 'No se repite',
        1 => 'Cada mes',
        12 => 'Cada año',
        24 => 'Cada 2 años',
        36 => 'Cada 3 años',
        final m => 'Cada $m meses',
      };
}

/// Límites y validaciones del formulario (iguales a firestore.rules).
abstract final class OwnerVaccineRules {
  static const minNombre = 2;
  static const maxNombre = 80;
  static const maxNotas = 200;

  static String? validateNombre(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escribe el nombre de la vacuna';
    if (v.length < minNombre || v.length > maxNombre) {
      return 'El nombre debe tener entre $minNombre y $maxNombre caracteres';
    }
    return null;
  }

  static String? validateNotas(String? value) {
    final v = value?.trim() ?? '';
    return v.length > maxNotas ? 'Máximo $maxNotas caracteres' : null;
  }

  /// La vacuna ya se aplicó: no puede ser una fecha futura.
  static String? validateFecha(DateTime? value, DateTime today) {
    if (value == null) return 'Elige la fecha en que se aplicó';
    final day = DateTime(today.year, today.month, today.day);
    if (DateTime(value.year, value.month, value.day).isAfter(day)) {
      return 'La fecha de aplicación no puede ser futura';
    }
    return null;
  }
}

/// Estado de la próxima dosis, con texto (no solo color, Cambio 3).
enum VaccineStatus {
  sinRefuerzo('Sin refuerzo'),
  alDia('Al día'),
  pronto('Próxima dosis pronto'),
  vencida('Dosis vencida');

  const VaccineStatus(this.label);

  final String label;

  /// "Pronto": faltan [soonDays] días o menos.
  static const soonDays = 30;

  static VaccineStatus of(DateTime? next, DateTime today) {
    if (next == null) return sinRefuerzo;
    final day = DateTime(today.year, today.month, today.day);
    final nextDay = DateTime(next.year, next.month, next.day);
    if (nextDay.isBefore(day)) return vencida;
    if (nextDay.difference(day).inDays <= soonDays) return pronto;
    return alDia;
  }
}
