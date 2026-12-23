import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/database.dart';
import 'saf_library.dart';

/// Asks for a music folder and registers it.
///
/// Linux: typed absolute path, validated on disk.
/// Android: system SAF folder picker, with a persisted read permission.
Future<bool> pickAndAddFolder(BuildContext context, AuristenDatabase db) async {
  if (Platform.isAndroid) {
    return _pickAndroidFolder(context, db);
  }

  final controller = TextEditingController(
    text: p.join(Platform.environment['HOME'] ?? '', 'Music'),
  );
  final path = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Adicionar pasta'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Caminho completo da pasta de músicas neste computador:'),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '/home/usuario/Música',
            ),
            onSubmitted: (value) => Navigator.pop(context, value.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Adicionar'),
        ),
      ],
    ),
  );
  if (path == null || path.isEmpty) return false;
  final directory = Directory(path);
  if (!await directory.exists()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pasta não encontrada: $path')),
      );
    }
    return false;
  }
  await db.addFolder(directory.absolute.path);
  return true;
}

Future<bool> _pickAndroidFolder(BuildContext context, AuristenDatabase db) async {
  final saf = SafLibrary();
  String? uri;
  try {
    uri = await saf.pickFolder();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o seletor de pastas.'),
        ),
      );
    }
    return false;
  }
  if (uri == null || uri.isEmpty) return false; // user cancelled

  if (!await saf.canRead(uri)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A pasta escolhida não permitiu leitura.'),
        ),
      );
    }
    return false;
  }
  await db.addFolder(uri);
  return true;
}

/// Releases the persisted SAF permission for a folder that is being removed
/// from the app. Audio files are not touched.
Future<void> releaseFolderAccess(String folderPath) async {
  if (!Platform.isAndroid) return;
  if (!folderPath.startsWith('content://')) return;
  await SafLibrary().release(folderPath);
}
