import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/database.dart';
import '../data/models.dart';
import 'saf_library.dart';
import 'scan_utils.dart';
import 'scanned_store.dart';
import 'tag_reader.dart';

/// Reads the tags of one file. Injected in tests so a slow or broken reader
/// can be simulated without touching real audio files.
typedef TagReader = Future<TagData> Function(String path, Duration timeout);

/// Scans the folders chosen by the user.
///
/// Rules honoured here:
///  * only reads files, never writes/moves/deletes them;
///  * one failing file never aborts the scan;
///  * rows are saved as they are parsed, so the app stays usable;
///  * files whose `modified_at` did not change are skipped;
///  * files that disappeared are flagged `is_missing`, not deleted.
///
/// Android folders are accessed through the Storage Access Framework, local
/// folders through `dart:io`.
class LibraryScanner {
  LibraryScanner(
    this.db,
    String coverDirectory, {
    SafLibrary? saf,
    TagReader? tagReader,
    this.tagTimeout = const Duration(seconds: 20),
  })  : saf = saf ?? SafLibrary(),
        _tagReader = tagReader ?? _readTagsInBackground,
        _store = ScannedStore(db, coverDirectory);

  /// Safety net: one pathological file must not stop the whole scan.
  static Future<TagData> _readTagsInBackground(String path, Duration timeout) =>
      readTagsSecurely(path, timeout: timeout);

  final AuristenDatabase db;
  final SafLibrary saf;
  final TagReader _tagReader;
  final Duration tagTimeout;
  final ScannedStore _store;

  bool _running = false;
  bool get isRunning => _running;

  Future<void> scanAll({void Function(ScanProgress)? onProgress}) async {
    if (_running) return;
    _running = true;
    try {
      for (final folder in await db.folders()) {
        // One unreachable or odd folder must never abort the whole scan and
        // leave the interface stuck on "Varrendo biblioteca...".
        try {
          if (folder.isSaf) {
            if (!Platform.isAndroid) {
              onProgress?.call(ScanProgress(
                message:
                    'Pasta do Android não pode ser lida neste dispositivo.',
              ));
              continue;
            }
            await scanSafFolder(folder, onProgress: onProgress);
          } else {
            await scanFolder(folder, onProgress: onProgress);
          }
        } catch (error) {
          debugPrint('Falha ao varrer ${folder.path}: $error');
          onProgress?.call(ScanProgress(
            message: 'Não foi possível varrer ${folder.displayName}: $error',
          ));
        }
      }
    } finally {
      _running = false;
      onProgress?.call(const ScanProgress(done: true));
    }
  }

  Future<void> scanFolder(
    MusicFolder folder, {
    void Function(ScanProgress)? onProgress,
  }) async {
    final directory = Directory(folder.path);
    var progress = ScanProgress(
      running: true,
      folderName: folder.displayName,
      message: 'Procurando arquivos...',
    );
    onProgress?.call(progress);

    final indexed = await db.indexedFiles(folder.id);
    final present = <String>{};
    final files = <File>[];

    if (!await directory.exists()) {
      onProgress?.call(progress.copyWith(
        running: false,
        done: true,
        message: 'Pasta indisponível: ${folder.path}',
      ));
      return;
    }
    try {
      await for (final entity
          in directory.list(recursive: true, followLinks: false)) {
        if (entity is File && isAudioFileName(entity.path)) files.add(entity);
      }
    } catch (_) {
      // Unreadable folder: keep previous rows instead of marking everything
      // missing, since the folder itself may just be temporarily unavailable.
      onProgress?.call(progress.copyWith(
        running: false,
        done: true,
        message: 'Não foi possível ler ${folder.path}.',
      ));
      return;
    }

    progress = progress.copyWith(
      filesFound: files.length,
      processed: 0,
      message: files.isEmpty ? 'Nenhum arquivo de áudio encontrado.' : null,
    );
    onProgress?.call(progress);

    var added = 0;
    var updated = 0;
    var skipped = 0;
    var errors = 0;

    for (final file in files) {
      present.add(file.path);
      final previousModified = indexed[file.path];
      int? size;
      int? modifiedAt;
      try {
        final stat = await file.stat();
        size = stat.size;
        modifiedAt = stat.modified.millisecondsSinceEpoch;
      } catch (_) {
        errors++;
      }

      if (indexed.containsKey(file.path) &&
          previousModified != null &&
          modifiedAt != null &&
          previousModified == modifiedAt) {
        skipped++;
      } else {
        var tags = const TagData();
        try {
          tags = await _tagReader(file.path, tagTimeout);
        } catch (_) {
          // Unreadable or timed-out tags: keep the file, index it by name.
          errors++;
        }
        try {
          final scanned = ScannedTrack(
            folderId: folder.id,
            path: file.path,
            fileSize: size,
            modifiedAt: modifiedAt,
            format: extensionOf(file.path),
            addedAt: DateTime.now().millisecondsSinceEpoch,
            durationMs: tags.durationMs,
            title: tags.title ?? fallbackTitle(file.path),
            artist: tags.artist,
            album: tags.album,
            albumArtist: tags.albumArtist,
            genre: tags.genre,
            year: tags.year,
            trackNumber: tags.trackNumber,
            coverBytes: tags.coverBytes,
            coverMimeType: tags.coverMimeType,
            embeddedLyrics: tags.embeddedLyrics,
          );
          final id = await db.upsertScannedTrack(scanned);
          await _store.save(id, scanned);
          if (indexed.containsKey(file.path)) {
            updated++;
          } else {
            added++;
          }
        } catch (_) {
          errors++;
        }
      }

      progress = progress.copyWith(
        processed: progress.processed + 1,
        currentFile: p.basename(file.path),
        added: added,
        updated: updated,
        skipped: skipped,
        errors: errors,
      );
      onProgress?.call(progress);
    }

    await db.setMissing(
      indexed.keys.where((path) => !present.contains(path)),
      missing: true,
    );
    await db.markFolderScanned(folder.id);

    onProgress?.call(progress.copyWith(
      running: false,
      done: true,
      currentFile: null,
      message: _summary(added, updated, skipped, errors),
    ));
  }

