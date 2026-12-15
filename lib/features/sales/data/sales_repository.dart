import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/constants/roles.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/text_match.dart';
import '../../../shared/models/app_notification.dart';
import '../../../shared/services/notifications_repository.dart';
import '../../auth/data/auth_repository.dart';
import 'sale_delivery_sync.dart';
import '../domain/payment.dart';
import '../domain/sale.dart';

/// Acceso a la colección `sales`.
///
/// La generación del consecutivo `CQG-XXX` se hace dentro de una transacción
/// atómica de Firestore, lo que garantiza que dos ventas creadas al mismo
/// tiempo nunca obtengan el mismo número.
class SalesRepository {
  SalesRepository(this._firestore, this._notifications, this._storage);

  final FirebaseFirestore _firestore;
  final NotificationsRepository _notifications;
  final FirebaseStorage _storage;

  late final SaleDeliverySync _sync = SaleDeliverySync(_firestore);

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(FirestorePaths.sales);

  DocumentReference<Map<String, dynamic>> get _counterRef => _firestore
      .collection(FirestorePaths.counters)
      .doc(FirestorePaths.salesCounter);

  /// Reserva el id de una venta nueva antes de crearla, para poder subir
  /// sus fotos a `sales/{id}/` y guardar las URLs en el mismo documento
  /// (mismo patrón que `newEntryRef()` en material).
  DocumentReference<Map<String, dynamic>> newSaleRef() => _col.doc();

  /// Sube las fotos de una venta y devuelve sus URLs de descarga. Si una
  /// falla, borra las que ya había subido en este envío y relanza el
  /// error: así no quedan archivos huérfanos de un intento a medias.
  Future<List<String>> uploadPhotos(
    String saleId,
    List<Uint8List> photos,
  ) async {
    final urls = <String>[];
    try {
      final stamp = DateTime.now().microsecondsSinceEpoch;
      for (var i = 0; i < photos.length; i++) {
        final ref = _storage.ref().child('sales/$saleId/${stamp}_$i.jpg');
        await ref.putData(
          photos[i],
          SettableMetadata(contentType: 'image/jpeg'),
        );
        urls.add(await ref.getDownloadURL());
      }
    } catch (_) {
      await deletePhotosByUrl(urls);
      rethrow;
    }
    return urls;
  }

  /// Borra archivos de Storage por su URL de descarga. Best-effort: un
  /// archivo que ya no existe o que no se puede borrar no debe tumbar la
  /// operación principal.
  Future<void> deletePhotosByUrl(Iterable<String> urls) async {
    await Future.wait(
      urls.map((url) async {
        try {
          await _storage.refFromURL(url).delete();
        } catch (_) {}
      }),
    );
  }

