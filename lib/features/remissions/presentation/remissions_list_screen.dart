import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/text_match.dart';
import '../../../shared/widgets/adaptive_cards.dart';
import '../../../shared/widgets/centered_content.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/search_filter_header.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../core/constants/roles.dart';
import '../../../shared/widgets/account_menu_button.dart';
import '../../../shared/widgets/module_bottom_bar.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../admin/presentation/admin_shell.dart';
import '../../auth/data/auth_repository.dart';
import '../data/remissions_repository.dart';
import '../domain/remission.dart';
import 'remissions_paths.dart';

/// Remisiones generadas, las más recientes primero, con búsqueda por
/// cualquier dato (número, conductor, placa, destino, mercancía…).
class RemissionsListScreen extends ConsumerStatefulWidget {
  const RemissionsListScreen({super.key});

  @override
  ConsumerState<RemissionsListScreen> createState() =>
      _RemissionsListScreenState();
}

class _RemissionsListScreenState extends ConsumerState<RemissionsListScreen> {
  String _query = '';
  DateTimeRange? _range;

  bool _matches(Remission r) {
    final range = _range;
    if (range != null) {
      final day = startOfDay(r.data.date);
      if (day.isBefore(startOfDay(range.start)) ||
          day.isAfter(startOfDay(range.end))) {
        return false;
      }
    }
    final q = normalizeForMatch(_query);
    return q.isEmpty ||
        normalizeForMatch('${r.consecutive} ${r.data.searchText}').contains(q);
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _range,
      helpText: 'Filtrar por fecha',
      saveText: 'Aplicar',
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(remissionsProvider);
    final all = async.valueOrNull ?? const <Remission>[];
    final list = all.where(_matches).toList();
    final range = _range;
    final user = ref.watch(currentProfileProvider).valueOrNull;
    final base = remissionsBase(user);
    final isAdmin = user?.isAdmin ?? false;

    return Scaffold(
      drawer: isAdmin ? adminDrawerOrNull(context, '/admin/remissions') : null,
      appBar: AppBar(
        title: const Text('Remisiones'),
        actions:
            isAdmin ? null : const [NotificationsBell(), AccountMenuButton()],
      ),
      bottomNavigationBar: const ModuleBottomBar(current: AppModule.remissions),
      floatingActionButton: canOperateRemissions(user)
          ? FloatingActionButton.extended(
              onPressed: () => context.push('$base/new'),
              icon: const Icon(Icons.add),
              label: const Text('Nueva remisión'),
            )
          : null,
      body: CenteredContent(
        maxWidth: 1280,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: SearchFilterHeader(
                hint: 'Buscar remisión…',
                query: _query,
                onQueryChanged: (q) => setState(() => _query = q),
                onOpenFilters: _pickRange,
                activeCount: range == null ? 0 : 1,
                active: [
                  if (range != null)
                    ActiveFilter(
                      label: '${formatDate(range.start)} – '
                          '${formatDate(range.end)}',
                      onRemove: () => setState(() => _range = null),
                    ),
                ],
                onClearAll: () => setState(() {
                  _query = '';
                  _range = null;
                }),
                summary: '${list.length} '
                    '${list.length == 1 ? 'remisión' : 'remisiones'}',
              ),
            ),
            ...async.when(
              loading: () => [
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: SkeletonList(),
                ),
              ],
              error: (e, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(remissionsProvider),
                  ),
                ),
              ],
              data: (_) {
                if (list.isEmpty) {
                  return [
                    SliverToBoxAdapter(
                      child: EmptyState(
                        icon: all.isEmpty
                            ? Icons.local_shipping_outlined
                            : Icons.search_off_outlined,
                        title: all.isEmpty
                            ? 'Aún no hay remisiones'
                            : 'Ninguna remisión coincide',
                        message: all.isEmpty
                            ? (canOperateRemissions(user)
                                ? 'Toca "Nueva remisión" para generar la primera.'
                                : 'Todavía no hay remisiones.')
                            : 'Prueba con otra palabra o quita algún filtro.',
                      ),
                    ),
                  ];
                }
                return [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    sliver: SliverAdaptiveCards(
                      itemCount: list.length,
                      itemBuilder: (context, i) => _RemissionCard(
                        remission: list[i],
                        onTap: () => context.push('$base/${list[i].id}'),
                      ),
                    ),
                  ),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RemissionCard extends StatelessWidget {
  const _RemissionCard({required this.remission, required this.onTap});

  final Remission remission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.72);
    final d = remission.data;
    final total = d.totalWeight;
    final goods = [
      d.items.first.description,
      if (d.items.length > 1) '+${d.items.length - 1} más',
      if (total != null) '${formatQuantity(total)} kg',
    ].join(' · ');
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No. ${remission.consecutive} · ${d.plate}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${d.clientName} · ${d.originCity} → ${d.clientCity}',
                      style: theme.textTheme.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      goods,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatDate(d.date)} · ${d.driverName}',
                      style: theme.textTheme.labelSmall?.copyWith(color: muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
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
