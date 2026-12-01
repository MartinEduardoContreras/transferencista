import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/geo_point.dart';
import '../models/pharmacy.dart';
import '../models/product_record.dart';
import '../models/track_point.dart';
import '../models/transfer.dart';
import '../models/visit_photo.dart';
import '../services/location_service.dart';
import '../services/movement_tracker.dart';
import '../widgets/signature_pad.dart';

/// Visita en ejecución: ya se registró la llegada, pero todavía no se firma ni se
/// finaliza. Vive en el [AppRepository], así que los datos capturados (productos,
/// fotos, transferencias, textos y trayecto) se conservan aunque la persona salga
/// de la pantalla de la visita y vuelva después.
class VisitDraft extends ChangeNotifier {
  VisitDraft({
    required this.pharmacy,
    required this.arrival,
    required this.checkIn,
    required this.locationService,
  }) : signerName = TextEditingController(text: pharmacy.manager);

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

  final List<VisitPhoto> photos = [];

  /// Productos encontrados, indexados por nombre. El orden es el de registro.
  final Map<String, ProductRecord> records = {};
  final List<Transfer> transfers = [];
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

  void _changed() {
    if (!_closed) notifyListeners();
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
