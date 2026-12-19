import 'dart:async';

import '../../../shared/widgets/centered_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/clock.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/money.dart';
import '../../../shared/widgets/duplicate_check.dart';
import '../../../shared/widgets/error_view.dart';
import '../../../shared/widgets/loading_button.dart';
import '../../../shared/widgets/master_list_field.dart';
import '../../../shared/widgets/multi_photo_picker_field.dart';
import '../../../shared/widgets/section_label.dart';
import '../../../shared/widgets/theme_mode_toggle.dart';
import '../../admin/data/master_lists_repository.dart';
import '../../admin/data/sales_delegation_repository.dart';
import '../../admin/domain/sales_delegation.dart';
import '../../auth/data/auth_repository.dart';
import '../data/sales_repository.dart';
import '../domain/sale.dart';
import 'widgets/delivery_editor.dart';
import 'widgets/sale_payment_section.dart';

const _defaultUnit = 'Kilogramos';

/// Pantalla para crear una nueva venta o editar una existente (si está
/// dentro de la ventana fija de 24 h desde `createdAt` o el usuario es
/// admin).
///
/// El formulario soporta uno o varios materiales por venta. El primer
/// material es obligatorio; los adicionales se agregan con el botón
/// "Agregar otro material" y se pueden quitar.
class SaleFormScreen extends ConsumerStatefulWidget {
  const SaleFormScreen({super.key, this.editingSale});

  final Sale? editingSale;

  @override
  ConsumerState<SaleFormScreen> createState() => _SaleFormScreenState();
}

