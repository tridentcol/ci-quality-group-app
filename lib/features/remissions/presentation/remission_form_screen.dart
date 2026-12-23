import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/centered_content.dart';
import '../../auth/data/auth_repository.dart';
import '../data/remissions_repository.dart';
import '../domain/remission.dart';
import 'remissions_paths.dart';

/// Alta y edición de una remisión, con los mismos datos del formato impreso.
/// La ciudad de origen sale de la última remisión, y el cliente y el conductor
/// se pueden elegir entre los ya usados para no escribirlos de nuevo.
class RemissionFormScreen extends ConsumerStatefulWidget {
  const RemissionFormScreen({super.key, this.editing});

  final Remission? editing;

  @override
  ConsumerState<RemissionFormScreen> createState() =>
      _RemissionFormScreenState();
}

/// Controladores de un renglón de mercancía.
class _ItemControllers {
  _ItemControllers([RemissionItem? i])
      : description = TextEditingController(text: i?.description ?? ''),
        bales = TextEditingController(text: i?.bales?.toString() ?? ''),
        unit =
            TextEditingController(text: i?.unit ?? RemissionItem.defaultUnit),
        empty = TextEditingController(text: _fmt(i?.emptyWeight)),
        full = TextEditingController(text: _fmt(i?.fullWeight));

  final TextEditingController description;
  final TextEditingController bales;
  final TextEditingController unit;
  final TextEditingController empty;
  final TextEditingController full;

  static String _fmt(num? n) => n == null
      ? ''
      : (n == n.roundToDouble() ? n.toInt().toString() : n.toString())
          .replaceAll('.', ',');

  static num? parseWeight(String s) {
    final t = s.trim().replaceAll(',', '.');
    return t.isEmpty ? null : num.tryParse(t);
  }

  bool get isBlank =>
      description.text.trim().isEmpty &&
      bales.text.trim().isEmpty &&
      empty.text.trim().isEmpty &&
      full.text.trim().isEmpty;

  RemissionItem toItem() => RemissionItem(
        description: description.text.trim(),
        bales: int.tryParse(bales.text.trim()),
        unit: unit.text.trim().isEmpty
            ? RemissionItem.defaultUnit
            : unit.text.trim().toUpperCase(),
        emptyWeight: parseWeight(empty.text),
        fullWeight: parseWeight(full.text),
      );

  void dispose() {
    for (final c in [description, bales, unit, empty, full]) {
      c.dispose();
    }
  }
}

