import 'package:material_ui/material_ui.dart';

import '../models/pharmacy.dart';
import '../models/product_record.dart';
import '../models/visit.dart';
import '../services/location_service.dart';
import 'local_store.dart';
import 'product_catalog.dart';
import 'visit_draft.dart';

/// Inicio del día (00:00 local) para usarlo como clave de fecha.
DateTime startOfDay(DateTime date) => DateTime(date.year, date.month, date.day);

/// Repositorio de la app. Mantiene los datos en memoria para la interfaz y los
/// guarda en el [LocalStore] (SQLite en el teléfono) en cada cambio.
class AppRepository extends ChangeNotifier {
  AppRepository({
    required List<Pharmacy> pharmacies,
    List<Visit> visits = const [],
    Map<DateTime, List<String>> plans = const {},
    LocalStore? store,
  })  : _pharmacies = List.of(pharmacies),
        _visits = List.of(visits),
        _plans = {
          for (final entry in plans.entries)
            startOfDay(entry.key): List.of(entry.value),
        },
        _store = store ?? MemoryStore();

  /// Abre el repositorio desde el almacenamiento local. No carga datos de prueba:
  /// la app inicia limpia y solo muestra lo que se registra. Si la app se cerró con
  /// una visita en ejecución, la retoma tal como quedó guardada.
  static Future<AppRepository> open(
    LocalStore store, {
    required LocationService locationService,
  }) async {
    final snapshot = await store.loadSnapshot();
    final repository = AppRepository(
      pharmacies: snapshot.pharmacies,
      visits: snapshot.visits,
      plans: snapshot.plans,
      store: store,
    );
    final saved = snapshot.activeVisit;
    if (saved != null) {
      try {
        final pharmacy = repository.pharmacyById(saved['pharmacy_id'] as String);
        if (pharmacy != null) {
          final draft = VisitDraft.fromJson(
            saved,
            pharmacy: pharmacy,
            locationService: locationService,
          );
          repository._activeVisit = draft;
          repository._watchActive(draft);
        }
      } catch (error) {
        // Datos dañados: la app debe abrir igual. La visita guardada se descarta.
        debugPrint('Visita en curso no se pudo leer, se descarta: $error');
        await store.clearActiveVisit();
      }
    }
    return repository;
  }

  // Escrituras al almacenamiento local, en orden. Así una visita terminada no
  // puede quedar "en ejecución" por una escritura pendiente de la visita anterior.
  Future<void> _queue = Future.value();

  // Evita encolar muchas escrituras seguidas de la visita en ejecución: la que se
  // ejecuta siempre guarda el estado más reciente.
  bool _activeWriteQueued = false;

  /// Espera a que se guarden los cambios pendientes (útil en pruebas).
  Future<void> get pendingWrites => _queue;

  Future<void> _enqueue(Future<void> Function() write) {
    final next = _queue.then((_) => write());
    _queue = next.catchError((Object error) {
      debugPrint('No se pudo guardar en el teléfono: $error');
    });
    return next;
  }

  void _queueActiveWrite() {
    if (_activeWriteQueued) return;
    _activeWriteQueued = true;
    _enqueue(() async {
      _activeWriteQueued = false;
      final draft = _activeVisit;
      if (draft == null) {
        await _store.clearActiveVisit();
      } else {
        await _store.saveActiveVisit(draft.toJson());
      }
    }).catchError((Object error) {
      debugPrint('No se pudo guardar la visita en curso: $error');
    });
  }

  /// Cada cambio de la visita en ejecución se guarda en el teléfono.
  void _watchActive(VisitDraft draft) {
    draft.onDataChanged = () {
      if (identical(_activeVisit, draft)) _queueActiveWrite();
    };
  }

  final List<Pharmacy> _pharmacies;
  final List<Visit> _visits;
  final LocalStore _store;

  /// Plan de visitas por día: lista de ids de farmacia en orden de visita.
  final Map<DateTime, List<String>> _plans;

  /// Visita en ejecución (con llegada registrada, sin finalizar). Solo puede haber una.
  VisitDraft? _activeVisit;

  VisitDraft? get activeVisit => _activeVisit;

  /// La visita en ejecución si es de [pharmacy]; null en otro caso.
  VisitDraft? activeVisitFor(Pharmacy pharmacy) =>
      _activeVisit?.pharmacy.id == pharmacy.id ? _activeVisit : null;

  /// Inicia la visita en ejecución. Mientras exista, la persona puede salir y volver.
  void beginVisit(VisitDraft draft) {
    _activeVisit = draft;
    _watchActive(draft);
    notifyListeners();
    _queueActiveWrite();
  }

  /// Descarta la visita en ejecución sin guardarla.
  void discardActiveVisit() {
    final draft = _activeVisit;
    _activeVisit = null;
    notifyListeners();
    _queueActiveWrite();
    draft?.close();
  }

  /// Productos del catálogo (productos.xlsx) que se registran en la visita y en
  /// las transferencias.
  List<String> get catalog => productCatalog;

  /// Todas las farmacias, ordenadas por nombre.
  List<Pharmacy> get pharmacies {
    final sorted = List.of(_pharmacies)..sort((a, b) => a.name.compareTo(b.name));
    return List.unmodifiable(sorted);
  }

  /// Todas las farmacias por prioridad (1 = más alta).
  List<Pharmacy> get route {
    final sorted = List.of(_pharmacies)
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return sorted;
  }