  /// Crea una nueva venta. El cliente arma la mayoría de campos; el
  /// repositorio se encarga del consecutivo, fechas de auditoría y la
  /// ventana de edición de 24 h.
  ///
  /// `items` lleva al menos un material. El total se calcula como la
  /// suma de `quantity * unitPrice` de cada item — para que la venta
  /// quede consistente aunque el cliente envíe valores parciales.
  ///
  /// El `state` controla cómo arrancan los agregados financieros:
  ///   - `procesada` (default, flujo legacy admin) → la venta se considera
  ///     pagada al instante: paidAmount = totalValue, financialStatus = paid.
  ///   - `generada` (flujo nuevo sales) → es una solicitud sin pago todavía:
  ///     paidAmount = 0, outstandingBalance = totalValue, status = pending.
  /// El resto de estados no tienen sentido al crear y caen al default.
  Future<Sale> createSale({
    required DateTime date,
    required String documentType,
    required String documentNumber,
    required String providerName,
    required List<SaleItem> items,
    required String paymentMethod,
    num? cashAmount,
    num? transferAmount,
    String? transferDestination,
    required String payerName,
    String? commissionAgent,
    required String createdBy,
    required String createdByName,
    SaleState state = SaleState.procesada,
    // ---------- Pago opcional bajo delegación caja ----------
    // Cuando rol sales envía la venta con el modo "delegación caja"
    // activo y al menos uno de los montos viene > 0, creamos un
    // SalePayment en la misma transacción y arrancamos los agregados
    // con `paidAmount` correspondiente. Si los tres montos vienen null
    // (o ambos 0) este branch no se activa: queda el flujo normal
    // generada con paidAmount = 0.
    //
    // El payment lleva `createdViaDelegation: true` — la rule de
    // payments lo exige para autorizar la creación desde sales.
    num? delegationPaymentCashAmount,
    num? delegationPaymentTransferAmount,
    String? delegationPaymentTransferDestination,
    String? delegationPaymentMethod,
    String? delegationPaymentPayerName,
    // Registro fotográfico: si el formulario ya reservó el id con
    // `newSaleRef()` y subió las fotos, las pasa aquí.
    DocumentReference<Map<String, dynamic>>? saleRef,
    List<String> photoUrls = const [],
    String? clientPhone,
    // Entrega: si la venta ya salió de bodega al crearla, se registra la
    // entrega y se generan sus salidas de material en la misma transacción.
    bool delivered = false,
    DateTime? deliveredAt,
    List<String> deliveryPhotoUrls = const [],
  }) async {
    assert(items.isNotEmpty, 'createSale requiere al menos un item.');
    final now = AppClock.now();
    final docRef = saleRef ?? _col.doc();

    if (delivered && deliveryPhotoUrls.isEmpty) {
      throw StateError('Una venta entregada necesita al menos una foto.');
    }
    final hasDelegationPayment =
        ((delegationPaymentCashAmount ?? 0) > 0) ||
            ((delegationPaymentTransferAmount ?? 0) > 0);

    return _firestore.runTransaction<Sale>((txn) async {
      final counterSnap = await txn.get(_counterRef);
      final current = (counterSnap.data()?['value'] as num?)?.toInt() ?? 0;
      final next = current + 1;
      final consecutive = _formatConsecutive(next);
      final syncPlan = delivered
          ? await _sync.load(txn, saleId: docRef.id, existingCount: 0)
          : null;

      final totalValue =
          items.fold<num>(0, (a, i) => a + i.quantity * i.unitPrice);

      // Tres ramas para arrancar los agregados financieros:
      //   - `procesada` legacy: cobrada al instante (paidAmount = total).
      //   - `generada` con delegación + pago: cajero todavía debe
      //     procesar la venta, pero el dinero ya entró. paidAmount =
      //     monto del payment registrado en este mismo submit.
      //   - `generada` sin pago: flujo normal sales → caja.
      final isRequest = state == SaleState.generada;
      final delegationPaid = hasDelegationPayment
          ? (delegationPaymentCashAmount ?? 0) +
              (delegationPaymentTransferAmount ?? 0)
          : 0;
      final num paidAmount;
      if (!isRequest) {
        paidAmount = totalValue;
      } else if (hasDelegationPayment) {
        paidAmount = delegationPaid;
      } else {
        paidAmount = 0;
      }
      final outstandingBalance = Sale.computeOutstandingBalance(
        totalValue: totalValue,
        paidAmount: paidAmount,
        lossAmount: 0,
      );
      final financialStatus = Sale.computeFinancialStatus(
        totalValue: totalValue,
        paidAmount: paidAmount,
        lossAmount: 0,
      );

      final sale = Sale(
        id: docRef.id,
        consecutive: consecutive,
        date: date,
        documentType: documentType,
        documentNumber: documentNumber,
        providerName: providerName,
        items: items,
        totalValue: totalValue,
        paymentMethod: paymentMethod,
        cashAmount: cashAmount,
        transferAmount: transferAmount,
        transferDestination: transferDestination,
        payerName: payerName,
        commissionAgent: commissionAgent,
        createdBy: createdBy,
        createdByName: createdByName,
        createdAt: now,
        // editableUntil queda fijo desde `createdAt`; jamás se reasigna
        // en `updateSale` (la ventana es estable y le da a sales 24h
        // ciertas para corregir lo que cargó).
        editableUntil: now.add(const Duration(hours: 24)),
        state: state,
        paidAmount: paidAmount,
        lossAmount: 0,
        outstandingBalance: outstandingBalance,
        financialStatus: financialStatus,
        createdWithDelegationPayment: hasDelegationPayment,
        photoUrls: photoUrls,
        clientPhone: clientPhone,
        delivery:
            delivered ? DeliveryStatus.delivered : DeliveryStatus.pending,
        deliveredAt: delivered ? (deliveredAt ?? now) : null,
        deliveredBy: delivered ? createdBy : null,
        deliveredByName: delivered ? createdByName : null,
        deliveryPhotoUrls: delivered ? deliveryPhotoUrls : const [],
        deliveryEntryCount: delivered ? items.length : 0,
      );

      txn.set(_counterRef, {'value': next}, SetOptions(merge: true));
      txn.set(docRef, sale.toMap());
      if (syncPlan != null) {
        _sync.apply(
          txn,
          syncPlan,
          saleId: docRef.id,
          saleConsecutive: consecutive,
          clientName: providerName,
          items: items,
          delivered: true,
          deliveredAt: sale.deliveredAt,
          photoUrls: deliveryPhotoUrls,
          actorUid: createdBy,
          actorName: createdByName,
        );
      }

      if (hasDelegationPayment) {
        final paymentRef = docRef.collection('payments').doc();
        final payment = SalePayment(
          id: paymentRef.id,
          amount: delegationPaid,
          paymentMethod: delegationPaymentMethod ?? 'Efectivo',
          cashAmount: (delegationPaymentCashAmount ?? 0) > 0
              ? delegationPaymentCashAmount
              : null,
          transferAmount: (delegationPaymentTransferAmount ?? 0) > 0
              ? delegationPaymentTransferAmount
              : null,
          transferDestination: delegationPaymentTransferDestination,
          payerName: delegationPaymentPayerName,
          registeredBy: createdBy,
          registeredByName: createdByName,
          registeredAt: now,
          createdViaDelegation: true,
        );
        txn.set(paymentRef, payment.toMap());

        _notifications.emitInTxn(
          txn,
          type: NotificationType.paymentDelegationRecorded,
          title: 'Abono bajo delegación',
          body:
              '$createdByName registró ${formatCop(delegationPaid)} en ${sale.consecutive}.',
          saleId: sale.id,
          actorUid: createdBy,
          actorName: createdByName,
          targetRoles: const [AppRole.cajero, AppRole.admin],
        );
      }

      // Cuando es una solicitud nueva (state=generada), avisar a caja +
      // admin para que la procesen. El flujo legacy (state=procesada) no
      // requiere intervención y por eso no emite notif.
      if (isRequest) {
        _notifications.emitInTxn(
          txn,
          type: NotificationType.saleCreated,
          title: 'Nueva solicitud',
          body:
              '${sale.consecutive} — $providerName, ${formatCop(totalValue)}',
          saleId: sale.id,
          actorUid: createdBy,
          actorName: createdByName,
          targetRoles: const [AppRole.cajero, AppRole.admin],
        );
      }
      return sale;
    });
  }

