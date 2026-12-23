import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

/// Tags and embedded data read from one audio file. Reading never writes.
class TagData {
  const TagData({
    this.durationMs,
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.genre,
    this.year,
    this.trackNumber,
    this.coverBytes,
    this.coverMimeType,
    this.embeddedLyrics,
  });

  final int? durationMs;
  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final List<int>? coverBytes;
  final String? coverMimeType;
  final String? embeddedLyrics;
}

/// Reads tags (and the embedded front cover) from [file].
///
/// A corrupt or unsupported file yields empty tags instead of throwing, so the
/// scan keeps going and the track stays available with "Desconhecido" fields.
Future<TagData> readTags(File file) async {
  AudioMetadata? metadata;
  try {
    metadata = readMetadata(file, getImage: true);
  } catch (_) {
    return const TagData();
  }

  final pictures = metadata.pictures;
  Picture? cover;
  for (final picture in pictures) {
    if (picture.pictureType == PictureType.coverFront) {
      cover = picture;
      break;
    }
  }
  cover ??= pictures.isEmpty ? null : pictures.first;

  final genres = metadata.genres;
  return TagData(
    durationMs: metadata.duration?.inMilliseconds,
    title: _clean(metadata.title),
    artist: _clean(metadata.artist),
    album: _clean(metadata.album),
    albumArtist: _clean(metadata.albumArtist),
    genre: genres.isEmpty ? null : _clean(genres.first),
    year: metadata.year?.year,
    trackNumber: metadata.trackNumber,
    coverBytes: cover?.bytes,
    coverMimeType: cover?.mimetype,
    embeddedLyrics: _clean(metadata.lyrics),
  );
}

String? _clean(String? value) {
  final trimmed = (value ?? '').trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Reads tags on a background isolate with a hard time limit.
///
/// Tag parsing is synchronous work. Running it on the UI isolate froze the
/// window while a big file was read, and one malformed file could block the
/// whole scan forever. Here each file gets its own short-lived isolate, which
/// is killed when [timeout] expires; the caller then indexes the track with the
/// file name as title and "Desconhecido" for the rest.
Future<TagData> readTagsSecurely(
  String path, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final port = ReceivePort();
  Isolate? isolate;
  try {
    isolate = await Isolate.spawn(
      _tagIsolateMain,
      <Object>[port.sendPort, path],
      debugName: 'auristen-tags',
    );
    final message = await port.first.timeout(timeout);
    return message is TagData ? message : const TagData();
  } on TimeoutException {
    return const TagData();
  } catch (_) {
    return const TagData();
  } finally {
    port.close();
    isolate?.kill(priority: Isolate.beforeNextEvent);
  }
}

Future<void> _tagIsolateMain(List<Object> args) async {
  final send = args[0] as SendPort;
  final path = args[1] as String;
  TagData data;
  try {
    data = await readTags(File(path));
  } catch (_) {
    data = const TagData();
  }
  send.send(data);
}
