import 'package:flutter/material.dart';
import '../../../shared/widgets/two_fields.dart';
import '../../../shared/widgets/centered_content.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../cashier/domain/cash_edit_window.dart';
import '../../../core/utils/dates.dart';
import '../../../shared/widgets/master_list_field.dart';
import '../../auth/data/auth_repository.dart';
import '../data/material_costs_repository.dart';
import '../data/material_entries_repository.dart';
import '../domain/material_entry.dart';
import 'widgets/photo_picker_field.dart';

/// Formulario de registro de un movimiento de material (ingreso o
/// salida, totalmente independientes de `sales`): foto del material,
/// cuánto y de qué material, foto de procedencia/destino y la empresa
/// contraparte (proveedor en ingreso, cliente en salida).
///
/// Con [editingEntry] pasa a modo edición: no se piden fotos nuevas
/// (las existentes se muestran de solo lectura — reemplazarlas no está
/// soportado en esta fase, ver `docs/data-model.md`) y el submit llama
/// `updateEntry` en vez de `createEntry`. Sin [editingEntry], [type]
/// decide si el formulario arranca en modo ingreso o salida.
class MaterialEntryFormScreen extends ConsumerStatefulWidget {
  const MaterialEntryFormScreen({
    super.key,
    this.editingEntry,
    this.type = MaterialMovementType.ingreso,
    this.initialDate,
  });

  final MaterialEntry? editingEntry;

  /// Fecha con la que abre al crear (corrección de la caja de un día anterior).
  final DateTime? initialDate;
  final MaterialMovementType type;

  @override
  ConsumerState<MaterialEntryFormScreen> createState() =>
      _MaterialEntryFormScreenState();
}