  /// Actualiza una venta existente. NO toca `editableUntil` — la ventana
  /// se fija al crear y permanece estable.
  ///
  /// Cuando se pasa `items`, se reemplaza completo el array, se
  /// recalcula `totalValue` y se recomputan los agregados financieros
  /// denormalizados (`outstandingBalance`, `financialStatus`) dentro
  /// de una transacción — de lo contrario, una edición que cambia el
  /// total deja el saldo y el estado financiero stale hasta el próximo
  /// abono. Los campos mirror del primer item (`material`,
  /// `materialVariant`, `unit`, `quantity`, `unitPrice`) se
  /// re-sincronizan para que los queries indexados sigan apuntando al
  /// principal.
  Future<void> updateSale(
    String id, {
    DateTime? date,
    String? documentType,
    String? documentNumber,
    String? providerName,
    List<SaleItem>? items,
    String? paymentMethod,
    // Para los campos de pago dividido pasamos `setNullable*: true`
    // cuando explícitamente queremos limpiar el valor (ej. cambiar
    // de Mixto a Solo Efectivo borra el `transferDestination`).
    // Si queda en false, no tocamos el campo en el patch.
    num? cashAmount,
    bool clearCashAmount = false,
    num? transferAmount,
    bool clearTransferAmount = false,
    String? transferDestination,
    bool clearTransferDestination = false,
    String? payerName,
    String? commissionAgent,
    bool clearCommissionAgent = false,
    List<String>? photoUrls,
    String? clientPhone,
    bool clearClientPhone = false,
  }) async {
    final basePatch = <String, dynamic>{
      if (photoUrls != null) 'photoUrls': photoUrls,
      if (clearClientPhone) 'clientPhone': null
      else if (clientPhone != null) 'clientPhone': clientPhone,
      if (date != null) 'date': Timestamp.fromDate(AppClock.toInstant(date)),
      if (documentType != null) 'documentType': documentType,
      if (documentNumber != null) 'documentNumber': documentNumber,
      if (providerName != null) 'providerName': providerName,
      if (paymentMethod != null) 'paymentMethod': paymentMethod,
      if (clearCashAmount) 'cashAmount': null
      else if (cashAmount != null) 'cashAmount': cashAmount,
      if (clearTransferAmount) 'transferAmount': null
      else if (transferAmount != null) 'transferAmount': transferAmount,
      if (clearTransferDestination) 'transferDestination': null
      else if (transferDestination != null)
        'transferDestination': transferDestination,
      if (payerName != null) 'payerName': payerName,
      if (clearCommissionAgent) 'commissionAgent': null
      else if (commissionAgent != null) 'commissionAgent': commissionAgent,
      'updatedAt': Timestamp.fromDate(AppClock.toInstant(AppClock.now())),
    };

    // Sin cambio de items ni de cliente: patch directo, no necesita lectura
    // previa (esos dos son los únicos que afectan totales y salidas).
    if (items == null && providerName == null) {
      await _col.doc(id).update(basePatch);
      return;
    }

    assert(
      items == null || items.isNotEmpty,
      'updateSale: items no puede quedar vacío.',
    );

    // Con cambio de items o de cliente: transacción para leer
    // paidAmount/lossAmount y recomputar agregados atomicamente, y para
    // resincronizar las salidas de material si la venta ya se entregó. Mismo
    // patrón que registerPayment en CashierRepository — así el saldo y el
    // financialStatus de la venta quedan consistentes con el nuevo total
    // inmediatamente, sin esperar a que se registre un nuevo abono.
    await _firestore.runTransaction((txn) async {
      final ref = _col.doc(id);
      final snap = await txn.get(ref);
      if (!snap.exists) {
        throw StateError('La venta no existe.');
      }
      final current = Sale.fromSnapshot(snap);
      final newItems = items ?? current.items;
      final newProvider = providerName ?? current.providerName;
      final syncPlan = current.isDelivered
          ? await _sync.load(
              txn,
              saleId: id,
              existingCount: current.deliveryEntryCount,
            )
          : null;

      final first = newItems.first;
      final newTotal =
          newItems.fold<num>(0, (a, i) => a + i.quantity * i.unitPrice);
      final newOutstanding = Sale.computeOutstandingBalance(
        totalValue: newTotal,
        paidAmount: current.paidAmount,
        lossAmount: current.lossAmount,
      );
      final newStatus = Sale.computeFinancialStatus(
        totalValue: newTotal,
        paidAmount: current.paidAmount,
        lossAmount: current.lossAmount,
      );

      var entryCount = current.deliveryEntryCount;
      if (syncPlan != null) {
        entryCount = _sync.apply(
          txn,
          syncPlan,
          saleId: id,
          saleConsecutive: current.consecutive,
          clientName: newProvider,
          items: newItems,
          delivered: true,
          deliveredAt: current.deliveredAt,
          photoUrls: current.deliveryPhotoUrls,
          actorUid: current.deliveredBy ?? current.createdBy,
          actorName: current.deliveredByName ?? current.createdByName,
        );
      }

      txn.update(ref, {
        ...basePatch,
        'items': newItems.map((i) => i.toMap()).toList(),
        'material': first.material,
        'materialVariant': first.materialVariant,
        'unit': first.unit,
        'quantity': first.quantity,
        'unitPrice': first.unitPrice,
        'totalValue': newTotal,
        'outstandingBalance': newOutstanding,
        'financialStatus': newStatus.id,
        if (syncPlan != null) 'deliveryEntryCount': entryCount,
      });
    });
  }

