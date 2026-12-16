import 'package:path/path.dart' as p;

/// Extensions we attempt to read. Playback support is a separate question,
/// decided by the audio backend of each platform.
const Set<String> supportedAudioExtensions = {
  'mp3',
  'flac',
  'm4a',
  'mp4',
  'aac',
  'ogg',
  'opus',
  'wav',
};

/// Lower-case extension without the dot, or an empty string.
String extensionOf(String fileNameOrPath) {
  final dot = fileNameOrPath.lastIndexOf('.');
  if (dot < 0 || dot == fileNameOrPath.length - 1) return '';
  return fileNameOrPath.substring(dot + 1).toLowerCase();
}

bool isAudioFileName(String name) =>
    supportedAudioExtensions.contains(extensionOf(name));

/// Title used when a file has no title tag: the file name without extension.
String fallbackTitle(String fileNameOrPath) => p.basenameWithoutExtension(fileNameOrPath);

/// Mime type hint used to store the extracted cover with the right extension.
String coverExtensionFor(String? mimeType) =>
    (mimeType ?? '').toLowerCase().contains('png') ? 'png' : 'jpg';

/// Turns a SAF tree URI into something readable for the folder list.
/// `content://com.android.externalstorage.documents/tree/primary%3AMusic`
/// becomes `Music`.
String safFolderLabel(String uriText) {
  final uri = Uri.tryParse(uriText);
  if (uri == null) return uriText;
  String decoded;
  try {
    decoded = Uri.decodeFull(uri.path);
  } catch (_) {
    decoded = uri.path;
  }
  final segments = decoded.split('/').where((part) => part.isNotEmpty).toList();
  if (segments.isEmpty) return uriText;
  var label = segments.last;
  final colon = label.indexOf(':');
  if (colon >= 0 && colon < label.length - 1) label = label.substring(colon + 1);
  final slash = label.lastIndexOf('/');
  if (slash >= 0 && slash < label.length - 1) label = label.substring(slash + 1);
  return label.isEmpty ? uriText : label;
}
