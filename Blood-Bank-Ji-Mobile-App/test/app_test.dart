import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodbank_ji/core/app_state.dart';
import 'package:bloodbank_ji/core/db.dart';
import 'package:bloodbank_ji/core/report_data.dart';
import 'package:bloodbank_ji/core/store.dart';
import 'package:bloodbank_ji/core/util.dart';
import 'package:bloodbank_ji/screens/dashboard.dart';
import 'package:bloodbank_ji/screens/forms.dart';
import 'package:bloodbank_ji/screens/notifications_screen.dart';
import 'package:bloodbank_ji/screens/reports_screen.dart';
import 'package:bloodbank_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tDonor: {"name": "Sample name", "age": "30", "bloodGroup": "A+", "mobile": "9000000001", "lastDonation": "2026-11-25", "eligibleFrom": "2026-11-25", "deferral": "Sample deferral"},
    tCamp: {"name": "Sample name", "campDate": "2026-11-25", "place": "Sample place", "medicalOfficer": "Sample medical officer", "target": "2", "status": "Planned"},
    tBag: {"bagNo": "Sample bag no", "collected": "2026-11-25", "volumeMl": "350", "component": "Whole blood", "bloodGroup": "A+", "expiry": "2026-12-05", "storage": "Sample storage", "hiv": "Pending", "hbv": "Pending", "hcv": "Pending", "malaria": "Pending", "vdrl": "Pending", "reaction": "Sample reaction", "status": "Quarantine"},
    tRequest: {"patient": "Sample patient", "hospital": "Sample hospital", "bloodGroup": "A+", "component": "PRBC", "units": "1", "requestDate": "2026-11-25", "crossMatch": "Pending", "status": "Requested"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });
  test('donor: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tDonor]!);
    final d = await donorBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('bag: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tBag]!);
    final d = await bagBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('request: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tRequest]!);
    final d = await requestBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
}