class _SaleFormScreenState extends ConsumerState<SaleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _docNumberCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _docFieldKey = GlobalKey<FormFieldState<String>>();

  DateTime _date = AppClock.now();
  String _documentType = 'Cédula';
  String? _provider;
  String? _commissionAgent;

  /// Cada item del formulario lleva sus propios controllers + selección
  /// reactiva de material/variante/unidad. La lista nunca queda vacía:
  /// arrancamos siempre con un item.
  late List<_ItemFormState> _items;

  bool _saving = false;
  String? _formError;

  /// Autocompletado de la cédula al elegir un cliente conocido. Guardamos
  /// el último valor que autocompletamos para saber si el campo lo sigue
  /// "poseyendo" (sticky): si el usuario lo editó a mano, `_docNumberCtrl`
  /// deja de coincidir con `_autofilledDoc` y no lo pisamos al cambiar de
  /// cliente. `_docLookupToken` cancela lookups viejos que resuelvan tarde.
  String? _autofilledDoc;
  String? _autofilledPhone;
  String? _lastProviderLookup;
  Timer? _docLookupDebounce;
  int _docLookupToken = 0;

  /// Key para acceder al state de la sección de pago bajo delegación.
  /// Solo se monta cuando corresponde (rol sales + create + delegación
  /// activa o usuario ya tipeó algo). Cuando no está montado, queda
  /// `null` y los lectores deben fallar a vacío.
  final _paymentKey = GlobalKey<SalePaymentSectionState>();

  /// `true` cuando el usuario tocó cualquier campo de pago. Lo usamos
  /// para mantener la sección montada (no destruir lo que escribió) y
  /// para mostrar el banner si la delegación se desactiva mientras
  /// llenaba.
  bool _didFillPayment = false;

  /// Registro fotográfico: URLs de las fotos que ya tenía la venta y se
  /// conservan, y fotos nuevas por subir. Las actualiza
  /// `MultiPhotoPickerField`; se leen al enviar.
  List<String> _keptPhotoUrls = [];
  List<Uint8List> _newPhotos = [];

  /// Estado de entrega que dejó el usuario en el editor (null hasta que
  /// el editor publique su primer valor; equivale a pendiente).
  DeliveryDraft? _delivery;

  bool get _isEdit => widget.editingSale != null;

  @override
  void initState() {
    super.initState();
    final s = widget.editingSale;
    if (s != null) {
      _date = s.date;
      _documentType = s.documentType;
      _docNumberCtrl.text = s.documentNumber;
      _phoneCtrl.text = s.clientPhone ?? '';
      _provider = s.providerName;
      _commissionAgent = s.commissionAgent;
      _items = s.items.map(_ItemFormState.fromSaleItem).toList();
      _keptPhotoUrls = [...s.photoUrls];
    } else {
      _items = [_ItemFormState.empty()];
    }
  }

  @override
  void dispose() {
    _docLookupDebounce?.cancel();
    _docNumberCtrl.dispose();
    _phoneCtrl.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  /// Reacciona al cambio de cliente: busca (con debounce) la cédula de su
  /// venta más reciente y la autocompleta. Sticky: solo rellena si el
  /// campo está vacío o si su contenido es un valor que autocompletamos
  /// antes (no pisa lo que el usuario tecleó a mano). No aplica en edición
  /// de una venta existente — ahí el documento ya viene cargado.
  void _onProviderChanged(String? provider) {
    setState(() => _provider = provider);
    if (_isEdit) return;
    final name = provider?.trim() ?? '';
    if (name == _lastProviderLookup) return;
    _lastProviderLookup = name;
    _docLookupDebounce?.cancel();
    if (name.isEmpty) return;
    _docLookupDebounce = Timer(const Duration(milliseconds: 400), () {
      _lookupClientInfoFor(name);
    });
  }

  Future<void> _lookupClientInfoFor(String provider) async {
    final token = ++_docLookupToken;
    // Sticky: si el usuario ya escribió algo propio (no autocompletado) en
    // ambos campos, respetamos sus valores y no consultamos.
    final docOwned = _ownsAutofill(_docNumberCtrl, _autofilledDoc);
    final phoneOwned = _ownsAutofill(_phoneCtrl, _autofilledPhone);
    if (!docOwned && !phoneOwned) return;
    // El autocompletado es best-effort: si la consulta falla (sin conexión
    // en web, que no tiene persistencia, o permisos) no rompemos el
    // formulario — el usuario escribe los datos a mano como siempre.
    ({String? document, String? phone}) info;
    try {
      info =
          await ref.read(salesRepositoryProvider).latestClientInfoFor(provider);
    } catch (_) {
      return;
    }
    // Descartamos si otro lookup más nuevo arrancó o si el widget se
    // desmontó mientras resolvía.
    if (!mounted || token != _docLookupToken) return;
    // Reconfirmamos tras el await que seguimos "dueños" de cada campo: si
    // el usuario escribió algo propio mientras la consulta viajaba,
    // respetarlo.
    if (_ownsAutofill(_docNumberCtrl, _autofilledDoc)) {
      _autofilledDoc =
          _applyAutofill(_docNumberCtrl, _autofilledDoc, info.document);
      // Con el valor ya puesto, se quita el aviso de "obligatorio" que
      // hubiera quedado de antes (la validación corre al perder el foco).
      if (info.document != null) _docFieldKey.currentState?.validate();
    }
    if (_ownsAutofill(_phoneCtrl, _autofilledPhone)) {
      _autofilledPhone =
          _applyAutofill(_phoneCtrl, _autofilledPhone, info.phone);
    }
  }

  /// `true` si el campo está vacío o su contenido es un valor que
  /// autocompletamos antes (no lo tecleó el usuario).
  bool _ownsAutofill(TextEditingController ctrl, String? autofilled) {
    final text = ctrl.text.trim();
    return text.isEmpty || text == autofilled;
  }

  /// Rellena el campo con [value] y devuelve el nuevo "último valor
  /// autocompletado". Si el cliente no tiene dato previo y el campo solo
  /// tenía lo autocompletado de otro cliente, lo limpia para no arrastrar
  /// un dato equivocado.
  String? _applyAutofill(
    TextEditingController ctrl,
    String? autofilled,
    String? value,
  ) {
    if (value != null) {
      ctrl.text = value;
      return value;
    }
    if (ctrl.text.trim().isNotEmpty && ctrl.text.trim() == autofilled) {
      ctrl.clear();
    }
    return null;
  }

  void _setError(String msg) {
    setState(() => _formError = msg);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: AppClock.now().add(const Duration(days: 1)),
      helpText: 'Selecciona la fecha de la venta',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _addItem() {
    setState(() => _items.add(_ItemFormState.empty()));
  }

  void _removeItem(int index) {
    // Bounds guard contra taps duplicados o rebuilds concurrentes:
    // si por algún motivo el index ya no está, no hacemos nada en lugar
    // de tirar RangeError.
    if (index < 0 || index >= _items.length) return;
    setState(() {
      final removed = _items.removeAt(index);
      removed.dispose();
    });
  }

  Future<void> _submit() async {
    setState(() => _formError = null);
    if (!_formKey.currentState!.validate()) return;

    // Si está editando una venta existente, verificar que la ventana de
    // 24 h no haya expirado mientras tenía el form abierto. Sin este
    // chequeo client-side, Firestore rebota el update con
    // `permission-denied` opaco; el user ve "no tienes permisos" en
    // lugar de "la ventana expiró".
    final editing = widget.editingSale;
    if (editing != null) {
      final profile = ref.read(currentProfileProvider).valueOrNull;
      final until = editing.editableUntil;
      // Admin pasa por encima de la ventana. Sales depende de ella.
      if (profile != null &&
          !profile.isAdmin &&
          until != null &&
          !AppClock.now().isBefore(until)) {
        _setError(
          'La ventana de edición de 24 h ya expiró. Solo el admin puede modificar esta venta.',
        );
        return;
      }
    }

    // Validaciones de items que el FormField no cubre: que todos tengan
    // material seleccionado.
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].material == null || _items[i].material!.trim().isEmpty) {
        _setError(
          _items.length == 1
              ? 'Selecciona el material.'
              : 'Selecciona el material del item ${i + 1}.',
        );
        return;
      }
    }

    // Anti-duplicados: si el "Cliente" se parece sospechosamente a uno
    // existente, abrimos el modal para confirmar. Cancelar aborta.
    if (_provider != null && _provider!.isNotEmpty) {
      final resolved = await confirmFreeTextValues(context, ref, [
        DuplicateCandidate(
          label: 'Cliente',
          value: _provider!,
          listId: 'providers',
        ),
      ]);
      if (!mounted) return;
      if (resolved == null) return;
      _provider = resolved['Cliente'] ?? _provider;
    }

    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) {
      _setError('Sesión no válida.');
      return;
    }

    final saleItems = _items.map((s) => s.toSaleItem()).toList();

    // Comisionista: normalizamos vacío/whitespace a null para que el
    // bucket "Bodega" del tracking no se ensucie con cadenas vacías.
    final commissionAgentValue = (_commissionAgent?.trim().isNotEmpty ?? false)
        ? _commissionAgent!.trim()
        : null;

    // Toda venta nueva entra al flujo de caja: arranca en `generada`,
    // sin método de pago, sin destino de transferencia, sin payerName.
    // Cajero define esos campos al registrar cada abono.
    const paymentMethodValue = '';
    const createState = SaleState.generada;

    // Re-evaluar la delegación AL momento del submit (no al abrir el
    // form): el caso "delegación se desactivó mientras llenaba" debe
    // dropear los datos de pago en silencio y dejarle al cajero el
    // cobro. Si quedó activa, validamos el draft del usuario.
    final delegationAtSubmit = ref.read(salesDelegationProvider).valueOrNull ??
        SalesDelegation.inactive();
    final acceptingPayment = !_isEdit &&
        profile.usesCashDelegation &&
        delegationAtSubmit.isCurrentlyActive;
    DelegationPaymentDraft? draftToSend;
    if (acceptingPayment) {
      final draft = _paymentKey.currentState?.currentDraft();
      if (draft != null && !draft.isEmpty) {
        final err = draft.validate();
        if (err != null) {
          _setError(err);
          return;
        }
        draftToSend = draft;
      }
    }
    final paymentDropped = _didFillPayment && !acceptingPayment;
    final deliveryError = _delivery?.error;
    if (deliveryError != null) {
      _setError(deliveryError);
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(salesRepositoryProvider);
      if (_isEdit) {
        final editing = widget.editingSale!;
        final newUrls = await _uploadPhotos(repo, editing.id);
        if (newUrls == null) return;
        try {
          await repo.updateSale(
            editing.id,
            date: _date,
            documentType: _documentType,
            documentNumber: _docNumberCtrl.text.trim(),
            clientPhone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            clearClientPhone: _phoneCtrl.text.trim().isEmpty,
            providerName: _provider!,
            items: saleItems,
            commissionAgent: commissionAgentValue,
            clearCommissionAgent: commissionAgentValue == null,
            photoUrls: [..._keptPhotoUrls, ...newUrls],
          );
        } catch (_) {
          await repo.deletePhotosByUrl(newUrls);
          rethrow;
        }
        // Con la venta ya guardada, borra de Storage las fotos que se
        // quitaron en esta edición.
        await repo.deletePhotosByUrl(
          editing.photoUrls.where((u) => !_keptPhotoUrls.contains(u)),
        );
        final delivery = _delivery;
        if (delivery != null && delivery.changedFrom(editing)) {
          await saveSaleDelivery(
            repo: repo,
            sale: editing,
            draft: delivery,
            actorUid: profile.uid,
            actorName: profile.fullName,
          );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Venta actualizada.')),
          );
          context.pop();
        }
      } else {
        // Se reserva el id antes de crear para subir las fotos a
        // `sales/{id}/` y guardar sus URLs en el mismo documento.
        final saleRef = repo.newSaleRef();
        final photoUrls = await _uploadPhotos(repo, saleRef.id);
        if (photoUrls == null) return;
        // Si la venta se registra ya entregada, sus fotos de entrega suben
        // junto con las demás y la entrega se guarda en el mismo envío.
        final delivery = _delivery;
        final deliveredOnCreate = delivery?.delivered ?? false;
        var deliveryUrls = <String>[];
        if (deliveredOnCreate && delivery!.newPhotos.isNotEmpty) {
          try {
            deliveryUrls =
                await repo.uploadPhotos(saleRef.id, delivery.newPhotos);
          } catch (e) {
            await repo.deletePhotosByUrl(photoUrls);
            _setError(
              'No se pudieron subir las fotos de la entrega: ${friendlyError(e)}',
            );
            return;
          }
        }
        final Sale sale;
        try {
          sale = await repo.createSale(
            date: _date,
            documentType: _documentType,
            documentNumber: _docNumberCtrl.text.trim(),
            clientPhone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            providerName: _provider!,
            items: saleItems,
            paymentMethod: paymentMethodValue,
            payerName: '',
            commissionAgent: commissionAgentValue,
            createdBy: profile.uid,
            createdByName: profile.fullName,
            state: createState,
            delegationPaymentCashAmount: draftToSend?.cashAmount,
            delegationPaymentTransferAmount: draftToSend?.transferAmount,
            delegationPaymentTransferDestination:
                draftToSend?.transferDestination,
            delegationPaymentMethod: draftToSend?.paymentMethod,
            delegationPaymentPayerName: draftToSend?.payerName,
            saleRef: saleRef,
            photoUrls: photoUrls,
            delivered: deliveredOnCreate,
            deliveredAt: deliveredOnCreate ? delivery!.at : null,
            deliveryPhotoUrls: deliveryUrls,
          );
        } catch (_) {
          await repo.deletePhotosByUrl([...photoUrls, ...deliveryUrls]);
          rethrow;
        }
        if (mounted) {
          final msg = paymentDropped
              ? 'Venta ${sale.consecutive} registrada. Los datos de pago no se guardaron porque el modo delegación se desactivó.'
              : 'Venta ${sale.consecutive} registrada.';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg)),
          );
          context.pop();
        }
      }
    } catch (e) {
      setState(() => _formError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Sube las fotos nuevas de la venta [saleId]. Devuelve sus URLs, o
  /// `null` si falló (deja el error en pantalla y no se guarda la venta:
  /// el usuario puede quitar las fotos y registrarla sin ellas).
  Future<List<String>?> _uploadPhotos(
    SalesRepository repo,
    String saleId,
  ) async {
    if (_newPhotos.isEmpty) return const [];
    try {
      return await repo.uploadPhotos(saleId, _newPhotos);
    } catch (e) {
      _setError(
        'No se pudieron subir las fotos: ${friendlyError(e)} Puedes quitarlas '
        'y registrar la venta sin fotos.',
      );
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    // Pago bajo delegación: solo aplica a NUEVAS ventas creadas por el
    // rol sales. Admin sigue usando el flujo de cajero; en edición el
    // payment ya existente no se toca desde acá.
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final delegation = ref.watch(salesDelegationProvider).valueOrNull ??
        SalesDelegation.inactive();
    final delegationActive = delegation.isCurrentlyActive;
    final eligibleForDelegationPayment =
        !_isEdit && (profile?.usesCashDelegation ?? false);
    // Mantener montada la sección si la delegación está activa O si el
    // usuario ya tipeó algo (para no destruirle los datos cuando admin
    // desactiva mid-form — el banner le explica que no se guardarán).
    final showPaymentSection =
        eligibleForDelegationPayment && (delegationActive || _didFillPayment);
    final paymentSectionEnabled =
        eligibleForDelegationPayment && delegationActive;
    final showDeactivatedBanner =
        eligibleForDelegationPayment && !delegationActive && _didFillPayment;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Editar venta' : 'Nueva venta'),
        actions: const [ThemeModeIconButton()],
      ),
      bottomNavigationBar: _SubmitBar(
        items: _items,
        loading: _saving,
        label: _isEdit ? 'Guardar cambios' : 'Registrar venta',
        onSubmit: _submit,
      ),
      body: CenteredContent(
        maxWidth: 760,
        child: AbsorbPointer(
          absorbing: _saving,
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + keyboardInset),
              children: [
                if (_isEdit) ...[
                  _ConsecutiveBadge(
                    consecutive: widget.editingSale!.consecutive,
                  ),
                  const SizedBox(height: 16),
                ],
                const SectionLabel('Datos generales'),
                const SizedBox(height: 4),
                Text(
                  '* Obligatorio',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                _DateField(value: _date, onTap: _pickDate),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _documentType,
                  decoration:
                      const InputDecoration(labelText: 'Tipo de documento'),
                  items: const [
                    DropdownMenuItem(value: 'Cédula', child: Text('Cédula')),
                    DropdownMenuItem(value: 'NIT', child: Text('NIT')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _documentType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: _docFieldKey,
                  controller: _docNumberCtrl,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'Número de documento *',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Este campo es obligatorio.'
                      : null,
                ),
                const SizedBox(height: 12),
                MasterListField(
                  listId: 'providers',
                  label: 'Nombre del cliente *',
                  initialValue: _provider,
                  required: true,
                  onChanged: _onProviderChanged,
                  helperText:
                      'Si no existe, escríbelo y queda como sugerencia.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Teléfono (opcional)',
                  ),
                ),
                const SizedBox(height: 12),
                _CommissionAgentField(
                  value: _commissionAgent,
                  onChanged: (v) => setState(() => _commissionAgent = v),
                ),
                const SizedBox(height: 24),
                ..._buildItemSections(),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _addItem,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Agregar otro material'),
                ),
                const SizedBox(height: 16),
                MultiPhotoPickerField(
                  // La key evita que el estado de las fotos se pierda cuando
                  // se agregan o quitan materiales y cambia la posición del
                  // campo en la lista.
                  key: const ValueKey('sale-photos'),
                  label: 'Fotos de la venta (opcional)',
                  initialUrls: widget.editingSale?.photoUrls ?? const [],
                  maxPhotos: Sale.maxPhotos,
                  onChanged: (kept, fresh) {
                    _keptPhotoUrls = kept;
                    _newPhotos = fresh;
                  },
                ),
                const SizedBox(height: 16),
                DeliveryEditor(
                  key: const ValueKey('sale-delivery'),
                  initialDelivered: widget.editingSale?.isDelivered ?? false,
                  initialAt: widget.editingSale?.deliveredAt,
                  initialUrls:
                      widget.editingSale?.deliveryPhotoUrls ?? const [],
                  onChanged: (d) {
                    _delivery = d;
                    // El aviso de "falta la foto" ya no aplica en cuanto hay una.
                    if (_formError != null && d.error == null && mounted) {
                      setState(() => _formError = null);
                    }
                  },
                ),
                if (showPaymentSection) ...[
                  const SizedBox(height: 16),
                  SalePaymentSection(
                    key: _paymentKey,
                    enabled: paymentSectionEnabled,
                    onChanged: () {
                      final hasInput =
                          _paymentKey.currentState?.hasInput ?? false;
                      if (hasInput != _didFillPayment) {
                        setState(() => _didFillPayment = hasInput);
                      }
                    },
                  ),
                ],
                if (showDeactivatedBanner) ...[
                  const SizedBox(height: 12),
                  const _DelegationDeactivatedBanner(),
                ],
                if (_formError != null) ...[
                  const SizedBox(height: 16),
                  FormErrorBanner(message: _formError!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildItemSections() {
    final widgets = <Widget>[];
    for (var i = 0; i < _items.length; i++) {
      if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 20));
      widgets.add(
        _ItemSection(
          index: i,
          total: _items.length,
          state: _items[i],
          onRemove: _items.length > 1 ? () => _removeItem(i) : null,
          onChanged: () => setState(() {}),
        ),
      );
    }
    return widgets;
  }
}

/// Estado mutable de un item del formulario. Empaqueta los controllers y
/// las selecciones para que la lista sea fácil de agregar/quitar sin
/// dejar controllers huérfanos.
class _ItemFormState {
  _ItemFormState({
    this.material,
    this.materialVariant,
    this.unit = _defaultUnit,
    String? quantityText,
    String? unitPriceText,
  })  : quantityCtrl = TextEditingController(text: quantityText ?? ''),
        unitPriceCtrl = TextEditingController(text: unitPriceText ?? '');

  factory _ItemFormState.empty() => _ItemFormState();

  factory _ItemFormState.fromSaleItem(SaleItem i) => _ItemFormState(
        material: i.material,
        materialVariant: i.materialVariant,
        unit: i.unit,
        quantityText: i.quantity.toString(),
        unitPriceText: i.unitPrice.toString(),
      );

  String? material;
  String? materialVariant;
  String unit;
  final TextEditingController quantityCtrl;
  final TextEditingController unitPriceCtrl;

  num get quantity => num.tryParse(quantityCtrl.text.replaceAll(',', '.')) ?? 0;

  num get unitPrice =>
      num.tryParse(unitPriceCtrl.text.replaceAll(',', '.')) ?? 0;

  num get totalValue => quantity * unitPrice;

  SaleItem toSaleItem() => SaleItem(
        material: material!,
        materialVariant: materialVariant,
        unit: unit,
        quantity: quantity,
        unitPrice: unitPrice,
      );

  void dispose() {
    quantityCtrl.dispose();
    unitPriceCtrl.dispose();
  }
}

/// Bloque visual de un item del formulario. Recibe el `_ItemFormState`
/// y delega los cambios al padre vía callbacks.
class _ItemSection extends ConsumerWidget {
  const _ItemSection({
    required this.index,
    required this.total,
    required this.state,
    required this.onChanged,
    this.onRemove,
  });

  final int index;
  final int total;
  final _ItemFormState state;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final showHeader = total > 1;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showHeader)
            Row(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Material ${index + 1}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Quitar',
                    icon: const Icon(Icons.delete_outline),
                    color: theme.colorScheme.error,
                    onPressed: onRemove,
                  ),
              ],
            )
          else
            const SectionLabel('Material'),
          const SizedBox(height: 8),
          MasterListField(
            listId: 'materials',
            label: 'Material',
            initialValue: state.material,
            required: true,
            onChanged: (v) {
              // Al cambiar de material, reseteamos el subtipo: cada
              // material tiene sus propios subtipos y los del anterior
              // pueden no aplicar.
              state.material = v;
              state.materialVariant = null;
              onChanged();
            },
          ),
          const SizedBox(height: 12),
          // Subtipo: aparece solo si el material seleccionado tiene
          // variantes registradas. Mientras carga la lista no se renderiza
          // para evitar parpadeo.
          if (state.material != null && state.material!.isNotEmpty)
            _VariantField(
              parentMaterial: state.material!,
              value: state.materialVariant,
              onChanged: (v) {
                state.materialVariant = v;
                onChanged();
              },
            ),
          MasterListField(
            listId: 'units',
            label: 'Unidad de medida *',
            initialValue: state.unit,
            required: true,
            allowSuggestions: false,
            onChanged: (v) {
              state.unit = v ?? _defaultUnit;
              onChanged();
            },
          ),
          const SizedBox(height: 12),
          _TwoFields(
            children: [
              Expanded(
                child: TextFormField(
                  controller: state.quantityCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Cantidad *',
                    helperText: state.unit,
                  ),
                  validator: _validatePositiveNumber,
                ),
              ),
              Expanded(
                child: TextFormField(
                  controller: state.unitPriceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Valor unitario *',
                    prefixText: r'$ ',
                  ),
                  validator: _validatePositiveNumber,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Subtotal del item, reactivo a los controllers.
          ListenableBuilder(
            listenable:
                Listenable.merge([state.quantityCtrl, state.unitPriceCtrl]),
            builder: (_, __) {
              final q = num.tryParse(
                state.quantityCtrl.text.replaceAll(',', '.'),
              );
              final p = num.tryParse(
                state.unitPriceCtrl.text.replaceAll(',', '.'),
              );
              final subtotal = (q != null && p != null) ? q * p : null;
              return Align(
                alignment: Alignment.centerRight,
                child: Text(
                  subtotal == null
                      ? 'Subtotal: por calcular'
                      : 'Subtotal: ${formatCop(subtotal)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Widget que muestra la lista de variantes para el material padre. Se
/// extrajo para encapsular el ref.watch del provider de subtipos y que
/// el rebuild quede acotado a este sub-arbol.
class _VariantField extends ConsumerWidget {
  const _VariantField({
    required this.parentMaterial,
    required this.value,
    required this.onChanged,
  });

  final String parentMaterial;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final variantsAsync = ref.watch(
      masterListItemsProvider(
        MasterListItemsQuery(listId: 'lamina_brands', parent: parentMaterial),
      ),
    );
    final variants = variantsAsync.valueOrNull;
    if (variants == null || variants.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MasterListField(
        listId: 'lamina_brands',
        parent: parentMaterial,
        label: 'Tipo de material',
        initialValue: value,
        onChanged: onChanged,
      ),
    );
  }
}

String? _validatePositiveNumber(String? v) {
  if (v == null || v.trim().isEmpty) return 'Ingresa un valor.';
  final n = num.tryParse(v.replaceAll(',', '.'));
  if (n == null || n <= 0) return 'Valor inválido.';
  return null;
}

class _DateField extends StatelessWidget {
  const _DateField({required this.value, required this.onTap});
  final DateTime value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Fecha',
          suffixIcon: Icon(Icons.calendar_today_outlined),
        ),
        child: Text(formatDate(value)),
      ),
    );
  }
}

/// Card que muestra el total de la venta. Escucha los controllers de
/// TODOS los items vía ListenableBuilder para recomputar sin disparar
/// rebuild del Scaffold entero.
/// Barra fija abajo: el total siempre a la vista y el botón de guardar sin
/// tener que bajar hasta el final del formulario.
class _SubmitBar extends StatelessWidget {
  const _SubmitBar({
    required this.items,
    required this.loading,
    required this.label,
    required this.onSubmit,
  });

  final List<_ItemFormState> items;
  final bool loading;
  final String label;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controllers = <Listenable>[];
    for (final i in items) {
      controllers
        ..add(i.quantityCtrl)
        ..add(i.unitPriceCtrl);
    }
    return Material(
      elevation: 8,
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: ListenableBuilder(
            listenable: Listenable.merge(controllers),
            builder: (context, _) {
              num total = 0;
              var allFilled = true;
              for (final i in items) {
                final q =
                    num.tryParse(i.quantityCtrl.text.replaceAll(',', '.'));
                final p =
                    num.tryParse(i.unitPriceCtrl.text.replaceAll(',', '.'));
                if (q == null || p == null) {
                  allFilled = false;
                  continue;
                }
                total += q * p;
              }
              return Row(
                children: [
                  Expanded(
                    child: Semantics(
                      container: true,
                      label: !allFilled && total == 0
                          ? 'Valor total por calcular'
                          : 'Valor total ${formatCop(total)}',
                      child: ExcludeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Valor total',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                !allFilled && total == 0
                                    ? 'Por calcular'
                                    : formatCop(total),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LoadingButton(
                      onPressed: onSubmit,
                      loading: loading,
                      label: label,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Dos campos lado a lado; con letra grande pasan uno encima del otro para
/// que las etiquetas no se corten.
class _TwoFields extends StatelessWidget {
  const _TwoFields({required this.children});

  /// Exactamente dos `Expanded`.
  final List<Expanded> children;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(14) > 16.5;
    if (!big) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [children[0], const SizedBox(width: 12), children[1]],
      );
    }
    return Column(
      children: [
        children[0].child,
        const SizedBox(height: 12),
        children[1].child,
      ],
    );
  }
}

/// Banner que aparece cuando la delegación se desactiva mientras el
/// vendedor tenía datos de pago tipeados. Le avisa que si envía la
/// venta ahora, los datos se descartan (no se guarda payment) y caja
/// los cobrará después como siempre.
class _DelegationDeactivatedBanner extends StatelessWidget {
  const _DelegationDeactivatedBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const accent = Color(0xFFE6A100);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_outlined, color: accent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'El modo delegación caja se desactivó. Si guardas ahora, los datos de pago no se registran — caja los cobrará después.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsecutiveBadge extends StatelessWidget {
  const _ConsecutiveBadge({required this.consecutive});
  final String consecutive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.tag, size: 14, color: theme.colorScheme.onPrimary),
          const SizedBox(width: 4),
          Text(
            consecutive,
            style: TextStyle(
              color: theme.colorScheme.onPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Selector de comisionista para la venta. Opcional y estricto: el
/// vendedor elige de la lista maestra `commission_agents` (que solo el
/// admin gestiona) o deja "Bodega (venta directa)" — la opción que
/// representa "sin comisionista".
///
/// No reusa `MasterListField` porque su dropdown estricto está pensado
/// para campos requeridos (unidad, método de pago) y no ofrece volver a
/// vacío. Aquí necesitamos exactamente eso: una opción explícita que
/// mapea a `null`.
class _CommissionAgentField extends ConsumerWidget {
  const _CommissionAgentField({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  static const _bodegaSentinel = '__bodega__';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(
      masterListItemsProvider(
        const MasterListItemsQuery(listId: 'commission_agents'),
      ),
    );

    final agents = itemsAsync.valueOrNull?.map((e) => e.value).toList() ?? [];
    // Si la venta que se edita apunta a un comisionista ya desactivado /
    // borrado de la lista, lo mostramos igual para no perder el dato al
    // guardar (mismo criterio que _DropdownField del MasterListField).
    final options = <String>[...agents];
    if (value != null && value!.isNotEmpty && !options.contains(value)) {
      options.add(value!);
    }

    return DropdownButtonFormField<String>(
      initialValue: value == null || value!.isEmpty ? _bodegaSentinel : value,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Comisionista (opcional)',
        helperText: 'Si la venta es directa, deja "Bodega".',
        prefixIcon: Icon(Icons.handshake_outlined),
      ),
      items: [
        const DropdownMenuItem(
          value: _bodegaSentinel,
          child: Text('Bodega (venta directa)'),
        ),
        for (final a in options) DropdownMenuItem(value: a, child: Text(a)),
      ],
      onChanged: (v) => onChanged(v == null || v == _bodegaSentinel ? null : v),
    );
  }
}
