import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../cashier/domain/cash_edit_window.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/data/auth_repository.dart';
import '../data/material_costs_repository.dart';
import '../data/material_entries_repository.dart';
import '../domain/material_entry.dart';
import 'widgets/material_entry_card.dart';
import 'widgets/photo_picker_field.dart';

class MaterialEntryDetailScreen extends ConsumerWidget {
  const MaterialEntryDetailScreen({super.key, required this.entryId});

  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entryAsync = ref.watch(materialEntryByIdProvider(entryId));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          entryAsync.valueOrNull?.type == MaterialMovementType.salida
              ? 'Salida de material'
              : 'Ingreso de material',
        ),
      ),
      body: CenteredContent(
        maxWidth: 760,
        child: entryAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (entry) {
            if (entry == null) {
              return const Center(child: Text('Movimiento no encontrado.'));
            }
            final profile = ref.watch(currentProfileProvider).valueOrNull;
            // Admin no tiene ventana de tiempo (igual que en sales/hours) —
            // solo el creador (rol hours) está limitado a las 24h.
            // Una salida generada por una venta se cambia desde la entrega de
            // la venta (la resincroniza): editarla o borrarla acá la dejaría
            // desalineada con la venta.
            final canEdit = !entry.isFromSale &&
                profile != null &&
                (profile.isAdmin ||
                    (profile.can(AppModule.material, Access.operate) &&
                        profile.uid == entry.createdBy &&
                        entry.isEditable));
            final canDelete = !entry.isFromSale && (profile?.isAdmin ?? false);
            // Una salida pendiente sin fotos no muestra el cuadro vacío.
            final showPhotos = !(entry.isPending &&
                entry.materialPhotoUrl.isEmpty &&
                entry.originPhotoUrl == null);
            final canDeliver = entry.isPending &&
                profile != null &&
                (profile.isAdmin ||
                    profile.can(AppModule.material, Access.operate));

            // En desktop (pantalla ancha), sin este límite las fotos —
            // que están en un Row con Expanded + AspectRatio 1:1 — crecen
            // con el ancho de la ventana y se ven gigantes. 640px es un
            // ancho de lectura razonable, igual que un form/detail typical.
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    Row(
                      children: [
                        Text(
                          entry.consecutive,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        const Spacer(),
                        Text(
                          formatDateTime(entry.date),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (entry.isPending) ...[
                      _PendingCard(
                        entry: entry,
                        onDeliver: canDeliver
                            ? () => _openDeliverSheet(context, ref, entry)
                            : null,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (showPhotos)
                      Row(
                        children: [
                          Expanded(
                            child: _PhotoCard(
                              label: entry.isPending
                                  ? 'Material (sin foto todavía)'
                                  : 'Material',
                              url: entry.materialPhotoUrl,
                            ),
                          ),
                          if (entry.originPhotoUrl != null) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: _PhotoCard(
                                label:
                                    entry.type == MaterialMovementType.ingreso
                                        ? 'Procedencia'
                                        : 'Destino',
                                url: entry.originPhotoUrl!,
                              ),
                            ),
                          ],
                        ],
                      ),
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (entry.isFromSale)
                              _DetailRow(
                                label: 'Origen',
                                value: 'Entrega de la venta '
                                    '${entry.saleConsecutive ?? ''}',
                              ),
                            _DetailRow(
                              label: entry.type.counterpartyLabel,
                              value: entry.counterpartyName,
                            ),
                            _DetailRow(
                              label: 'Material',
                              value: entry.displayLabel,
                            ),
                            if ((profile?.isAdmin ?? false) &&
                                entry.type == MaterialMovementType.ingreso)
                              _CostRow(entryId: entry.id),
                            _DetailRow(
                              label: 'Cantidad',
                              value:
                                  '${formatQuantity(entry.quantity)} ${entry.unit}',
                            ),
                            if (entry.originDescription != null)
                              _DetailRow(
                                label:
                                    entry.type == MaterialMovementType.ingreso
                                        ? 'Origen'
                                        : 'Destino',
                                value: entry.originDescription!,
                              ),
                            if (entry.vehicleRef != null)
                              _DetailRow(
                                label: 'Vehículo / vagón',
                                value: entry.vehicleRef!,
                              ),
                            if (entry.notes != null)
                              _DetailRow(label: 'Notas', value: entry.notes!),
                            _DetailRow(
                              label: 'Registrado por',
                              value: entry.createdByName,
                            ),
                            if (entry.deliveredAt != null)
                              _DetailRow(
                                label: 'Entregada el',
                                value: formatDateTime(entry.deliveredAt!),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (canEdit || canDelete) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          if (canEdit)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => context.push(
                                  '/material/${entry.id}/edit',
                                  extra: entry,
                                ),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Editar'),
                              ),
                            ),
                          if (canEdit && canDelete) const SizedBox(width: 12),
                          if (canDelete)
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor:
                                      Theme.of(context).colorScheme.error,
                                  side: BorderSide(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .error
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                onPressed: () async {
                                  final ok = await showConfirmDialog(
                                    context,
                                    title:
                                        'Borrar ${entry.type.label.toLowerCase()}',
                                    message:
                                        'Se borra ${entry.consecutive} de forma '
                                        'permanente, incluidas sus fotos. No se '
                                        'puede deshacer.',
                                    confirmLabel: 'Borrar',
                                    destructive: true,
                                    icon: Icons.delete_outline,
                                  );
                                  if (!ok) return;
                                  await ref
                                      .read(materialEntriesRepositoryProvider)
                                      .deleteEntry(entry.id);
                                  if (context.mounted) context.pop();
                                },
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Borrar'),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Costo de compra del ingreso. Solo lo monta el admin: es quien puede leer
/// `material_costs`.
class _CostRow extends ConsumerWidget {
  const _CostRow({required this.entryId});
  final String entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cost = ref.watch(materialCostProvider(entryId)).valueOrNull;
    return _DetailRow(
      label: 'Costo de compra',
      value: cost == null ? 'Sin costo cargado' : formatCop(cost.totalCost),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.label, required this.url});
  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.image_not_supported_outlined),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => _PhotoViewerPage(url: url)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _PhotoViewerPage extends StatelessWidget {
  const _PhotoViewerPage({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          child: Image.network(url),
        ),
      ),
    );
  }
}

/// Aviso de que la salida sigue en la bodega, con el botón para entregarla.
class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.entry, this.onDeliver});

  final MaterialEntry entry;
  final VoidCallback? onDeliver;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: AppColors.warning.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PendingPill(text: 'Pendiente de entrega · en bodega'),
            const SizedBox(height: 10),
            Text(
              'Este material sigue en la bodega. Cuando salga, márcala como '
              'entregada: se pone la fecha de entrega y se toma la foto.',
              style: theme.textTheme.bodyMedium,
            ),
            if (onDeliver != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onDeliver,
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: const Text('Marcar como entregada'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> _openDeliverSheet(
  BuildContext context,
  WidgetRef ref,
  MaterialEntry entry,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _DeliverSheet(entry: entry),
    ),
  );
}

/// Fecha y hora de la entrega (ya propuestas con el momento) y la foto.
class _DeliverSheet extends ConsumerStatefulWidget {
  const _DeliverSheet({required this.entry});

  final MaterialEntry entry;

  @override
  ConsumerState<_DeliverSheet> createState() => _DeliverSheetState();
}

class _DeliverSheetState extends ConsumerState<_DeliverSheet> {
  DateTime _at = AppClock.now();
  Uint8List? _photo;
  bool _saving = false;
  String? _error;

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: CashEditWindow.pickerFirst(AppClock.now(), _at),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      helpText: 'Fecha de la entrega',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
      helpText: 'Hora de la entrega',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (time == null || !mounted) return;
    setState(() {
      _at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    if (_photo == null && !CashEditWindow.isLate(_at, AppClock.now())) {
      setState(() => _error = 'Toma la foto de la entrega.');
      return;
    }
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) {
      setState(() => _error = 'No se pudo identificar tu sesión.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(materialEntriesRepositoryProvider).markDelivered(
            widget.entry,
            deliveredAt: _at,
            photo: _photo,
            actorUid: profile.uid,
            actorName: profile.fullName,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No se pudo guardar: ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Entregar ${widget.entry.consecutive}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: 'Fecha y hora de la entrega: ${formatDateTime(_at)}. '
                  'Toca para cambiarla.',
              excludeSemantics: true,
              onTap: _pickDateTime,
              child: InkWell(
                onTap: _pickDateTime,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Fecha y hora de la entrega',
                    helperText: 'Cámbiala si la entrega fue antes.',
                    suffixIcon: Icon(Icons.schedule_outlined),
                  ),
                  child: Text(formatDateTime(_at)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PhotoPickerField(
              label: 'Foto de la entrega',
              required: true,
              onChanged: (bytes) => setState(() => _photo = bytes),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : const Text('Guardar entrega'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