  /// Marca o desmarca la entrega de una venta y deja sus salidas de
  /// material sincronizadas, todo en una transacción.
  ///
  /// - `delivered: true` exige al menos una foto ([photoUrls], las ya
  ///   subidas a Storage: las que se conservan más las nuevas) y fija
  ///   `deliveredAt` (por defecto ahora; se puede corregir después).
  /// - `delivered: false` vuelve la venta a pendiente y borra sus salidas.
  ///
  /// No requiere estar dentro de la ventana de 24 h: la entrega se puede
  /// cargar o corregir en cualquier momento (ver `firestore.rules`).
  Future<void> setDelivery({
    required String saleId,
    required bool delivered,
    DateTime? deliveredAt,
    List<String> photoUrls = const [],
    required String actorUid,
    required String actorName,
  }) async {
    if (delivered && photoUrls.isEmpty) {
      throw StateError('Una venta entregada necesita al menos una foto.');
    }
    await _firestore.runTransaction((txn) async {
      final ref = _col.doc(saleId);
      final snap = await txn.get(ref);
      if (!snap.exists) throw StateError('La venta no existe.');
      final sale = Sale.fromSnapshot(snap);
      if (sale.state == SaleState.cancelada) {
        throw StateError('No se puede registrar la entrega de una venta cancelada.');
      }
      final plan = await _sync.load(
        txn,
        saleId: saleId,
        existingCount: sale.deliveryEntryCount,
      );
      final at = deliveredAt ?? AppClock.now();
      final count = _sync.apply(
        txn,
        plan,
        saleId: saleId,
        saleConsecutive: sale.consecutive,
        clientName: sale.providerName,
        items: sale.items,
        delivered: delivered,
        deliveredAt: at,
        photoUrls: photoUrls,
        actorUid: actorUid,
        actorName: actorName,
      );
      txn.update(ref, {
        'deliveryStatus': (delivered
                ? DeliveryStatus.delivered
                : DeliveryStatus.pending)
            .id,
        'deliveredAt':
            delivered ? Timestamp.fromDate(AppClock.toInstant(at)) : null,
        'deliveredBy': delivered ? actorUid : null,
        'deliveredByName': delivered ? actorName : null,
        'deliveryPhotoUrls': delivered ? photoUrls : <String>[],
        'deliveryEntryCount': count,
        'updatedAt': Timestamp.fromDate(AppClock.toInstant(AppClock.now())),
      });
    });
  }

