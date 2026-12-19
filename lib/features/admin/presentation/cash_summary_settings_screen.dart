import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/errors.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/data/auth_repository.dart';
import '../../cashier/data/cash_shift_repository.dart';
import '../../cashier/data/cash_summary_service.dart';
import '../../cashier/data/cash_summary_settings_repository.dart';
import 'admin_shell.dart';

/// A quién le llega el resumen PDF del día cuando se cierra la caja, y si
/// el envío está activo. Mientras no se guarde nada, el envío no ocurre.
class CashSummarySettingsScreen extends ConsumerStatefulWidget {
  const CashSummarySettingsScreen({super.key});

  @override
  ConsumerState<CashSummarySettingsScreen> createState() =>
      _CashSummarySettingsScreenState();
}

class _CashSummarySettingsScreenState
    extends ConsumerState<CashSummarySettingsScreen> {
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _controller = TextEditingController();
  List<String>? _draft;
  bool _enabled = true;

  // Lo último guardado, para saber si hay cambios sin guardar. `_saved` es
  // falso mientras el admin no haya guardado nunca la configuración.
  bool _saved = false;
  List<String> _savedEmails = const [];
  bool _savedEnabled = true;

  bool _busy = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _initFrom(CashSummarySettings? settings) {
    if (_draft != null) return;
    _saved = settings != null;
    _savedEmails = settings?.recipientEmails ?? const [];
    _savedEnabled = settings?.enabled ?? true;
    // Sin configuración guardada se propone el destinatario habitual.
    _draft = settings == null
        ? [CashSummarySettings.suggestedRecipient]
        : [...settings.recipientEmails];
    _enabled = _savedEnabled;
  }

  bool get _dirty =>
      !_saved ||
      _enabled != _savedEnabled ||
      _draft!.length != _savedEmails.length ||
      !_draft!.every(_savedEmails.contains);

  void _add() {
    final email = _controller.text.trim().toLowerCase();
    if (!_emailRegex.hasMatch(email)) {
      setState(() => _error = 'Escribe un correo válido.');
      return;
    }
    if (!_draft!.contains(email)) {
      _draft = [..._draft!, email];
    }
    setState(() {
      _controller.clear();
      _error = null;
    });
  }

  void _remove(String email) {
    setState(() => _draft = _draft!.where((e) => e != email).toList());
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final settings = CashSummarySettings(
        recipientEmails: _draft!,
        enabled: _enabled,
      );
      await ref.read(cashSummarySettingsRepositoryProvider).save(settings);
      setState(() {
        _saved = true;
        _savedEmails = [..._draft!];
        _savedEnabled = _enabled;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Configuración guardada.')),
        );
      }
    } catch (e) {
      setState(() => _error = 'No se pudo guardar: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Envía ahora el resumen del último cierre a los destinatarios
  /// guardados. Sirve para comprobar que el correo y el PDF llegan bien sin
  /// tener que cerrar la caja.
  Future<void> _sendLatest() async {
    final actor = ref.read(currentProfileProvider).valueOrNull;
    if (actor == null) return;
    setState(() => _sending = true);
    try {
      final shifts = await ref.read(closedCashShiftsProvider.future);
      if (!mounted) return;
      if (shifts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Todavía no hay cierres de caja.')),
        );
        return;
      }
      final latest = shifts.first;
      final ok = await showConfirmDialog(
        context,
        title: 'Enviar el último resumen',
        message: 'Se enviará el resumen del cierre del '
            '${latest.businessDate} a: ${_savedEmails.join(', ')}.',
        confirmLabel: 'Enviar',
        icon: Icons.send_outlined,
      );
      if (!ok || !mounted) return;
      final result =
          await ref.read(cashSummaryServiceProvider).sendForShift(latest, actor);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.outcome == CashSummaryOutcome.sent
                ? 'Resumen enviado a ${result.to.join(', ')}.'
                : 'No se envió: no hay destinatarios activos.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo enviar: ${friendlyError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsAsync = ref.watch(cashSummarySettingsProvider);

    return Scaffold(
      drawer: adminDrawerOrNull(context, '/admin/settings/cash-summary'),
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text('Resumen del cierre'),
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: ${friendlyError(e)}')),
        data: (settings) {
          _initFrom(settings);
          final draft = _draft!;
          return AbsorbPointer(
            absorbing: _busy || _sending,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Al cerrar la caja, la app arma el informe del día en PDF: el '
                    'resultado (vendido, gastos y compras), las ventas con '
                    'pago, el dinero de ventas de otros días, el cuadre, los '
                    'gastos, el material y la actividad con quién y a qué '
                    'hora. Lo envía por correo a estas direcciones. El '
                    'informe de cada cierre también se puede descargar o '
                    'reenviar desde el "Historial de cierres".',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (!_saved) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Todavía no está guardado: el resumen no se envía '
                            'hasta que toques "Guardar cambios".',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enviar el resumen al cerrar la caja'),
                  subtitle: const Text(
                    'Si lo apagas, el cierre no manda correo (el PDF se '
                    'puede seguir descargando).',
                  ),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Agregar correo',
                          hintText: 'gerencia@empresa.com',
                        ),
                        onSubmitted: (_) => _add(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _add,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                if (draft.isEmpty)
                  Text(
                    'Sin destinatarios: no se enviará ningún correo.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final email in draft)
                        Chip(
                          label: Text(email),
                          onDeleted: () => _remove(email),
                        ),
                    ],
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: (_busy || !_dirty) ? null : _save,
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : Text(_dirty ? 'Guardar cambios' : 'Sin cambios'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: (_dirty || !_savedEnabled || _savedEmails.isEmpty)
                      ? null
                      : _sendLatest,
                  icon: _sending
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_outlined),
                  label: const Text('Enviar ahora el último cierre'),
                ),
                if (_dirty && _saved)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Guarda los cambios para poder enviar.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
