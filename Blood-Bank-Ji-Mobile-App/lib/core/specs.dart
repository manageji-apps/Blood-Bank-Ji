import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tDonor = 'donor';
const tCamp = 'camp';
const tBag = 'bag';
const tRequest = 'request';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tDonor, tCamp, tBag, tRequest, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tDonor, tCamp};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const donorBloodgroup = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
const campStatus = ['Planned', 'Held', 'Cancelled'];
const bagComponent = ['Whole blood', 'PRBC', 'Plasma', 'Platelets'];
const bagBloodgroup = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
const bagHiv = ['Pending', 'Negative', 'Positive'];
const bagHbv = ['Pending', 'Negative', 'Positive'];
const bagHcv = ['Pending', 'Negative', 'Positive'];
const bagMalaria = ['Pending', 'Negative', 'Positive'];
const bagVdrl = ['Pending', 'Negative', 'Positive'];
const bagStatus = ['Quarantine', 'Available', 'Issued', 'Discarded', 'Expired'];
const requestBloodgroup = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
const requestComponent = ['Whole blood', 'PRBC', 'Plasma', 'Platelets'];
const requestCrossmatch = ['Pending', 'Compatible', 'Incompatible'];
const requestStatus = ['Requested', 'Issued', 'Returned', 'Rejected'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specDonor = Spec(
  type: tDonor, title: 'Donor', plural: 'Donors', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('age', 'Age', FT.number),
    Fld('bloodGroup', 'Blood group', FT.choice, opts: donorBloodgroup, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('lastDonation', 'Last donation', FT.date),
    Fld('eligibleFrom', 'Eligible from', FT.date),
    Fld('deferral', 'Deferral', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('bloodGroup'), r.s('mobile'), fmtDate(r.s('lastDonation'))]),
  numberPrefix: 'DNR',
  dateKey: 'lastDonation',
  descending: true,
  alert: (r) => donorAlert(r),
  beforeSave: donorBefore,
);

final specCamp = Spec(
  type: tCamp, title: 'Camp', plural: 'Camps', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('campDate', 'Camp date', FT.date, req: true),
    Fld('place', 'Place', FT.text),
    Fld('medicalOfficer', 'Medical officer', FT.text),
    Fld('target', 'Target', FT.number),
    Fld('status', 'Status', FT.choice, opts: campStatus, def: 'Planned'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('campDate')), r.s('place'), r.s('medicalOfficer')]),
  statusKey: 'status',
  dateKey: 'campDate',
  descending: true,
);

