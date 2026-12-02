import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/geo_point.dart';
import '../models/pharmacy.dart';
import '../models/product_record.dart';
import '../models/promotion.dart';
import '../models/track_point.dart';
import '../models/transfer.dart';
import '../models/visit_photo.dart';
import '../services/location_service.dart';
import '../services/movement_tracker.dart';
import '../widgets/signature_pad.dart';

/// Visita en ejecución: ya se registró la llegada, pero todavía no se firma ni se
/// finaliza. Vive en el [AppRepository] y se guarda en el teléfono en cada cambio,
/// así que los datos capturados (productos, fotos, transferencias, textos, firma y
/// trayecto) se conservan aunque la persona salga de la pantalla o cierre la app.
class VisitDraft extends ChangeNotifier {
  VisitDraft({
    required this.pharmacy,
    required this.arrival,
    required this.checkIn,
    required this.locationService,
  }) : signerName = TextEditingController(text: pharmacy.manager) {
    for (final controller in [competitors, notes, training, signerName]) {
      controller.addListener(_dataChanged);
    }
    signature.addListener(_dataChanged);
  }

  /// Reconstruye una visita en ejecución guardada con [toJson].
  factory VisitDraft.fromJson(
    Map<String, Object?> json, {
    required Pharmacy pharmacy,
    required LocationService locationService,
  }) {
    final checkInJson = json['check_in'] as Map<String, Object?>;
    final draft = VisitDraft(
      pharmacy: pharmacy,
      arrival: DateTime.fromMillisecondsSinceEpoch(json['arrival_ms'] as int),
      checkIn: GeoPoint(
        latitude: (checkInJson['lat'] as num).toDouble(),
        longitude: (checkInJson['lng'] as num).toDouble(),
        accuracyMeters: (checkInJson['acc'] as num).toDouble(),
      ),
      locationService: locationService,
    );

    for (final photo in json['photos'] as List<Object?>) {
      final map = photo as Map<String, Object?>;
      draft.photos.add(VisitPhoto(
        kind: VisitPhotoKind.values.byName(map['kind'] as String),
        path: map['path'] as String,
        takenAt: DateTime.fromMillisecondsSinceEpoch(map['taken_at_ms'] as int),
      ));
    }
    for (final record in json['records'] as List<Object?>) {
      final parsed = _recordFromJson(record as Map<String, Object?>);
      draft.records[parsed.product] = parsed;
    }
    for (final transfer in json['transfers'] as List<Object?>) {
      final map = transfer as Map<String, Object?>;
      draft.transfers.add(Transfer(
        product: map['product'] as String,
        distributor: map['distributor'] as String,
        quantity: map['quantity'] as int,
      ));
    }
    for (final promo in (json['promotions'] as List<Object?>?) ?? const <Object?>[]) {
      draft.promotions.add(_promotionFromJson(promo as Map<String, Object?>));
    }
    draft.competitors.text = json['competitors'] as String;
    draft.notes.text = json['notes'] as String;
    draft.training.text = json['training'] as String;
    draft.signerName.text = json['signer_name'] as String;

    final strokes = <List<ui.Offset>>[
      for (final stroke in json['signature'] as List<Object?>)
        [
          for (final point in stroke as List<Object?>)
            ui.Offset(
              ((point as List<Object?>)[0] as num).toDouble(),
              (point[1] as num).toDouble(),
            ),
        ],
    ];
    draft.signature.restoreStrokes(strokes);

    final consent = json['tracking_consent'] as bool;
    final track = [
      for (final point in json['track'] as List<Object?>)
        _trackPointFromJson(point as Map<String, Object?>),
    ];
    if (consent) draft.restoreTracking(track);
    return draft;
  }

  final Pharmacy pharmacy;
  final DateTime arrival;
  final GeoPoint checkIn;
  final LocationService locationService;

  /// La transferencista aceptó el registro de trayecto al iniciar la visita.
  bool trackingConsent = false;