  /// Android: walks the SAF tree, copies each changed file to a temporary
  /// location only to read its tags, and stores rows incrementally.
  Future<void> scanSafFolder(
    MusicFolder folder, {
    void Function(ScanProgress)? onProgress,
  }) async {
    var progress = ScanProgress(
      running: true,
      folderName: folder.displayName,
      message: 'Procurando arquivos na pasta do Android...',
    );
    onProgress?.call(progress);

    final indexed = await db.indexedFiles(folder.id);
    final present = <String>{};
    final entries = <SafFile>[];
    var pageErrors = 0;

    try {
      await for (final entry in saf.walk(Uri.parse(folder.path))) {
        if (entry.isDirectory || !isAudioFileName(entry.name)) continue;
        entries.add(entry);
        if (entries.length % 25 == 0) {
          onProgress?.call(progress.copyWith(
            filesFound: entries.length,
            message: 'Procurando arquivos... ${entries.length}',
          ));
        }
      }
    } catch (_) {
      pageErrors++;
    }

    progress = progress.copyWith(
      filesFound: entries.length,
      processed: 0,
      message: entries.isEmpty
          ? 'Nenhum arquivo de áudio encontrado. Verifique a permissão da pasta.'
          : null,
    );
    onProgress?.call(progress);

    var added = 0;
    var updated = 0;
    var skipped = 0;
    var errors = pageErrors;

    for (final entry in entries) {
      final uri = entry.uri.toString();
      present.add(uri);
      final previousModified = indexed[uri];
      final unchanged = indexed.containsKey(uri) &&
          previousModified != null &&
          entry.modifiedAt != null &&
          previousModified == entry.modifiedAt;
      if (unchanged) {
        skipped++;
      } else {
        try {
          final scanned = await saf.readEntry(
            entry,
            folder.id,
            tagTimeout: tagTimeout,
          );
          final id = await db.upsertScannedTrack(scanned);
          await _store.save(id, scanned);
          if (indexed.containsKey(uri)) {
            updated++;
          } else {
            added++;
          }
        } catch (_) {
          errors++;
        }
      }
      progress = progress.copyWith(
        processed: progress.processed + 1,
        currentFile: entry.name,
        added: added,
        updated: updated,
        skipped: skipped,
        errors: errors,
      );
      onProgress?.call(progress);
    }

    await db.setMissing(
      indexed.keys.where((path) => !present.contains(path)),
      missing: true,
    );
    await db.markFolderScanned(folder.id);

    onProgress?.call(progress.copyWith(
      running: false,
      done: true,
      currentFile: null,
      message: _summary(added, updated, skipped, errors),
    ));
  }

  String _summary(int added, int updated, int skipped, int errors) =>
      '$added novas, $updated atualizadas, $skipped sem mudança'
      '${errors > 0 ? ', $errors com erro' : ''}.';
}
