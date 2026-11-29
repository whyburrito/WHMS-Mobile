import 'dart:async';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/campus_room.dart';
import '../models/wifi_scan_record.dart';
import '../models/manual_report.dart';

/// SQLite database helper for offline-first telemetry caching, manual reporting,
/// and cached campus layout / access point metadata.
///
/// Manages local tables for:
/// - `wifi_scans`: automated telemetry (BSSID, SSID, RSSI, frequency, linkSpeedMbps,
///   downloadMbps, latencyMs, room, floorPlanId, x, y, timestamp, sync flag)
/// - `manual_reports`: community reports (campus, floor, room, floorPlanId, x, y,
///   quality rating, notes, sync flag)
/// - `cached_floor_plans`: latest admin-configured floor plans & room zones from Firestore
/// - `cached_access_points`: latest registered APs from Firestore
class LocalDbHelper {
  static const String _databaseName = 'whms_telemetry.db';
  static const int _databaseVersion = 7;

  static const String tableWifiScans = 'wifi_scans';
  static const String tableManualReports = 'manual_reports';
  static const String tableCachedFloorPlans = 'cached_floor_plans';
  static const String tableCachedAccessPoints = 'cached_access_points';
  static const String tableAppPreferences = 'app_preferences';

  // Singleton instance
  LocalDbHelper._internal();
  static final LocalDbHelper instance = LocalDbHelper._internal();

  static Database? _database;

  final StreamController<void> _dbChangeController =
      StreamController<void>.broadcast();

  /// Emits whenever local SQLite data changes (insert, sync mark, or purge).
  Stream<void> get onDatabaseChanged => _dbChangeController.stream;

