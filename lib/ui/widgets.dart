import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';

class TrackCover extends StatelessWidget {
  const TrackCover({
    super.key,
    required this.path,
    this.size = 48,
    this.radius = 6,
    this.cacheWidth = 128,
  });

  final String? path;
  final double size;
  final double radius;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final file = path == null ? null : File(path!);
    final shape = BorderRadius.circular(radius);
    if (file == null || !file.existsSync()) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: shape,
        ),
        child: Icon(
          Icons.music_note,
          size: size * 0.45,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return ClipRRect(
      borderRadius: shape,
      child: Image.file(
        file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: theme.colorScheme.surfaceContainerHighest,
          child: Icon(Icons.music_note, size: size * 0.45),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class BlurredCoverBackground extends StatelessWidget {
  const BlurredCoverBackground({
    super.key,
    required this.coverPath,
    required this.child,
  });

  final String? coverPath;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final file = coverPath == null ? null : File(coverPath!);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (file != null && file.existsSync())
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Image.file(
              file,
              fit: BoxFit.cover,
              cacheWidth: 64,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        Container(
          color: (dark ? Colors.black : Colors.white).withValues(alpha: 0.72),
        ),
        child,
      ],
    );
  }
}

String formatDuration(int? milliseconds) {
  if (milliseconds == null || milliseconds <= 0) return '--:--';
  final minutes = milliseconds ~/ 60000;
  final seconds = (milliseconds % 60000) ~/ 1000;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

String formatPosition(Duration position) =>
    formatDuration(position.inMilliseconds);

/// "2 h 15 min" / "12 min" / "40 s" for totals.
String formatTotal(int milliseconds) {
  if (milliseconds <= 0) return '0 min';
  final hours = milliseconds ~/ 3600000;
  final minutes = (milliseconds % 3600000) ~/ 60000;
  if (hours > 0) return '$hours h ${minutes.toString().padLeft(2, '0')} min';
  if (minutes > 0) return '$minutes min';
  return '${(milliseconds / 1000).round()} s';
}

/// Artist and album, hiding "Desconhecido" parts so files without tags do not
/// show a subtitle full of placeholders.
String trackSubtitle(MusicTrack track) {
  final artist = track.displayArtist;
  final album = track.displayAlbum;
  if (album == unknownLabel) return artist;
  return '$artist • $album';
}
