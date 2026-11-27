import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/campus_room.dart';
import 'local_db_helper.dart';

/// Synchronizes admin-managed `floorPlans` (custom floor images + `customZones`)
/// and `access_points` from Cloud Firestore into [CampusLayoutCatalog] in real time,
/// while persisting every snapshot to local SQLite so dead-zone field surveyors
/// keep the latest layout offline.
class CampusCatalogService {
  CampusCatalogService._internal();
  static final CampusCatalogService instance = CampusCatalogService._internal();

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _floorPlansSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _accessPointsSub;
  bool _started = false;

  /// Loads cached catalog from SQLite first, then subscribes to real-time Firestore
  /// updates for `floorPlans` and `access_points`.
  Future<void> startSync() async {
    if (_started) return;
    _started = true;

    // 1. Hydrate immediately from SQLite offline cache of prior Firestore snapshots
    try {
      final cachedPlans = await LocalDbHelper.instance.getCachedFloorPlans();
      final cachedAps = await LocalDbHelper.instance.getCachedAccessPoints();
      CampusLayoutCatalog.instance.applySyncedCatalog(
        floorPlans: cachedPlans,
        accessPoints: cachedAps,
      );
    } catch (e) {
      debugPrint('CampusCatalogService: offline cache load skipped ($e)');
    }

    // 2. Attach real-time Firestore listeners (if Firebase is initialized)
    try {
      final firestore = FirebaseFirestore.instance;

      _floorPlansSub = firestore
          .collection('floorPlans')
          .snapshots()
          .listen(
            (snapshot) async {
              final plans = snapshot.docs
                  .map(
                    (doc) =>
                        CampusFloorPlan.fromMap(doc.data(), docId: doc.id),
                  )
                  .toList();
              CampusLayoutCatalog.instance.applySyncedCatalog(
                floorPlans: plans,
              );
              try {
                await LocalDbHelper.instance.saveCachedFloorPlans(plans);
              } catch (e) {
                debugPrint('CampusCatalogService: save floorPlans failed ($e)');
              }
            },
            onError: (e) {
              debugPrint('CampusCatalogService: floorPlans listener error ($e)');
            },
          );

      _accessPointsSub = firestore
          .collection('access_points')
          .snapshots()
          .listen(
            (snapshot) async {
              final aps = snapshot.docs
                  .map(
                    (doc) => RegisteredAccessPoint.fromMap(
                      doc.data(),
                      docId: doc.id,
                    ),
                  )
                  .where((ap) => ap.bssid.isNotEmpty)
                  .toList();
              CampusLayoutCatalog.instance.applySyncedCatalog(
                accessPoints: aps,
              );
              try {
                await LocalDbHelper.instance.saveCachedAccessPoints(aps);
              } catch (e) {
                debugPrint(
                  'CampusCatalogService: save access_points failed ($e)',
                );
              }
            },
            onError: (e) {
              debugPrint(
                'CampusCatalogService: access_points listener error ($e)',
              );
            },
          );
    } catch (e) {
      debugPrint('CampusCatalogService: Firestore unavailable ($e)');
    }
  }

  Future<void> dispose() async {
    await _floorPlansSub?.cancel();
    await _accessPointsSub?.cancel();
    _floorPlansSub = null;
    _accessPointsSub = null;
    _started = false;
  }
}