  /// Si en este momento la persona está fuera del radio de la farmacia.
  bool outsideRadius = false;

  /// Aviso que la pantalla muestra cuando la persona se aleja (solo si está abierta).
  void Function()? onLeftRadius;

  /// Lo llama el repositorio para guardar la visita en el teléfono cada vez que algo cambia.
  void Function()? onDataChanged;

  final List<VisitPhoto> photos = [];

  /// Productos encontrados, indexados por nombre. El orden es el de registro.
  final Map<String, ProductRecord> records = {};
  final List<Transfer> transfers = [];
  final List<Promotion> promotions = [];
  final TextEditingController competitors = TextEditingController();
  final TextEditingController notes = TextEditingController();
  final TextEditingController training = TextEditingController();
  final TextEditingController signerName;
  final SignatureController signature = SignatureController();

  MovementTracker? _tracker;
  StreamSubscription<GeoPoint>? _trackingSub;
  bool _closed = false;

  /// Puntos del trayecto registrados hasta ahora.
  List<TrackPoint> get track => _tracker?.points ?? const <TrackPoint>[];

  /// Guarda la decisión sobre el trayecto y, si se acepta, empieza a registrarlo.
  void acceptTracking(bool accepted) {
    trackingConsent = accepted;
    if (accepted) _startTracking();
    _changed();
  }

  void _startTracking() {
    _tracker = MovementTracker(site: checkIn);
    _trackingSub = locationService.watchPositions().listen((position) {
      if (_closed) return;
      final event = _tracker!.onPosition(position, DateTime.now());
      outsideRadius = _tracker!.isOutside;
      if (event == TrackEvent.leftRadius) onLeftRadius?.call();
      _changed();
    });
  }

  /// Retoma el trayecto de una visita guardada, conservando los puntos ya registrados.
  void restoreTracking(List<TrackPoint> saved) {
    trackingConsent = true;
    _startTracking();
    _tracker!.restorePoints(saved);
  }

  void setPhoto(VisitPhotoKind kind, String path) {
    photos.removeWhere((photo) => photo.kind == kind);
    photos.add(VisitPhoto(kind: kind, path: path, takenAt: DateTime.now()));
    _changed();
  }

  void putRecord(ProductRecord record) {
    records[record.product] = record;
    _changed();
  }

  void removeRecord(String product) {
    records.remove(product);
    _changed();
  }

  void addTransfers(Iterable<Transfer> newTransfers) {
    transfers.addAll(newTransfers);
    _changed();
  }

  void removeTransfer(int index) {
    transfers.removeAt(index);
    _changed();
  }

  /// Precarga los productos de la visita anterior de la farmacia para completarlos o
  /// corregirlos. No se copian las fotos: cada visita tiene las suyas.
  void prefillProducts(Iterable<ProductRecord> previous) {
    for (final record in previous) {
      records.putIfAbsent(
        record.product,
        () => ProductRecord(
          product: record.product,
          displayed: record.displayed,
          priceVisible: record.priceVisible,
          productVisible: record.productVisible,
          units: record.units,
          competitionPresent: record.competitionPresent,
          popPresent: record.popPresent,
          outOfStock: record.outOfStock,
        ),
      );
    }
  }

  void addPromotion(Promotion promotion) {
    promotions.add(promotion);
    _changed();
  }

  void removePromotion(int index) {
    promotions.removeAt(index);
    _changed();
  }

  void _changed() {
    if (_closed) return;
    notifyListeners();
    onDataChanged?.call();
  }

  /// Cambios de textos y firma: se guardan, pero no redibujan la visita.
  void _dataChanged() {
    if (!_closed) onDataChanged?.call();
  }

  /// Si la visita ya se cerró (finalizada o descartada).
  bool get isClosed => _closed;

  /// Cierra la visita: detiene el trayecto. Se llama al finalizarla (ya guardada)
  /// o al descartarla. Los controles se liberan después, con [releaseControls], cuando
  /// la pantalla de la visita ya no está en pantalla.
  void close() {
    if (_closed) return;
    _closed = true;
    _trackingSub?.cancel();
    _trackingSub = null;
    onLeftRadius = null;
  }

