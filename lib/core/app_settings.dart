import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/database.dart';

/// User preferences persisted in the `settings` table.
class AppSettings extends ChangeNotifier {
  AppSettings(this.db);

  final AuristenDatabase db;

  static const coverBackgroundKey = 'cover_background';
  static const gridViewKey = 'grid_view';

  bool _coverBackground = !Platform.isAndroid;
  bool _gridView = true;
  bool _loaded = false;

  bool get coverBackground => _coverBackground;
  bool get gridView => _gridView;
  bool get loaded => _loaded;

  /// Android defaults to off, desktop to on (spec section 8).
  Future<void> load() async {
    final stored = await db.setting(coverBackgroundKey);
    if (stored == null) {
      await db.setSetting(coverBackgroundKey, _coverBackground.toString());
    } else {
      _coverBackground = stored == 'true';
    }
    final grid = await db.setting(gridViewKey);
    _gridView = grid == null ? true : grid == 'true';
    _loaded = true;
    notifyListeners();
  }

  Future<void> setCoverBackground(bool value) async {
    _coverBackground = value;
    notifyListeners();
    await db.setSetting(coverBackgroundKey, value.toString());
  }

  Future<void> setGridView(bool value) async {
    _gridView = value;
    notifyListeners();
    await db.setSetting(gridViewKey, value.toString());
  }
}