  void _notifyChange() {
    if (!_dbChangeController.isClosed) {
      _dbChangeController.add(null);
    }
  }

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
        record_id TEXT NOT NULL,
        bssid TEXT NOT NULL,
        ssid TEXT NOT NULL DEFAULT '<hidden>',
        rssi INTEGER NOT NULL,
        frequency INTEGER NOT NULL DEFAULT 0,
        link_speed_mbps INTEGER,
        download_mbps REAL,
        latency_ms INTEGER,
        timestamp INTEGER NOT NULL,
        campus TEXT NOT NULL DEFAULT 'CIIT Interweave',
        floor TEXT NOT NULL DEFAULT '5th Floor',
        room TEXT NOT NULL DEFAULT 'Room 501',
        floor_plan_id TEXT NOT NULL DEFAULT 'campus-building-fl5',
        x REAL NOT NULL DEFAULT 677.5,
        y REAL NOT NULL DEFAULT 690.0,
        latitude REAL NOT NULL DEFAULT 690.0,
        longitude REAL NOT NULL DEFAULT 677.5,
        session_id TEXT NOT NULL DEFAULT 'session',
        user_id TEXT NOT NULL DEFAULT 'anonymous',
        location_source TEXT NOT NULL DEFAULT 'manual',
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_wifi_scans_synced ON $tableWifiScans (is_synced)
    ''');

    await db.execute('''
      CREATE INDEX idx_wifi_scans_timestamp ON $tableWifiScans (timestamp)
    ''');

    await db.execute('''
      CREATE INDEX idx_wifi_scans_room ON $tableWifiScans (floor, room)
    ''');

    // 2. Manual community reports table
    await db.execute('''
      CREATE TABLE $tableManualReports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        record_id TEXT NOT NULL,
        campus TEXT NOT NULL,
        floor TEXT NOT NULL,
        room TEXT NOT NULL,
        floor_plan_id TEXT NOT NULL DEFAULT 'campus-building-fl5',
        x REAL NOT NULL DEFAULT 677.5,
        y REAL NOT NULL DEFAULT 690.0,
        signal_quality TEXT NOT NULL,
        notes TEXT,
        timestamp INTEGER NOT NULL,
        user_id TEXT NOT NULL DEFAULT 'anonymous',
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_manual_reports_synced ON $tableManualReports (is_synced)
    ''');

    await db.execute('''
      CREATE INDEX idx_manual_reports_timestamp ON $tableManualReports (timestamp)
    ''');

    await db.execute('''
      CREATE INDEX idx_manual_reports_room ON $tableManualReports (floor, room)
    ''');

    // 3. Offline cache tables for admin-managed floorPlans & access_points
    await db.execute('''
      CREATE TABLE $tableCachedFloorPlans (
        floor_plan_id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableCachedAccessPoints (
        bssid TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    // 4. Key-value app preferences (onboarding flag, dark mode)
    await db.execute('''
      CREATE TABLE $tableAppPreferences (
        pref_key TEXT PRIMARY KEY,
        pref_value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $tableManualReports (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          record_id TEXT NOT NULL DEFAULT '',
          campus TEXT NOT NULL,
          floor TEXT NOT NULL,
          room TEXT NOT NULL,
          floor_plan_id TEXT NOT NULL DEFAULT 'campus-building-fl5',
          x REAL NOT NULL DEFAULT 677.5,
          y REAL NOT NULL DEFAULT 690.0,
          signal_quality TEXT NOT NULL,
          notes TEXT,
          timestamp INTEGER NOT NULL,
          user_id TEXT NOT NULL DEFAULT 'anonymous',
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

    if (oldVersion < 3) {
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'record_id',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'ssid',
        "TEXT NOT NULL DEFAULT '<hidden>'",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'frequency',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'campus',
        "TEXT NOT NULL DEFAULT 'CIIT Interweave'",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'floor',
        "TEXT NOT NULL DEFAULT '5th Floor'",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'room',
        "TEXT NOT NULL DEFAULT 'Room 501'",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'floor_plan_id',
        "TEXT NOT NULL DEFAULT 'campus-building-fl5'",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'x',
        'REAL NOT NULL DEFAULT 677.5',
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'y',
        'REAL NOT NULL DEFAULT 690.0',
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'session_id',
        "TEXT NOT NULL DEFAULT 'session'",
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'user_id',
        "TEXT NOT NULL DEFAULT 'anonymous'",
      );

      await _addColumnIfMissing(
        db,
        tableManualReports,
        'record_id',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        tableManualReports,
        'floor_plan_id',
        "TEXT NOT NULL DEFAULT 'campus-building-fl5'",
      );
      await _addColumnIfMissing(
        db,
        tableManualReports,
        'x',
        'REAL NOT NULL DEFAULT 677.5',
      );
      await _addColumnIfMissing(
        db,
        tableManualReports,
        'y',
        'REAL NOT NULL DEFAULT 690.0',
      );
      await _addColumnIfMissing(
        db,
        tableManualReports,
        'user_id',
        "TEXT NOT NULL DEFAULT 'anonymous'",
      );
    }

    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'link_speed_mbps',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'download_mbps',
        'REAL',
      );
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'latency_ms',
        'INTEGER',
      );
    }

    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $tableCachedFloorPlans (
          floor_plan_id TEXT PRIMARY KEY,
          payload_json TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS $tableCachedAccessPoints (
          bssid TEXT PRIMARY KEY,
          payload_json TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        )
      ''');
    }

    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $tableAppPreferences (
          pref_key TEXT PRIMARY KEY,
          pref_value TEXT NOT NULL
        )
      ''');
    }

    if (oldVersion < 7) {
      await _addColumnIfMissing(
        db,
        tableWifiScans,
        'location_source',
        "TEXT NOT NULL DEFAULT 'manual'",
      );
    }
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String columnName,
    String columnDef,
  ) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnName $columnDef');
    } catch (_) {
      // Column already exists; ignore.
    }
  }

  // ---------------------------------------------------------------------------
  // Offline Catalog Cache (floorPlans & access_points synced from Firestore)
  // ---------------------------------------------------------------------------

  Future<void> saveCachedFloorPlans(List<CampusFloorPlan> plans) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete(tableCachedFloorPlans);
      final batch = txn.batch();
      for (final plan in plans) {
        batch.insert(
          tableCachedFloorPlans,
          {
            'floor_plan_id': plan.id,
            'payload_json': plan.toJson(),
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<CampusFloorPlan>> getCachedFloorPlans() async {
    final db = await database;
    final rows = await db.query(tableCachedFloorPlans);
    final result = <CampusFloorPlan>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['payload_json'] as String);
        if (decoded is Map<String, dynamic>) {
          result.add(
            CampusFloorPlan.fromMap(
              decoded,
              docId: row['floor_plan_id'] as String?,
            ),
          );
        }
      } catch (_) {
        // Skip malformed cache entries
      }
    }
    return result;
  }

  Future<void> saveCachedAccessPoints(List<RegisteredAccessPoint> aps) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete(tableCachedAccessPoints);
      final batch = txn.batch();
      for (final ap in aps) {
        batch.insert(
          tableCachedAccessPoints,
          {
            'bssid': ap.bssid.toLowerCase(),
            'payload_json': jsonEncode(ap.toMap()),
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<RegisteredAccessPoint>> getCachedAccessPoints() async {
    final db = await database;
    final rows = await db.query(tableCachedAccessPoints);
    final result = <RegisteredAccessPoint>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['payload_json'] as String);
        if (decoded is Map<String, dynamic>) {
          result.add(
            RegisteredAccessPoint.fromMap(
              decoded,
              docId: row['bssid'] as String?,
            ),
          );
        }
      } catch (_) {
        // Skip malformed cache entries
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Automated Wi-Fi Telemetry CRUD
  // ---------------------------------------------------------------------------

  /// Insert a new telemetry scan record. Returns the auto-generated row ID.
  Future<int> insertScanRecord(WifiScanRecord record) async {
    final db = await database;
    final id = await db.insert(tableWifiScans, record.toMap());
    _notifyChange();
    return id;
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
    _notifyChange();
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
    _notifyChange();
  }

  /// Total count of un-synced telemetry records.
  Future<int> getUnsyncedCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $tableWifiScans WHERE is_synced = 0',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Total count of all cached telemetry records.
  Future<int> getTotalTelemetryCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $tableWifiScans',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Retrieve all telemetry records.
  Future<List<WifiScanRecord>> getAllRecords({int limit = 500}) async {
    final db = await database;
    final maps = await db.query(
      tableWifiScans,
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return maps.map((map) => WifiScanRecord.fromMap(map)).toList();
  }

  /// Retrieve telemetry records for a specific floor (by floor name or floorPlanId).
  Future<List<WifiScanRecord>> getRecordsForFloor(
    String floor, {
    String? floorPlanId,
  }) async {
    final db = await database;
    final targetPlanId =
        floorPlanId ?? CampusLayoutCatalog.floorPlanIdsByFloor[floor];
    final maps = targetPlanId != null
        ? await db.query(
            tableWifiScans,
            where: 'floor = ? OR floor_plan_id = ?',
            whereArgs: [floor, targetPlanId],
            orderBy: 'timestamp DESC',
          )
        : await db.query(
            tableWifiScans,
            where: 'floor = ?',
            whereArgs: [floor],
            orderBy: 'timestamp DESC',
          );
    return maps.map((map) => WifiScanRecord.fromMap(map)).toList();
  }

  /// Delete synced telemetry and manual report records older than [cutoff].
  Future<int> purgeSyncedRecords(DateTime cutoff) async {
    final db = await database;
    final cutoffMs = cutoff.millisecondsSinceEpoch;
    final deletedScans = await db.delete(
      tableWifiScans,
      where: 'is_synced = 1 AND timestamp < ?',
      whereArgs: [cutoffMs],
    );
    final deletedReports = await db.delete(
      tableManualReports,
      where: 'is_synced = 1 AND timestamp < ?',
      whereArgs: [cutoffMs],
    );
    if (deletedScans > 0 || deletedReports > 0) {
      _notifyChange();
    }
    return deletedScans + deletedReports;
  }

  // ---------------------------------------------------------------------------
  // Manual Community Reports CRUD
  // ---------------------------------------------------------------------------

  /// Insert a manual report. Returns the generated row ID.
  Future<int> insertManualReport(ManualReport report) async {
    final db = await database;
    final id = await db.insert(tableManualReports, report.toMap());
    _notifyChange();
    return id;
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
    _notifyChange();
  }

  /// Return count of un-synced manual reports.
  Future<int> getUnsyncedManualReportsCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $tableManualReports WHERE is_synced = 0',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Total count of all cached manual reports.
  Future<int> getTotalManualReportsCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM $tableManualReports',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Retrieve all manual reports.
  Future<List<ManualReport>> getAllManualReports({int limit = 200}) async {
    final db = await database;
    final maps = await db.query(
      tableManualReports,
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return maps.map((map) => ManualReport.fromMap(map)).toList();
  }

  /// Retrieve manual reports for a specific floor (by floor name or floorPlanId).
  Future<List<ManualReport>> getManualReportsForFloor(
    String floor, {
    String? floorPlanId,
  }) async {
    final db = await database;
    final targetPlanId =
        floorPlanId ?? CampusLayoutCatalog.floorPlanIdsByFloor[floor];
    final maps = targetPlanId != null
        ? await db.query(
            tableManualReports,
            where: 'floor = ? OR floor_plan_id = ?',
            whereArgs: [floor, targetPlanId],
            orderBy: 'timestamp DESC',
          )
        : await db.query(
            tableManualReports,
            where: 'floor = ?',
            whereArgs: [floor],
            orderBy: 'timestamp DESC',
          );
    return maps.map((map) => ManualReport.fromMap(map)).toList();
  }

  /// Combined total of all un-synced items across telemetry and reports.
  Future<int> getTotalUnsyncedCount() async {
    final telemetryCount = await getUnsyncedCount();
    final reportsCount = await getUnsyncedManualReportsCount();
    return telemetryCount + reportsCount;
  }

  // ---------------------------------------------------------------------------
  // Spatial Room Heat & Speed Aggregation (for Mobile Heat Map Viewer)
  // ---------------------------------------------------------------------------

  /// Compute room-level signal (`dBm`) and speed (`Mbps` / `ms`) summaries for
  /// [floor] by merging local SQLite records with optional cloud records.
  Future<Map<String, RoomSignalSummary>> buildRoomSummaries({
    required String floor,
    List<WifiScanRecord> cloudTelemetry = const [],
    List<ManualReport> cloudReports = const [],
    Duration? maxAge,
  }) async {
    final floorPlanId = CampusLayoutCatalog.floorPlanIdsByFloor[floor];
    final rooms = CampusLayoutCatalog.roomsForFloor(floor);
    final cutoff = maxAge != null ? DateTime.now().subtract(maxAge) : null;
    final localTelemetry = await getRecordsForFloor(
      floor,
      floorPlanId: floorPlanId,
    );
    final localReports = await getManualReportsForFloor(
      floor,
      floorPlanId: floorPlanId,
    );

    // De-duplicate by recordId and match floorPlanId strictly like whms-web
    final telemetryById = <String, WifiScanRecord>{};
    for (final rec in cloudTelemetry) {
      if (rec.room.trim().isEmpty && rec.floorPlanId.trim().isEmpty) continue;
      if (cutoff != null && !rec.timestamp.isAfter(cutoff)) continue;
      final matchesPlan = floorPlanId != null
          ? rec.floorPlanId == floorPlanId
          : rec.floor == floor;
      if (matchesPlan) {
        telemetryById[rec.recordId] = rec;
      }
    }
    for (final rec in localTelemetry) {
      if (rec.ssid == '<hidden>') continue;
      if (cutoff != null && !rec.timestamp.isAfter(cutoff)) continue;
      if (floorPlanId != null &&
          rec.floorPlanId.isNotEmpty &&
          rec.floorPlanId != floorPlanId) {
        continue;
      }
      telemetryById[rec.recordId] = rec;
    }

    final reportsById = <String, ManualReport>{};
    for (final rep in cloudReports) {
      if (rep.room.trim().isEmpty && rep.floorPlanId.trim().isEmpty) continue;
      if (cutoff != null && !rep.timestamp.isAfter(cutoff)) continue;
      final matchesPlan = floorPlanId != null
          ? rep.floorPlanId == floorPlanId
          : rep.floor == floor;
      if (matchesPlan) {
        reportsById[rep.recordId] = rep;
      }
    }
    for (final rep in localReports) {
      if (cutoff != null && !rep.timestamp.isAfter(cutoff)) continue;
      reportsById[rep.recordId] = rep;
    }

    final allTelemetry = telemetryById.values.toList();
    final allReports = reportsById.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final summaries = <String, RoomSignalSummary>{};

    for (final room in rooms) {
      final matchingScans = allTelemetry
          .where((t) => room.matchesRecord(t.room, x: t.x, y: t.y))
          .toList();

      final matchingReports = allReports
          .where((r) => room.matchesRecord(r.room, x: r.x, y: r.y))
          .toList();

      double? avgRssi;
      double? avgDownloadMbps;
      int? avgLatencyMs;
      int? avgLinkSpeedMbps;
      String? strongestBssid;
      String? strongestSsid;
      int? strongestRssi;
      DateTime? lastUpdated;

      if (matchingScans.isNotEmpty) {
        int rssiSum = 0;
        double dlSum = 0.0;
        int dlCount = 0;
        int latencySum = 0;
        int latencyCount = 0;
        int linkSpeedSum = 0;
        int linkSpeedCount = 0;

        for (final scan in matchingScans) {
          rssiSum += scan.rssi;
          if (scan.downloadMbps != null) {
            dlSum += scan.downloadMbps!;
            dlCount++;
          }
          if (scan.latencyMs != null) {
            latencySum += scan.latencyMs!;
            latencyCount++;
          }
          if (scan.linkSpeedMbps != null && scan.linkSpeedMbps! > 0) {
            linkSpeedSum += scan.linkSpeedMbps!;
            linkSpeedCount++;
          }
          if (strongestRssi == null || scan.rssi > strongestRssi) {
            strongestRssi = scan.rssi;
            strongestBssid = scan.bssid;
            strongestSsid = scan.ssid;
          }
          if (lastUpdated == null || scan.timestamp.isAfter(lastUpdated)) {
            lastUpdated = scan.timestamp;
          }
        }
        avgRssi = rssiSum / matchingScans.length;
        if (dlCount > 0) {
          avgDownloadMbps = dlSum / dlCount;
        }
        if (latencyCount > 0) {
          avgLatencyMs = (latencySum / latencyCount).round();
        }
        if (linkSpeedCount > 0) {
          avgLinkSpeedMbps = (linkSpeedSum / linkSpeedCount).round();
        }
      }

      String? latestManualQuality;
      String? latestManualNotes;
      if (matchingReports.isNotEmpty) {
        final newest = matchingReports.first;
        latestManualQuality = newest.signalQuality;
        latestManualNotes = newest.notes;
        if (lastUpdated == null || newest.timestamp.isAfter(lastUpdated)) {
          lastUpdated = newest.timestamp;
        }
      }

      summaries[room.id] = RoomSignalSummary(
        room: room,
        averageRssi: avgRssi,
        averageDownloadMbps: avgDownloadMbps,
        averageLatencyMs: avgLatencyMs,
        averageLinkSpeedMbps: avgLinkSpeedMbps,
        telemetrySampleCount: matchingScans.length,
        strongestBssid: strongestBssid,
        strongestSsid: strongestSsid,
        strongestRssi: strongestRssi,
        manualReportCount: matchingReports.length,
        latestManualQuality: latestManualQuality,
        latestManualNotes: latestManualNotes,
        lastUpdated: lastUpdated,
      );
    }

    return summaries;
  }

  // ---------------------------------------------------------------------------
  // App Preferences (onboarding flag, theme mode)
  // ---------------------------------------------------------------------------

  Future<String?> getPreference(String key) async {
    try {
      final db = await database;
      final rows = await db.query(
        tableAppPreferences,
        columns: ['pref_value'],
        where: 'pref_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return rows.first['pref_value'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> setPreference(String key, String value) async {
    try {
      final db = await database;
      await db.insert(
        tableAppPreferences,
        {'pref_key': key, 'pref_value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {
      // Ignore preference write errors gracefully (e.g., in unit tests without sqflite)
    }
  }

  /// Close database connection.
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
