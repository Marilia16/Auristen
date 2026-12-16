import 'package:material_ui/material_ui.dart';

import '../core/app_settings.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../library/folder_picker.dart';
import '../library/scanner.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.db,
    required this.scanner,
    required this.settings,
  });

  final AuristenDatabase db;
  final LibraryScanner scanner;
  final AppSettings settings;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  List<MusicFolder> _folders = const [];
  ScanProgress? _progress;
  int _trackCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final folders = await widget.db.folders();
    final tracks = await widget.db.tracks(includeMissing: true);
    if (!mounted) return;
    setState(() {
      _folders = folders;
      _trackCount = tracks.where((track) => !track.isMissing).length;
    });
  }

  Future<void> _scan() async {
    await widget.scanner.scanAll(
      onProgress: (progress) {
        if (mounted) setState(() => _progress = progress);
      },
    );
    await _load();
    if (mounted) setState(() => _progress = null);
  }

  Future<void> _addFolder() async {
    final added = await pickAndAddFolder(context, widget.db);
    await _load();
    if (added) await _scan();
  }

  Future<void> _removeFolder(MusicFolder folder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover pasta'),
        content: Text(
          '"${folder.displayName}" será removida do Auristen. '
          'Os arquivos de música não serão apagados nem alterados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover do app'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.db.removeFolder(folder.id);
    await releaseFolderAccess(folder.path);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _progress;
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Aparência', style: theme.textTheme.titleMedium),
          ),
          SwitchListTile(
            title: const Text('Fundo com a capa do álbum'),
            subtitle: const Text(
              'Usa a capa borrada como fundo no player e na letra, com uma camada '
              'para manter o contraste. Vale na hora, sem reiniciar.',
            ),
            value: widget.settings.coverBackground,
            onChanged: (value) => widget.settings.setCoverBackground(value),
          ),
          ListTile(
            title: const Text('Tema'),
            subtitle: const Text('Segue o tema claro/escuro do sistema.'),
            trailing: const Icon(Icons.brightness_auto),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Biblioteca', style: theme.textTheme.titleMedium),
          ),
          ListTile(
            title: const Text('Músicas indexadas'),
            subtitle: Text('$_trackCount na biblioteca'),
            leading: const Icon(Icons.library_music_outlined),
          ),
          for (final folder in _folders)
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(folder.displayName),
              subtitle: Text(
                folder.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: 'Remover do app (não apaga arquivos)',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => _removeFolder(folder),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Adicionar pasta'),
            onTap: _addFolder,
          ),
          ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('Reescanear agora'),
            subtitle: const Text('Lê só arquivos novos ou modificados.'),
            enabled: progress?.running != true,
            onTap: progress?.running == true ? null : _scan,
          ),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: progress.done ? null : progress.fraction,
                    minHeight: 6,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    progress.message ??
                        '${progress.processed} de ${progress.filesFound} arquivos',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Privacidade', style: theme.textTheme.titleMedium),
          ),
          const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Tudo fica no seu aparelho'),
            subtitle: Text(
              'Biblioteca, capas, playlists, favoritos, letras, histórico e '
              'configurações ficam em um banco local. O app não tem conta, '
              'servidor, sincronização ou coleta de dados. Tocar músicas locais '
              'não usa internet.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.shield_outlined),
            title: Text('Seus arquivos não são alterados'),
            subtitle: Text(
              'O Auristen só lê os arquivos. Nada é movido, copiado, '
              'modificado ou apagado. Também não há envio de áudio para '
              'serviços externos.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Auristen 1.0.0'),
            subtitle: Text('Flutter • SQLite local'),
          ),
        ],
      ),
    );
  }
}
