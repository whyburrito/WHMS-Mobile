import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whms_mobile/main.dart';
import 'package:whms_mobile/models/campus_room.dart';
import 'package:whms_mobile/models/manual_report.dart';
import 'package:whms_mobile/models/wifi_scan_record.dart';

void main() {
  setUp(() {
    CampusLayoutCatalog.instance.resetToBuiltIn();
  });

  testWidgets('WhmsApp renders shell with homeOverride', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const WhmsApp(
        homeOverride: Scaffold(
          body: Center(child: Text('CIIT WHMS Ready')),
        ),
      ),
    );

    expect(find.text('CIIT WHMS Ready'), findsOneWidget);
  });

  test('SignalCondition classifies RSSI thresholds per SRS', () {
    expect(SignalCondition.fromRssi(-45), SignalCondition.strong);
    expect(SignalCondition.fromRssi(-62), SignalCondition.moderate);
    expect(SignalCondition.fromRssi(-78), SignalCondition.weak);
    expect(SignalCondition.fromRssi(-90), SignalCondition.deadZone);
    expect(SignalCondition.fromRssi(null), SignalCondition.noData);
  });

  test('SpeedCondition classifies download throughput thresholds', () {
    expect(SpeedCondition.fromMbps(48.5), SpeedCondition.fast);
    expect(SpeedCondition.fromMbps(25.0), SpeedCondition.fast);
    expect(SpeedCondition.fromMbps(18.2), SpeedCondition.moderate);
    expect(SpeedCondition.fromMbps(5.4), SpeedCondition.slow);
    expect(SpeedCondition.fromMbps(0.8), SpeedCondition.noThroughput);
    expect(SpeedCondition.fromMbps(0.0), SpeedCondition.noThroughput);
    expect(SpeedCondition.fromMbps(null), SpeedCondition.noData);
  });

  test('CampusLayoutCatalog provides all 8 CIIT Interweave floors with 0 hardcoded APs', () {
    expect(CampusLayoutCatalog.floors.length, 8);
    expect(CampusLayoutCatalog.floors.first, '1st Floor');
    expect(CampusLayoutCatalog.floors.last, '8th Floor/Bleachers');

    expect(CampusLayoutCatalog.roomsForFloor('1st Floor').length, 2);
    expect(CampusLayoutCatalog.roomsForFloor('2nd Floor').length, 4);
    expect(CampusLayoutCatalog.roomsForFloor('3rd Floor').length, 3);
    expect(CampusLayoutCatalog.roomsForFloor('4th Floor').length, 2);
    expect(CampusLayoutCatalog.roomsForFloor('5th Floor').length, 4);
    expect(CampusLayoutCatalog.roomsForFloor('6th Floor').length, 3);
    expect(CampusLayoutCatalog.roomsForFloor('7th Floor').length, 3);
    expect(CampusLayoutCatalog.roomsForFloor('8th Floor/Bleachers').length, 1);

    // Strictly 0 hardcoded APs until synced from Firestore
    expect(CampusLayoutCatalog.accessPoints, isEmpty);
    expect(CampusLayoutCatalog.matchBestAccessPoint(['de:d6:df:09:be:31']), isNull);
  });

  test('CampusLayoutCatalog syncs Firestore floorPlans customZones and AP adds/edits/removals 1:1', () {
    final updatedFloor = CampusFloorPlan.fromMap({
      'floorPlanId': 'campus-building-fl5',
      'building': 'Interweave',
      'floor': '5th Floor',
      'name': 'CIIT Interweave - 5th Floor Updated',
      'customZones': [
        {
          'id': 'custom-599',
          'name': 'Robotics Arena 599',
          'subtitle': 'Admin Edited Zone',
          'left': 200,
          'top': 200,
          'width': 300,
          'height': 200,
        },
      ],
    }, docId: 'campus-building-fl5');

    final ap1 = RegisteredAccessPoint.fromMap({
      'bssid': 'aa:11:22:33:44:55',
      'label': 'AP-5F-CUSTOM',
      'ssid': 'Student_CIIT',
      'floor': '5th Floor',
      'floorPlanId': 'campus-building-fl5',
      'room': 'Robotics Arena 599',
      'x': 350,
      'y': 300,
      'status': 'active',
    });

    CampusLayoutCatalog.instance.applySyncedCatalog(
      floorPlans: [updatedFloor],
      accessPoints: [ap1],
    );

    final rooms5f = CampusLayoutCatalog.roomsForFloor('5th Floor');
    expect(rooms5f.length, 1);
    expect(rooms5f.first.name, 'Robotics Arena 599');
    expect(CampusLayoutCatalog.accessPoints.length, 1);

    final customMatch = CampusLayoutCatalog.matchBestAccessPoint([
      'aa:11:22:33:44:55',
    ]);
    expect(customMatch, isNotNull);
    expect(customMatch!.ap.label, 'AP-5F-CUSTOM');
    expect(customMatch.room?.name, 'Robotics Arena 599');

    // Removing APs in Firestore removes them 1:1 on mobile
    CampusLayoutCatalog.instance.applySyncedCatalog(accessPoints: const []);
    expect(CampusLayoutCatalog.accessPoints, isEmpty);
  });

  test('WifiScanRecord and ManualReport serialize CIIT Interweave room and speed metrics', () {
    final room = CampusLayoutCatalog.defaultRoom;
    final scan = WifiScanRecord(
      bssid: 'b2:29:48:f9:9f:21',
      ssid: 'Student_CIIT',
      rssi: -59,
      frequency: 5180,
      timestamp: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      campus: room.campus,
      floor: room.floor,
      room: room.name,
      floorPlanId: room.floorPlanId,
      x: room.centerX,
      y: room.centerY,
      linkSpeedMbps: 433,
      downloadMbps: 36.4,
      latencyMs: 24,
      locationSource: 'auto_ap',
    );

    final map = scan.toMap();
    final roundTrip = WifiScanRecord.fromMap(map);
    expect(roundTrip.campus, 'CIIT Interweave');
    expect(roundTrip.room, 'Room 501, 502');
    expect(roundTrip.floorPlanId, 'campus-building-fl5');
    expect(roundTrip.x, room.centerX);
    expect(roundTrip.y, room.centerY);
    expect(roundTrip.linkSpeedMbps, 433);
    expect(roundTrip.downloadMbps, 36.4);
    expect(roundTrip.latencyMs, 24);
    expect(roundTrip.locationSource, 'auto_ap');

    final firestoreMap = roundTrip.toFirestoreMap();
    expect(firestoreMap['campus'], 'CIIT Interweave');
    expect(firestoreMap['linkSpeedMbps'], 433);
    expect(firestoreMap['downloadMbps'], 36.4);
    expect(firestoreMap['latencyMs'], 24);
    expect(firestoreMap['locationSource'], 'auto_ap');

    final isoScan = WifiScanRecord.fromFirestore({
      'bssid': 'b2:29:48:f9:9f:21',
      'ssid': 'Student_CIIT',
      'rssi': -60,
      'timestampIso': '2026-11-22T08:47:00.000Z',
      'floor': '5th Floor',
      'room': 'Room 501, 502',
      'floorPlanId': 'campus-building-fl5',
    }, docId: 'scout-student-48');
    expect(isoScan.timestamp.toUtc(), DateTime.utc(2026, 11, 22, 8, 47));

    final report = ManualReport(
      campus: room.campus,
      floor: room.floor,
      room: room.name,
      floorPlanId: room.floorPlanId,
      x: room.centerX,
      y: room.centerY,
      signalQuality: 'weak',
      notes: 'Intermittent drops',
      timestamp: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );
    final repTrip = ManualReport.fromMap(report.toMap());
    expect(repTrip.campus, 'CIIT Interweave');
    expect(repTrip.room, 'Room 501, 502');
    expect(repTrip.signalQuality, 'weak');
  });
}
