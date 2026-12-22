import 'package:flutter/material.dart';
import '../../sales/presentation/sale_detail_screen.dart' show SalePhotosCard;
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/roles.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hero_banner.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/app_user.dart';
import '../../sales/data/sales_repository.dart';
import '../../sales/domain/payment.dart';
import '../../sales/domain/sale.dart';
import '../data/cashier_repository.dart';
import 'sale_payments_screen.dart';

/// Detalle de una venta visto desde caja. Permite mover el workflow:
/// tomar (soft-lock), procesar, devolver a sales, cancelar. El registro
/// de abonos / pérdidas / plazo entra en Fase 4 — acá solo enlazamos.
class SaleProcessScreen extends ConsumerWidget {
  const SaleProcessScreen({super.key, required this.saleId});

  final String saleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saleAsync = ref.watch(saleByIdProvider(saleId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cobro de venta'),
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
            return _Body(sale: sale);
          },
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 32),
      children: [
        // Lo que importa al cobrar es cuánto falta: el total y lo pagado ya
        // están en la tarjeta de abajo, así que aquí no se repiten.
        HeroBanner(
          title: sale.outstandingBalance > 0
              ? '${sale.consecutive} · Por cobrar'
              : '${sale.consecutive} · ${formatDate(sale.date)}',
          primaryValue: formatCop(
            sale.outstandingBalance > 0
                ? sale.outstandingBalance
                : sale.totalValue,
          ),
          secondary: sale.hasMultipleItems
              ? '${sale.items.length} materiales'
              : '${sale.quantity} ${sale.unit.toLowerCase()} · '
                  '${sale.items.first.displayLabel}',
          icon: Icons.tag,
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _StatusCard(sale: sale),
        ),
        // Acciones primero: lo que el cajero casi siempre viene a hacer
        // (cobrar o procesar) queda a la vista sin desplazarse.
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _ActionsBar(sale: sale),
        ),
        // Si vino algún pago de delegación (típicamente 1 por venta),
        // mostramos su detalle ANTES del resto para que el cajero vea de un
        // vistazo qué tiene que verificar / qué quedó recibido. El título y
        // color cambian según el momento del workflow: amarillo "a
        // verificar" mientras está abierta, gris "recibido" cuando ya quedó
        // cerrada.
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _DelegationPaymentDetail(sale: sale),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SalePaymentsPanel(sale: sale),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _DetailsCard(sale: sale),
        ),
        // Las mismas fotos que se ven en el detalle de ventas.
        if (sale.photoUrls.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SalePhotosCard(urls: sale.photoUrls),
          ),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.sale});
  final Sale sale;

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
                _BigPill(
                  label: _stateLabel(sale.state),
                  color: _stateColor(sale.state, theme),
                ),
              ],
            ),
            if (sale.processedAt != null) ...[
              const Divider(height: 24),
              _Line(
                icon: Icons.check_circle_outline,
                text: 'Procesada por ${sale.processedByName ?? '—'} · '
                    '${formatDateTime(sale.processedAt!)}',
              ),
            ],
            if (sale.canceledAt != null) ...[
              const Divider(height: 24),
              _Line(
                icon: Icons.cancel_outlined,
                text: 'Cancelada por ${sale.canceledByName ?? '—'} · '
                    '${formatDateTime(sale.canceledAt!)}',
              ),
              if (sale.cancelReason != null &&
                  sale.cancelReason!.isNotEmpty) ...[
                const SizedBox(height: 4),
                _Line(
                  icon: Icons.notes_outlined,
                  text: 'Motivo: ${sale.cancelReason}',
                ),
              ],
            ],
            if (sale.markedAsLossAt != null) ...[
              const Divider(height: 24),
              _Line(
                icon: Icons.report_gmailerrorred_outlined,
                text: 'Saldo marcado como pérdida por '
                    '${sale.markedAsLossByName ?? '—'} · '
                    '${formatDateTime(sale.markedAsLossAt!)}',
              ),
              if (sale.lossReason != null && sale.lossReason!.isNotEmpty) ...[
                const SizedBox(height: 4),
                _Line(
                  icon: Icons.notes_outlined,
                  text: 'Motivo: ${sale.lossReason}',
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailsCard extends ConsumerWidget {
  const _DetailsCard({required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // `Sale.payerName` está seteado solo en el flujo legacy (admin
    // viejo). En el flujo nuevo (sales → caja, y delegación caja) el
    // payer real vive en cada `SalePayment` de la subcolección.
    // Para no mostrar "Quién recibe: (vacío)" caemos al payer del
    // payment más reciente; si tampoco hay payments, ocultamos la fila.
    final fallbackPayer = sale.payerName.trim().isNotEmpty
        ? sale.payerName
        : ref
                .watch(paymentsBySaleProvider(sale.id))
                .valueOrNull
                ?.where(
                  (p) => p.payerName != null && p.payerName!.trim().isNotEmpty,
                )
                .map((p) => p.payerName!)
                .firstOrNull ??
            '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _Row(label: 'Cliente', value: sale.providerName),
            _Row(
              label: 'Documento',
              value: '${sale.documentType} · ${sale.documentNumber}',
            ),
            if (sale.clientPhone?.trim().isNotEmpty ?? false)
              _Row(label: 'Teléfono', value: sale.clientPhone!),
            if (sale.delivery != null)
              _Row(
                label: 'Entrega',
                value: sale.isDelivered && sale.deliveredAt != null
                    ? 'Entregada · ${formatDateTime(sale.deliveredAt!)}'
                    : sale.delivery!.label,
              ),
            const Divider(height: 24),
            _ItemsList(items: sale.items),
            if (fallbackPayer.isNotEmpty) ...[
              const SizedBox(height: 4),
              _Row(label: 'Quién recibe', value: fallbackPayer),
            ],
            const Divider(height: 24),
            _Row(label: 'Solicitada por', value: sale.createdByName),
            _Row(
              label: 'Fecha de solicitud',
              value: formatDateTime(sale.createdAt),
            ),
            if (sale.creditDueDate != null)
              _Row(
                label: 'Plazo de pago',
                value: formatDate(sale.creditDueDate!),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionsBar extends ConsumerStatefulWidget {
  const _ActionsBar({required this.sale});
  final Sale sale;

  @override
  ConsumerState<_ActionsBar> createState() => _ActionsBarState();
}

class _ActionsBarState extends ConsumerState<_ActionsBar> {
  // Un doble toque lanzaba dos transacciones: la segunda encontraba la
  // venta ya en proceso y fallaba aunque la primera hubiera funcionado.
  bool _busy = false;

  Sale get sale => widget.sale;

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    if (profile == null) {
      return const SizedBox.shrink();
    }
    final canOperate = profile.can(AppModule.cashier, Access.operate);
    final isFinal =
        sale.state == SaleState.procesada || sale.state == SaleState.cancelada;
    if (!canOperate && !isFinal) {
      return const SizedBox.shrink();
    }
    // Cuando la venta llegó pre-cobrada por sales bajo delegación, el
    // mindset del cajero cambia: no está procesando una solicitud nueva,
    // está verificando que el dinero reportado entró. Los labels y el
    // banner reflejan ese rol.
    final verification = sale.isDelegationPrepaid;
    final processLabel =
        verification ? 'Confirmar recibido' : 'Procesar sin cobrar';
    final returnLabel = verification ? 'Reportar discrepancia' : 'Devolver';
    final isOpen =
        sale.state == SaleState.generada || sale.state == SaleState.enProceso;
    final canPay = canOperate &&
        sale.state != SaleState.cancelada &&
        (isOpen || sale.outstandingBalance > 0);
    final actions = <Widget>[];
    if (verification && isOpen) {
      actions
        ..add(const _VerificationBanner())
        ..add(const SizedBox(height: 12));
    }
    // Un solo paso para cobrar: abre el registro de pago y, al guardarlo,
    // la venta queda procesada. En una verificación de delegación el pago ya
    // está: lo principal es confirmar que llegó.
    if (canPay && !(verification && isOpen)) {
      actions.add(
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => showRegisterPaymentSheet(context, ref, sale, profile),
          icon: const Icon(Icons.payments_outlined),
          label: Text(isOpen ? 'Cobrar' : 'Registrar abono'),
        ),
      );
    }
    if (canOperate && isOpen) {
      if (verification) {
        actions.add(
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _guard(() => _process(context, ref, profile)),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(processLabel),
          ),
        );
      } else {
        actions
          ..add(const SizedBox(height: 10))
          ..add(
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _guard(() => _process(context, ref, profile)),
              icon: const Icon(Icons.check_circle_outline),
              label: Text(processLabel),
            ),
          );
      }
      actions
        ..add(const SizedBox(height: 10))
        ..add(
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () =>
                          _guard(() => _returnToSales(context, ref, profile)),
                  icon: const Icon(Icons.undo_outlined),
                  label: Text(returnLabel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _guard(() => _cancel(context, ref, profile)),
                  icon: const Icon(Icons.close),
                  label: const Text('Cancelar'),
                ),
              ),
            ],
          ),
        );
    }
    if (actions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: actions,
    );
  }

  Future<void> _process(
    BuildContext context,
    WidgetRef ref,
    AppUser actor,
  ) async {
    try {
      await ref
          .read(cashierRepositoryProvider)
          .processRequest(saleId: sale.id, actor: actor);
      if (context.mounted) {
        final msg = sale.isDelegationPrepaid
            ? '${sale.consecutive} confirmada como recibida.'
            : '${sale.consecutive} procesada.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }

  Future<void> _returnToSales(
    BuildContext context,
    WidgetRef ref,
    AppUser actor,
  ) async {
    final isVerification = sale.isDelegationPrepaid;
    final reason = await _askReason(
      context,
      title: isVerification ? 'Reportar discrepancia' : 'Devolver solicitud',
      hint: isVerification
          ? 'Describe qué no cuadra (monto, transferencia, etc.)'
          : 'Motivo (opcional)',
      confirmLabel: isVerification ? 'Reportar discrepancia' : 'Devolver',
      requireText: isVerification,
    );
    if (reason == null) return;
    try {
      await ref.read(cashierRepositoryProvider).returnToSales(
            saleId: sale.id,
            actor: actor,
            reason: reason.isEmpty ? null : reason,
          );
      if (context.mounted) {
        final msg = isVerification
            ? '${sale.consecutive}: discrepancia reportada a sales.'
            : '${sale.consecutive} devuelta.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    AppUser actor,
  ) async {
    final reason = await _askReason(
      context,
      title: 'Cancelar solicitud',
      hint: 'Motivo de la cancelación',
      confirmLabel: 'Confirmar',
      requireText: true,
      destructive: true,
    );
    if (reason == null) return;
    try {
      await ref.read(cashierRepositoryProvider).cancelRequest(
            saleId: sale.id,
            actor: actor,
            reason: reason,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${sale.consecutive} cancelada.')),
        );
      }
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }

  void _showError(BuildContext context, Object error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(friendlyError(error))),
    );
  }
}

/// Modal genérico para pedir una razón antes de una transición destructiva
/// o reversible. Devuelve `null` si se cancela, o el texto (posiblemente
/// vacío si `requireText == false`) cuando se confirma.
Future<String?> _askReason(
  BuildContext context, {
  required String title,
  required String hint,
  required String confirmLabel,
  required bool requireText,
  bool destructive = false,
}) {
  final ctrl = TextEditingController();
  return showDialog<String?>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Volver'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                  )
                : null,
            onPressed: () {
              final text = ctrl.text.trim();
              if (requireText && text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('El motivo es obligatorio.'),
                  ),
                );
                return;
              }
              Navigator.of(context).pop(text);
            },
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
}

/// Lista de items de material para la card de caja. Compacta cuando
/// hay uno solo, expandida con sub-cards cuando hay varios.
class _ItemsList extends StatelessWidget {
  const _ItemsList({required this.items});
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
            _Row(label: 'Tipo', value: i.materialVariant!),
          _Row(label: 'Unidad', value: i.unit),
          _Row(label: 'Cantidad', value: i.quantity.toString()),
          _Row(label: 'Valor unitario', value: formatCop(i.unitPrice)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Materiales (${items.length})',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        for (var idx = 0; idx < items.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 8),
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
                  _Row(label: 'Tipo', value: items[idx].materialVariant!),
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

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});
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
        Expanded(
          child: Text(text, style: theme.textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _BigPill extends StatelessWidget {
  const _BigPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

String _stateLabel(SaleState s) => switch (s) {
      SaleState.generada => 'Generada',
      SaleState.enProceso => 'En proceso',
      SaleState.procesada => 'Procesada',
      SaleState.cancelada => 'Cancelada',
    };

Color _stateColor(SaleState s, ThemeData theme) => switch (s) {
      SaleState.generada => const Color(0xFFE6A100),
      SaleState.enProceso => theme.colorScheme.primary,
      SaleState.procesada => const Color(0xFF2E7D32),
      SaleState.cancelada =>
        theme.colorScheme.onSurface.withValues(alpha: 0.72),
    };

class _DelegationPaymentDetail extends ConsumerWidget {
  const _DelegationPaymentDetail({required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentsAsync = ref.watch(paymentsBySaleProvider(sale.id));
    final payments = paymentsAsync.valueOrNull;
    if (payments == null) return const SizedBox.shrink();
    final delegationPayments =
        payments.where((p) => p.createdViaDelegation).toList();
    if (delegationPayments.isEmpty) return const SizedBox.shrink();
    final pending =
        sale.state == SaleState.generada || sale.state == SaleState.enProceso;
    return _DelegationDetailCard(
      payments: delegationPayments,
      pending: pending,
    );
  }
}

class _DelegationDetailCard extends StatelessWidget {
  const _DelegationDetailCard({
    required this.payments,
    required this.pending,
  });

  final List<SalePayment> payments;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = pending
        ? const Color(0xFFE6A100)
        : theme.colorScheme.onSurface.withValues(alpha: 0.72);
    final title = pending ? 'Pago a verificar' : 'Pago recibido (delegación)';
    final subtitle = pending
        ? 'Sales registró este pago. Verifica los datos antes de confirmar.'
        : 'Registrado bajo el modo delegación caja. Datos preservados '
            'para trazabilidad.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  pending ? Icons.fact_check_outlined : Icons.verified_outlined,
                  color: accent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < payments.length; i++) ...[
              if (i > 0) const Divider(height: 24),
              _PaymentBlock(payment: payments[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentBlock extends StatelessWidget {
  const _PaymentBlock({required this.payment});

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
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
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
        const SizedBox(height: 8),
        if (isMixed)
          _Line(
            icon: Icons.payments_outlined,
            text: '${formatCop(payment.cashAmount ?? 0)} efectivo · '
                '${formatCop(payment.transferAmount ?? 0)} transferencia'
                '${payment.transferDestination == null ? '' : ' a ${payment.transferDestination}'}',
          )
        else if (payment.transferDestination != null &&
            payment.transferDestination!.isNotEmpty)
          _Line(
            icon: Icons.account_balance_outlined,
            text: 'Destino: ${payment.transferDestination}',
          ),
        if (payment.payerName != null && payment.payerName!.isNotEmpty) ...[
          const SizedBox(height: 4),
          _Line(
            icon: Icons.person_outline,
            text: 'Recibido por: ${payment.payerName}',
          ),
        ],
        const SizedBox(height: 4),
        _Line(
          icon: Icons.badge_outlined,
          text: 'Sales · ${payment.registeredByName} · '
              '${formatDateTime(payment.registeredAt)}',
        ),
      ],
    );
  }
}

/// Tarjeta arriba de los botones del cajero cuando la venta llegó
/// pre-cobrada por sales. Le aclara su rol: ya no procesa, verifica.
class _VerificationBanner extends StatelessWidget {
  const _VerificationBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const accent = Color(0xFFE6A100);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.fact_check_outlined, color: accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verificación de pago',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Sales registró el pago en el form. Confirma que el dinero entró (efectivo en caja o transferencia en banco) antes de finalizar.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
