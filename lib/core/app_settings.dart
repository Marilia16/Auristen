import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/database.dart';

/// Which theme the app uses: follow the system or force light/dark.
enum AppTheme { system, light, dark }

/// User preferences persisted in the `settings` table.
class AppSettings extends ChangeNotifier {
  AppSettings(this.db);

  final AuristenDatabase db;

  static const coverBackgroundKey = 'cover_background';
  static const gridViewKey = 'grid_view';
  static const themeKey = 'theme_mode';

  bool _coverBackground = !Platform.isAndroid;
  bool _gridView = true;
  AppTheme _theme = AppTheme.system;
  bool _loaded = false;

  bool get coverBackground => _coverBackground;
  bool get gridView => _gridView;
  AppTheme get theme => _theme;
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
    final theme = await db.setting(themeKey);
    _theme = AppTheme.values.firstWhere(
      (value) => value.name == theme,
      orElse: () => AppTheme.system,
    );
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

  /// Applies right away (the whole app listens) and is remembered.
  Future<void> setTheme(AppTheme value) async {
    if (_theme == value) return;
    _theme = value;
    notifyListeners();
    await db.setSetting(themeKey, value.name);
  }
}
