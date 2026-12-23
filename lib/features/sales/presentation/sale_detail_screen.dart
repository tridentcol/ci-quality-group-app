import 'package:fl_chart/fl_chart.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hero_banner.dart';
import '../../../shared/widgets/photo_viewer.dart';
import '../../../shared/widgets/state_pill.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/app_user.dart';
import '../../cashier/data/cashier_repository.dart';
import '../data/sales_repository.dart';
import '../domain/payment.dart';
import '../domain/sale.dart';
import 'widgets/delivery_editor.dart';

/// Detalle de una venta. Permite editar/anular cuando:
///  - El usuario es admin (siempre).
///  - El usuario creó la venta y todavía está dentro de la ventana de 24 h.
class SaleDetailScreen extends ConsumerWidget {
  const SaleDetailScreen({super.key, required this.saleId});

  final String saleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saleAsync = ref.watch(saleByIdProvider(saleId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de venta'),
        actions: const [ThemeModeIconButton()],
      ),
      body: CenteredContent(
        maxWidth: 760,
        child: saleAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => AppErrorView(
            error: e,
            onRetry: () => ref.invalidate(saleByIdProvider(saleId)),
          ),
          data: (sale) {
            if (sale == null) {
              return const Center(child: Text('Esta venta ya no existe.'));
            }
            return _SaleDetailBody(sale: sale);
          },
        ),
      ),
    );
  }
}

class _SaleDetailBody extends ConsumerWidget {
  const _SaleDetailBody({required this.sale});

  final Sale sale;

  bool _canEdit(WidgetRef ref) {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return false;
    if (profile.isAdmin) return true;
    if (!profile.can(AppModule.sales, Access.operate)) return false;
    if (profile.uid != sale.createdBy) return false;
    // Sales puede editar su propia venta durante las primeras 24 h
    // desde `createdAt` (ventana fija que no se reinicia al editar).
    // No filtramos por estado workflow — el único gate es el tiempo.
    final until = sale.editableUntil;
    if (until == null) return false;
    return AppClock.now().isBefore(until);
  }

