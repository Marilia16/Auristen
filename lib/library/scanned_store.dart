import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/database.dart';
import '../data/models.dart';
import 'scan_utils.dart';

/// Persists the data embedded in a scanned file: cover image and lyrics tag.
///
/// Shared by the Linux/desktop scanner and the Android SAF scanner.
class ScannedStore {
  ScannedStore(this.db, this.coverDirectory);

  final AuristenDatabase db;
  final String coverDirectory;

  Future<void> save(int trackId, ScannedTrack scanned) async {
    final lyrics = scanned.embeddedLyrics;
    if (lyrics != null && lyrics.isNotEmpty) {
      final isSynced = RegExp(r'\[\d{1,3}:\d{2}(\.\d{1,3})?\]').hasMatch(lyrics);
      await db.saveLyrics(
        trackId: trackId,
        content: lyrics,
        isSynced: isSynced,
        source: 'tag',
      );
    }

    final cover = scanned.coverBytes;
    if (cover == null || cover.isEmpty) return;
    try {
      await Directory(coverDirectory).create(recursive: true);
      final extension = coverExtensionFor(scanned.coverMimeType);
      final target = p.join(coverDirectory, 'cover_$trackId.$extension');
      await File(target).writeAsBytes(cover, flush: true);
      await db.updateCoverPath(trackId, target);
    } catch (_) {
      // Cover extraction is best effort; the track stays usable.
    }
  }
}
