import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/utils/clock.dart';
import '../../../../core/utils/dates.dart';
import '../../../../shared/widgets/multi_photo_picker_field.dart';
import '../../../cashier/domain/cash_edit_window.dart';
import '../../data/sales_repository.dart';
import '../../domain/sale.dart';

/// Lo que el usuario dejó en el editor de entrega: estado, fecha y hora, y
/// las fotos (las ya guardadas que conserva más las nuevas por subir).
class DeliveryDraft {
  const DeliveryDraft({
    required this.delivered,
    required this.at,
    this.keptUrls = const [],
    this.newPhotos = const [],
  });

  final bool delivered;
  final DateTime at;
  final List<String> keptUrls;
  final List<Uint8List> newPhotos;

  bool get hasPhotos => keptUrls.isNotEmpty || newPhotos.isNotEmpty;

  /// Mensaje si el borrador no se puede guardar, o null si está bien.
  /// En una entrega de un día anterior (carga tardía) la foto es opcional.
  String? get error => delivered &&
          !hasPhotos &&
          !CashEditWindow.isLate(at, AppClock.now())
      ? 'Toma al menos una foto de la entrega.'
      : null;

  /// `true` si respecto a [sale] cambió algo que haya que guardar.
  bool changedFrom(Sale sale) {
    if (delivered != sale.isDelivered) return true;
    if (!delivered) return false;
    final same = sale.deliveredAt != null &&
        sale.deliveredAt!.difference(at).inMinutes.abs() == 0;
    return !same ||
        newPhotos.isNotEmpty ||
        keptUrls.length != sale.deliveryPhotoUrls.length;
  }
}

/// Editor del estado de entrega: Pendiente / Entregada. Al pasar a
/// Entregada propone la fecha y hora de este momento (editables, por si la
/// entrega se está cargando después) y pide la foto de la entrega.
class DeliveryEditor extends StatefulWidget {
  const DeliveryEditor({
    super.key,
    required this.onChanged,
    this.initialDelivered = false,
    this.initialAt,
    this.initialUrls = const [],
  });

  final bool initialDelivered;
  final DateTime? initialAt;
  final List<String> initialUrls;
  final ValueChanged<DeliveryDraft> onChanged;

  @override
  State<DeliveryEditor> createState() => _DeliveryEditorState();
}

class _DeliveryEditorState extends State<DeliveryEditor> {
  late bool _delivered = widget.initialDelivered;
  late DateTime _at = widget.initialAt ?? AppClock.now();
  late List<String> _kept = [...widget.initialUrls];
  List<Uint8List> _fresh = [];

  void _notify() => widget.onChanged(
        DeliveryDraft(
          delivered: _delivered,
          at: _at,
          keptUrls: _kept,
          newPhotos: _fresh,
        ),
      );

  @override
  void initState() {
    super.initState();
    // Publica el estado inicial para que el padre siempre tenga un borrador.
    WidgetsBinding.instance.addPostFrameCallback((_) => _notify());
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: CashEditWindow.pickerFirst(AppClock.now(), _at),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      helpText: 'Fecha de la entrega',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
      helpText: 'Hora de la entrega',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (time == null || !mounted) return;
    setState(() {
      _at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
    _notify();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Entrega del material', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.hourglass_top_outlined),
                label: Text('Queda en bodega'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.local_shipping_outlined),
                label: Text('Entregada'),
              ),
            ],
            selected: {_delivered},
            onSelectionChanged: (v) {
              setState(() {
                _delivered = v.first;
                // Al marcarla entregada sin fecha previa, propone el momento.
                if (_delivered && widget.initialAt == null) {
                  _at = AppClock.now();
                }
              });
              _notify();
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _delivered
              ? 'Ya salió: pon la fecha y toma la foto de la entrega.'
              : 'Queda pendiente de entrega. Cuando salga, abre la venta, '
                  'márcala como entregada y toma la foto.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
        if (_delivered) ...[
          const SizedBox(height: 12),
          Semantics(
            button: true,
            label: 'Fecha y hora de la entrega: ${formatDateTime(_at)}. '
                'Toca para cambiarla.',
            excludeSemantics: true,
            onTap: _pickDateTime,
            child: InkWell(
              onTap: _pickDateTime,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Fecha y hora de la entrega',
                  helperText: 'Cámbiala si la entrega fue antes.',
                  suffixIcon: Icon(Icons.schedule_outlined),
                ),
                child: Text(formatDateTime(_at)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          MultiPhotoPickerField(
            label: 'Foto de la entrega',
            initialUrls: widget.initialUrls,
            onChanged: (kept, fresh) {
              _kept = kept;
              _fresh = fresh;
              _notify();
            },
          ),
        ],
      ],
    );
  }
}

/// Guarda un [DeliveryDraft] sobre una venta existente: sube las fotos
/// nuevas, actualiza la entrega (con sus salidas de material) y borra de
/// Storage las fotos que se quitaron. Si algo falla antes de guardar, no
/// deja archivos huérfanos.
Future<void> saveSaleDelivery({
  required SalesRepository repo,
  required Sale sale,
  required DeliveryDraft draft,
  required String actorUid,
  required String actorName,
}) async {
  final error = draft.error;
  if (error != null) throw StateError(error);

  final uploaded = draft.delivered && draft.newPhotos.isNotEmpty
      ? await repo.uploadPhotos(sale.id, draft.newPhotos)
      : <String>[];
  try {
    await repo.setDelivery(
      saleId: sale.id,
      delivered: draft.delivered,
      deliveredAt: draft.delivered ? draft.at : null,
      photoUrls: draft.delivered ? [...draft.keptUrls, ...uploaded] : const [],
      actorUid: actorUid,
      actorName: actorName,
    );
  } catch (_) {
    await repo.deletePhotosByUrl(uploaded);
    rethrow;
  }
  final removed = draft.delivered
      ? sale.deliveryPhotoUrls.where((u) => !draft.keptUrls.contains(u))
      : sale.deliveryPhotoUrls;
  await repo.deletePhotosByUrl(removed);
}
