import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/domain/pet.dart';
import '../../../core/theme/app_theme.dart';
import '../mascotas_routes.dart';
import 'date_label.dart';
import 'documents_tab.dart';
import 'medical_history_tab.dart';
import 'vaccines_tab.dart';
import 'pets_providers.dart';
import 'widgets/patient_access_card.dart';
import 'widgets/pet_avatar.dart';

/// Perfil de una mascota: datos, vacunas (Cambio 8), historial médico
/// (RF-08) y la pestaña de documentos: placa QR (RF-17) y carnet (RF-18).
class PetProfilePage extends ConsumerWidget {
  const PetProfilePage({super.key, required this.petId, this.initialTab = PetProfileTab.datos});

  final String petId;

  /// Pestaña al abrir (el home abre "Documentos" desde "Carnet").
  final PetProfileTab initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pet = ref.watch(petProvider(petId));
    final loaded = pet.value;

    return DefaultTabController(
      length: PetProfileTab.values.length,
      initialIndex: initialTab.index,
      child: Scaffold(
        appBar: AppBar(
          title: Text(loaded?.nombre ?? 'Mascota'),
          actions: [
            if (loaded != null)
              TextButton.icon(
                onPressed: () => context.push(MascotasRoutes.edit(petId)),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
              ),
          ],
          bottom: loaded == null
              ? null
              : const TabBar(
                  // Cuatro pestañas: con letra grande se desplazan en vez de
                  // cortarse (Cambio 3).
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(text: 'Datos'),
                    Tab(text: 'Vacunas'),
                    Tab(text: 'Historial médico'),
                    Tab(text: 'Documentos'),
                  ],
                ),
        ),
        body: switch (pet) {
          AsyncValue(value: final Pet p) => TabBarView(
              children: [
                _PetDetails(pet: p),
                VaccinesTab(petId: p.id),
                MedicalHistoryTab(petId: p.id),
                DocumentsTab(pet: p),
              ],
            ),
          AsyncData() => const _Centered(child: Text('No encontramos esta mascota.')),
          AsyncError() => _Centered(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No pudimos cargar la mascota. Verifica tu conexión.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => ref.invalidate(petProvider(petId)),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          _ => const _Centered(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

/// Pestañas de la ficha, en orden. `?tab=documentos` en la ruta.
enum PetProfileTab {
  datos,
  vacunas,
  historial,
  documentos;

  static PetProfileTab fromQuery(String? value) =>
      values.firstWhere((t) => t.name == value, orElse: () => datos);
}

class _PetDetails extends StatelessWidget {
  const _PetDetails({required this.pet});

  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final now = DateTime.now();
    final birth = pet.fechaNacimiento;
    final contact = pet.contactoEmergencia;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      children: [
        Center(child: PetAvatar(name: pet.nombre, photoPath: pet.fotoPath, size: 112)),
        const SizedBox(height: 12),
        Text(
          pet.nombre,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        Text(
          pet.summary(now),
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 16),
        _Info(label: 'Especie', value: pet.especie.label),
        _Info(label: 'Raza', value: pet.raza ?? 'Sin registrar'),
        _Info(label: 'Sexo', value: pet.sexoTexto),
        _Info(
          label: 'Fecha de nacimiento',
          value: birth == null
              ? 'Sin registrar'
              : dateLabel(context, birth),
        ),
        _Tags(title: 'Alergias', values: pet.alergias, empty: 'Sin alergias registradas'),
        _Tags(
          title: 'Condiciones',
          values: pet.condiciones,
          empty: 'Sin condiciones registradas',
        ),
        _Info(
          label: 'Contacto de emergencia',
          value: contact == null ? 'Sin registrar' : '${contact.nombre} · ${contact.telefono}',
        ),
        PatientAccessCard(pet: pet),
      ],
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textMuted)),
      subtitle: Text(value,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary)),
    );
  }
}

class _Tags extends StatelessWidget {
  const _Tags({required this.title, required this.values, required this.empty});

  final String title;
  final List<String> values;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted)),
          const SizedBox(height: 4),
          if (values.isEmpty)
            Text(empty, style: textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary))
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [for (final v in values) Chip(label: Text(v))],
            ),
        ],
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Center(child: Padding(padding: const EdgeInsets.all(24), child: child));
}
