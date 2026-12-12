import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class HealthStore {
  HealthStore._();
  static final HealthStore instance = HealthStore._();
  Database? _db;

  Future<void> open() async {
    if (_db != null) return;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'vitalia_health.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE health_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type TEXT NOT NULL,
            recorded_at TEXT NOT NULL,
            glucose_mg_dl REAL,
            timing TEXT,
            meal TEXT,
            minutes_after_meal INTEGER,
            systolic_mmhg INTEGER,
            diastolic_mmhg INTEGER,
            pulse_bpm INTEGER,
            notes TEXT,
            source TEXT NOT NULL DEFAULT 'manual',
            sync_status TEXT NOT NULL DEFAULT 'pending'
          )
        ''');
        await db.execute('CREATE INDEX idx_health_entries_recorded_at ON health_entries(recorded_at DESC)');
        await db.execute('CREATE INDEX idx_health_entries_sync_status ON health_entries(sync_status)');
      },
    );
  }

  Future<void> addGlucose({
    required double value, required String timing, required String meal,
    int? minutesAfterMeal, required String notes, required DateTime recordedAt,
  }) async {
    await _db!.insert('health_entries', {
      'type': 'glucose', 'recorded_at': recordedAt.toIso8601String(),
      'glucose_mg_dl': value, 'timing': timing, 'meal': meal,
      'minutes_after_meal': minutesAfterMeal, 'notes': notes,
      'source': 'manual', 'sync_status': 'pending',
    });
  }

  Future<void> addBloodPressure({
    required int systolic, required int diastolic, int? pulse,
    required String notes, required DateTime recordedAt,
  }) async {
    await _db!.insert('health_entries', {
      'type': 'blood_pressure', 'recorded_at': recordedAt.toIso8601String(),
      'systolic_mmhg': systolic, 'diastolic_mmhg': diastolic,
      'pulse_bpm': pulse, 'notes': notes,
      'source': 'manual', 'sync_status': 'pending',
    });
  }

  Future<List<Map<String, Object?>>> latestEntries({int limit = 30}) async =>
      _db!.query('health_entries', orderBy: 'recorded_at DESC', limit: limit);
}
