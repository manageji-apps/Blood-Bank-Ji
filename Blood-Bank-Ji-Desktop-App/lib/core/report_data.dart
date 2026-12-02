import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Donors', 'Overdue donors', 'Camps', 'Camps by status', 'Blood bags', 'Blood bags by status', 'Overdue blood bags', 'Requests and issues', 'Requests and issues by status'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Donors':
      final rows = [for (final x in await Store.sorted(tDonor)) if (r.has(x.s('lastDonation'))) [x.s('no'), x.s('name'), x.s('age'), x.s('bloodGroup'), x.s('mobile'), d(x, 'lastDonation'), d(x, 'eligibleFrom')]];
      return ReportTable(name, ['No', 'Name', 'Age', 'Blood group', 'Mobile', 'Last donation', 'Eligible from'], rows, notes: []);
    case 'Overdue donors':
      final rows = [for (final x in await Store.sorted(tDonor)) if (r.has(x.s('lastDonation')) && (donorAlert(x) == 3)) [x.s('no'), x.s('name'), x.s('age'), x.s('bloodGroup'), x.s('mobile'), d(x, 'lastDonation'), d(x, 'eligibleFrom')]];
      return ReportTable(name, ['No', 'Name', 'Age', 'Blood group', 'Mobile', 'Last donation', 'Eligible from'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Camps':
      final rows = [for (final x in await Store.sorted(tCamp)) if (r.has(x.s('campDate'))) [x.s('name'), d(x, 'campDate'), x.s('place'), x.s('medicalOfficer'), x.s('target'), x.s('status')]];
      return ReportTable(name, ['Name', 'Camp date', 'Place', 'Medical officer', 'Target', 'Status'], rows, notes: []);
    case 'Camps by status':
      final rs = [for (final x in await Store.list(tCamp)) if (r.has(x.s('campDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Blood bags':
      final rows = [for (final x in await Store.sorted(tBag)) if (r.has(x.s('collected'))) [x.s('bagNo'), x.s('donorName'), x.s('campName'), d(x, 'collected'), x.s('volumeMl'), x.s('component')]];
      return ReportTable(name, ['Bag no', 'Donor', 'Camp', 'Collected', 'Volume ml', 'Component'], rows, notes: []);
    case 'Blood bags by status':
      final rs = [for (final x in await Store.list(tBag)) if (r.has(x.s('collected'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue blood bags':
      final rows = [for (final x in await Store.sorted(tBag)) if (r.has(x.s('collected')) && (bagAlert(x) == 3)) [x.s('bagNo'), x.s('donorName'), x.s('campName'), d(x, 'collected'), x.s('volumeMl'), x.s('component')]];
      return ReportTable(name, ['Bag no', 'Donor', 'Camp', 'Collected', 'Volume ml', 'Component'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Requests and issues':
      final rows = [for (final x in await Store.sorted(tRequest)) if (r.has(x.s('requestDate'))) [x.s('no'), x.s('patient'), x.s('hospital'), x.s('bloodGroup'), x.s('component'), x.s('units'), d(x, 'requestDate')]];
      return ReportTable(name, ['No', 'Patient', 'Hospital', 'Blood group', 'Component', 'Units', 'Request date'], rows, notes: []);
    case 'Requests and issues by status':
      final rs = [for (final x in await Store.list(tRequest)) if (r.has(x.s('requestDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