class _RemissionFormScreenState extends ConsumerState<RemissionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late DateTime _date;
  late final TextEditingController _clientName;
  late final TextEditingController _clientNit;
  late final TextEditingController _clientDv;
  late final TextEditingController _clientAddress;
  late final TextEditingController _clientCity;
  late final TextEditingController _internalDoc;
  late final TextEditingController _originCity;
  late final TextEditingController _vehicleType;
  late final TextEditingController _driverName;
  late final TextEditingController _driverId;
  late final TextEditingController _driverPhone;
  late final TextEditingController _plate;
  late final TextEditingController _observations;
  final List<_ItemControllers> _items = [];

  bool _submitting = false;
  bool _originFilled = false;
  String? _error;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final d = widget.editing?.data;
    TextEditingController c(String? v) => TextEditingController(text: v ?? '');
    _date = d?.date ?? AppClock.now();
    _clientName = c(d?.clientName);
    _clientNit = c(d?.clientNit);
    _clientDv = c(d?.clientDv);
    _clientAddress = c(d?.clientAddress);
    _clientCity = c(d?.clientCity);
    _internalDoc = c(d?.internalDoc);
    _originCity = c(d?.originCity);
    _vehicleType = c(d?.vehicleType);
    _driverName = c(d?.driverName);
    _driverId = c(d?.driverIdNumber);
    _driverPhone = c(d?.driverPhone);
    _plate = c(d?.plate);
    _observations = c(d?.observations);
    _items.addAll(
      d == null || d.items.isEmpty
          ? [_ItemControllers()]
          : [for (final i in d.items) _ItemControllers(i)],
    );
    _originFilled = d != null;
  }

  @override
  void dispose() {
    for (final c in [
      _clientName,
      _clientNit,
      _clientDv,
      _clientAddress,
      _clientCity,
      _internalDoc,
      _originCity,
      _vehicleType,
      _driverName,
      _driverId,
      _driverPhone,
      _plate,
      _observations,
    ]) {
      c.dispose();
    }
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  /// Toma la ciudad de origen de la última remisión, una sola vez y solo al
  /// crear, para no pisar lo que ya se escribió.
  void _prefillOrigin(List<Remission> all) {
    if (_originFilled || all.isEmpty) return;
    _originFilled = true;
    if (_originCity.text.isEmpty) _originCity.text = all.first.data.originCity;
  }

  Future<void> _pickDate() async {
    final now = AppClock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 7)),
      helpText: 'Selecciona la fecha de la remisión',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _addItem() {
    if (_items.length >= RemissionData.maxItems) return;
    setState(() => _items.add(_ItemControllers()));
  }

  void _removeItem(int i) {
    setState(() => _items.removeAt(i).dispose());
  }

  /// Total de los netos de los renglones que ya tienen los dos pesos.
  num? get _total {
    num? total;
    for (final i in _items) {
      final e = _ItemControllers.parseWeight(i.empty.text);
      final f = _ItemControllers.parseWeight(i.full.text);
      if (e != null && f != null && f >= e) total = (total ?? 0) + (f - e);
    }
    return total;
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final items = [
      for (final i in _items)
        if (!i.isBlank) i.toItem(),
    ];
    if (items.isEmpty) {
      setState(() => _error = 'Agrega al menos un renglón de mercancía.');
      return;
    }

    setState(() => _submitting = true);
    try {
      String t(TextEditingController c) => c.text.trim();
      final data = RemissionData(
        date: _date,
        clientName: t(_clientName),
        clientNit: t(_clientNit),
        clientDv: t(_clientDv),
        clientAddress: t(_clientAddress),
        clientCity: t(_clientCity),
        internalDoc: t(_internalDoc),
        driverName: t(_driverName),
        driverIdNumber: t(_driverId),
        driverPhone: t(_driverPhone),
        plate: Remission.normalizePlate(_plate.text),
        originCity: t(_originCity),
        vehicleType: t(_vehicleType),
        items: items,
        observations: t(_observations),
      );
      final repo = ref.read(remissionsRepositoryProvider);
      final editing = widget.editing;
      if (editing != null) {
        await repo.update(editing.id, data);
        if (mounted) context.pop();
        return;
      }
      final profile = ref.read(currentProfileProvider).valueOrNull;
      if (profile == null) {
        setState(() => _error = 'No se pudo identificar tu sesión.');
        return;
      }
      final created = await repo.create(
        data,
        createdBy: profile.uid,
        createdByName: profile.fullName,
      );
      if (mounted) {
        context.pushReplacement(
          '${remissionsBase(ref.read(currentProfileProvider).valueOrNull)}/${created.id}',
        );
      }
    } catch (e) {
      setState(() => _error = 'No se pudo guardar: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _required(String? v, String message) =>
      (v == null || v.trim().isEmpty) ? message : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = ref.watch(remissionsProvider).valueOrNull ?? const [];
    if (!_isEditing) _prefillOrigin(all);
    final clients = _knownClients(all);
    final drivers = _knownDrivers(all);
    final descriptions = _knownDescriptions(all);
    final total = _total;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar remisión' : 'Nueva remisión'),
      ),
      bottomNavigationBar: Material(
        elevation: 8,
        color: theme.colorScheme.surface,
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
                  : Text(_isEditing ? 'Guardar cambios' : 'Generar remisión'),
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
            autovalidateMode: AutovalidateMode.onUnfocus,
            // Columna y no ListView: la lista destruye los campos que salen de
            // pantalla y los de sugerencias pierden lo escrito.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('* Obligatorio', style: theme.textTheme.bodySmall),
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
                  _section(theme, 'Cliente (señores)'),
                  _SuggestField<RemissionData>(
                    controller: _clientName,
                    label: 'Nombre o razón social *',
                    options: clients,
                    textOf: (c) => c.clientName,
                    subtitleOf: (c) => [
                      if (c.clientNit.isNotEmpty) 'NIT ${c.clientNit}',
                      c.clientCity,
                    ].join(' · '),
                    onPicked: (c) => setState(() {
                      _clientNit.text = c.clientNit;
                      _clientDv.text = c.clientDv;
                      _clientAddress.text = c.clientAddress;
                      _clientCity.text = c.clientCity;
                    }),
                    validator: (v) => _required(v, 'Escribe el cliente.'),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: _clientNit,
                          decoration: const InputDecoration(labelText: 'NIT'),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.-]'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _clientDv,
                          decoration: const InputDecoration(labelText: 'DV'),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(1),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _clientAddress,
                    decoration: const InputDecoration(labelText: 'Dirección'),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _clientCity,
                    decoration: const InputDecoration(
                      labelText: 'Ciudad de destino *',
                    ),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => _required(v, 'Escribe la ciudad.'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _internalDoc,
                    decoration: const InputDecoration(
                      labelText: 'Documento interno (opcional)',
                      hintText: 'Ej. número de la venta',
                    ),
                  ),
                  _section(theme, 'Viaje'),
                  TextFormField(
                    controller: _originCity,
                    decoration:
                        const InputDecoration(labelText: 'Ciudad de origen *'),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => _required(v, 'Escribe la ciudad.'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _vehicleType,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de vehículo',
                      hintText: 'Ej. Tractomula',
                    ),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  _section(theme, 'Mercancía'),
                  for (var i = 0; i < _items.length; i++)
                    _ItemCard(
                      index: i,
                      item: _items[i],
                      descriptions: descriptions,
                      canRemove: _items.length > 1,
                      onRemove: () => _removeItem(i),
                      onChanged: () => setState(() {}),
                    ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: _items.length >= RemissionData.maxItems
                        ? null
                        : _addItem,
                    icon: const Icon(Icons.add),
                    label: Text(
                      _items.length >= RemissionData.maxItems
                          ? 'Máximo ${RemissionData.maxItems} renglones'
                          : 'Agregar otro renglón',
                    ),
                  ),
                  if (total != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Peso total: ${formatQuantity(total)} kg',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  _section(theme, 'Conductor y vehículo'),
                  _SuggestField<RemissionData>(
                    controller: _driverName,
                    label: 'Nombre del conductor *',
                    options: drivers,
                    textOf: (c) => c.driverName,
                    subtitleOf: (c) => '${c.plate} · C.C. ${c.driverIdNumber}',
                    onPicked: (c) => setState(() {
                      _driverId.text = c.driverIdNumber;
                      _driverPhone.text = c.driverPhone;
                      _plate.text = c.plate;
                      if (_vehicleType.text.isEmpty) {
                        _vehicleType.text = c.vehicleType;
                      }
                    }),
                    validator: (v) => _required(v, 'Escribe el nombre.'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _driverId,
                    decoration: const InputDecoration(labelText: 'Cédula *'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    validator: (v) => _required(v, 'Escribe la cédula.'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _driverPhone,
                    decoration: const InputDecoration(
                      labelText: 'Teléfono (opcional)',
                    ),
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _plate,
                    decoration: const InputDecoration(
                      labelText: 'Placa del vehículo *',
                      hintText: 'ABC123',
                    ),
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9 -]'),
                      ),
                      _UpperCaseFormatter(),
                      LengthLimitingTextInputFormatter(8),
                    ],
                    validator: (v) =>
                        Remission.normalizePlate(v ?? '').length < 5
                            ? 'Escribe la placa completa.'
                            : null,
                  ),
                  _section(theme, 'Observaciones'),
                  TextFormField(
                    controller: _observations,
                    decoration: const InputDecoration(
                      labelText: 'Observaciones (opcional)',
                    ),
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(ThemeData theme, String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        child: Semantics(
          header: true,
          container: true,
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );

  /// Clientes ya usados, el más reciente de cada nombre.
  List<RemissionData> _knownClients(List<Remission> all) =>
      _distinctBy(all, (d) => d.clientName);

  /// Conductores ya usados, el más reciente de cada nombre.
  List<RemissionData> _knownDrivers(List<Remission> all) =>
      _distinctBy(all, (d) => d.driverName);

  /// Descripciones de mercancía ya usadas, las más recientes primero.
  List<String> _knownDescriptions(List<Remission> all) {
    final seen = <String>{};
    return [
      for (final r in all)
        for (final i in r.data.items)
          if (i.description.isNotEmpty && seen.add(i.description.toLowerCase()))
            i.description,
    ];
  }

  List<RemissionData> _distinctBy(
    List<Remission> all,
    String Function(RemissionData) key,
  ) {
    final seen = <String>{};
    return [
      for (final r in all)
        if (seen.add(key(r.data).toLowerCase())) r.data,
    ];
  }
}

/// Un renglón de mercancía: descripción, pacas, unidad y pesos, con el neto
/// calculado.
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.index,
    required this.item,
    required this.descriptions,
    required this.canRemove,
    required this.onRemove,
    required this.onChanged,
  });

  final int index;
  final _ItemControllers item;
  final List<String> descriptions;
  final bool canRemove;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  static final _weightFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = _ItemControllers.parseWeight(item.empty.text);
    final full = _ItemControllers.parseWeight(item.full.text);
    final net =
        empty != null && full != null && full >= empty ? full - empty : null;
    final unit = item.unit.text.trim().toLowerCase();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Renglón ${index + 1}',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (canRemove)
                  IconButton(
                    tooltip: 'Quitar el renglón ${index + 1}',
                    onPressed: onRemove,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _SuggestField<String>(
              controller: item.description,
              label: 'Descripción del artículo *',
              options: descriptions,
              textOf: (d) => d,
              onPicked: (_) => onChanged(),
              capitalization: TextCapitalization.sentences,
              validator: (v) {
                if (item.isBlank) return null;
                return (v == null || v.trim().isEmpty)
                    ? 'Describe el artículo.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: item.bales,
                    decoration: const InputDecoration(labelText: 'Pacas'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: item.unit,
                    decoration: const InputDecoration(labelText: 'Unidad'),
                    textCapitalization: TextCapitalization.characters,
                    onChanged: (_) => onChanged(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: item.empty,
                    decoration: InputDecoration(
                      labelText: 'Peso vacío',
                      suffixText: unit,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _weightFormatters,
                    onChanged: (_) => onChanged(),
                    validator: (_) => _weightError(
                      item.empty.text,
                      item.full.text,
                      isEmptyField: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: item.full,
                    decoration: InputDecoration(
                      labelText: 'Peso lleno',
                      suffixText: unit,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: _weightFormatters,
                    onChanged: (_) => onChanged(),
                    validator: (_) => _weightError(
                      item.empty.text,
                      item.full.text,
                      isEmptyField: false,
                    ),
                  ),
                ),
              ],
            ),
            if (net != null) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(
                  'Peso neto: ${formatQuantity(net)} $unit',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String? _weightError(
    String emptyText,
    String fullText, {
    required bool isEmptyField,
  }) {
    final item = RemissionItem(
      description: '-',
      emptyWeight: _ItemControllers.parseWeight(emptyText),
      fullWeight: _ItemControllers.parseWeight(fullText),
    );
    final msg = item.weightError;
    if (msg == null) return null;
    // Cada mensaje se muestra en el campo al que se refiere.
    final aboutEmpty = msg.contains('vacío') && !msg.contains('menor');
    if (msg.contains('menor')) return isEmptyField ? null : msg;
    return aboutEmpty == isEmptyField ? msg : null;
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Campo de texto con sugerencias de opciones ya usadas. Las sugerencias se
/// abren hacia arriba: con el teclado abierto, hacia abajo quedarían tapadas.
class _SuggestField<T extends Object> extends StatefulWidget {
  const _SuggestField({
    required this.controller,
    required this.label,
    required this.options,
    required this.textOf,
    this.subtitleOf,
    required this.onPicked,
    required this.validator,
    this.capitalization = TextCapitalization.words,
  });

  final TextEditingController controller;
  final String label;
  final List<T> options;
  final String Function(T) textOf;
  final String Function(T)? subtitleOf;
  final ValueChanged<T> onPicked;
  final FormFieldValidator<String> validator;
  final TextCapitalization capitalization;

  @override
  State<_SuggestField<T>> createState() => _SuggestFieldState<T>();
}

class _SuggestFieldState<T extends Object> extends State<_SuggestField<T>> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<T>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsViewOpenDirection: OptionsViewOpenDirection.up,
      displayStringForOption: widget.textOf,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        if (q.isEmpty) return Iterable<T>.empty();
        return widget.options.where((o) {
          final name = widget.textOf(o).toLowerCase();
          return name.contains(q) && name != q;
        });
      },
      onSelected: widget.onPicked,
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
        controller: ctrl,
        focusNode: focus,
        decoration: InputDecoration(labelText: widget.label),
        textCapitalization: widget.capitalization,
        validator: widget.validator,
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.bottomLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 520),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    title: Text(widget.textOf(o)),
                    subtitle: widget.subtitleOf == null
                        ? null
                        : Text(widget.subtitleOf!(o)),
                    onTap: () => onSelected(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
