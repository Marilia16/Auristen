import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/app_info.dart';

/// A lyrics version returned by LRCLIB.
class LyricCandidate {
  const LyricCandidate({
    required this.trackName,
    required this.artistName,
    required this.albumName,
    this.id,
    this.durationSeconds,
    this.syncedLyrics,
    this.plainLyrics,
  });

  final int? id;
  final String trackName;
  final String artistName;
  final String albumName;
  final int? durationSeconds;
  final String? syncedLyrics;
  final String? plainLyrics;

  bool get hasSynced => (syncedLyrics ?? '').trim().isNotEmpty;
  String get bestContent => hasSynced ? syncedLyrics!.trim() : (plainLyrics ?? '').trim();
}

/// Minimal LRCLIB client (https://lrclib.net), free and key-less.
///
/// Only title, artist, album and duration are sent — never audio.
class LrclibClient {
  LrclibClient({http.Client? client, this.timeout = const Duration(seconds: 8)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const _base = 'https://lrclib.net/api';
  static const _userAgent = '$appName/$appVersion (local music player)';

  Future<List<LyricCandidate>> search({
    required String title,
    required String artist,
    String? album,
    int? durationMs,
  }) async {
    final query = <String, String>{
      'track_name': title,
      'artist_name': artist,
      if (album != null && album.trim().isNotEmpty) 'album_name': album.trim(),
      if (durationMs != null && durationMs > 0)
        'duration': (durationMs / 1000).round().toString(),
    };
    final uri = Uri.parse('$_base/search').replace(queryParameters: query);
    final response = await _client
        .get(uri, headers: const {'User-Agent': _userAgent})
        .timeout(timeout);
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map<String, dynamic>)
          LyricCandidate(
            id: item['id'] as int?,
            trackName: (item['trackName'] as String? ?? '').trim(),
            artistName: (item['artistName'] as String? ?? '').trim(),
            albumName: (item['albumName'] as String? ?? '').trim(),
            durationSeconds: (item['duration'] as num?)?.round(),
            syncedLyrics: item['syncedLyrics'] as String?,
            plainLyrics: item['plainLyrics'] as String?,
          ),
    ].where((candidate) => candidate.bestContent.isNotEmpty).toList();
  }

  /// Picks the version that matches the track best, using the duration to
  /// avoid grabbing the lyrics of a different recording.
  static LyricCandidate? pickBest(
    List<LyricCandidate> candidates, {
    required String title,
    required String artist,
    String? album,
    int? durationMs,
  }) {
    if (candidates.isEmpty) return null;
    String norm(String value) => value.toLowerCase().trim();
    int score(LyricCandidate candidate) {
      var total = 0;
      if (norm(candidate.trackName) == norm(title)) total += 3;
      if (norm(candidate.artistName) == norm(artist)) total += 3;
      if (album != null &&
          album.trim().isNotEmpty &&
          norm(candidate.albumName) == norm(album)) {
        total += 2;
      }
      final seconds = durationMs == null ? null : (durationMs / 1000).round();
      final candidateSeconds = candidate.durationSeconds;
      if (seconds != null && candidateSeconds != null) {
        final diff = (seconds - candidateSeconds).abs();
        if (diff <= 2) {
          total += 4;
        } else if (diff <= 5) {
          total += 2;
        } else if (diff > 15) {
          total -= 3;
        }
      }
      if (candidate.hasSynced) total += 1;
      return total;
    }

    final sorted = [...candidates]..sort((a, b) => score(b).compareTo(score(a)));
    return score(sorted.first) > 0 ? sorted.first : null;
  }
}