  /// La entrega se puede cargar o corregir fuera de la ventana de 24 h:
  /// la rule solo exige poder operar ventas, caja o material.
  bool _canDeliver(WidgetRef ref) {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null || sale.state == SaleState.cancelada) return false;
    return profile.isAdmin ||
        profile.can(AppModule.sales, Access.operate) ||
        profile.can(AppModule.cashier, Access.operate) ||
        profile.can(AppModule.material, Access.operate);
  }

  Future<void> _editDelivery(BuildContext context, WidgetRef ref) async {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DeliverySheet(sale: sale, profile: profile),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Entrega actualizada.')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Anular venta',
      message:
          '¿Seguro que deseas anular la venta ${sale.consecutive}? No se puede deshacer.',
      confirmLabel: 'Anular',
      destructive: true,
      icon: Icons.delete_outline,
    );
    if (!ok) return;
    try {
      await ref.read(salesRepositoryProvider).deleteSale(sale.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Venta ${sale.consecutive} anulada.')),
        );
        context.pop();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final canEdit = _canEdit(ref);
    final isAdmin = ref.watch(
      currentProfileProvider.select(
        (a) => a.valueOrNull?.isAdmin ?? false,
      ),
    );

    // Sales no ve nada financiero. El admin sí — payment breakdown,
    // método de pago, destino, etc. Esto NO incluye paidAmount /
    // outstandingBalance / financialStatus (eso vive solo en la
    // pantalla de pagos de caja).
    final showPaymentInfo = isAdmin;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 32),
      children: [
        HeroBanner(
          title: '${sale.consecutive} · ${formatDate(sale.date)}',
          primaryValue: formatCop(sale.totalValue),
          secondary: sale.hasMultipleItems
              ? '${sale.items.length} materiales · '
                  '${_totalQuantityLabel(sale.items)}'
              : '${sale.quantity} ${sale.unit.toLowerCase()} · '
                  '${sale.items.first.displayLabel}',
          icon: Icons.tag,
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _StateHeader(sale: sale),
        ),
        // La acción de entregar va arriba, a la vista, no al final de todo.
        if (sale.delivery != null) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _DeliveryCard(
              sale: sale,
              onEdit:
                  _canDeliver(ref) ? () => _editDelivery(context, ref) : null,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _Row(
                    label: 'Documento',
                    value: '${sale.documentType} ${sale.documentNumber}',
                  ),
                  _Row(label: 'Cliente', value: sale.providerName),
                  if (sale.clientPhone?.trim().isNotEmpty ?? false)
                    _Row(label: 'Teléfono', value: sale.clientPhone!),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => context.push(
                        '/sales?client=${Uri.encodeQueryComponent(sale.providerName)}',
                      ),
                      icon: const Icon(Icons.history_outlined, size: 18),
                      label: const Text('Ver historial del cliente'),
                    ),
                  ),
                  _Row(
                    label: 'Comisionista',
                    value: (sale.commissionAgent?.trim().isNotEmpty ?? false)
                        ? sale.commissionAgent!
                        : 'Bodega (venta directa)',
                  ),
                  const Divider(height: 24),
                  _ItemsBlock(items: sale.items),
                  const SizedBox(height: 8),
                  _Row(label: 'Valor total', value: formatCop(sale.totalValue)),
                  if (showPaymentInfo) ...[
                    const Divider(height: 24),
                    if (sale.paymentMethod.isNotEmpty)
                      _Row(label: 'Método de pago', value: sale.paymentMethod),
                    if (sale.transferDestination != null &&
                        sale.transferDestination!.isNotEmpty)
                      _Row(
                        label: 'Destino transferencia',
                        value: sale.transferDestination!,
                      ),
                    if (sale.payerName.isNotEmpty)
                      _Row(label: 'Quién recibe', value: sale.payerName),
                  ],
                  const Divider(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Registrada por ${sale.createdByName} · '
                      '${formatDateTime(sale.createdAt)}'
                      '${sale.updatedAt == null ? '' : ' · editada ${formatDateTime(sale.updatedAt!)}'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                  if (sale.editableUntil != null && !isAdmin)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        AppClock.now().isBefore(sale.editableUntil!)
                            ? 'Editable hasta ${formatDateTime(sale.editableUntil!)} '
                                '(24 h desde el registro, no se reinicia al editar).'
                            : 'Ya pasó la ventana de edición. Solo el admin puede modificar.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // Registro fotográfico: lo ve cualquiera que pueda abrir la venta
        // (ventas, caja, auditoría).
        if (sale.photoUrls.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SalePhotosCard(urls: sale.photoUrls),
          ),
        ],
        // Breakdown de pago: solo admin lo ve y solo cuando aporta info
        // más allá del row "Método de pago: Efectivo".
        if (showPaymentInfo &&
            (sale.isMixedPayment ||
                (sale.transferDestination != null &&
                    sale.transferDestination!.isNotEmpty))) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _PaymentBreakdownCard(sale: sale),
          ),
        ],
        // Recibo del pago bajo delegación caja — solo se monta si el
        // doc del sale tiene el flag (cheap check antes de subscribir
        // al stream de payments). Visible para el creator (sales) y
        // para admin/cajero. Otros sales reciben permission-denied
        // silencioso por la regla de payments.
        if (sale.createdWithDelegationPayment) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _DelegationPaymentReceiptCard(saleId: sale.id),
          ),
        ],
        const SizedBox(height: 16),
        if (canEdit)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        context.push('/sales/${sale.id}/edit', extra: sale),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar'),
                  ),
                ),
                const SizedBox(width: 12),
                if (isAdmin)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmDelete(context, ref),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Anular'),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Estado de entrega del material: pendiente o entregada (con fecha, quién
