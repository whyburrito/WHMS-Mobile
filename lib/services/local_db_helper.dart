import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/wifi_scan_record.dart';
import '../models/manual_report.dart';

/// SQLite database helper for offline-first telemetry caching and manual reporting.
///
/// Manages local tables for:
/// - `wifi_scans`: automated telemetry (BSSID, RSSI, timestamps, lat/long, sync flag)
/// - `manual_reports`: community reports (campus, floor, room, quality rating, notes, sync flag)
///
/// Uses the singleton pattern to ensure a single SQLite connection.
class LocalDbHelper {
  static const String _databaseName = 'whms_telemetry.db';
  static const int _databaseVersion = 2;

  static const String tableWifiScans = 'wifi_scans';
  static const String tableManualReports = 'manual_reports';

  // Singleton instance
  LocalDbHelper._internal();
  static final LocalDbHelper instance = LocalDbHelper._internal();

  static Database? _database;

  /// Returns the singleton database instance, creating it on first access.
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _databaseName);

    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. Automated telemetry table
    await db.execute('''
      CREATE TABLE $tableWifiScans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bssid TEXT NOT NULL,
        rssi INTEGER NOT NULL,
        timestamp INTEGER NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_wifi_scans_synced ON $tableWifiScans (is_synced)
    ''');

    await db.execute('''
      CREATE INDEX idx_wifi_scans_timestamp ON $tableWifiScans (timestamp)
    ''');

    // 2. Manual community reports table (SRS §3.1.2)
    await db.execute('''
      CREATE TABLE $tableManualReports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        campus TEXT NOT NULL,
        floor TEXT NOT NULL,
        room TEXT NOT NULL,
        signal_quality TEXT NOT NULL,
        notes TEXT,
        timestamp INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_manual_reports_synced ON $tableManualReports (is_synced)
    ''');

    await db.execute('''
      CREATE INDEX idx_manual_reports_timestamp ON $tableManualReports (timestamp)
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Add manual_reports table if upgrading from version 1
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $tableManualReports (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          campus TEXT NOT NULL,
          floor TEXT NOT NULL,
          room TEXT NOT NULL,
          signal_quality TEXT NOT NULL,
          notes TEXT,
          timestamp INTEGER NOT NULL,
          is_synced INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_manual_reports_synced ON $tableManualReports (is_synced)
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_manual_reports_timestamp ON $tableManualReports (timestamp)
      ''');
    }
  }

  // ---------------------------------------------------------------------------
  // Automated Wi-Fi Telemetry CRUD (SRS §3.1.1, §3.1.3)
  // ---------------------------------------------------------------------------

  /// Insert a new telemetry scan record. Returns the auto-generated row ID.
  Future<int> insertScanRecord(WifiScanRecord record) async {
    final db = await database;
    return await db.insert(tableWifiScans, record.toMap());
  }

  /// Insert multiple scan records within a single transaction.
  Future<void> insertBatch(List<WifiScanRecord> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final record in records) {
        batch.insert(tableWifiScans, record.toMap());
      }
      await batch.commit(noResult: true);
    });
  }

  /// Retrieve telemetry records that have not yet been synced to Firestore.
  Future<List<WifiScanRecord>> getUnsyncedRecords({int limit = 50}) async {
    final db = await database;
    final maps = await db.query(
      tableWifiScans,
      where: 'is_synced = ?',
      whereArgs: [0],
      limit: limit,
      orderBy: 'timestamp ASC',
    );
    return maps.map((map) => WifiScanRecord.fromMap(map)).toList();
  }

  /// Mark telemetry records as synced after successful Firestore upload.
  Future<void> markAsSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in ids) {
        batch.update(
          tableWifiScans,
          {'is_synced': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Total count of un-synced telemetry records.
  Future<int> getUnsyncedCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $tableWifiScans WHERE is_synced = 0',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Retrieve all telemetry records.
  Future<List<WifiScanRecord>> getAllRecords() async {
    final db = await database;
    final maps = await db.query(tableWifiScans, orderBy: 'timestamp DESC');
    return maps.map((map) => WifiScanRecord.fromMap(map)).toList();
  }

  /// Delete synced telemetry records older than [cutoff] to reclaim storage.
  Future<int> purgeSyncedRecords(DateTime cutoff) async {
    final db = await database;
    return await db.delete(
      tableWifiScans,
      where: 'is_synced = 1 AND timestamp < ?',
      whereArgs: [cutoff.millisecondsSinceEpoch],
    );
  }

  // ---------------------------------------------------------------------------
  // Manual Community Reports CRUD (SRS §3.1.2, §4.4)
  // ---------------------------------------------------------------------------

  /// Insert a manual report. Returns the generated row ID.
  Future<int> insertManualReport(ManualReport report) async {
    final db = await database;
    return await db.insert(tableManualReports, report.toMap());
  }

  /// Retrieve manual reports awaiting sync.
  Future<List<ManualReport>> getUnsyncedManualReports({int limit = 50}) async {
    final db = await database;
    final maps = await db.query(
      tableManualReports,
      where: 'is_synced = ?',
      whereArgs: [0],
      limit: limit,
      orderBy: 'timestamp ASC',
    );
    return maps.map((map) => ManualReport.fromMap(map)).toList();
  }

  /// Mark manual reports as synced after Firestore batch upload.
  Future<void> markManualReportsAsSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in ids) {
        batch.update(
          tableManualReports,
          {'is_synced': 1},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Return count of un-synced manual reports.
  Future<int> getUnsyncedManualReportsCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $tableManualReports WHERE is_synced = 0',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Retrieve all manual reports (for display or export).
  Future<List<ManualReport>> getAllManualReports() async {
    final db = await database;
    final maps = await db.query(tableManualReports, orderBy: 'timestamp DESC');
    return maps.map((map) => ManualReport.fromMap(map)).toList();
  }

  /// Combined total of all un-synced items across telemetry and reports.
  Future<int> getTotalUnsyncedCount() async {
    final telemetryCount = await getUnsyncedCount();
    final reportsCount = await getUnsyncedManualReportsCount();
    return telemetryCount + reportsCount;
  }

  /// Close database connection.
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
