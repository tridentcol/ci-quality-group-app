import 'package:flutter/material.dart';
import '../../../shared/widgets/adaptive_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/notifications_bell.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../auth/data/auth_repository.dart';
import '../../workers/data/workers_repository.dart';
import '../../workers/domain/worker.dart';
import '../data/hours_repository.dart';
import '../data/work_schedule_repository.dart';
import '../data/work_shifts_repository.dart';
import '../domain/hours_categories.dart';
import '../domain/hours_entry.dart';
import '../domain/work_schedule.dart';
import '../domain/work_shift.dart';
import '../../../shared/widgets/module_bottom_bar.dart';
import '../../../shared/widgets/account_menu_button.dart';

/// Pantalla principal del encargado de horas: lista de trabajadores activos
/// con su estado del día (sin abrir, abierto, cerrado).
class HoursHomeScreen extends ConsumerStatefulWidget {
  const HoursHomeScreen({super.key});

  @override
  ConsumerState<HoursHomeScreen> createState() => _HoursHomeScreenState();
}

class _HoursHomeScreenState extends ConsumerState<HoursHomeScreen> {
  String _query = '';

  /// Trabajadores con una marca en curso, para no repetir el toque.
  final Set<String> _busy = {};

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<WorkSchedule> _scheduleFor(String? shiftId) async {
    final base =
        ref.read(workScheduleProvider).valueOrNull ?? const WorkSchedule();
    if (shiftId == null) return base;
    final shifts = await ref.read(workShiftsProvider.future);
    return resolveSchedule(base, shifts, shiftId);
  }

