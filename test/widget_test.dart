import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whms_mobile/main.dart';
import 'package:whms_mobile/models/campus_room.dart';
import 'package:whms_mobile/models/manual_report.dart';
import 'package:whms_mobile/models/wifi_scan_record.dart';

void main() {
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

  test('WifiScanRecord and ManualReport serialize room and coordinates', () {
    final room = CampusLayoutCatalog.defaultRoom;
    final scan = WifiScanRecord(
      bssid: 'aa:bb:cc:dd:ee:ff',
      ssid: 'CIIT-Student',
      rssi: -52,
      frequency: 5180,
      timestamp: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      campus: room.campus,
      floor: room.floor,
      room: room.name,
      floorPlanId: room.floorPlanId,
      x: room.centerX,
      y: room.centerY,
    );

    final map = scan.toMap();
    final roundTrip = WifiScanRecord.fromMap(map);
    expect(roundTrip.room, 'Room 501');
    expect(roundTrip.floorPlanId, 'campus-building-fl5');
    expect(roundTrip.x, room.centerX);
    expect(roundTrip.y, room.centerY);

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
    expect(repTrip.room, 'Room 501');
    expect(repTrip.signalQuality, 'weak');
  });
}