  /// Borra la venta + cascade delete de su subcolección `payments`.
  /// Sin esto los abonos quedan huérfanos en Firestore y aparecen como
  /// data fantasma en el collectionGroup query del dashboard (también
  /// pueden romper iteraciones que asuman `doc.reference.parent.parent`
  /// no nulo). Firestore no hace cascade automático.
  ///
  /// Usamos `WriteBatch` (no transaction) porque las transactions no
  /// admiten queries de subcolección. El batch es atómico hasta 500
  /// ops — suficiente para cualquier venta real (raramente >5 abonos).
  Future<void> deleteSale(String id) async {
    final ref = _col.doc(id);
    final payments = await ref.collection('payments').get();
    final saleSnap = await ref.get();
    final entryCount =
        (saleSnap.data()?['deliveryEntryCount'] as num?)?.toInt() ?? 0;
    final batch = _firestore.batch();
    for (final doc in payments.docs) {
      batch.delete(doc.reference);
    }
    // Las salidas de material que generó la venta se van con ella.
    for (final entryId in SaleDeliverySync.entryIds(id, entryCount)) {
      batch.delete(
        _firestore.collection(FirestorePaths.materialEntries).doc(entryId),
      );
    }
    batch.delete(ref);
    await batch.commit();

    // Después de borrar la venta, limpia sus fotos. Best-effort: si
    // Storage falla la venta ya está borrada y no se debe reportar error.
    try {
      final files = await _storage.ref().child('sales/$id').listAll();
      await Future.wait(files.items.map((f) => f.delete()));
    } catch (_) {}
  }

