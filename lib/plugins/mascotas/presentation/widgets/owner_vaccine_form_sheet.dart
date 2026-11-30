import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/offline_write.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/pets_repository.dart';
import '../../domain/owner_vaccine.dart';
import '../date_label.dart';
import '../owner_vaccines_providers.dart';

/// Hoja "Agregar vacuna" / "Editar vacuna" (Cambio 8). [initial] con id
/// nuevo para agregar; [previous] es la vacuna guardada al editar.
Future<void> showOwnerVaccineForm(
  BuildContext context, {
  required OwnerVaccine initial,
  OwnerVaccine? previous,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => OwnerVaccineFormSheet(initial: initial, previous: previous),
    );

class OwnerVaccineFormSheet extends ConsumerStatefulWidget {
  const OwnerVaccineFormSheet({super.key, required this.initial, this.previous});

  final OwnerVaccine initial;
  final OwnerVaccine? previous;

  static const saved = 'Vacuna guardada';
  static const deleted = 'Vacuna eliminada';

  @override
  ConsumerState<OwnerVaccineFormSheet> createState() => _OwnerVaccineFormSheetState();
}

class _OwnerVaccineFormSheetState extends ConsumerState<OwnerVaccineFormSheet> {
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.initial.nombre);
  late final _notas = TextEditingController(text: widget.initial.notas ?? '');
  late DateTime? _fecha = widget.previous == null ? null : widget.initial.fechaAplicacion;
  late int? _frecuencia = widget.initial.frecuenciaMeses;
  String? _fechaError;
  String? _error;
  bool _busy = false;

  bool get _editing => widget.previous != null;

  @override
  void dispose() {
    _nombre.dispose();
    _notas.dispose();
    super.dispose();
  }

  DateTime get _today => ref.read(vaccinesClockProvider)();

  Future<void> _pickDate() async {
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _fecha ?? today,
      firstDate: DateTime(today.year - 30),
      lastDate: today,
      helpText: 'Fecha de aplicación',
    );
    if (picked != null) {
      setState(() {
        _fecha = picked;
        _fechaError = null;
      });
    }
  }

  OwnerVaccine get _current => widget.initial.copyWith(
        nombre: _nombre.text.trim(),
        fechaAplicacion: _fecha,
        frecuenciaMeses: () => _frecuencia,
        notas: () => _notas.text.trim().isEmpty ? null : _notas.text.trim(),
      );

  Future<void> _save() async {
    final fechaError = OwnerVaccineRules.validateFecha(_fecha, _today);
    final valid = _form.currentState!.validate();
    setState(() {
      _fechaError = fechaError;
      _error = null;
    });
    if (!valid || fechaError != null) return;
    await _run(
      () => ref.read(ownerVaccinesRepositoryProvider).save(_current, previous: widget.previous),
      OwnerVaccineFormSheet.saved,
    );
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar la vacuna?'),
        content: Text('Se borrará "${widget.previous!.nombre}" y su recordatorio.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirm != true) return;
    await _run(
      () => ref.read(ownerVaccinesRepositoryProvider).delete(widget.previous!),
      OwnerVaccineFormSheet.deleted,
    );
  }

  Future<void> _run(Future<bool> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final confirmed = await action();
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(confirmed ? done : offlineWriteMessage)));
    } on PetPermissionDenied {
      if (mounted) setState(() => _error = 'No tienes permiso para modificar esta mascota.');
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fecha = _fecha;
    final next = fecha == null || _frecuencia == null ? null : addMonths(fecha, _frecuencia!);
    final status = next == null ? null : VaccineStatus.of(next, _today);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Text(_editing ? 'Editar vacuna' : 'Agregar vacuna',
                style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Registra las vacunas que ya tiene tu mascota. Si se repite, te '
              'avisaremos unos días antes de la próxima dosis.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _nombre,
              textCapitalization: TextCapitalization.sentences,
              maxLength: OwnerVaccineRules.maxNombre,
              decoration: const InputDecoration(
                labelText: 'Nombre de la vacuna',
                hintText: 'Ej.: Rabia, Moquillo, Triple felina',
              ),
              validator: OwnerVaccineRules.validateNombre,
            ),
            const SizedBox(height: 8),
            Text('Fecha de aplicación', style: textTheme.labelLarge),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(fecha == null ? 'Elegir fecha' : dateLabel(context, fecha)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                alignment: Alignment.centerLeft,
              ),
            ),
            if (_fechaError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 12),
                child: Text(_fechaError!,
                    style: textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              initialValue: _frecuencia,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '¿Cada cuánto se repite?'),
              items: [
                for (final months in <int?>[null, ...VaccineFrequency.options])
                  DropdownMenuItem(value: months, child: Text(VaccineFrequency.label(months))),
              ],
              onChanged: _busy ? null : (v) => setState(() => _frecuencia = v),
            ),
            if (next != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      status == VaccineStatus.vencida ? Icons.warning_amber_rounded : Icons.event_repeat,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status == VaccineStatus.vencida
                            ? 'La próxima dosis era el ${dateLabel(context, next)}. Ya pasó: '
                                'consulta con tu veterinaria.'
                            : 'Próxima dosis: ${dateLabel(context, next)}',
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _notas,
              maxLines: 3,
              minLines: 1,
              maxLength: OwnerVaccineRules.maxNotas,
              decoration: const InputDecoration(
                labelText: 'Notas (opcional)',
                hintText: 'Ej.: aplicada en otra veterinaria, marca, lote',
              ),
              validator: OwnerVaccineRules.validateNotas,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!,
                  style: textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _busy
                  ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
            if (_editing) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Eliminar vacuna'),
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
