import 'package:flutter/material.dart';
import '../../../shared/widgets/view_switcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../auth/data/auth_repository.dart';
import '../../material/data/material_costs_repository.dart';
import '../../material/data/material_entries_repository.dart';
import '../../material/domain/material_entry.dart';

/// Ingresos de material con su costo de compra. Por defecto muestra los que
/// todavía no tienen costo, para cargarlos rápido: de ellos depende que la
/// utilidad se pueda calcular.
class MaterialCostsScreen extends ConsumerStatefulWidget {
  const MaterialCostsScreen({super.key});

  @override
  ConsumerState<MaterialCostsScreen> createState() =>
      _MaterialCostsScreenState();
}

class _MaterialCostsScreenState extends ConsumerState<MaterialCostsScreen> {
  bool _onlyMissing = true;

  Future<void> _edit(MaterialEntry entry, num? current) async {
    final value = await showDialog<num?>(
      context: context,
      builder: (_) => _CostDialog(entry: entry, current: current),
    );
    if (value == null || !mounted) return;
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    try {
      await ref.read(materialCostsRepositoryProvider).setCost(
            entryId: entry.id,
            totalCost: value,
            uid: profile.uid,
            name: profile.fullName,
            asAdmin: true,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(
      materialEntriesByRangeProvider(MaterialDateRange.allTime()),
    );
    final costsAsync = ref.watch(materialCostsByEntryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Costos de compra')),
      body: entriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => AppErrorView(error: e),
        data: (all) => costsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => AppErrorView(error: e),
          data: (costs) {
            final ingresos = all
                .where((e) => e.type == MaterialMovementType.ingreso)
                .toList();
            final missing =
                ingresos.where((e) => !costs.containsKey(e.id)).length;
            final shown = _onlyMissing
                ? ingresos.where((e) => !costs.containsKey(e.id)).toList()
                : ingresos;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: ViewSwitcher<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: true,
                        label: Text('Sin costo ($missing)'),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('Todos (${ingresos.length})'),
                      ),
                    ],
                    selected: {_onlyMissing},
                    onSelectionChanged: (v) =>
                        setState(() => _onlyMissing = v.first),
                  ),
                ),
                Expanded(
                  child: shown.isEmpty
                      ? const EmptyState(
                          icon: Icons.task_alt_outlined,
                          title: 'Todo tiene costo',
                          message: 'Cada ingreso ya tiene su valor de compra.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                          itemCount: shown.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final e = shown[i];
                            final cost = costs[e.id]?.totalCost;
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${e.consecutive} · ${e.counterpartyName}',
                              ),
                              subtitle: Text(
                                '${e.displayLabel} · '
                                '${formatQuantity(e.quantity)} '
                                '${e.unit.toLowerCase()} · ${formatDate(e.date)}',
                              ),
                              trailing: cost == null
                                  ? const Chip(label: Text('Sin costo'))
                                  : Text(
                                      formatCop(cost),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                              onTap: () => _edit(e, cost),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Diálogo para cargar el costo de un ingreso. Es un widget con estado propio
/// para que el controlador del campo viva mientras el diálogo se anima al
/// cerrarse (liberarlo desde fuera rompe el árbol de widgets).
class _CostDialog extends StatefulWidget {
  const _CostDialog({required this.entry, required this.current});

  final MaterialEntry entry;
  final num? current;

  @override
  State<_CostDialog> createState() => _CostDialogState();
}

class _CostDialogState extends State<_CostDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.current == null ? '' : '${widget.current}',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return AlertDialog(
      title: Text('Costo de ${entry.consecutive}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${entry.displayLabel} · ${formatQuantity(entry.quantity)} '
            '${entry.unit.toLowerCase()} de ${entry.counterpartyName}',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Valor total pagado',
              prefixText: r'$ ',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, num.tryParse(_ctrl.text.trim())),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
