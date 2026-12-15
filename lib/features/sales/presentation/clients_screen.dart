import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/text_match.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../data/clients_provider.dart';
import '../domain/client_summary.dart';

enum _ClientFilter {
  all('Todos'),
  pendingDelivery('Entrega pendiente'),
  recent('Compraron en 30 días'),
  inactive('Sin comprar hace 90+ días');

  const _ClientFilter(this.label);
  final String label;
}

enum _ClientSort {
  recent('Última compra'),
  total('Mayor compra'),
  count('Más ventas'),
  name('Nombre');

  const _ClientSort(this.label);
  final String label;
}

/// Buscador de clientes: encuentra a cualquiera por nombre, documento o
/// teléfono, lo filtra y lo ordena, y de ahí se abre todo su historial.
class ClientsScreen extends ConsumerStatefulWidget {
  const ClientsScreen({super.key});

  @override
  ConsumerState<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends ConsumerState<ClientsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _ClientFilter _filter = _ClientFilter.all;
  _ClientSort _sort = _ClientSort.recent;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ClientSummary> _apply(List<ClientSummary> all) {
    final q = normalizeForMatch(_query);
    final now = AppClock.now();
    final out = all.where((c) {
      if (q.isNotEmpty && !c.searchText.contains(q)) return false;
      final last = c.lastSaleDate;
      switch (_filter) {
        case _ClientFilter.all:
          return true;
        case _ClientFilter.pendingDelivery:
          return c.pendingDeliveries > 0;
        case _ClientFilter.recent:
          return last != null && now.difference(last).inDays <= 30;
        case _ClientFilter.inactive:
          return last == null || now.difference(last).inDays >= 90;
      }
    }).toList();
    out.sort((a, b) {
      switch (_sort) {
        case _ClientSort.recent:
          final da = a.lastSaleDate ?? DateTime(2000);
          final db = b.lastSaleDate ?? DateTime(2000);
          return db.compareTo(da);
        case _ClientSort.total:
          return b.totalValue.compareTo(a.totalValue);
        case _ClientSort.count:
          return b.salesCount.compareTo(a.salesCount);
        case _ClientSort.name:
          return a.key.compareTo(b.key);
      }
    });
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final clientsAsync = ref.watch(clientSummariesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clientes'),
        actions: [
          PopupMenuButton<_ClientSort>(
            tooltip: 'Ordenar',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final s in _ClientSort.values)
                PopupMenuItem(value: s, child: Text(s.label)),
            ],
          ),
          const ThemeModeIconButton(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, documento o teléfono',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in _ClientFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.label),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: clientsAsync.when(
              loading: () => const SkeletonList(),
              error: (e, _) => AppErrorView(
                error: e,
                onRetry: () => ref.invalidate(clientSummariesProvider),
              ),
              data: (all) {
                final list = _apply(all);
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.groups_outlined,
                    title: all.isEmpty
                        ? 'Todavía no hay clientes'
                        : 'Ningún cliente coincide',
                    message: all.isEmpty
                        ? 'Aparecen cuando se registra la primera venta.'
                        : 'Prueba con otro nombre o quita el filtro.',
                  );
                }
                final total = list.fold<num>(0, (a, c) => a + c.totalValue);
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Text(
                        '${list.length} cliente${list.length == 1 ? '' : 's'} '
                        '· ${formatCop(total)} vendido',
                        style: Theme.of(context).textTheme.bodySmall,
                      );
                    }
                    final c = list[i - 1];
                    return _ClientCard(
                      client: c,
                      onTap: () => context.push(
                        '/sales/clients/${Uri.encodeComponent(c.key)}',
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client, required this.onTap});

  final ClientSummary client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.65);
    final last = client.lastSaleDate;
    final contact = [
      if (client.documentNumber != null) client.documentNumber!,
      if (client.phone != null) client.phone!,
    ].join(' · ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.12),
                child: Text(
                  client.name.isEmpty ? '?' : client.name[0].toUpperCase(),
                  style: TextStyle(color: theme.colorScheme.primary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      client.name,
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (contact.isNotEmpty)
                      Text(
                        contact,
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: 2),
                    Text(
                      '${client.salesCount} venta${client.salesCount == 1 ? '' : 's'}'
                      '${last == null ? '' : ' · última ${formatDate(last)}'}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    if (client.pendingDeliveries > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.hourglass_top_outlined,
                              size: 14,
                              color: theme.colorScheme.tertiary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${client.pendingDeliveries} entrega'
                              '${client.pendingDeliveries == 1 ? '' : 's'} pendiente'
                              '${client.pendingDeliveries == 1 ? '' : 's'}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.tertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatCop(client.totalValue),
                style: theme.textTheme.titleSmall,
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
