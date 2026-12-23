import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/services/xlsx_export_service.dart';
import '../../../shared/widgets/centered_content.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/error_view.dart';
import '../data/remission_pdf.dart';
import '../data/remissions_repository.dart';
import '../domain/remission.dart';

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
      final bytes = await RemissionPdf.build(r, generatedAt: AppClock.now());
      if (!mounted) return;
      await XlsxExportService.deliverPdf(
        context: context,
        bytes: bytes,
        filename: RemissionPdf.filenameFor(r),
        subject: 'Remisión ${r.consecutive} — ${r.originCompany}',
        message: 'Remisión ${r.consecutive} del ${formatDate(r.date)}.',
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
      message: '¿Borrar la remisión ${r.consecutive}? Si ya se le entregó al '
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

    return Scaffold(
      appBar: AppBar(
        title: Text(r?.consecutive ?? 'Remisión'),
        actions: [
          if (r != null) ...[
            IconButton(
              tooltip: 'Editar remisión',
              onPressed: () => context.push('/admin/remissions/${r.id}/edit'),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Borrar remisión',
              onPressed: () => _delete(r),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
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
                      '${formatDate(r.date)} · registrada por '
                      '${r.createdByName}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Group(
                      title: 'Origen',
                      rows: [
                        ('Ciudad', r.originCity),
                        ('Empresa', r.originCompany),
                      ],
                    ),
                    _Group(
                      title: 'Destino',
                      rows: [
                        ('Ciudad', r.destinationCity),
                        ('Destinatario', r.recipient),
                      ],
                    ),
                    _Group(title: 'Mercancía', rows: [('Detalle', r.goods)]),
                    _Group(
                      title: 'Conductor y vehículo',
                      rows: [
                        ('Nombre', r.driverName),
                        ('Cédula', r.driverIdNumber),
                        ('Teléfono', r.driverPhone),
                        ('Placa', r.plate),
                      ],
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
            for (final (label, value) in rows) ...[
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
