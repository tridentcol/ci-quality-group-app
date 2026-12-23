import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/widgets/centered_content.dart';
import '../../auth/data/auth_repository.dart';
import '../data/remissions_repository.dart';
import '../domain/remission.dart';

/// Alta y edición de una remisión. Pide solo lo que va en el papel; la
/// empresa y la ciudad de origen salen de la última remisión y el conductor
/// se puede elegir entre los que ya llevaron mercancía.
class RemissionFormScreen extends ConsumerStatefulWidget {
  const RemissionFormScreen({super.key, this.editing});

  final Remission? editing;

  @override
  ConsumerState<RemissionFormScreen> createState() =>
      _RemissionFormScreenState();
}

class _RemissionFormScreenState extends ConsumerState<RemissionFormScreen> {
  static const _defaultCompany = 'CI Quality Group';

  final _formKey = GlobalKey<FormState>();
  late DateTime _date;
  late final TextEditingController _originCompany;
  late final TextEditingController _originCity;
  late final TextEditingController _recipient;
  late final TextEditingController _destinationCity;
  late final TextEditingController _goods;
  late final TextEditingController _driverName;
  late final TextEditingController _driverId;
  late final TextEditingController _driverPhone;
  late final TextEditingController _plate;

  bool _submitting = false;
  bool _originFilled = false;
  String? _error;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final r = widget.editing;
    _date = r?.date ?? AppClock.now();
    _originCompany = TextEditingController(text: r?.originCompany ?? '');
    _originCity = TextEditingController(text: r?.originCity ?? '');
    _recipient = TextEditingController(text: r?.recipient ?? '');
    _destinationCity = TextEditingController(text: r?.destinationCity ?? '');
    _goods = TextEditingController(text: r?.goods ?? '');
    _driverName = TextEditingController(text: r?.driverName ?? '');
    _driverId = TextEditingController(text: r?.driverIdNumber ?? '');
    _driverPhone = TextEditingController(text: r?.driverPhone ?? '');
    _plate = TextEditingController(text: r?.plate ?? '');
    if (r != null) {
      _originFilled = true;
    } else {
      _originCompany.text = _defaultCompany;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _originCompany,
      _originCity,
      _recipient,
      _destinationCity,
      _goods,
      _driverName,
      _driverId,
      _driverPhone,
      _plate,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Toma la empresa y la ciudad de origen de la última remisión, una sola
  /// vez y solo al crear, para no pisar lo que ya se escribió.
  void _prefillOrigin(List<Remission> all) {
    if (_originFilled || all.isEmpty) return;
    _originFilled = true;
    final last = all.first;
    if (_originCity.text.isEmpty) _originCity.text = last.originCity;
    if (_originCompany.text == _defaultCompany) {
      _originCompany.text = last.originCompany;
    }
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

  Future<void> _submit() async {
    setState(() => _error = null);
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    setState(() => _submitting = true);
    try {
      final repo = ref.read(remissionsRepositoryProvider);
      String t(TextEditingController c) => c.text.trim();
      final plate = Remission.normalizePlate(_plate.text);
      final editing = widget.editing;
      if (editing != null) {
        await repo.update(
          editing.id,
          date: _date,
          originCompany: t(_originCompany),
          originCity: t(_originCity),
          recipient: t(_recipient),
          destinationCity: t(_destinationCity),
          goods: t(_goods),
          driverName: t(_driverName),
          driverIdNumber: t(_driverId),
          driverPhone: t(_driverPhone),
          plate: plate,
        );
        if (mounted) context.pop();
        return;
      }
      final profile = ref.read(currentProfileProvider).valueOrNull;
      if (profile == null) {
        setState(() => _error = 'No se pudo identificar tu sesión.');
        return;
      }
      final created = await repo.create(
        date: _date,
        originCompany: t(_originCompany),
        originCity: t(_originCity),
        recipient: t(_recipient),
        destinationCity: t(_destinationCity),
        goods: t(_goods),
        driverName: t(_driverName),
        driverIdNumber: t(_driverId),
        driverPhone: t(_driverPhone),
        plate: plate,
        createdBy: profile.uid,
        createdByName: profile.fullName,
      );
      if (mounted) context.pushReplacement('/admin/remissions/${created.id}');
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
    final drivers = _knownDrivers(all);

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
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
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
                _section(theme, 'Origen'),
                TextFormField(
                  controller: _originCompany,
                  decoration:
                      const InputDecoration(labelText: 'Empresa de origen *'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => _required(v, 'Escribe la empresa.'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _originCity,
                  decoration:
                      const InputDecoration(labelText: 'Ciudad de origen *'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => _required(v, 'Escribe la ciudad.'),
                ),
                _section(theme, 'Destino'),
                TextFormField(
                  controller: _recipient,
                  decoration:
                      const InputDecoration(labelText: 'Destinatario *'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => _required(v, 'Escribe el destinatario.'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _destinationCity,
                  decoration:
                      const InputDecoration(labelText: 'Ciudad de destino *'),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => _required(v, 'Escribe la ciudad.'),
                ),
                _section(theme, 'Mercancía'),
                TextFormField(
                  controller: _goods,
                  decoration: const InputDecoration(
                    labelText: 'Qué lleva el vehículo *',
                    hintText: 'Ej. 20 toneladas de chatarra',
                  ),
                  minLines: 2,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => _required(v, 'Describe la mercancía.'),
                ),
                _section(theme, 'Conductor y vehículo'),
                _DriverNameField(
                  controller: _driverName,
                  drivers: drivers,
                  onPicked: (d) => setState(() {
                    _driverId.text = d.idNumber;
                    _driverPhone.text = d.phone;
                    _plate.text = d.plate;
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
                  decoration: const InputDecoration(labelText: 'Teléfono *'),
                  keyboardType: TextInputType.phone,
                  validator: (v) => _required(v, 'Escribe el teléfono.'),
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
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 -]')),
                    _UpperCaseFormatter(),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  validator: (v) => Remission.normalizePlate(v ?? '').length < 5
                      ? 'Escribe la placa completa.'
                      : null,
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

  /// Conductores ya usados, el más reciente de cada nombre.
  List<_Driver> _knownDrivers(List<Remission> all) {
    final seen = <String>{};
    final out = <_Driver>[];
    for (final r in all) {
      if (seen.add(r.driverName.toLowerCase())) {
        out.add(
          _Driver(r.driverName, r.driverIdNumber, r.driverPhone, r.plate),
        );
      }
    }
    return out;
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

class _Driver {
  const _Driver(this.name, this.idNumber, this.phone, this.plate);

  final String name;
  final String idNumber;
  final String phone;
  final String plate;
}

/// Nombre del conductor con sugerencias de los ya registrados: al elegir
/// uno se llenan su cédula, teléfono y placa.
class _DriverNameField extends StatefulWidget {
  const _DriverNameField({
    required this.controller,
    required this.drivers,
    required this.onPicked,
    required this.validator,
  });

  final TextEditingController controller;
  final List<_Driver> drivers;
  final ValueChanged<_Driver> onPicked;
  final FormFieldValidator<String> validator;

  @override
  State<_DriverNameField> createState() => _DriverNameFieldState();
}

class _DriverNameFieldState extends State<_DriverNameField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drivers = widget.drivers;
    return RawAutocomplete<_Driver>(
      textEditingController: widget.controller,
      focusNode: _focus,
      // Hacia arriba: con el teclado abierto, la lista hacia abajo queda tapada.
      optionsViewOpenDirection: OptionsViewOpenDirection.up,
      displayStringForOption: (d) => d.name,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        if (q.isEmpty) return const Iterable<_Driver>.empty();
        return drivers.where(
          (d) => d.name.toLowerCase().contains(q) && d.name.toLowerCase() != q,
        );
      },
      onSelected: widget.onPicked,
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
        controller: ctrl,
        focusNode: focus,
        decoration: const InputDecoration(labelText: 'Nombre del conductor *'),
        textCapitalization: TextCapitalization.words,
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
                for (final d in options)
                  ListTile(
                    title: Text(d.name),
                    subtitle: Text('${d.plate} · C.C. ${d.idNumber}'),
                    onTap: () => onSelected(d),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