  /// Estado completo de la visita para guardarlo en el teléfono.
  Map<String, Object?> toJson() => {
        'pharmacy_id': pharmacy.id,
        'arrival_ms': arrival.millisecondsSinceEpoch,
        'check_in': {
          'lat': checkIn.latitude,
          'lng': checkIn.longitude,
          'acc': checkIn.accuracyMeters,
        },
        'tracking_consent': trackingConsent,
        'photos': [
          for (final photo in photos)
            {
              'kind': photo.kind.name,
              'path': photo.path,
              'taken_at_ms': photo.takenAt.millisecondsSinceEpoch,
            },
        ],
        'records': [for (final record in records.values) _recordToJson(record)],
        'transfers': [
          for (final transfer in transfers)
            {
              'product': transfer.product,
              'distributor': transfer.distributor,
              'quantity': transfer.quantity,
            },
        ],
        'promotions': [for (final promo in promotions) _promotionToJson(promo)],
        'competitors': competitors.text,
        'notes': notes.text,
        'training': training.text,
        'signer_name': signerName.text,
        'signature': [
          for (final stroke in signature.strokes)
            [
              for (final point in stroke) [point.dx, point.dy],
            ],
        ],
        'track': [
          for (final point in track)
            {
              'time_ms': point.time.millisecondsSinceEpoch,
              'lat': point.point.latitude,
              'lng': point.point.longitude,
              'acc': point.point.accuracyMeters,
              'distance': point.distanceFromSiteMeters,
            },
        ],
      };

  static Map<String, Object?> _promotionToJson(Promotion promo) => {
        'kind': promo.kind.name,
        'description': promo.description,
        'product': promo.product,
        'quantity': promo.quantity,
        'bonus_quantity': promo.bonusQuantity,
      };

  static Promotion _promotionFromJson(Map<String, Object?> json) => Promotion(
        kind: PromotionKind.values.byName(json['kind'] as String),
        description: json['description'] as String,
        product: json['product'] as String?,
        quantity: json['quantity'] as int?,
        bonusQuantity: json['bonus_quantity'] as int?,
      );

  static Map<String, Object?> _recordToJson(ProductRecord record) => {
        'product': record.product,
        'displayed': record.displayed,
        'price_visible': record.priceVisible,
        'product_visible': record.productVisible,
        'units': record.units,
        'competition': record.competitionPresent,
        'pop': record.popPresent,
        'out_of_stock': record.outOfStock,
        'photo_path': record.photoPath,
      };

  static ProductRecord _recordFromJson(Map<String, Object?> json) => ProductRecord(
        product: json['product'] as String,
        displayed: json['displayed'] as bool,
        priceVisible: json['price_visible'] as bool,
        productVisible: json['product_visible'] as bool,
        units: json['units'] as int,
        competitionPresent: json['competition'] as bool,
        popPresent: json['pop'] as bool,
        outOfStock: json['out_of_stock'] as bool,
        photoPath: json['photo_path'] as String?,
      );

  static TrackPoint _trackPointFromJson(Map<String, Object?> json) => TrackPoint(
        time: DateTime.fromMillisecondsSinceEpoch(json['time_ms'] as int),
        point: GeoPoint(
          latitude: (json['lat'] as num).toDouble(),
          longitude: (json['lng'] as num).toDouble(),
          accuracyMeters: (json['acc'] as num).toDouble(),
        ),
        distanceFromSiteMeters: (json['distance'] as num).toDouble(),
      );

  bool _released = false;

  /// Libera los controles y el notificador. Solo después de [close] y cuando la
  /// pantalla de la visita ya se desmontó.
  void releaseControls() {
    if (!_closed || _released) return;
    _released = true;
    competitors.dispose();
    notes.dispose();
    training.dispose();
    signerName.dispose();
    signature.dispose();
    super.dispose();
  }
}
