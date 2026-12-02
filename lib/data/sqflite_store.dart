import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/geo_point.dart';
import '../models/pharmacy.dart';
import '../models/product_record.dart';
import '../models/promotion.dart';
import '../models/track_point.dart';
import '../models/transfer.dart';
import '../models/visit.dart';
import '../models/visit_photo.dart';
import 'local_store.dart';

const _dbName = 'transferencista.db';
const _dbVersion = 10;

/// Promociones, bonificaciones y obsequios de una visita. Se creó en la versión 8.
const _visitPromotionsTable = '''
  CREATE TABLE visit_promotions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,
    description TEXT NOT NULL,
    product TEXT,
    quantity INTEGER,
    bonus_quantity INTEGER
  )''';

/// Visita en ejecución (un solo registro, id = 1), guardada como JSON. Se creó en la
/// versión 7 para no perder la visita si la app se cierra antes de finalizarla.
const _activeVisitTable = '''
  CREATE TABLE active_visit (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    data TEXT NOT NULL
  )''';

/// Transferencias (pedidos) de una visita. Se creó en la versión 4.
const _visitTransfersTable = '''
  CREATE TABLE visit_transfers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE,
    product TEXT NOT NULL,
    distributor TEXT NOT NULL,
    quantity INTEGER NOT NULL
  )''';

/// Tabla de productos por visita. Se creó en la versión 2; `photo_path` se agregó
/// en la versión 3 (ver `onUpgrade`).
const _visitProductsTable = '''
  CREATE TABLE visit_products (
    visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE,
    product TEXT NOT NULL,
    displayed INTEGER NOT NULL DEFAULT 0,
    price_visible INTEGER NOT NULL DEFAULT 0,
    product_visible INTEGER NOT NULL DEFAULT 0,
    units INTEGER NOT NULL DEFAULT 0,
    competition INTEGER NOT NULL DEFAULT 0,
    pop INTEGER NOT NULL DEFAULT 0,
    out_of_stock INTEGER NOT NULL DEFAULT 0,
    photo_path TEXT,
    PRIMARY KEY (visit_id, product)
  )''';

/// Esquema completo de la versión actual. Las columnas `checks`, `inventory`,
/// `top_product`, `new_product` y `recent_products` son de la versión 1 y ya no
/// se usan; se dejan para no reescribir la tabla.
const _schema = <String>[
  '''
  CREATE TABLE pharmacies (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    chain TEXT NOT NULL,
    zone TEXT NOT NULL,
    address TEXT NOT NULL DEFAULT '',
    manager TEXT NOT NULL DEFAULT '',
    priority INTEGER NOT NULL,
    days_since_last_purchase INTEGER,
    top_product TEXT,
    new_product TEXT,
    recent_products TEXT NOT NULL DEFAULT '[]',
    estimated_stock TEXT NOT NULL DEFAULT '{}'
  )''',
  '''
  CREATE TABLE plan_items (
    day TEXT NOT NULL,
    position INTEGER NOT NULL,
    pharmacy_id TEXT NOT NULL,
    PRIMARY KEY (day, position)
  )''',
  '''
  CREATE TABLE visits (
    id TEXT PRIMARY KEY,
    pharmacy_id TEXT NOT NULL,
    arrival_ms INTEGER NOT NULL,
    departure_ms INTEGER NOT NULL,
    finalized INTEGER NOT NULL DEFAULT 1,
    checks TEXT NOT NULL DEFAULT '[]',
    inventory TEXT NOT NULL DEFAULT '{}',
    competitors TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    check_in_lat REAL,
    check_in_lng REAL,
    check_in_acc REAL,
    check_out_lat REAL,
    check_out_lng REAL,
    check_out_acc REAL,
    tracking_consent INTEGER NOT NULL DEFAULT 0,
    signer_name TEXT NOT NULL DEFAULT '',
    signature_path TEXT,
    training_notes TEXT NOT NULL DEFAULT ''
  )''',
  _visitProductsTable,
  _visitTransfersTable,
  '''
  CREATE TABLE visit_photos (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,
    path TEXT NOT NULL,
    taken_at_ms INTEGER NOT NULL
  )''',
  '''
  CREATE TABLE track_points (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE,
    time_ms INTEGER NOT NULL,
    lat REAL NOT NULL,
    lng REAL NOT NULL,
    acc REAL NOT NULL,
    distance REAL NOT NULL
  )''',
  _activeVisitTable,
  _visitPromotionsTable,
];