  /// Todas las visitas, de la más reciente a la más antigua.
  List<Visit> get visits {
    final sorted = List.of(_visits)
      ..sort((a, b) => b.arrival.compareTo(a.arrival));
    return List.unmodifiable(sorted);
  }

  /// Ids de farmacias planeadas para [day], en orden de visita.
  List<String> planIds(DateTime day) =>
      List.unmodifiable(_plans[startOfDay(day)] ?? const <String>[]);

  /// Farmacias planeadas para [day], en orden de visita.
  List<Pharmacy> planFor(DateTime day) {
    final result = <Pharmacy>[];
    for (final id in planIds(day)) {
      final pharmacy = pharmacyById(id);
      if (pharmacy != null) result.add(pharmacy);
    }
    return result;
  }

  /// Reemplaza el plan de [day] con los ids dados, en ese orden.
  Future<void> setPlan(DateTime day, List<String> pharmacyIds) async {
    final key = startOfDay(day);
    if (pharmacyIds.isEmpty) {
      _plans.remove(key);
    } else {
      _plans[key] = List.of(pharmacyIds);
    }
    notifyListeners();
    await _store.savePlan(key, pharmacyIds);
  }

  /// Si el plan de [day] se puede reemplazar: no es un día pasado y ninguna
  /// farmacia de ese plan tiene visita realizada o en curso.
  bool canReplacePlanOn(DateTime day) {
    final key = startOfDay(day);
    if (key.isBefore(startOfDay(DateTime.now()))) return false;
    return !planFor(key).any(
      (p) => hasVisitRecordOn(p, key) || isVisitInProgressOn(p, key),
    );
  }

  /// Copia el plan de [from] a cada día de [targets], reemplazando el plan de esos días.
  /// No copia a los días que no se pueden reemplazar (ver [canReplacePlanOn]) ni al
  /// día de origen. Devuelve los días que se omitieron.
  Future<List<DateTime>> copyPlan(DateTime from, Iterable<DateTime> targets) async {
    final source = startOfDay(from);
    final ids = planIds(source);
    final skipped = <DateTime>[];
    for (final target in targets.map(startOfDay)) {
      if (target == source) continue;
      if (!canReplacePlanOn(target)) {
        skipped.add(target);
        continue;
      }
      await setPlan(target, ids);
    }
    return skipped;
  }

  Pharmacy? pharmacyById(String id) {
    final matches = _pharmacies.where((p) => p.id == id);
    return matches.isEmpty ? null : matches.first;
  }

  bool wasVisitedToday(Pharmacy pharmacy) => wasVisitedOn(pharmacy, DateTime.now());

  /// Si la farmacia tiene una visita registrada en el día [day].
  bool wasVisitedOn(Pharmacy pharmacy, DateTime day) {
    return _visits.any(
      (v) => v.finalized && v.pharmacyId == pharmacy.id && _isSameDay(v.arrival, day),
    );
  }

  /// Si la farmacia tiene algún registro de visita en el día [day]: finalizada o
  /// cerrada sin finalizar. Sirve para bloquear el plan de ese día.
  bool hasVisitRecordOn(Pharmacy pharmacy, DateTime day) {
    return _visits.any(
      (v) => v.pharmacyId == pharmacy.id && _isSameDay(v.arrival, day),
    );
  }

  /// Si hay una visita en ejecución de la farmacia el día [day].
  bool isVisitInProgressOn(Pharmacy pharmacy, DateTime day) {
    final active = activeVisitFor(pharmacy);
    return active != null && _isSameDay(active.arrival, day);
  }

  Visit? lastVisit(Pharmacy pharmacy) {
    final visits = _visits.where((v) => v.pharmacyId == pharmacy.id).toList()
      ..sort((a, b) => b.arrival.compareTo(a.arrival));
    return visits.isEmpty ? null : visits.first;
  }

  /// Último registro de [product] en la farmacia, buscando en las visitas
  /// de la más reciente a la más antigua. Null si nunca se registró.
  ProductHistoryEntry? lastProductRecord(Pharmacy pharmacy, String product) {
    for (final visit in visits) {
      if (visit.pharmacyId != pharmacy.id) continue;
      for (final record in visit.products) {
        if (record.product == product) {
          return ProductHistoryEntry(date: visit.arrival, record: record);
        }
      }
    }
    return null;
  }

  String newPharmacyId() => 'ph-${DateTime.now().microsecondsSinceEpoch}';

  Future<void> addPharmacy(Pharmacy pharmacy) async {
    _pharmacies.add(pharmacy);
    notifyListeners();
    await _store.savePharmacy(pharmacy);
  }

  /// Reemplaza los datos de una farmacia existente, identificada por su id.
  Future<void> updatePharmacy(Pharmacy pharmacy) async {
    final index = _pharmacies.indexWhere((p) => p.id == pharmacy.id);
    if (index < 0) return;
    _pharmacies[index] = pharmacy;
    notifyListeners();
    await _store.savePharmacy(pharmacy);
  }

  /// Guarda una visita terminada. Si era la visita en ejecución de esa farmacia,
  /// la cierra.
  Future<void> saveVisit(Visit visit) async {
    _visits.add(visit);
    final finished = _activeVisit?.pharmacy.id == visit.pharmacyId ? _activeVisit : null;
    if (finished != null) _activeVisit = null;
    notifyListeners();
    await _enqueue(() => _store.saveVisit(visit));
    finished?.close();
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
