import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../auth/data/auth_repository.dart';
import '../data/cash_shift_repository.dart';
import '../domain/cash_shift.dart';

/// Registra el conteo de caja de [day] (opcional): cuenta el efectivo, confirma
/// las transferencias, razón solo si algo no cuadra, retiro opcional. Devuelve
/// `true` si se guardó.
Future<bool> registerCashCount(
  BuildContext context,
  WidgetRef ref,
  DateTime day,
) async {
  final repo = ref.read(cashShiftRepositoryProvider);
  final actor = ref.read(currentProfileProvider).valueOrNull;
  if (actor == null) return false;
  final expectation = await repo.expectationForDay(day);
  if (!context.mounted) return false;
  final isToday = CashShift.businessDateLabel(day) ==
      CashShift.businessDateLabel(AppClock.now());
  final choice = await showModalBottomSheet<_CountChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CountSheet(
      expectation: expectation,
      dayLabel: isToday ? 'hoy' : formatDate(day),
    ),
  );
  if (choice == null || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final saved = await repo.saveCount(
      actor: actor,
      day: day,
      countedCash: choice.countedCash,
      confirmedTransfer: choice.confirmedTransfer,
      cashReason: choice.cashReason,
      transferReason: choice.transferReason,
      withdrawalAmount: choice.withdrawal,
      note: choice.note,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved.balances
              ? 'Conteo guardado. Todo cuadra.'
              : 'Conteo guardado con diferencias.',
        ),
      ),
    );
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('No se pudo guardar el conteo: ${friendlyError(e)}'),
      ),
    );
    return false;
  }
}

class _CountChoice {
  const _CountChoice({
    required this.countedCash,
    required this.confirmedTransfer,
    this.cashReason,
    this.transferReason,
    this.withdrawal,
    this.note,
  });
  final num countedCash;
  final num confirmedTransfer;
  final String? cashReason;
  final String? transferReason;
  final num? withdrawal;
  final String? note;
}

class _CountSheet extends StatefulWidget {
  const _CountSheet({required this.expectation, required this.dayLabel});
  final CashShiftExpectation expectation;

  /// "hoy" o la fecha del día que se está contando.
  final String dayLabel;

  @override
  State<_CountSheet> createState() => _CountSheetState();
}

class _CountSheetState extends State<_CountSheet> {
  final _cashCtrl = TextEditingController();
  final _transferCtrl = TextEditingController();
  final _cashReasonCtrl = TextEditingController();
  final _transferReasonCtrl = TextEditingController();
  final _withdrawalCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    // Precargamos la transferencia con lo esperado: casi siempre el cajero
    // confirma el mismo número (las transferencias ya quedaron registradas).
    _transferCtrl.text = widget.expectation.expectedTransfer > 0
        ? '${widget.expectation.expectedTransfer}'
        : '';
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    _transferCtrl.dispose();
    _cashReasonCtrl.dispose();
    _transferReasonCtrl.dispose();
    _withdrawalCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  num get _countedCash => num.tryParse(_cashCtrl.text.trim()) ?? 0;
  num get _confirmedTransfer => num.tryParse(_transferCtrl.text.trim()) ?? 0;
  num get _withdrawal => num.tryParse(_withdrawalCtrl.text.trim()) ?? 0;

  String? _detail({required num other, required num today}) {
    if (other <= 0) return null;
    return 'Incluye abonos de deudas y días anteriores ${formatCop(other)} '
        '+ ventas del día ${formatCop(today)}';
  }

  num get _cashDiscrepancy => _countedCash - widget.expectation.expectedCash;
  num get _transferDiscrepancy =>
      _confirmedTransfer - widget.expectation.expectedTransfer;

  bool get _cashFilled => _cashCtrl.text.trim().isNotEmpty;