final specBag = Spec(
  type: tBag, title: 'Blood bag', plural: 'Blood bags', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('bagNo', 'Bag no', FT.text, req: true),
    Fld('donorId', 'Donor', FT.ref, ref: tDonor, req: true),
    Fld('campId', 'Camp', FT.ref, ref: tCamp),
    Fld('collected', 'Collected', FT.date, req: true),
    Fld('volumeMl', 'Volume ml', FT.number, def: '350'),
    Fld('component', 'Component', FT.choice, opts: bagComponent, def: 'Whole blood'),
    Fld('bloodGroup', 'Blood group', FT.choice, opts: bagBloodgroup),
    Fld('expiry', 'Expiry', FT.date, req: true),
    Fld('storage', 'Storage', FT.text),
    Fld('hiv', 'Hiv', FT.choice, opts: bagHiv, def: 'Pending'),
    Fld('hbv', 'Hbv', FT.choice, opts: bagHbv, def: 'Pending'),
    Fld('hcv', 'Hcv', FT.choice, opts: bagHcv, def: 'Pending'),
    Fld('malaria', 'Malaria', FT.choice, opts: bagMalaria, def: 'Pending'),
    Fld('vdrl', 'Vdrl', FT.choice, opts: bagVdrl, def: 'Pending'),
    Fld('reaction', 'Reaction', FT.text),
    Fld('status', 'Status', FT.choice, opts: bagStatus, def: 'Quarantine'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('bagNo'), r.s('component')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('bloodGroup'), fmtDate(r.s('expiry')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'collected',
  descending: true,
  alert: (r) => bagAlert(r),
  beforeSave: bagBefore,
  actions: [
      RecAction('Release to stock', Icons.verified_rounded, (r) => r.s('status') == 'Quarantine', (r) => {'status': 'Available'}, roles: {'org_admin', 'officer', 'tech'}, confirm: 'All tests must be negative before release. Release this bag?', ),
      RecAction('Discard', Icons.delete_outline, (r) => r.s('status') == 'Quarantine' || r.s('status') == 'Available', (r) => {'status': 'Discarded'}, roles: {'org_admin', 'officer'}, confirm: 'Discard this bag?', ),
    ],
);

final specRequest = Spec(
  type: tRequest, title: 'Blood request', plural: 'Requests and issues', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('patient', 'Patient', FT.text, req: true),
    Fld('hospital', 'Hospital', FT.text),
    Fld('bloodGroup', 'Blood group', FT.choice, opts: requestBloodgroup, req: true),
    Fld('component', 'Component', FT.choice, opts: requestComponent, def: 'PRBC'),
    Fld('units', 'Units', FT.number, def: '1'),
    Fld('requestDate', 'Request date', FT.date, req: true),
    Fld('bagId', 'Blood bag', FT.ref, ref: tBag),
    Fld('crossMatch', 'Cross match', FT.choice, opts: requestCrossmatch, def: 'Pending'),
    Fld('status', 'Status', FT.choice, opts: requestStatus, def: 'Requested'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('patient')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('bloodGroup'), r.s('component'), r.s('units'), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'REQ',
  dateKey: 'requestDate',
  descending: true,
  beforeSave: requestBefore,
  actions: [
      RecAction('Issue', Icons.bloodtype_rounded, (r) => r.s('status') == 'Requested', (r) => {'status': 'Issued'}, roles: {'org_admin', 'officer', 'tech'}, confirm: 'Issue blood? Cross-match must be compatible.', ),
    ],
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tDonor: specDonor,
  tCamp: specCamp,
  tBag: specBag,
  tRequest: specRequest,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tRequest && f.key == 'status' && !Perms.hasAny({'org_admin', 'officer', 'tech'})) return [for (final o in f.opts) if (o != 'Issued') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int donorAlert(Rec r) {
  return dateAlert(r.s('eligibleFrom'), 0);
}

Future<Map<String, dynamic>?> donorBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['mobile'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tDonor)).any((x) => x.s('mobile').toLowerCase() == '${d['mobile'] ?? ''}'.toLowerCase())) {
      _say('This mobile already exists.');
      return null;
    }
  }
  if ('${d['age'] ?? ''}'.isNotEmpty && (_nv(d['age']) < 18 || _nv(d['age']) > 65)) {
    _say('Donor age must be between 18 and 65.');
    return null;
  }
  return d;
}

int bagAlert(Rec r) {
  if ({'Issued', 'Discarded'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('expiry'), 3);
}

Future<Map<String, dynamic>?> bagBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['bagNo'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tBag)).any((x) => x.s('bagNo').toLowerCase() == '${d['bagNo'] ?? ''}'.toLowerCase())) {
      _say('This bag no already exists.');
      return null;
    }
  }
  if ('${d['status']}' == 'Available' && ['hiv', 'hbv', 'hcv', 'malaria', 'vdrl'].any((k) => '${d[k]}' != 'Negative')) {
    _say('A bag can be made available only when every test is Negative.');
    return null;
  }
  return d;
}

Future<Map<String, dynamic>?> requestBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if ('${d['status']}' == 'Issued' && '${d['crossMatch']}' != 'Compatible') {
    _say('Cross-match must be Compatible before issue.');
    return null;
  }
  return d;
}