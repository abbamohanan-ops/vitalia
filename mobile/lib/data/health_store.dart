import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'health_record_codec.dart';

class HealthStore {
  HealthStore._();
  static final HealthStore instance = HealthStore._();
  static const _uuid = Uuid();
  Database? _db;

  Future<void> open() async {
    if (_db != null) return;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'vitalia_health.db'),
      version: 6,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE health_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            client_record_id TEXT NOT NULL UNIQUE,
            profile_id TEXT,
            type TEXT NOT NULL,
            recorded_at TEXT NOT NULL,
            glucose_mg_dl REAL,
            weight_kg REAL,
            detail TEXT,
            duration_minutes INTEGER,
            timing TEXT,
            meal TEXT,
            minutes_after_meal INTEGER,
            systolic_mmhg INTEGER,
            diastolic_mmhg INTEGER,
            pulse_bpm INTEGER,
            notes TEXT,
            quantity REAL,
            quantity_unit TEXT,
            metric_name TEXT,
            metric_value REAL,
            metric_unit TEXT,
            intensity TEXT,
            distance_km REAL,
            lab_test_name TEXT,
            lab_value TEXT,
            lab_unit TEXT,
            lab_reference_range TEXT,
            lab_status TEXT,
            source TEXT NOT NULL DEFAULT 'manual',
            sync_status TEXT NOT NULL DEFAULT 'pending',
            sync_error TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_health_entries_recorded_at ON health_entries(recorded_at DESC)');
        await db.execute('CREATE INDEX idx_health_entries_sync_status ON health_entries(sync_status)');
        await db.execute('CREATE INDEX idx_health_entries_profile ON health_entries(profile_id, recorded_at DESC)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE health_entries ADD COLUMN client_record_id TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN profile_id TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN sync_error TEXT');
          await db.execute("ALTER TABLE health_entries ADD COLUMN created_at TEXT NOT NULL DEFAULT ''");
          await db.execute("ALTER TABLE health_entries ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''");
          final oldRows = await db.query('health_entries', columns: ['id']);
          for (final row in oldRows) {
            final id = row['id'] as int;
            final now = DateTime.now().toUtc().toIso8601String();
            await db.update('health_entries', {
              'client_record_id': _uuid.v4(),
              'created_at': now,
              'updated_at': now,
            }, where: 'id = ?', whereArgs: [id]);
          }
          await db.execute('CREATE UNIQUE INDEX idx_health_entries_client_id ON health_entries(client_record_id)');
          await db.execute('CREATE INDEX idx_health_entries_profile ON health_entries(profile_id, recorded_at DESC)');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE health_entries ADD COLUMN weight_kg REAL');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE health_entries ADD COLUMN detail TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN duration_minutes INTEGER');
        }
        if (oldVersion < 6) {
          await db.execute('ALTER TABLE health_entries ADD COLUMN quantity REAL');
          await db.execute('ALTER TABLE health_entries ADD COLUMN quantity_unit TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN metric_name TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN metric_value REAL');
          await db.execute('ALTER TABLE health_entries ADD COLUMN metric_unit TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN intensity TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN distance_km REAL');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE health_entries ADD COLUMN lab_test_name TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN lab_value TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN lab_unit TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN lab_reference_range TEXT');
          await db.execute('ALTER TABLE health_entries ADD COLUMN lab_status TEXT');
        }
      },
    );
  }

  /// Imports a previously confirmed reading exactly once using a stable client ID.
  Future<void> ensureKnownGlucoseReading() async {
    const clientId = '00000000-0000-4000-8000-000000000350';
    final existing = await _db!.query(
      'health_entries',
      columns: ['id'],
      where: 'client_record_id = ?',
      whereArgs: [clientId],
      limit: 1,
    );
    if (existing.isNotEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _db!.insert('health_entries', {
      'client_record_id': clientId,
      'profile_id': null,
      'type': 'glucose',
      'recorded_at': DateTime.utc(2026, 12, 13, 10, 20).toIso8601String(),
      'glucose_mg_dl': 112.0,
      'timing': 'After meal',
      'meal': 'Lunch',
      'minutes_after_meal': 120,
      'notes': 'Confirmed historical reading; entered during Vitalia setup.',
      'source': 'manual',
      'sync_status': 'pending',
      'sync_error': null,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> addGlucose({
    required double value, required String timing, String? meal,
    int? minutesAfterMeal, required String notes, required DateTime recordedAt,
  }) async {
    await _insert({
      'type': 'glucose', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt),
      'glucose_mg_dl': value, 'timing': timing, 'meal': meal,
      'minutes_after_meal': minutesAfterMeal, 'notes': notes,
    });
  }

  Future<void> addBloodPressure({
    required int systolic, required int diastolic, int? pulse,
    required String notes, required DateTime recordedAt,
  }) async {
    await _insert({
      'type': 'blood_pressure', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt),
      'systolic_mmhg': systolic, 'diastolic_mmhg': diastolic,
      'pulse_bpm': pulse, 'notes': notes,
    });
  }

  Future<void> addWeight({required double value, required String notes, required DateTime recordedAt}) async {
    await _insert({'type': 'weight', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt), 'weight_kg': value, 'notes': notes});
  }

  Future<void> addMeal({required String detail, required double quantity, required String quantityUnit, required String meal, required String notes, required DateTime recordedAt}) async {
    await _insert({'type': 'meal', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt), 'detail': detail, 'quantity': quantity, 'quantity_unit': quantityUnit, 'meal': meal, 'notes': notes});
  }

  Future<void> addVitalMetric({required String name, required double value, required String unit, required String notes, required DateTime recordedAt}) async {
    await _insert({'type': 'vital_metric', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt), 'metric_name': name, 'metric_value': value, 'metric_unit': unit, 'notes': notes});
  }

  Future<void> addSymptom({required String detail, required String notes, required DateTime recordedAt}) async {
    await _insert({'type': 'symptom', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt), 'detail': detail, 'notes': notes});
  }

  Future<void> addExercise({required String detail, required int durationMinutes, required String intensity, double? distanceKm, required String notes, required DateTime recordedAt}) async {
    await _insert({'type': 'exercise', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt), 'detail': detail, 'duration_minutes': durationMinutes, 'intensity': intensity, 'distance_km': distanceKm, 'notes': notes});
  }

  Future<void> addNote({required String detail, required String notes, required DateTime recordedAt}) async {
    await _insert({'type': 'note', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt), 'detail': detail, 'notes': notes});
  }

  Future<void> addLabResult({
    required String testName, required String value, required String unit,
    required String referenceRange, required String status, required String notes,
    required DateTime recordedAt,
  }) async {
    await _insert({
      'type': 'lab_result', 'recorded_at': HealthRecordCodec.utcTimestamp(recordedAt),
      'lab_test_name': testName, 'lab_value': value, 'lab_unit': unit,
      'lab_reference_range': referenceRange, 'lab_status': status, 'notes': notes,
    });
  }

  Future<void> _insert(Map<String, Object?> values) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _db!.insert('health_entries', {
      ...values,
      'client_record_id': _uuid.v4(),
      'profile_id': null,
      'source': 'manual',
      'sync_status': 'pending',
      'sync_error': null,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> latestEntries({int limit = 30}) async =>
      _db!.query('health_entries', orderBy: 'recorded_at DESC', limit: limit);

  Future<List<Map<String, Object?>>> pendingEntries({int limit = 100}) async =>
      _db!.query('health_entries', where: "sync_status IN ('pending', 'error')", orderBy: 'created_at ASC', limit: limit);

  Future<void> importCloudEntry(Map<String, Object?> entry) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _db!.insert(
      'health_entries',
      {
        ...entry,
        'sync_status': 'synced',
        'sync_error': null,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> markSynced(String clientRecordId, String profileId) async {
    await _db!.update('health_entries', {
      'profile_id': profileId, 'sync_status': 'synced',
      'sync_error': null, 'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: 'client_record_id = ?', whereArgs: [clientRecordId]);
  }

  Future<void> markSyncError(String clientRecordId, String message) async {
    await _db!.update('health_entries', {
      'sync_status': 'error', 'sync_error': message,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: 'client_record_id = ?', whereArgs: [clientRecordId]);
  }
}