  /// Marca la entrada de hoy sin abrir la ficha del trabajador.
  Future<void> _markEntry(Worker worker) async {
    setState(() => _busy.add(worker.id));
    try {
      final profile = ref.read(currentProfileProvider).valueOrNull;
      if (profile == null) throw StateError('Sesión inválida.');
      final shift = activeShiftById(
        await ref.read(workShiftsProvider.future),
        worker.shiftId,
      );
      await ref.read(hoursRepositoryProvider).openDay(
            workerId: worker.id,
            workerName: worker.fullName,
            checkIn: AppClock.now(),
            createdBy: profile.uid,
            createdByName: profile.fullName,
            shiftId: shift?.id,
            shiftName: shift?.name,
          );
      _toast('Entrada de ${worker.fullName} marcada.');
    } catch (e) {
      _toast('No se pudo marcar la entrada: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy.remove(worker.id));
    }
  }

  /// Cierra el día con la hora actual, con una confirmación.
  Future<void> _markExit(Worker worker, HoursEntry entry) async {
    final now = AppClock.now();
    final ok = await showConfirmDialog(
      context,
      title: 'Marcar salida',
      message: '${worker.fullName}: entrada ${formatTime(entry.checkIn)}, '
          'salida ${formatTime(now)}. Se cierra el día.',
      confirmLabel: 'Marcar salida',
      icon: Icons.logout_outlined,
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(worker.id));
    try {
      await ref.read(hoursRepositoryProvider).closeDay(
            entry.id,
            checkOut: now,
            schedule: await _scheduleFor(entry.shiftId),
          );
      _toast('Salida de ${worker.fullName} marcada.');
    } catch (e) {
      _toast('No se pudo marcar la salida: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy.remove(worker.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final workers = ref.watch(activeWorkersProvider);
    final today = ref.watch(todayHoursByWorkerProvider);
    final shiftNames = {
      for (final s in ref.watch(workShiftsProvider).valueOrNull ?? const [])
        if (s.active) s.id: s.name,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de horas'),
        actions: [
          IconButton(
            tooltip: 'Turnos',
            icon: const Icon(Icons.groups_outlined),
            onPressed: () => context.push('/hours/shifts'),
          ),
          const NotificationsBell(),
          const AccountMenuButton(),
        ],
      ),
      bottomNavigationBar: const ModuleBottomBar(current: AppModule.hours),
      body: Column(
        children: [
          _TodayHeader(
            entries: today.valueOrNull ?? const {},
            workers: workers.valueOrNull ?? const [],
          ),
          if (today.hasError)
            _DiagnosticBanner(
              source: 'hours_entries',
              error: today.error!,
              onRetry: () => ref.invalidate(todayHoursByWorkerProvider),
            ),
          if (workers.hasError)
            _DiagnosticBanner(
              source: 'workers',
              error: workers.error!,
              onRetry: () => ref.invalidate(activeWorkersProvider),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Buscar trabajador…',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(activeWorkersProvider);
                ref.invalidate(todayHoursByWorkerProvider);
              },
              child: workers.when(
                loading: () => const SkeletonList(),
                error: (e, _) => AppErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(activeWorkersProvider),
                ),
                data: (data) {
                  final filtered = _query.isEmpty
                      ? data
                      : data
                          .where(
                            (w) =>
                                w.fullName.toLowerCase().contains(_query) ||
                                w.role.toLowerCase().contains(_query),
                          )
                          .toList();
                  if (filtered.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        EmptyState(
                          icon: Icons.engineering_outlined,
                          title: data.isEmpty
                              ? 'Sin trabajadores activos'
                              : 'Sin coincidencias',
                          message: data.isEmpty
                              ? 'Pídele al admin que los cargue desde el panel.'
                              : 'Prueba con otro término.',
                        ),
                      ],
                    );
                  }
                  return AdaptiveCardList(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final w = filtered[i];
                      final entry = (today.valueOrNull ?? const {})[w.id];
                      return _WorkerHoursCard(
                        worker: w,
                        entry: entry,
                        shiftName: shiftNames[w.shiftId],
                        busy: _busy.contains(w.id),
                        onEntry: () => _markEntry(w),
                        onExit:
                            entry == null ? null : () => _markExit(w, entry),
                        onTap: () => context.push('/hours/${w.id}'),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosticBanner extends StatelessWidget {
  const _DiagnosticBanner({
    required this.source,
    required this.error,
    required this.onRetry,
  });

  final String source;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: theme.colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$source: $error',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.entries, required this.workers});

  final Map<String, HoursEntry> entries;
  final List<Worker> workers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeIds = workers.map((w) => w.id).toSet();
    int closed = 0;
    int open = 0;
    for (final e in entries.values) {
      if (!activeIds.contains(e.workerId)) continue;
      if (e.isOpen) {
        open++;
      } else {
        closed++;
      }
    }
    final pending = workers.length - open - closed;
    final onPrimary = theme.colorScheme.onPrimary;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hoy ${formatDate(AppClock.now())}',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: onPrimary.withValues(alpha: 0.75)),
          ),
          const SizedBox(height: 12),
          // Wrap: con letra grande o pantalla angosta los tres contadores bajan
          // de renglón en vez de cortarse.
          Wrap(
            spacing: 28,
            runSpacing: 8,
            children: [
              _Stat(label: 'Abiertos', value: '$open', color: onPrimary),
              _Stat(label: 'Cerrados', value: '$closed', color: onPrimary),
              _Stat(
                label: 'Sin marcar',
                value: '$pending',
                color: onPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: Theme.of(context)
              .textTheme
              .headlineMedium
              ?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: color.withValues(alpha: 0.85)),
        ),
      ],
    );
  }
}

class _WorkerHoursCard extends StatelessWidget {
  const _WorkerHoursCard({
    required this.worker,
    required this.entry,
    required this.shiftName,
    required this.onTap,
    required this.onEntry,
    required this.onExit,
    required this.busy,
  });

  final Worker worker;
  final HoursEntry? entry;

  /// Turno asignado al trabajador; `null` = jornada general.
  final String? shiftName;
  final VoidCallback onTap;

  /// Marcas rápidas desde la lista: entrada (sin marcar) o salida (abierto).
  final VoidCallback onEntry;
  final VoidCallback? onExit;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasEntry = entry != null;
    final isOpen = entry?.isOpen ?? false;
    final color = !hasEntry
        ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
        : isOpen
            ? theme.colorScheme.primary
            : theme.colorScheme.secondary;
    final statusLabel = !hasEntry
        ? 'Sin marcar'
        : isOpen
            ? 'Día abierto'
            : 'Cerrado';
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 56,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          worker.fullName,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          shiftName == null
                              ? worker.role
                              : '${worker.role} · $shiftName',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.72),
                          ),
                        ),
                        if (hasEntry) ...[
                          const SizedBox(height: 6),
                          Text(
                            _summary(entry!),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: color),
                        ),
                      ),
                      if (hasEntry && !entry!.isOpen) ...[
                        const SizedBox(height: 6),
                        Text(
                          formatHours(entry!.breakdown.totalPaid),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              if (!hasEntry || isOpen) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                    ),
                    onPressed: busy ? null : (hasEntry ? onExit : onEntry),
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            hasEntry
                                ? Icons.logout_outlined
                                : Icons.login_outlined,
                          ),
                    label: Text(hasEntry ? 'Marcar salida' : 'Marcar entrada'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _summary(HoursEntry e) {
    final inStr = formatTime(e.checkIn);
    final outStr = e.checkOut != null ? formatTime(e.checkOut!) : '—';
    return 'Entrada $inStr · Salida $outStr';
  }
}
