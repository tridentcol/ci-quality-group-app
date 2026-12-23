import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/services/xlsx_export_service.dart';
import '../../../shared/widgets/centered_content.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/error_view.dart';
import '../../auth/data/auth_repository.dart';
import '../data/remission_pdf.dart';
import '../data/remissions_repository.dart';
import '../domain/remission.dart';
import 'remissions_paths.dart';

/// Una remisión con sus datos y el botón principal: descargar o compartir
/// el PDF para el conductor.
class RemissionDetailScreen extends ConsumerStatefulWidget {
  const RemissionDetailScreen({super.key, required this.remissionId});

  final String remissionId;

  @override
  ConsumerState<RemissionDetailScreen> createState() =>
      _RemissionDetailScreenState();
}

class _RemissionDetailScreenState extends ConsumerState<RemissionDetailScreen> {
  bool _busy = false;

  Future<void> _sharePdf(Remission r) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final bytes = await RemissionPdf.build(r);
      if (!mounted) return;
      await XlsxExportService.deliverPdf(
        context: context,
        bytes: bytes,
        filename: RemissionPdf.filenameFor(r),
        subject: 'Remisión No. ${r.consecutive} — CI Quality Group',
        message:
            'Remisión No. ${r.consecutive} del ${formatDate(r.data.date)}.',
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo generar el PDF: ${friendlyError(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Remission r) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Borrar remisión',
      message:
          '¿Borrar la remisión No. ${r.consecutive}? Si ya se le entregó al '
          'conductor, el PDF que tiene sigue existiendo. No se puede deshacer.',
      confirmLabel: 'Borrar',
      destructive: true,
      icon: Icons.delete_outline,
    );
    if (!ok) return;
    try {
      await ref.read(remissionsRepositoryProvider).delete(r.id);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo borrar: ${friendlyError(e)}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(remissionByIdProvider(widget.remissionId));
    final r = async.valueOrNull;
    final theme = Theme.of(context);
    final user = ref.watch(currentProfileProvider).valueOrNull;
    final isAdmin = user?.isAdmin ?? false;
    // Quien opera edita dentro de las primeras 24 h; borrar es del admin.
    final canEdit = r != null &&
        canOperateRemissions(user) &&
        (isAdmin || AppClock.now().difference(r.createdAt).inHours < 24);

    return Scaffold(
      appBar: AppBar(
        title: Text(r == null ? 'Remisión' : 'Remisión No. ${r.consecutive}'),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: 'Editar remisión',
              onPressed: () =>
                  context.push('${remissionsBase(user)}/${r.id}/edit'),
              icon: const Icon(Icons.edit_outlined),
            ),
          if (r != null && isAdmin)
            IconButton(
              tooltip: 'Borrar remisión',
              onPressed: () => _delete(r),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      bottomNavigationBar: r == null
          ? null
          : Material(
              elevation: 8,
              color: theme.colorScheme.surface,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _sharePdf(r),
                    icon: _busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Descargar o compartir PDF'),
                  ),
                ),
              ),
            ),
      body: CenteredContent(
        maxWidth: 760,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => AppErrorView(
            error: e,
            onRetry: () =>
                ref.invalidate(remissionByIdProvider(widget.remissionId)),
          ),
          data: (r) => r == null
              ? const Center(child: Text('Remisión no encontrada.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    Text(
                      '${formatDate(r.data.date)} · registrada por '
                      '${r.createdByName}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Group(
                      title: 'Cliente',
                      rows: [
                        ('Señores', r.data.clientName),
                        (
                          'NIT',
                          [
                            r.data.clientNit,
                            if (r.data.clientDv.isNotEmpty)
                              '-${r.data.clientDv}',
                          ].join(),
                        ),
                        ('Dirección', r.data.clientAddress),
                        ('Ciudad de destino', r.data.clientCity),
                        ('Documento interno', r.data.internalDoc),
                      ],
                    ),
                    _Group(
                      title: 'Viaje',
                      rows: [
                        ('Ciudad de origen', r.data.originCity),
                        ('Tipo de vehículo', r.data.vehicleType),
                      ],
                    ),
                    _ItemsCard(data: r.data),
                    _Group(
                      title: 'Conductor y vehículo',
                      rows: [
                        ('Nombre', r.data.driverName),
                        ('Información', r.data.driverInfo),
                        ('Placa', r.data.plate),
                      ],
                    ),
                    _Group(
                      title: 'Observaciones',
                      rows: [('Detalle', r.data.observations)],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = [
      for (final row in rows)
        if (row.$2.trim().isNotEmpty) row,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              container: true,
              child: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final (label, value) in shown) ...[
              const SizedBox(height: 10),
              Semantics(
                container: true,
                label: '$label: $value',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                    SelectableText(value, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Los renglones de mercancía con sus pesos y el total.
class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.data});

  final RemissionData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = data.totalWeight;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              container: true,
              child: Text(
                'Mercancía',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final (i, item) in data.items.indexed) ...[
              const SizedBox(height: 12),
              Semantics(
                container: true,
                label: _label(i, item),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${item.description}',
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (_details(item).isNotEmpty)
                      Text(
                        _details(item),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.72),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (total != null) ...[
              const Divider(height: 24),
              Semantics(
                container: true,
                label: 'Peso total: ${formatQuantity(total)} kilos',
                excludeSemantics: true,
                child: Text(
                  'Peso total: ${formatQuantity(total)} kg',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _details(RemissionItem i) => [
        if (i.bales != null) '${i.bales} pacas',
        if (i.emptyWeight != null)
          'vacío ${formatQuantity(i.emptyWeight!)} ${i.unit}',
        if (i.fullWeight != null)
          'lleno ${formatQuantity(i.fullWeight!)} ${i.unit}',
        if (i.netWeight != null)
          'neto ${formatQuantity(i.netWeight!)} ${i.unit}',
      ].join(' · ');

  static String _label(int index, RemissionItem i) {
    final d = _details(i);
    return 'Renglón ${index + 1}: ${i.description}${d.isEmpty ? '' : ', $d'}';
  }
}