/// la registró y sus fotos). Con [onEdit] permite marcarla o corregirla.
class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({required this.sale, this.onEdit});

  final Sale sale;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final delivered = sale.isDelivered;
    final color = delivered ? AppColors.success : AppColors.warning;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  delivered
                      ? Icons.local_shipping_outlined
                      : Icons.hourglass_top_outlined,
                  size: 18,
                  color: color,
                ),
                const SizedBox(width: 8),
                Text('Entrega', style: theme.textTheme.titleSmall),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    sale.delivery!.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: delivered
                          ? color
                          : AppColors.warningInk(theme.brightness),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (delivered) ...[
              const SizedBox(height: 12),
              if (sale.deliveredAt != null)
                _Row(
                  label: 'Entregada el',
                  value: formatDateTime(sale.deliveredAt!),
                ),
              if (sale.deliveredByName != null)
                _Row(label: 'Registrada por', value: sale.deliveredByName!),
              if (sale.deliveryPhotoUrls.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < sale.deliveryPhotoUrls.length; i++)
                      PhotoThumb(
                        urls: sale.deliveryPhotoUrls,
                        index: i,
                        size: 96,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Cada material entregado quedó como salida en Control de '
                'material.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                ),
              ),
            ],
            if (!delivered) ...[
              const SizedBox(height: 8),
              Text(
                'Este material sigue en la bodega. Cuando salga, márcala como '
                'entregada: se pone la fecha de entrega y se toma la foto.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                ),
              ),
            ],
            if (onEdit != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: delivered
                    ? OutlinedButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar entrega'),
                      )
                    : FilledButton.icon(
                        onPressed: onEdit,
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

/// Hoja para marcar o corregir la entrega de una venta ya registrada.
class _DeliverySheet extends ConsumerStatefulWidget {
  const _DeliverySheet({required this.sale, required this.profile});

  final Sale sale;
  final AppUser profile;

  @override
  ConsumerState<_DeliverySheet> createState() => _DeliverySheetState();
}

class _DeliverySheetState extends ConsumerState<_DeliverySheet> {
  DeliveryDraft? _draft;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null) return;
    final error = draft.error;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    if (!draft.changedFrom(widget.sale)) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await saveSaleDelivery(
        repo: ref.read(salesRepositoryProvider),
        sale: widget.sale,
        draft: draft,
        actorUid: widget.profile.uid,
        actorName: widget.profile.fullName,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Entrega de ${sale.consecutive}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            DeliveryEditor(
              initialDelivered: sale.isDelivered,
              initialAt: sale.deliveredAt,
              initialUrls: sale.deliveryPhotoUrls,
              onChanged: (d) {
                _draft = d;
                // El aviso de "falta la foto" ya no aplica en cuanto hay una.
                if (_error != null && d.error == null && mounted) {
                  setState(() => _error = null);
                }
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : const Text('Guardar entrega'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Galería de miniaturas del registro fotográfico de la venta; al tocar una
/// se abre el visor con zoom y se desliza entre las demás.
/// Fotos de la venta con miniaturas que abren el visor. La usan el detalle de
/// ventas y el de caja.
class SalePhotosCard extends StatelessWidget {
  const SalePhotosCard({super.key, required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.photo_camera_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Fotos de la venta (${urls.length})',
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < urls.length; i++)
                  PhotoThumb(urls: urls, index: i, size: 96),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Donut chart + texto con el desglose del pago. Solo se renderiza
/// cuando aporta valor (pago mixto o transferencia con destino) — en
/// ventas 100% efectivo el row "Método de pago" del card principal
/// ya transmite todo lo que hay que saber.
class _PaymentBreakdownCard extends StatelessWidget {
  const _PaymentBreakdownCard({required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cash = sale.cashPortion;
    final transfer = sale.transferPortion;
    final total = sale.totalValue;
    final cashPct = total > 0 ? (cash / total) * 100 : 0;
    final transferPct = total > 0 ? (transfer / total) * 100 : 0;
    final cashColor = AppColors.leafGreen;
    final transferColor = theme.colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Desglose del pago',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                // Donut con las dos porciones. Si una es 0, fl_chart
                // recibe una sola sección y se ve como dona completa.
                SizedBox(
                  width: 110,
                  height: 110,
                  child: PieChart(
                    PieChartData(
                      startDegreeOffset: -90,
                      centerSpaceRadius: 32,
                      sectionsSpace: 2,
                      sections: [
                        if (cash > 0)
                          PieChartSectionData(
                            value: cash.toDouble(),
                            color: cashColor,
                            radius: 18,
                            showTitle: false,
                          ),
                        if (transfer > 0)
                          PieChartSectionData(
                            value: transfer.toDouble(),
                            color: transferColor,
                            radius: 18,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cash > 0)
                        _BreakdownRow(
                          color: cashColor,
                          label: 'Efectivo',
                          amount: cash,
                          percent: cashPct.toDouble(),
                        ),
                      if (cash > 0 && transfer > 0) const SizedBox(height: 8),
                      if (transfer > 0)
                        _BreakdownRow(
                          color: transferColor,
                          label: sale.transferDestination == null
                              ? 'Transferencia'
                              : 'Transferencia · '
                                  '${sale.transferDestination}',
                          amount: transfer,
                          percent: transferPct.toDouble(),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.color,
    required this.label,
    required this.amount,
    required this.percent,
  });
  final Color color;
  final String label;
  final num amount;
  final double percent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              Text(
                '${formatCop(amount)}  ·  ${percent.toStringAsFixed(0)}%',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Encabezado de estado: muestra el state pill prominente + trazas
/// (procesada → quién y cuándo; cancelada → razón). Sales NO ve nada
/// financiero acá: paidAmount / outstandingBalance / financialStatus
/// son del dominio de caja.
class _StateHeader extends StatelessWidget {
  const _StateHeader({required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatePill(state: sale.state),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _captionFor(sale.state),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
            if (sale.state == SaleState.procesada &&
                sale.processedAt != null) ...[
              const SizedBox(height: 8),
              _TraceLine(
                icon: Icons.check_circle_outline,
                text: 'Procesada por ${sale.processedByName ?? '—'} · '
                    '${formatDateTime(sale.processedAt!)}',
              ),
            ],
            if (sale.state == SaleState.cancelada) ...[
              if (sale.canceledAt != null) ...[
                const SizedBox(height: 8),
                _TraceLine(
                  icon: Icons.cancel_outlined,
                  text: 'Cancelada por ${sale.canceledByName ?? '—'} · '
                      '${formatDateTime(sale.canceledAt!)}',
                ),
              ],
              if (sale.cancelReason != null &&
                  sale.cancelReason!.isNotEmpty) ...[
                const SizedBox(height: 4),
                _TraceLine(
                  icon: Icons.notes_outlined,
                  text: 'Motivo: ${sale.cancelReason}',
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _captionFor(SaleState state) => switch (state) {
        SaleState.generada => 'En espera de caja.',
        SaleState.enProceso => 'En revisión por caja.',
        SaleState.procesada => 'Confirmada. Lista para entregar.',
        SaleState.cancelada => 'Solicitud cancelada.',
      };
}

class _TraceLine extends StatelessWidget {
  const _TraceLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 16,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelText = Text(
      label,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
      ),
    );
    final valueText = Text(value, style: theme.textTheme.bodyMedium);
    // Con letra grande la etiqueta se partía a mitad de palabra: se apila.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 18;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelText, valueText],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: labelText),
                Expanded(flex: 3, child: valueText),
              ],
            ),
    );
  }
}

/// Bloque que enumera los materiales de la venta. Compacto cuando hay
/// uno solo (mismo layout que antes); expandido a card-por-item cuando
/// hay varios.
class _ItemsBlock extends StatelessWidget {
  const _ItemsBlock({required this.items});
  final List<SaleItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (items.length == 1) {
      final i = items.first;
      return Column(
        children: [
          _Row(label: 'Material', value: i.material),
          if (i.materialVariant != null)
            _Row(label: 'Tipo de material', value: i.materialVariant!),
          _Row(label: 'Unidad', value: i.unit),
          _Row(label: 'Cantidad', value: i.quantity.toString()),
          _Row(label: 'Valor unitario', value: formatCop(i.unitPrice)),
        ],
      );
    }
    // Más de un material — los listamos como sub-bloques.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Materiales (${items.length})',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        for (var idx = 0; idx < items.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                _Row(label: 'Material', value: items[idx].material),
                if (items[idx].materialVariant != null)
                  _Row(
                    label: 'Tipo de material',
                    value: items[idx].materialVariant!,
                  ),
                _Row(label: 'Unidad', value: items[idx].unit),
                _Row(label: 'Cantidad', value: items[idx].quantity.toString()),
                _Row(
                  label: 'Valor unitario',
                  value: formatCop(items[idx].unitPrice),
                ),
                _Row(
                  label: 'Subtotal',
                  value: formatCop(items[idx].totalValue),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Recibo de pago bajo delegación caja: card pequeño que aparece en
/// la pantalla de detalle de la venta cuando sales pre-cobró en el
/// mismo submit. Sirve para:
///   - Confirmar al sales que su cobro quedó persistido.
///   - Mostrar al admin (auditando) los datos del cobro sin tener que
///     abrir la pantalla de caja.
/// Usa el stream de payments para mostrar info en vivo; si el doc se
/// anula desde caja, la card desaparece.
class _DelegationPaymentReceiptCard extends ConsumerWidget {
  const _DelegationPaymentReceiptCard({required this.saleId});

  final String saleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentsAsync = ref.watch(paymentsBySaleProvider(saleId));
    final payments = paymentsAsync.valueOrNull;
    if (payments == null) return const SizedBox.shrink();
    final delegation = payments.where((p) => p.createdViaDelegation).toList();
    if (delegation.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    const accent = Color(0xFFE6A100);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.payments_outlined, color: accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Cobro registrado bajo delegación',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < delegation.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _DelegationReceiptBlock(payment: delegation[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _DelegationReceiptBlock extends StatelessWidget {
  const _DelegationReceiptBlock({required this.payment});

  final SalePayment payment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMixed = payment.paymentMethod.toLowerCase() == 'mixto';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              formatCop(payment.amount),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                payment.paymentMethod,
                style: theme.textTheme.labelSmall,
              ),
            ),
          ],
        ),
        if (isMixed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${formatCop(payment.cashAmount ?? 0)} efectivo · '
              '${formatCop(payment.transferAmount ?? 0)} transferencia'
              '${payment.transferDestination == null ? '' : ' a ${payment.transferDestination}'}',
              style: theme.textTheme.bodySmall,
            ),
          )
        else if (payment.transferDestination != null &&
            payment.transferDestination!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Destino: ${payment.transferDestination}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (payment.payerName != null && payment.payerName!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Recibido por: ${payment.payerName}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Registrado por ${payment.registeredByName} · '
            '${formatDateTime(payment.registeredAt)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
        ),
      ],
    );
  }
}

/// Resumen "X kg + Y un" para el banner cuando hay varios items con
/// posiblemente distintas unidades.
String _totalQuantityLabel(List<SaleItem> items) {
  final byUnit = <String, num>{};
  for (final i in items) {
    byUnit.update(i.unit, (v) => v + i.quantity, ifAbsent: () => i.quantity);
  }
  return byUnit.entries
      .map((e) => '${e.value} ${e.key.toLowerCase()}')
      .join(' + ');
}