  Stream<List<Sale>> watchByDateRange(DateTime start, DateTime end) {
    return _col
        .where('date',
            isGreaterThanOrEqualTo:
                Timestamp.fromDate(AppClock.toInstant(start)),)
        .where('date',
            isLessThanOrEqualTo: Timestamp.fromDate(AppClock.toInstant(end)),)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(Sale.fromSnapshot).toList());
  }

  /// Stream de ventas filtradas por un campo específico. Lo usa el
  /// dashboard del auditor: `watchByField('materialVariant', 'PEDRO')`
  /// devuelve TODAS las ventas históricas (sin rango) cuyo
  /// `materialVariant == 'PEDRO'`. El filtro de rango después se aplica
  /// en memoria sobre el resultado para no requerir un índice compuesto
  /// extra por cada combinación field+date.
  ///
  /// Nota: este filtro matchea solo el mirror del item principal
  /// (items[0]). Si la venta tiene un material secundario, no aparece
  /// para auditores filtrados por ese material — limitación aceptada
  /// para mantener el query indexado y barato.
  Stream<List<Sale>> watchByField(String field, String value) {
    return _col
        .where(field, isEqualTo: value)
        .snapshots()
        .map((snap) {
      final docs = snap.docs.map(Sale.fromSnapshot).toList();
      // Orden cronológico DESC en memoria (cabe holgado para el
      // volumen típico de un auditor — ~cientos de ventas máximo).
      docs.sort((a, b) => b.date.compareTo(a.date));
      return docs;
    });
  }

  /// Cédula y teléfono más recientes de un cliente (por `providerName`),
  /// cada uno tomado de la venta más reciente que lo tenga cargado. Sirve
  /// para autocompletar el formulario al elegir un cliente ya conocido.
  ///
  /// Dos pasos:
  ///   1. Fast path: query indexada por igualdad exacta de `providerName`.
  ///      Cubre el caso normal — el `MasterListField` "snappea" el nombre
  ///      al valor canónico al seleccionar, así que coincide con el que se
  ///      guardó. Sin `orderBy` para no requerir un índice compuesto:
  ///      elige la más reciente en memoria.
  ///   2. Fallback tolerante: si el fast path no encontró nada, puede ser
  ///      que ventas históricas guardaran el nombre con otra variante
  ///      (mayúsculas/acentos/espacios). Recorremos las ventas recientes y
  ///      matcheamos con `normalizeForMatch` — mismo criterio con que el
  ///      `MasterListField` deduplica. Acotado a 300 para no traer la
  ///      colección entera.
  Future<({String? document, String? phone})> latestClientInfoFor(
    String providerName,
  ) async {
    final trimmed = providerName.trim();
    if (trimmed.isEmpty) return (document: null, phone: null);

    final exact = await _col.where('providerName', isEqualTo: trimmed).get();
    final fromExact = _latestInfoIn(exact.docs.map(Sale.fromSnapshot));
    if (fromExact.document != null || fromExact.phone != null) {
      return fromExact;
    }

    final target = normalizeForMatch(trimmed);
    final recent = await _col
        .orderBy('createdAt', descending: true)
        .limit(300)
        .get();
    return _latestInfoIn(
      recent.docs
          .map(Sale.fromSnapshot)
          .where((s) => normalizeForMatch(s.providerName) == target),
    );
  }

  static ({String? document, String? phone}) _latestInfoIn(
    Iterable<Sale> sales,
  ) {
    final sorted = sales.toList()..sort((a, b) => b.date.compareTo(a.date));
    String? document;
    String? phone;
    for (final s in sorted) {
      document ??= s.documentNumber.trim().isNotEmpty
          ? s.documentNumber.trim()
          : null;
      phone ??= (s.clientPhone?.trim().isNotEmpty ?? false)
          ? s.clientPhone!.trim()
          : null;
      if (document != null && phone != null) break;
    }
    return (document: document, phone: phone);
  }

  Stream<List<Sale>> watchRecent({int limit = 50}) {
    return _col
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(Sale.fromSnapshot).toList());
  }

  Future<Sale?> getSale(String id) async {
    final snap = await _col.doc(id).get();
    if (!snap.exists) return null;
    return Sale.fromSnapshot(snap);
  }

  /// Stream reactivo a un solo doc. Lo usa SaleDetailScreen para que las
  /// ediciones se reflejen sin tener que invalidar el cache.
  Stream<Sale?> watchSale(String id) {
    return _col
        .doc(id)
        .snapshots()
        .map((snap) => snap.exists ? Sale.fromSnapshot(snap) : null);
  }

  static String _formatConsecutive(int value) {
    final padded = value.toString().padLeft(3, '0');
    return 'CQG-$padded';
  }
}

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  return SalesRepository(
    FirebaseFirestore.instance,
    ref.watch(notificationsRepositoryProvider),
    FirebaseStorage.instance,
  );
});