/// Implementación del almacenamiento local con SQLite (sqflite).
class SqfliteStore implements LocalStore {
  SqfliteStore._(this._db);

  final Database _db;

  /// Abre (o crea) la base de datos del teléfono.
  static Future<SqfliteStore> open({String? directory}) async {
    final dir = directory ?? await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, _dbName),
      version: _dbVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        for (final statement in _schema) {
          await db.execute(statement);
        }
      },
      onUpgrade: (db, oldVersion, _) async {
        // Quien viene de la versión 1 no tenía la tabla: se crea ya con photo_path.
        if (oldVersion < 2) {
          await db.execute(_visitProductsTable);
        } else if (oldVersion < 3) {
          await db.execute('ALTER TABLE visit_products ADD COLUMN photo_path TEXT');
        }
        if (oldVersion < 4) {
          await db.execute(_visitTransfersTable);
        }
        if (oldVersion < 5) {
          await db.execute("ALTER TABLE visits ADD COLUMN signer_name TEXT NOT NULL DEFAULT ''");
          await db.execute('ALTER TABLE visits ADD COLUMN signature_path TEXT');
        }
        if (oldVersion < 6) {
          await db.execute("ALTER TABLE visits ADD COLUMN training_notes TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 7) {
          await db.execute(_activeVisitTable);
        }
        if (oldVersion < 8) {
          await db.execute(_visitPromotionsTable);
        }
        if (oldVersion < 9) {
          // Las visitas anteriores ya estaban finalizadas.
          await _addColumnIfMissing(db, 'visits', 'finalized', 'INTEGER NOT NULL DEFAULT 1');
        }
        if (oldVersion < 10) {
          await _addColumnIfMissing(db, 'visit_promotions', 'bonus_quantity', 'INTEGER');
        }
      },
    );
    return SqfliteStore._(db);
  }

  /// Agrega una columna solo si no existe. Evita fallar al abrir la base de datos
  /// cuando una migración ya se aplicó parcialmente o la tabla se creó con la columna.
  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final exists = columns.any((c) => c['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  @override
  Future<StoreSnapshot> loadSnapshot() async {
    final pharmacyRows = await _db.query('pharmacies');
    final visitRows = await _db.query('visits');
    final productRows = await _db.query('visit_products', orderBy: 'visit_id, product');
    final transferRows = await _db.query('visit_transfers', orderBy: 'id');
    final photoRows = await _db.query('visit_photos', orderBy: 'id');
    final trackRows = await _db.query('track_points', orderBy: 'id');
    final planRows = await _db.query('plan_items', orderBy: 'day, position');
    final activeRows = await _db.query('active_visit');
    final promotionRows = await _db.query('visit_promotions', orderBy: 'id');

    final promotionsByVisit = <String, List<Promotion>>{};
    for (final row in promotionRows) {
      promotionsByVisit.putIfAbsent(row['visit_id'] as String, () => []).add(
            Promotion(
              kind: PromotionKind.values.byName(row['kind'] as String),
              description: row['description'] as String,
              product: row['product'] as String?,
              quantity: row['quantity'] as int?,
              bonusQuantity: row['bonus_quantity'] as int?,
            ),
          );
    }

    final productsByVisit = <String, List<ProductRecord>>{};
    for (final row in productRows) {
      productsByVisit.putIfAbsent(row['visit_id'] as String, () => []).add(
            _productFromRow(row),
          );
    }

    final transfersByVisit = <String, List<Transfer>>{};
    for (final row in transferRows) {
      transfersByVisit.putIfAbsent(row['visit_id'] as String, () => []).add(
            Transfer(
              product: row['product'] as String,
              distributor: row['distributor'] as String,
              quantity: row['quantity'] as int,
            ),
          );
    }

    final photosByVisit = <String, List<VisitPhoto>>{};
    for (final row in photoRows) {
      photosByVisit.putIfAbsent(row['visit_id'] as String, () => []).add(
            VisitPhoto(
              kind: VisitPhotoKind.values.byName(row['kind'] as String),
              path: row['path'] as String,
              takenAt: DateTime.fromMillisecondsSinceEpoch(row['taken_at_ms'] as int),
            ),
          );
    }

    final trackByVisit = <String, List<TrackPoint>>{};
    for (final row in trackRows) {
      trackByVisit.putIfAbsent(row['visit_id'] as String, () => []).add(
            TrackPoint(
              time: DateTime.fromMillisecondsSinceEpoch(row['time_ms'] as int),
              point: GeoPoint(
                latitude: row['lat'] as double,
                longitude: row['lng'] as double,
                accuracyMeters: row['acc'] as double,
              ),
              distanceFromSiteMeters: row['distance'] as double,
            ),
          );
    }

    final plans = <DateTime, List<String>>{};
    for (final row in planRows) {
      final parts = (row['day'] as String).split('-');
      final day = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      plans.putIfAbsent(day, () => []).add(row['pharmacy_id'] as String);
    }

    return StoreSnapshot(
      pharmacies: [for (final row in pharmacyRows) _pharmacyFromRow(row)],
      visits: [
        for (final row in visitRows)
          _visitFromRow(
            row,
            products: productsByVisit[row['id'] as String] ?? const [],
            transfers: transfersByVisit[row['id'] as String] ?? const [],
            photos: photosByVisit[row['id'] as String] ?? const [],
            track: trackByVisit[row['id'] as String] ?? const [],
            promotions: promotionsByVisit[row['id'] as String] ?? const [],
          ),
      ],
      plans: plans,
      activeVisit: _decodeActive(activeRows),
    );
  }

  /// Lee la visita en curso guardada. Si el dato está dañado, devuelve null: la app
  /// debe poder abrirse aunque la visita guardada no se pueda leer.
  static Map<String, Object?>? _decodeActive(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return null;
    try {
      return jsonDecode(rows.single['data'] as String) as Map<String, Object?>;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveActiveVisit(Map<String, Object?> data) async {
    await _db.insert(
      'active_visit',
      {'id': 1, 'data': jsonEncode(data)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> clearActiveVisit() async {
    await _db.delete('active_visit');
  }

  @override
  Future<void> savePharmacy(Pharmacy pharmacy) async {
    await _db.insert(
      'pharmacies',
      {
        'id': pharmacy.id,
        'name': pharmacy.name,
        'chain': pharmacy.chain,
        'zone': pharmacy.zone,
        'address': pharmacy.address,
        'manager': pharmacy.manager,
        'priority': pharmacy.priority,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> savePlan(DateTime day, List<String> pharmacyIds) async {
    final key = dayKey(day);
    await _db.transaction((txn) async {
      await txn.delete('plan_items', where: 'day = ?', whereArgs: [key]);
      for (var i = 0; i < pharmacyIds.length; i++) {
        await txn.insert('plan_items', {
          'day': key,
          'position': i,
          'pharmacy_id': pharmacyIds[i],
        });
      }
    });
  }

  @override
  Future<void> saveVisit(Visit visit) async {
    await _db.transaction((txn) async {
      await txn.insert(
        'visits',
        {
          'id': visit.id,
          'pharmacy_id': visit.pharmacyId,
          'arrival_ms': visit.arrival.millisecondsSinceEpoch,
          // Sin salida, la columna guarda la llegada; el indicador `finalized` dice si aplica.
          'departure_ms': (visit.departure ?? visit.arrival).millisecondsSinceEpoch,
          'finalized': visit.finalized ? 1 : 0,
          'competitors': visit.competitors,
          'notes': visit.notes,
          'check_in_lat': visit.checkIn?.latitude,
          'check_in_lng': visit.checkIn?.longitude,
          'check_in_acc': visit.checkIn?.accuracyMeters,
          'check_out_lat': visit.checkOut?.latitude,
          'check_out_lng': visit.checkOut?.longitude,
          'check_out_acc': visit.checkOut?.accuracyMeters,
          'tracking_consent': visit.trackingConsent ? 1 : 0,
          'signer_name': visit.signerName,
          'signature_path': visit.signaturePath,
        'training_notes': visit.trainingNotes,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      await txn.delete('visit_products', where: 'visit_id = ?', whereArgs: [visit.id]);
      for (final record in visit.products) {
        await txn.insert('visit_products', {
          'visit_id': visit.id,
          'product': record.product,
          'displayed': record.displayed ? 1 : 0,
          'price_visible': record.priceVisible ? 1 : 0,
          'product_visible': record.productVisible ? 1 : 0,
          'units': record.units,
          'competition': record.competitionPresent ? 1 : 0,
          'pop': record.popPresent ? 1 : 0,
          'out_of_stock': record.outOfStock ? 1 : 0,
          'photo_path': record.photoPath,
        });
      }

      await txn.delete('visit_transfers', where: 'visit_id = ?', whereArgs: [visit.id]);
      for (final transfer in visit.transfers) {
        await txn.insert('visit_transfers', {
          'visit_id': visit.id,
          'product': transfer.product,
          'distributor': transfer.distributor,
          'quantity': transfer.quantity,
        });
      }

      await txn.delete('visit_promotions', where: 'visit_id = ?', whereArgs: [visit.id]);
      for (final promo in visit.promotions) {
        await txn.insert('visit_promotions', {
          'visit_id': visit.id,
          'kind': promo.kind.name,
          'description': promo.description,
          'product': promo.product,
          'quantity': promo.quantity,
          'bonus_quantity': promo.bonusQuantity,
        });
      }

      await txn.delete('visit_photos', where: 'visit_id = ?', whereArgs: [visit.id]);
      for (final photo in visit.photos) {
        await txn.insert('visit_photos', {
          'visit_id': visit.id,
          'kind': photo.kind.name,
          'path': photo.path,
          'taken_at_ms': photo.takenAt.millisecondsSinceEpoch,
        });
      }

      await txn.delete('track_points', where: 'visit_id = ?', whereArgs: [visit.id]);
      for (final point in visit.track) {
        await txn.insert('track_points', {
          'visit_id': visit.id,
          'time_ms': point.time.millisecondsSinceEpoch,
          'lat': point.point.latitude,
          'lng': point.point.longitude,
          'acc': point.point.accuracyMeters,
          'distance': point.distanceFromSiteMeters,
        });
      }

      // La visita ya está guardada: deja de estar en ejecución, en la misma transacción.
      await txn.delete('active_visit');
    });
  }

  static Pharmacy _pharmacyFromRow(Map<String, Object?> row) {
    return Pharmacy(
      id: row['id'] as String,
      name: row['name'] as String,
      chain: row['chain'] as String,
      zone: row['zone'] as String,
      address: row['address'] as String,
      manager: row['manager'] as String,
      priority: row['priority'] as int,
    );
  }

  static ProductRecord _productFromRow(Map<String, Object?> row) {
    return ProductRecord(
      product: row['product'] as String,
      displayed: (row['displayed'] as int) == 1,
      priceVisible: (row['price_visible'] as int) == 1,
      productVisible: (row['product_visible'] as int) == 1,
      units: row['units'] as int,
      competitionPresent: (row['competition'] as int) == 1,
      popPresent: (row['pop'] as int) == 1,
      outOfStock: (row['out_of_stock'] as int) == 1,
      photoPath: row['photo_path'] as String?,
    );
  }

  static Visit _visitFromRow(
    Map<String, Object?> row, {
    required List<ProductRecord> products,
    required List<Transfer> transfers,
    required List<VisitPhoto> photos,
    required List<TrackPoint> track,
    required List<Promotion> promotions,
  }) {
    GeoPoint? geo(String latKey, String lngKey, String accKey) {
      final lat = row[latKey] as double?;
      final lng = row[lngKey] as double?;
      if (lat == null || lng == null) return null;
      return GeoPoint(
        latitude: lat,
        longitude: lng,
        accuracyMeters: (row[accKey] as num?)?.toDouble() ?? 0,
      );
    }

    return Visit(
      id: row['id'] as String,
      pharmacyId: row['pharmacy_id'] as String,
      arrival: DateTime.fromMillisecondsSinceEpoch(row['arrival_ms'] as int),
      departure: (row['finalized'] as int? ?? 1) == 1
          ? DateTime.fromMillisecondsSinceEpoch(row['departure_ms'] as int)
          : null,
      products: products,
      transfers: transfers,
      competitors: row['competitors'] as String,
      notes: row['notes'] as String,
      checkIn: geo('check_in_lat', 'check_in_lng', 'check_in_acc'),
      checkOut: geo('check_out_lat', 'check_out_lng', 'check_out_acc'),
      photos: photos,
      trackingConsent: (row['tracking_consent'] as int) == 1,
      track: track,
      signerName: (row['signer_name'] as String?) ?? '',
      signaturePath: row['signature_path'] as String?,
      trainingNotes: (row['training_notes'] as String?) ?? '',
      promotions: promotions,
    );
  }
}
