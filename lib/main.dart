import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/app_settings.dart';
import 'data/database.dart';
import 'library/scanner.dart';
import 'playback/playback_controller.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Linux needs the media_kit backend; Android uses the native ExoPlayer one.
  // media_kit throws when libmpv is missing, which used to kill the app on
  // launch. The library must still open, so the failure becomes a banner.
  String? audioWarning;
  if (!Platform.isAndroid) {
    try {
      JustAudioMediaKit.ensureInitialized();
    } catch (error) {
      audioWarning = 'Áudio desativado: não encontrei a libmpv. Instale o mpv '
          '(sudo pacman -S mpv) e abra o Auristen de novo.';
      debugPrint('Backend de áudio indisponível: $error');
    }
  }

  final db = await AuristenDatabase.open();
  final support = await getApplicationSupportDirectory();
  final scanner = LibraryScanner(db, p.join(support.path, 'covers'));
  final settings = AppSettings(db);
  await settings.load();

  final controller = PlaybackController(db, player: AudioPlayer());
  await controller.init();

  // Android: notificação de mídia. Linux: o audio_service_mpris publica o app
  // como player MPRIS, e o desktop (GNOME, KDE...) passa a mandar as teclas de
  // mídia (play/pausa, próxima, anterior) para ele.
  if (Platform.isAndroid || Platform.isLinux) {
    controller.handler = await AudioService.init<AuristenAudioHandler>(
      builder: () => AuristenAudioHandler(controller),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'app.auristen.playback',
        androidNotificationIcon: 'drawable/ic_stat_music',
        androidNotificationChannelName: 'Reprodução',
        androidNotificationChannelDescription:
            'Controles de reprodução do Auristen',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
    controller.handler!.publish();
  }

  runApp(AuristenApp(
    db: db,
    scanner: scanner,
    settings: settings,
    controller: controller,
    audioWarning: audioWarning,
  ));
}

class AuristenApp extends StatefulWidget {
  const AuristenApp({
    super.key,
    required this.db,
    required this.scanner,
    required this.settings,
    required this.controller,
    this.audioWarning,
  });

  final AuristenDatabase db;
  final LibraryScanner scanner;
  final AppSettings settings;
  final PlaybackController controller;
  final String? audioWarning;

  @override
  State<AuristenApp> createState() => _AuristenAppState();
}

class _AuristenAppState extends State<AuristenApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Rescan when the app comes back (no continuous folder monitoring).
      widget.scanner.scanAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the person changes the theme in Settings.
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) => MaterialApp(
        title: 'Auristen',
        debugShowCheckedModeBanner: false,
        themeMode: switch (widget.settings.theme) {
          AppTheme.system => ThemeMode.system,
          AppTheme.light => ThemeMode.light,
          AppTheme.dark => ThemeMode.dark,
        },
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2F6F62),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2F6F62),
            brightness: Brightness.dark,
          ),
          // Black background in dark mode, as requested.
          scaffoldBackgroundColor: Colors.black,
          useMaterial3: true,
        ),
        home: AppShell(
          db: widget.db,
          scanner: widget.scanner,
          settings: widget.settings,
          controller: widget.controller,
          audioWarning: widget.audioWarning,
        ),
      ),
    );
  }
}
