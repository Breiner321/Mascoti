import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/data/medical_records_providers.dart';
import '../../../core/domain/medical_record.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/owner_vaccine.dart';
import 'date_label.dart';
import 'owner_vaccines_providers.dart';
import 'widgets/owner_vaccine_form_sheet.dart';

/// Pestaña "Vacunas" de la ficha (Cambio 8): las vacunas que registró el
/// dueño (las puede agregar, corregir y borrar) junto con las que aplicaron
/// las clínicas en el historial (solo lectura), con el estado de la próxima
/// dosis.
class VaccinesTab extends ConsumerWidget {
  const VaccinesTab({super.key, required this.petId});

  final String petId;

  static const emptyTitle = 'Aún no hay vacunas registradas';
  static const addLabel = 'Agregar vacuna';

  void _add(BuildContext context, WidgetRef ref) {
    final uid = ref.read(currentUserProvider)?.uid;
    if (uid == null) return;
    showOwnerVaccineForm(
      context,
      initial: OwnerVaccine(
        id: ref.read(ownerVaccinesRepositoryProvider).newId(petId),
        petId: petId,
        ownerUid: uid,
        nombre: '',
        fechaAplicacion: ref.read(vaccinesClockProvider)(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownerVaccinesProvider(petId));
    final records = ref.watch(medicalRecordsProvider(petId));
    final today = ref.watch(vaccinesClockProvider)();

    if (own.hasError || records.hasError) {
      return _Message(
        text: 'No pudimos cargar las vacunas. Verifica tu conexión.',
        onRetry: () {
          ref.invalidate(ownerVaccinesProvider(petId));
          ref.invalidate(medicalRecordsProvider(petId));
        },
      );
    }
    final ownList = own.value;
    final recordList = records.value;
    if (ownList == null || recordList == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final entries = [
      for (final v in ownList) _Entry.own(v),
      for (final r in recordList)
        for (final v in r.vacunas) _Entry.clinic(v, r.clinicNombre),
    ]..sort((a, b) => b.aplicada.compareTo(a.aplicada));

    final add = FilledButton.icon(
      onPressed: () => _add(context, ref),
      icon: const Icon(Icons.add),
      label: const Text(addLabel),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
    );

    if (entries.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: [
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: AppColors.primaryContainer, shape: BoxShape.circle),
              child: Icon(Icons.vaccines_outlined, size: 48, color: AppColors.primary),
            ),
          ),
          const SizedBox(height: 16),
          Text(emptyTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Agrega las vacunas que ya tiene tu mascota y te avisaremos cuando le '
            'toque la siguiente dosis.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 20),
          add,
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        add,
        const SizedBox(height: 16),
        for (final e in entries) _VaccineCard(entry: e, today: today),
      ],
    );
  }
}

/// Una vacuna de la lista: del dueño (editable) o de una clínica.
class _Entry {
  _Entry.own(OwnerVaccine this.own)
      : nombre = own.nombre,
        aplicada = own.fechaAplicacion,
        proxima = own.fechaProximaDosis,
        origen = 'Registrada por ti';

  _Entry.clinic(Vaccine v, String clinica)
      : own = null,
        nombre = v.nombre,
        aplicada = v.fechaAplicacion,
        proxima = v.fechaProximaDosis,
        origen = 'Aplicada en $clinica';

  final OwnerVaccine? own;
  final String nombre;
  final DateTime aplicada;
  final DateTime? proxima;
  final String origen;
}

class _VaccineCard extends StatelessWidget {
  const _VaccineCard({required this.entry, required this.today});

  final _Entry entry;
  final DateTime today;

  IconData get _statusIcon => switch (VaccineStatus.of(entry.proxima, today)) {
        VaccineStatus.sinRefuerzo => Icons.remove_circle_outline,
        VaccineStatus.alDia => Icons.check_circle_outline,
        VaccineStatus.pronto => Icons.schedule,
        VaccineStatus.vencida => Icons.warning_amber_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = VaccineStatus.of(entry.proxima, today);
    final next = entry.proxima;
    final own = entry.own;
    final urgent = status == VaccineStatus.vencida || status == VaccineStatus.pronto;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: urgent ? AppColors.primary : AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: own == null ? null : () => showOwnerVaccineForm(context, initial: own, previous: own),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.vaccines_outlined, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.nombre,
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('Aplicada: ${dateLabel(context, entry.aplicada)}', style: textTheme.bodyMedium),
                    Text(
                      next == null ? 'No se repite' : 'Próxima dosis: ${dateLabel(context, next)}',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(entry.origen, style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted)),
                    const SizedBox(height: 8),
                    // Estado con ícono y texto (Cambio 3: no solo color).
                    Row(
                      children: [
                        Icon(_statusIcon, size: 18, color: urgent ? AppColors.primary : AppColors.textMuted),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(status.label,
                              style: textTheme.labelLarge?.copyWith(
                                  color: urgent ? AppColors.primary : AppColors.textMuted)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (own != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.edit_outlined, color: AppColors.textMuted, semanticLabel: 'Editar'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 40, color: AppColors.textMuted),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