class SalesDateRange {
  const SalesDateRange({required this.start, required this.end});
  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is SalesDateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

final salesByRangeProvider =
    StreamProvider.family.autoDispose<List<Sale>, SalesDateRange>((ref, range) {
  ref.watch(authStateProvider);
  return ref
      .watch(salesRepositoryProvider)
      .watchByDateRange(range.start, range.end);
});

final recentSalesProvider = StreamProvider.autoDispose<List<Sale>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(salesRepositoryProvider).watchRecent();
});

/// Argumentos para el filtro genérico por campo. Lo usa el dashboard
/// del auditor: el campo lo dicta su `auditFilter` (ej. materialVariant
/// = 'PEDRO').
class SalesFieldQuery {
  const SalesFieldQuery({required this.field, required this.value});
  final String field;
  final String value;

  @override
  bool operator ==(Object other) =>
      other is SalesFieldQuery && other.field == field && other.value == value;

  @override
  int get hashCode => Object.hash(field, value);
}

final salesByFieldProvider =
    StreamProvider.family.autoDispose<List<Sale>, SalesFieldQuery>((ref, q) {
  ref.watch(authStateProvider);
  return ref.watch(salesRepositoryProvider).watchByField(q.field, q.value);
});

/// Stream a una venta específica. Mantener actualizado en vivo (en lugar
/// de FutureProvider con cache) hace que al volver de editar se vea el
/// cambio inmediato.
final saleByIdProvider =
    StreamProvider.family.autoDispose<Sale?, String>((ref, id) {
  ref.watch(authStateProvider);
  return ref.watch(salesRepositoryProvider).watchSale(id);
});
