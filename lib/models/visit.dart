import 'geo_point.dart';
import 'product_record.dart';
import 'promotion.dart';
import 'track_point.dart';
import 'transfer.dart';
import 'visit_photo.dart';

/// Registro de una visita a una farmacia.
class Visit {
  const Visit({
    required this.id,
    required this.pharmacyId,
    required this.arrival,
    this.departure,
    this.products = const [],
    this.transfers = const [],
    this.competitors = '',
    this.notes = '',
    this.checkIn,
    this.checkOut,
    this.photos = const [],
    this.trackingConsent = false,
    this.track = const [],
    this.signerName = '',
    this.signaturePath,
    this.trainingNotes = '',
    this.promotions = const [],
  });

  final String id;
  final String pharmacyId;

  /// Hora del check-in (llegada). Coincide con la ubicación de [checkIn].
  final DateTime arrival;

  /// Hora de salida. Null cuando la visita se cerró sin finalizar: no tuvo firma ni
  /// check-out, y no tiene duración.
  final DateTime? departure;

  /// Si la visita se finalizó (firmada y con check-out). Una visita cerrada sin
  /// finalizar no cuenta como visitada.
  bool get finalized => departure != null;

  /// Ubicación GPS al llegar y al salir de la farmacia.
  final GeoPoint? checkIn;
  final GeoPoint? checkOut;

  /// Productos revisados en esta visita, con lo que se encontró de cada uno.
  final List<ProductRecord> products;

  /// Pedidos (transferencias) registrados en esta visita. Puede haber varios.
  final List<Transfer> transfers;
  final String competitors;
  final String notes;

  /// Fotos de exhibición tomadas durante la visita.
  final List<VisitPhoto> photos;

  /// La transferencista aceptó el registro de trayecto al iniciar la visita.
  final bool trackingConsent;

  /// Puntos registrados cuando la persona se alejó más de 500 m de la farmacia.
  final List<TrackPoint> track;

  /// Nombre del responsable de la droguería que firma la visita.
  final String signerName;

  /// Ruta del PNG con la firma del responsable.
  final String? signaturePath;

  /// Detalles de la capacitación realizada en la farmacia (texto libre).
  final String trainingNotes;

  /// Promociones, bonificaciones y obsequios aplicados en la visita.
  final List<Promotion> promotions;

  /// Duración de la visita, o null si no se finalizó.
  Duration? get duration => departure?.difference(arrival);
}
