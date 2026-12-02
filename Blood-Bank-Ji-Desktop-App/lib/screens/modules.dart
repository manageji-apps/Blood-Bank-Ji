import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Donors', const Color(0xFF2F6AE0), () => Perms.canRead(tDonor), () => EntityListScreen(spec: specDonor)),
      Module(Icons.receipt_long_rounded, 'Camps', const Color(0xFF2EA66B), () => Perms.canRead(tCamp), () => EntityListScreen(spec: specCamp, prefill: {'campDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Blood bags', const Color(0xFFF08A24), () => Perms.canRead(tBag), () => EntityListScreen(spec: specBag, prefill: {'collected': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Requests and issues', const Color(0xFF8B6CF0), () => Perms.canRead(tRequest), () => EntityListScreen(spec: specRequest, prefill: {'requestDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tDonor)) (Icons.people_alt_rounded, 'Add donor', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specDonor)),
      if (Perms.canWrite(tCamp)) (Icons.receipt_long_rounded, 'Add camp', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specCamp, prefill: {'campDate': dateStr(today())})),
      if (Perms.canWrite(tBag)) (Icons.inventory_2_rounded, 'Add blood bag', const Color(0xFFF08A24), () => EntityEditScreen(spec: specBag, prefill: {'collected': dateStr(today())})),
      if (Perms.canWrite(tRequest)) (Icons.event_note_rounded, 'Add blood request', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specRequest, prefill: {'requestDate': dateStr(today())})),

    ];
