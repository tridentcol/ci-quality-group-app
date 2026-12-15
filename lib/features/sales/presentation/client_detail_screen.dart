import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/text_match.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/hero_banner.dart';
import '../../../shared/widgets/kpi_card.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../auth/data/auth_repository.dart';
import '../data/clients_provider.dart';
import '../domain/client_summary.dart';
import '../domain/sale.dart';
import 'widgets/sale_card.dart';

enum _DeliveryFilter {
  all('Todas'),
  pending('Entrega pendiente'),
  delivered('Entregadas');

  const _DeliveryFilter(this.label);
  final String label;
}

/// Todo el detalle e histórico de un cliente: contacto, cuánto ha comprado,
/// de qué materiales y cada una de sus ventas, con búsqueda y filtros.
class ClientDetailScreen extends ConsumerStatefulWidget {
  const ClientDetailScreen({super.key, required this.clientKey});

  /// Nombre normalizado del cliente (ver `ClientSummary.key`).
  final String clientKey;

  @override
  ConsumerState<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends ConsumerState<ClientDetailScreen> {
  String _query = '';
  _DeliveryFilter _delivery = _DeliveryFilter.all;
  DateTimeRange? _range;

  List<Sale> _filtered(ClientSummary c) {
    final q = normalizeForMatch(_query);
    return c.sales.where((s) {
      if (_range != null &&
          (s.date.isBefore(startOfDay(_range!.start)) ||
              s.date.isAfter(endOfDay(_range!.end)))) {
        return false;
      }
      switch (_delivery) {
        case _DeliveryFilter.all:
          break;
        case _DeliveryFilter.pending:
          if (s.delivery != DeliveryStatus.pending) return false;
        case _DeliveryFilter.delivered:
          if (!s.isDelivered) return false;
      }
      if (q.isEmpty) return true;
      final hay = normalizeForMatch(
        '${s.consecutive} ${s.items.map((i) => i.displayLabel).join(' ')}',
      );
      return hay.contains(q);
    }).toList();
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(clientSummaryProvider(widget.clientKey));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del cliente'),
        actions: const [ThemeModeIconButton()],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => AppErrorView(
          error: e,
          onRetry: () => ref.invalidate(clientSummariesProvider),
        ),
        data: (client) {
          if (client == null) {
            return const EmptyState(
              icon: Icons.person_off_outlined,
              title: 'Cliente no encontrado',
              message: 'Ya no tiene ventas registradas.',
            );
          }
          return _body(context, client);
        },
      ),
    );
  }

  Widget _body(BuildContext context, ClientSummary client) {
    final theme = Theme.of(context);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    // El saldo por cobrar es información de caja: ventas no lo ve.
    final showFinancial = profile != null &&
        (profile.isAdmin || profile.can(AppModule.cashier));
    final sales = _filtered(client);
    final materials = client.materials;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        HeroBanner(
          title: client.name,
          primaryValue: formatCop(client.totalValue),
          secondary: '${client.salesCount} '
              'venta${client.salesCount == 1 ? '' : 's'} en total',
          icon: Icons.person_outline,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _InfoRow(
                    label: 'Documento',
                    value: client.documentNumber == null
                        ? 'Sin documento'
                        : '${client.documentType ?? ''} · ${client.documentNumber}',
                  ),
                  _InfoRow(
                    label: 'Teléfono',
                    value: client.phone ?? 'Sin teléfono',
                    onCopy: client.phone == null
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: client.phone!));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Teléfono copiado.')),
                            );
                          },
                  ),
                  if (client.firstSaleDate != null)
                    _InfoRow(
                      label: 'Primera compra',
                      value: formatDate(client.firstSaleDate!),
                    ),
                  if (client.lastSaleDate != null)
                    _InfoRow(
                      label: 'Última compra',
                      value: formatDate(client.lastSaleDate!),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: KpiRow(
            cards: [
              KpiCard(
                label: 'Ticket promedio',
                value: formatCop(client.averageTicket.round()),
                icon: Icons.calculate_outlined,
              ),
              KpiCard(
                label: 'Entregas pendientes',
                value: '${client.pendingDeliveries}',
                icon: Icons.hourglass_top_outlined,
                color: client.pendingDeliveries > 0
                    ? theme.colorScheme.tertiary
                    : null,
              ),
              if (showFinancial)
                KpiCard(
                  label: 'Saldo por cobrar',
                  value: formatCop(client.outstandingBalance),
                  icon: Icons.account_balance_wallet_outlined,
                  color: client.outstandingBalance > 0
                      ? theme.colorScheme.error
                      : null,
                ),
            ],
          ),
        ),
        if (materials.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lo que ha comprado', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    for (final m in materials)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.label,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            Text(
                              '${formatQuantity(m.quantity)} ${m.unit.toLowerCase()}',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              formatCop(m.value),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Text('Historial', style: theme.textTheme.titleMedium),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por consecutivo o material',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            children: [
              for (final f in _DeliveryFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: _delivery == f,
                    onSelected: (_) => setState(() => _delivery = f),
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.date_range_outlined, size: 18),
                label: Text(
                  _range == null
                      ? 'Todas las fechas'
                      : '${formatDate(_range!.start)} – ${formatDate(_range!.end)}',
                ),
                onPressed: _pickRange,
              ),
              if (_range != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ActionChip(
                    label: const Text('Quitar fechas'),
                    onPressed: () => setState(() => _range = null),
                  ),
                ),
            ],
          ),
        ),
        if (sales.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: EmptyState(
              icon: Icons.search_off_outlined,
              title: 'Sin ventas con ese filtro',
            ),
          )
        else
          for (final s in sales)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: SaleCard(
                sale: s,
                onTap: () => context.push('/sales/${s.id}'),
              ),
            ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.onCopy});

  final String label;
  final String value;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
          if (onCopy != null)
            IconButton(
              tooltip: 'Copiar',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy_outlined, size: 18),
              onPressed: onCopy,
            ),
        ],
      ),
    );
  }
}
