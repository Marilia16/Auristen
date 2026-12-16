import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shared_storage/shared_storage.dart' as saf;

import '../data/models.dart';
import 'scan_utils.dart';
import 'tag_reader.dart';

/// A file discovered through the Android Storage Access Framework.
class SafFile {
  const SafFile({
    required this.uri,
    required this.name,
    required this.isDirectory,
    this.size,
    this.modifiedAt,
  });

  final Uri uri;
  final String name;
  final bool isDirectory;
  final int? size;
  final int? modifiedAt;
}

/// Android-only access to user folders through SAF.
///
/// The user grants read access to a tree, and the app lists/reads documents.
/// Nothing is ever written, renamed or deleted inside that tree.
class SafLibrary {
  static const _columns = [
    saf.DocumentFileColumn.displayName,
    saf.DocumentFileColumn.mimeType,
    saf.DocumentFileColumn.size,
    saf.DocumentFileColumn.lastModified,
    saf.DocumentFileColumn.id,
  ];

  /// How deep the traversal may go, as a guard against pathological trees.
  static const int maxDepth = 24;
  static const int maxDirectories = 5000;

  /// Shows the system folder picker. Returns the persisted tree URI, or `null`
  /// when the user cancels.
  Future<String?> pickFolder() async {
    final uri = await saf.openDocumentTree(
      grantWritePermission: false,
      persistablePermission: true,
    );
    return uri?.toString();
  }

  /// Gives up the persisted permission for a removed folder. The files are not
  /// touched; the app simply can no longer read that tree.
  Future<void> release(String uriText) async {
    try {
      await saf.releasePersistableUriPermission(Uri.parse(uriText));
    } catch (_) {
      // Permission may already be gone.
    }
  }

  Future<bool> canRead(String uriText) async {
    try {
      return await saf.canRead(Uri.parse(uriText)) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Recursively lists [root], yielding files and directories as they are
  /// found. Errors in one directory do not abort the whole walk.
  Stream<SafFile> walk(Uri root) async* {
    final pending = <(Uri, int)>[(root, 0)];
    final visited = <String>{};
    var directories = 0;

    while (pending.isNotEmpty && directories < maxDirectories) {
      final (directory, depth) = pending.removeLast();
      if (!visited.add(directory.toString()) || depth > maxDepth) continue;
      directories++;
      List<saf.DocumentFile> children;
      try {
        children = await _children(directory);
      } catch (_) {
        continue;
      }
      for (final child in children) {
        final name = child.name;
        if (name == null) continue;
        final file = SafFile(
          uri: child.uri,
          name: name,
          isDirectory: child.isDirectory ?? false,
          size: child.size,
          modifiedAt: child.lastModified?.millisecondsSinceEpoch,
        );
        if (file.isDirectory) {
          pending.add((child.uri, depth + 1));
        }
        yield file;
      }
    }
  }

  Future<List<saf.DocumentFile>> _children(Uri directory) {
    final completer = Completer<List<saf.DocumentFile>>();
    final files = <saf.DocumentFile>[];
    StreamSubscription<saf.DocumentFile>? subscription;
    final timer = Timer(const Duration(seconds: 30), () {
      subscription?.cancel();
      if (!completer.isCompleted) completer.complete(files);
    });
    subscription = saf.listFiles(directory, columns: _columns).listen(
      files.add,
      onError: (Object error) {
        timer.cancel();
        if (!completer.isCompleted) completer.completeError(error);
      },
      onDone: () {
        timer.cancel();
        if (!completer.isCompleted) completer.complete(files);
      },
    );
    return completer.future;
  }

  /// Reads tags for a SAF file by copying it to a temporary file.
  ///
  /// The copy exists only while its tags are being read and is deleted right
  /// after; the original document is never modified. Very large files are
  /// indexed from the file name alone, to avoid copying gigabytes.
  Future<ScannedTrack> readEntry(
    SafFile entry,
    int folderId, {
    Duration tagTimeout = const Duration(seconds: 20),
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final format = extensionOf(entry.name);
    final tooLarge = (entry.size ?? 0) > 128 * 1024 * 1024;

    TagData tags = const TagData();
    if (!tooLarge) {
      Directory? temp;
      try {
        final bytes = await saf.getDocumentContent(entry.uri);
        if (bytes != null && bytes.isNotEmpty) {
          temp = await Directory.systemTemp.createTemp('auristen_saf_');
          final file = File(p.join(temp.path, 'tags.$format'));
          await file.writeAsBytes(bytes, flush: true);
          tags = await readTagsSecurely(file.path, timeout: tagTimeout);
        }
      } catch (_) {
        tags = const TagData();
      } finally {
        if (temp != null) {
          try {
            await temp.delete(recursive: true);
          } catch (_) {}
        }
      }
    }

    return ScannedTrack(
      folderId: folderId,
      path: entry.uri.toString(),
      fileSize: entry.size,
      modifiedAt: entry.modifiedAt,
      format: format,
      addedAt: now,
      durationMs: tags.durationMs,
      title: tags.title ?? fallbackTitle(entry.name),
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
  }
}