  void _submit() {
    final cashReason = _cashReasonCtrl.text.trim();
    final transferReason = _transferReasonCtrl.text.trim();
    if (!_cashFilled) {
      setState(() => _error = 'Cuenta el efectivo antes de guardar.');
      return;
    }
    if (_cashDiscrepancy != 0 && cashReason.isEmpty) {
      setState(() => _error = 'El efectivo no cuadra: indica una razón.');
      return;
    }
    if (_transferDiscrepancy != 0 && transferReason.isEmpty) {
      setState(
        () => _error = 'Las transferencias no cuadran: indica una razón.',
      );
      return;
    }
    if (_withdrawal > _countedCash) {
      setState(
        () => _error = 'El retiro no puede ser mayor al efectivo contado.',
      );
      return;
    }
    Navigator.pop(
      context,
      _CountChoice(
        countedCash: _countedCash,
        confirmedTransfer: _confirmedTransfer,
        cashReason: cashReason.isEmpty ? null : cashReason,
        transferReason: transferReason.isEmpty ? null : transferReason,
        withdrawal: _withdrawal > 0 ? _withdrawal : null,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exp = widget.expectation;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final remaining = _countedCash - _withdrawal;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + viewInsets),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Contar la caja',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Cuenta lo que hay en caja de ${widget.dayLabel} y confirma las '
                'transferencias. Si algo no cuadra, anota por qué. Es opcional: '
                'el informe del día se arma solo.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 20),
              _ArqueoBlock(
                title: 'Efectivo',
                expectedLabel: 'En el sistema: ${formatCop(exp.expectedCash)}',
                expectedDetail: _detail(
                  other: exp.otherCash,
                  today: exp.todayCash,
                ),
                controller: _cashCtrl,
                fieldLabel: 'Efectivo contado',
                onChanged: () => setState(() => _error = null),
                discrepancy: _cashFilled ? _cashDiscrepancy : null,
                reasonController: _cashReasonCtrl,
              ),
              const SizedBox(height: 20),
              _ArqueoBlock(
                title: 'Transferencias',
                expectedLabel:
                    'En el sistema: ${formatCop(exp.expectedTransfer)}',
                expectedDetail: _detail(
                  other: exp.otherTransfer,
                  today: exp.todayTransfer,
                ),
                controller: _transferCtrl,
                fieldLabel: 'Transferencias confirmadas',
                onChanged: () => setState(() => _error = null),
                discrepancy: _transferDiscrepancy,
                reasonController: _transferReasonCtrl,
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 8),
              _MoneyField(
                controller: _withdrawalCtrl,
                label: 'Retiro o consignación (opcional)',
                onChanged: () => setState(() => _error = null),
              ),
              if (_withdrawal > 0 && _withdrawal <= _countedCash) ...[
                const SizedBox(height: 8),
                Text(
                  'Queda en caja: ${formatCop(remaining)}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _noteCtrl,
                maxLength: 200,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Guardar conteo'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bloque de arqueo por método: esperado + campo de conteo + chip en vivo
/// (cuadra / sobra / falta) + razón que aparece solo si hay diferencia.
class _ArqueoBlock extends StatelessWidget {
  const _ArqueoBlock({
    required this.title,
    required this.expectedLabel,
    this.expectedDetail,
    required this.controller,
    required this.fieldLabel,
    required this.onChanged,
    required this.discrepancy,
    required this.reasonController,
  });

  final String title;
  final String expectedLabel;
  final String? expectedDetail;
  final TextEditingController controller;
  final String fieldLabel;
  final VoidCallback onChanged;

  /// `null` = todavía no se ingresó el conteo (no mostrar chip).
  final num? discrepancy;
  final TextEditingController reasonController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showReason = discrepancy != null && discrepancy != 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style:
              theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          expectedLabel,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
        if (expectedDetail != null)
          Text(
            expectedDetail!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MoneyField(
                controller: controller,
                label: fieldLabel,
                onChanged: onChanged,
              ),
            ),
            const SizedBox(width: 10),
            _BalanceChip(discrepancy: discrepancy),
          ],
        ),
        if (showReason) ...[
          const SizedBox(height: 10),
          TextField(
            controller: reasonController,
            onChanged: (_) => onChanged(),
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Razón de la diferencia',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ],
    );
  }
}

class _BalanceChip extends StatelessWidget {
  const _BalanceChip({required this.discrepancy});

  /// `null` = sin conteo todavía.
  final num? discrepancy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (discrepancy == null) {
      return const SizedBox(width: 84);
    }
    final d = discrepancy!;
    final (Color color, String label, IconData icon) = d == 0
        ? (const Color(0xFF2E7D32), 'Cuadra', Icons.check_circle_outline)
        : d > 0
            ? (
                const Color(0xFFE6A100),
                'Sobra ${formatCop(d)}',
                Icons.arrow_upward,
              )
            : (
                theme.colorScheme.error,
                'Falta ${formatCop(d.abs())}',
                Icons.arrow_downward,
              );
    return Container(
      width: 84,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Campo numérico de moneda — solo dígitos, teclado numérico.
class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.controller,
    required this.label,
    this.onChanged,
  });
  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: false),
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: onChanged == null ? null : (_) => onChanged!(),
      decoration: InputDecoration(
        labelText: label,
        prefixText: r'$ ',
        border: const OutlineInputBorder(),
      ),
    );
  }
}