class _MaterialEntryFormScreenState
    extends ConsumerState<MaterialEntryFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final MaterialMovementType _type;
  late DateTime _date;
  String? _material;
  String? _materialVariant;
  late final TextEditingController _quantityCtrl;
  String? _unit;
  String? _providerName;
  String? _clientName;
  late final TextEditingController _originDescriptionCtrl;
  late final TextEditingController _vehicleRefCtrl;
  late final TextEditingController _notesCtrl;
  final _costCtrl = TextEditingController();
  bool _costLoaded = false;

  Uint8List? _materialPhoto;
  Uint8List? _originPhoto;

  /// Salida que queda en la bodega sin entregar todavía (standby).
  bool _pending = false;

  bool _submitting = false;
  String? _error;

  bool get _isEditing => widget.editingEntry != null;
  bool get _isIngreso => _type == MaterialMovementType.ingreso;

  /// Mismo criterio que `sale_form_screen.dart`: en es_CO se escribe la
  /// coma como separador decimal.
  static num? _parseQuantity(String text) =>
      num.tryParse(text.trim().replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    final e = widget.editingEntry;
    _type = e?.type ?? widget.type;
    _date = e?.date ?? widget.initialDate ?? AppClock.now();
    _material = e?.material;
    _materialVariant = e?.materialVariant;
    _quantityCtrl =
        TextEditingController(text: e == null ? '' : '${e.quantity}');
    _unit = e?.unit;
    _providerName = e?.providerName;
    _clientName = e?.clientName;
    _originDescriptionCtrl =
        TextEditingController(text: e?.originDescription ?? '');
    _vehicleRefCtrl = TextEditingController(text: e?.vehicleRef ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _quantityCtrl.dispose();
    _originDescriptionCtrl.dispose();
    _vehicleRefCtrl.dispose();
    _notesCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: CashEditWindow.pickerFirst(AppClock.now(), _date),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      helpText: _isIngreso
          ? 'Selecciona la fecha del ingreso'
          : 'Selecciona la fecha de la salida',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// El costo se pide solo en ingresos. Al crear lo ve quien opera material
  /// (solo lo escribe); al editar únicamente el admin, que es quien puede
  /// leerlo.
  bool get _showCostField {
    if (!_isIngreso) return false;
    if (!_isEditing) return true;
    return ref.read(currentProfileProvider).valueOrNull?.isAdmin ?? false;
  }

  Widget _buildCostField() {
    if (_isEditing && !_costLoaded) {
      final cost = ref.watch(materialCostProvider(widget.editingEntry!.id));
      if (cost.hasValue) {
        _costLoaded = true;
        final value = cost.value?.totalCost;
        if (value != null) _costCtrl.text = '$value';
      }
    }
    return TextFormField(
      controller: _costCtrl,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: const InputDecoration(
        labelText: 'Valor total de la compra (opcional)',
        helperText: 'Cuánto se pagó por este ingreso. Sirve para calcular '
            'la utilidad; solo la gerencia lo ve.',
        helperMaxLines: 3,
        prefixText: r'$ ',
      ),
    );
  }

  num? get _costValue {
    final raw = _costCtrl.text.trim();
    if (raw.isEmpty) return null;
    return num.tryParse(raw);
  }

  /// Costo de un ingreso nuevo: lo puede crear quien opera material. Se
  /// escribe después del movimiento; si falla no se pierde el ingreso, el
  /// admin puede cargarlo luego desde el ingreso.
  Future<void> _saveCostForNew(String entryId, String uid, String name) async {
    final cost = _costValue;
    if (!_isIngreso || cost == null) return;
    try {
      await ref.read(materialCostsRepositoryProvider).setCost(
            entryId: entryId,
            totalCost: cost,
            uid: uid,
            name: name,
          );
    } catch (_) {
      // El ingreso ya quedó guardado; ver docstring.
    }
  }

  /// En edición solo el admin puede leer y cambiar el costo.
  Future<void> _saveCostIfAdmin(String entryId) async {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null || !profile.isAdmin || !_isIngreso) return;
    final repo = ref.read(materialCostsRepositoryProvider);
    final cost = _costValue;
    if (cost == null) {
      await repo.deleteCost(entryId);
      return;
    }
    await repo.setCost(
      entryId: entryId,
      totalCost: cost,
      uid: profile.uid,
      name: profile.fullName,
      asAdmin: true,
    );
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    // Un registro tardío (de un día anterior) puede ir sin foto.
    if (!_isEditing &&
        !_pending &&
        _materialPhoto == null &&
        !CashEditWindow.isLate(_date, AppClock.now())) {
      setState(() => _error = 'Falta la foto del material.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final repo = ref.read(materialEntriesRepositoryProvider);
      if (_isEditing) {
        await repo.updateEntry(
          widget.editingEntry!.id,
          date: _date,
          material: _material,
          materialVariant: _materialVariant,
          quantity: _parseQuantity(_quantityCtrl.text)!,
          unit: _unit,
          providerName: _isIngreso ? _providerName : null,
          clientName: _isIngreso ? null : _clientName,
          originDescription: _originDescriptionCtrl.text.trim().isEmpty
              ? null
              : _originDescriptionCtrl.text.trim(),
          vehicleRef: _vehicleRefCtrl.text.trim().isEmpty
              ? null
              : _vehicleRefCtrl.text.trim(),
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        );
        await _saveCostIfAdmin(widget.editingEntry!.id);
        if (mounted) context.pop();
        return;
      }

      final profile = ref.read(currentProfileProvider).valueOrNull;
      if (profile == null) {
        setState(() => _error = 'No se pudo identificar tu sesión.');
        return;
      }
      final entryRef = repo.newEntryRef();
      final materialUrl = _materialPhoto == null
          ? ''
          : await repo.uploadPhoto(
              entryId: entryRef.id,
              kind: 'material',
              bytes: _materialPhoto!,
            );
      String? originUrl;
      if (_originPhoto != null) {
        originUrl = await repo.uploadPhoto(
          entryId: entryRef.id,
          kind: 'origin',
          bytes: _originPhoto!,
        );
      }

      await repo.createEntry(
        entryRef: entryRef,
        type: _type,
        date: _date,
        material: _material!,
        materialVariant: _materialVariant,
        quantity: _parseQuantity(_quantityCtrl.text)!,
        unit: _unit!,
        providerName: _isIngreso ? _providerName! : null,
        clientName: _isIngreso ? null : _clientName!,
        originDescription: _originDescriptionCtrl.text.trim().isEmpty
            ? null
            : _originDescriptionCtrl.text.trim(),
        vehicleRef: _vehicleRefCtrl.text.trim().isEmpty
            ? null
            : _vehicleRefCtrl.text.trim(),
        materialPhotoUrl: materialUrl,
        originPhotoUrl: originUrl,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        createdBy: profile.uid,
        createdByName: profile.fullName,
        pendingDelivery: _pending && !_isIngreso,
      );
      await _saveCostForNew(entryRef.id, profile.uid, profile.fullName);

      if (mounted) context.pop();
    } catch (e) {
      setState(() => _error = 'No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? 'Editar ${_isIngreso ? 'ingreso' : 'salida'}'
              : 'Registrar ${_isIngreso ? 'ingreso' : 'salida'}',
        ),
      ),
      bottomNavigationBar: Material(
        elevation: 8,
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : Text(
                      _isEditing
                          ? 'Guardar cambios'
                          : _pending
                              ? 'Dejar salida pendiente'
                              : 'Registrar ${_isIngreso ? 'ingreso' : 'salida'}',
                    ),
            ),
          ),
        ),
      ),
      body: CenteredContent(
        maxWidth: 760,
        child: AbsorbPointer(
          absorbing: _submitting,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Text(
                  '* Obligatorio',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Fecha',
                      suffixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    child: Text(formatDate(_date)),
                  ),
                ),
                if (!_isIngreso && !_isEditing) ...[
                  const SizedBox(height: 16),
                  _DeliveryChoice(
                    pending: _pending,
                    onChanged: (v) => setState(() => _pending = v),
                  ),
                ],
                const SizedBox(height: 16),
                if (_isIngreso)
                  MasterListField(
                    listId: 'material_providers',
                    label: 'Proveedor *',
                    required: true,
                    initialValue: _providerName,
                    onChanged: (v) => setState(() => _providerName = v),
                  )
                else
                  MasterListField(
                    listId: 'providers',
                    label: 'Cliente *',
                    required: true,
                    initialValue: _clientName,
                    onChanged: (v) => setState(() => _clientName = v),
                  ),
                const SizedBox(height: 16),
                MasterListField(
                  listId: 'materials',
                  label: 'Material *',
                  freeTextHint:
                      'Si no está en la lista, escríbelo y queda agregado.',
                  required: true,
                  initialValue: _material,
                  onChanged: (v) => setState(() {
                    _material = v;
                    _materialVariant = null;
                  }),
                ),
                const SizedBox(height: 16),
                const SizedBox(height: 16),
                TwoFields(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _quantityCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Cantidad *'),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (v) {
                          final n = _parseQuantity(v ?? '');
                          if (n == null || n <= 0) return 'Valor inválido.';
                          return null;
                        },
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: MasterListField(
                        listId: 'units',
                        label: 'Unidad *',
                        required: true,
                        initialValue: _unit,
                        onChanged: (v) => setState(() => _unit = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_isEditing) ...[
                  Text(
                    'Fotos',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Las fotos no se pueden reemplazar desde acá. Si hay que '
                    'corregirlas, borra este ingreso y regístralo de nuevo.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.72),
                        ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _ExistingPhotoThumb(
                        url: widget.editingEntry!.materialPhotoUrl,
                      ),
                      if (widget.editingEntry!.originPhotoUrl != null) ...[
                        const SizedBox(width: 8),
                        _ExistingPhotoThumb(
                          url: widget.editingEntry!.originPhotoUrl!,
                        ),
                      ],
                    ],
                  ),
                ] else
                  PhotoPickerField(
                    label: _pending
                        ? 'Foto del material (opcional por ahora)'
                        : 'Foto del material',
                    required: !_pending,
                    onChanged: (bytes) =>
                        setState(() => _materialPhoto = bytes),
                  ),
                const SizedBox(height: 16),
                _OptionalGroup(
                  children: [
                    MasterListField(
                      listId: 'lamina_brands',
                      label: 'Tipo (opcional)',
                      parent: _material,
                      initialValue: _materialVariant,
                      onChanged: (v) => setState(() => _materialVariant = v),
                    ),
                    const SizedBox(height: 16),
                    const SizedBox(height: 16),
                    if (_showCostField) ...[
                      const SizedBox(height: 16),
                      _buildCostField(),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _originDescriptionCtrl,
                      decoration: InputDecoration(
                        labelText: _isIngreso
                            ? 'Origen (opcional)'
                            : 'Destino (opcional)',
                        hintText: _isIngreso
                            ? 'Ej. Barranquilla — Recicladora XYZ'
                            : 'Ej. Cartagena — Recicladora XYZ',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _vehicleRefCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Vehículo / vagón (opcional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _notesCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Notas (opcional)'),
                      maxLines: 3,
                    ),
                    if (!_isEditing) ...[
                      const SizedBox(height: 16),
                      PhotoPickerField(
                        label: _isIngreso
                            ? 'Foto de procedencia (opcional)'
                            : 'Foto de destino (opcional)',
                        onChanged: (bytes) =>
                            setState(() => _originPhoto = bytes),
                      ),
                    ],
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .error
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExistingPhotoThumb extends StatelessWidget {
  const _ExistingPhotoThumb({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        url,
        width: 96,
        height: 96,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 96,
          height: 96,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.broken_image_outlined),
        ),
      ),
    );
  }
}

/// Campos opcionales plegados: lo obligatorio queda a la vista y no hay que
/// recorrer una lista larga para llegar a la foto y al botón de guardar.
class _OptionalGroup extends StatelessWidget {
  const _OptionalGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Text(
            'Más datos (opcional)',
            style: theme.textTheme.titleSmall,
          ),
          subtitle: const Text('Tipo, costo, origen, vehículo, notas y fotos'),
          children: children,
        ),
      ),
    );
  }
}

/// Elige si la salida ya se entregó o se queda en la bodega esperando.
class _DeliveryChoice extends StatelessWidget {
  const _DeliveryChoice({required this.pending, required this.onChanged});

  final bool pending;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('¿El material ya salió?', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.local_shipping_outlined),
                label: Text('Ya se entregó'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.hourglass_top_outlined),
                label: Text('Queda en bodega'),
              ),
            ],
            selected: {pending},
            onSelectionChanged: (v) => onChanged(v.first),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          pending
              ? 'Queda pendiente de entrega. Cuando salga, ábrela, márcala '
                  'como entregada y toma la foto de la entrega.'
              : 'Se registra ahora con la foto del material.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
      ],
    );
  }
}
