import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart'
    show NeoAppUpdateBanner, NeoBootSplash, NeoFestiveOverlay, NeoHomeBanner;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'main_auth.dart';
import 'main_controller.dart';
import 'main_floating.dart';
import 'main_shell.dart';
import 'main_theme.dart';
import 'l10n/gen/app_l10n.dart';
import 'src/app_update_source.dart';
import 'src/desktop/meeting_detector.dart';
import 'src/desktop/window_coordinator.dart';
import 'src/devices/audio_codec_decoder.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  unawaited(initializeWearableAudioCodecs());
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows)) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      await const DesktopWindowCoordinator().initialWindowOptions(),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }
  runApp(const NeoRecallApp());
}

class NeoRecallApp extends StatefulWidget {
  const NeoRecallApp({super.key});
  @override
  State<NeoRecallApp> createState() => _NeoRecallAppState();
}

class _NeoRecallAppState extends State<NeoRecallApp>
    with WindowListener, TrayListener, WidgetsBindingObserver {
  late final NeoRecallController controller = NeoRecallController()
    ..addListener(_changed);
  bool _trayRecording = false;
  bool _floatingMode = false;
  bool _desktopExperienceReady = false;
  bool _configuringWindow = false;
  bool _meetingEnded = false;
  MeetingActivity? _meetingActivity;
  MeetingDetector? _meetingDetector;
  StreamSubscription<MeetingActivity>? _meetingSubscription;
  final DesktopWindowCoordinator _window = const DesktopWindowCoordinator();
  bool get _desktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(controller.initialize());
    if (_desktop) {
      controller.appUpdater.quit = _quit;
      _initializeDesktopShell();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning to the foreground proactively resumes sync and refresh instead
    // of waiting for the periodic upload timer or a connectivity event.
    if (state == AppLifecycleState.resumed) {
      unawaited(controller.onAppResumed());
    } else {
      controller.onAppPaused();
    }
  }

  void _changed() {
    final recordingStopped = _trayRecording && !controller.isRecording;
    if (recordingStopped && _meetingEnded) {
      _meetingActivity = null;
      _meetingEnded = false;
    }
    if (mounted) setState(() {});
    if (_desktop && _trayRecording != controller.isRecording) {
      _trayRecording = controller.isRecording;
      _updateTray();
    }
    if (_desktop) unawaited(_syncDesktopExperience());
  }

  Future<void> _initializeDesktopShell() async {
    windowManager.addListener(this);
    trayManager.addListener(this);
    await windowManager.setPreventClose(true);
    await _updateTray();
  }

  Future<void> _showWindow() async {
    if (controller.authenticated) {
      await _enterFloatingMode();
    } else {
      await _window.show();
    }
  }

  Future<void> _hideWindow() => _window.hide();

  Future<void> _syncDesktopExperience() async {
    if (_configuringWindow || !controller.initialized) return;
    if (!controller.authenticated) {
      if (_desktopExperienceReady) {
        _desktopExperienceReady = false;
        await _meetingSubscription?.cancel();
        _meetingSubscription = null;
        await _meetingDetector?.dispose();
        _meetingDetector = null;
        await _openLibrary(selectNotes: false);
      } else if (_desktop) {
        // Sign-in and local setup are ordinary windows: make sure nothing left
        // the native window transparent from an earlier floating session.
        await _applyChromeBackground();
      }
      return;
    }
    if (_desktopExperienceReady) return;
    _desktopExperienceReady = true;
    _meetingDetector = createMeetingDetector();
    _meetingSubscription = _meetingDetector!.activities.listen(
      _onMeetingActivity,
    );
    await _meetingDetector!.start();
    await _enterFloatingMode();
  }

  void _onMeetingActivity(MeetingActivity activity) {
    if (!mounted) return;
    if (activity.type == MeetingActivityType.started) {
      setState(() {
        _meetingActivity = activity;
        _meetingEnded = false;
      });
      if (!controller.isRecording) {
        unawaited(_enterFloatingMode(activate: false));
      }
      return;
    }
    if (_meetingActivity?.application == activity.application) {
      if (controller.isRecording) {
        setState(() => _meetingEnded = true);
        unawaited(_enterFloatingMode(activate: false));
      } else {
        setState(() {
          _meetingActivity = null;
          _meetingEnded = false;
        });
      }
    }
  }

  Future<void> _enterFloatingMode({bool activate = true}) async {
    if (!_desktop || !controller.authenticated || _configuringWindow) return;
    _configuringWindow = true;
    try {
      if (mounted && !_floatingMode) setState(() => _floatingMode = true);
      await _window.showFloating(activate: activate);
    } finally {
      _configuringWindow = false;
    }
  }

  Future<void> _openLibrary({bool selectNotes = true}) async {
    if (!_desktop || _configuringWindow) return;
    _configuringWindow = true;
    try {
      if (selectNotes && controller.page == RecallPage.record) {
        controller.selectLibraryTab(LibraryTab.moments);
      }
      if (mounted && _floatingMode) setState(() => _floatingMode = false);
      await _window.showLibrary(
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
      );
    } finally {
      _configuringWindow = false;
    }
  }

  Future<void> _updateTray() async {
    final stem = controller.isRecording ? 'tray_recording' : 'tray_idle';
    await trayManager.setIcon(
      'assets/branding/$stem.${Platform.isWindows ? 'ico' : 'png'}',
    );
    await trayManager.setToolTip(
      controller.isRecording ? 'NeoRecall — Recording' : 'NeoRecall',
    );
    await trayManager.setContextMenu(
      Menu(
        items: <MenuItem>[
          MenuItem(
            label: controller.strings.trayQuickCapture,
            onClick: (_) => _showWindow(),
          ),
          MenuItem(
            label: controller.strings.trayOpenLibrary,
            onClick: (_) => _openLibrary(),
          ),
          if (controller.isRecording)
            MenuItem(
              label: controller.strings.trayStopRecording,
              onClick: (_) async => controller.stopRecording(),
            ),
          MenuItem.separator(),
          MenuItem(
            label: controller.strings.trayQuit,
            onClick: (_) => _quit(),
          ),
        ],
      ),
    );
  }

  /// Quits for real: from the tray, and when an update replaces the app.
  Future<void> _quit() async {
    if (controller.isRecording) await controller.stopRecording();
    await windowManager.setPreventClose(false);
    await trayManager.destroy();
    await windowManager.destroy();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_desktop) {
      windowManager.removeListener(this);
      trayManager.removeListener(this);
    }
    unawaited(_meetingSubscription?.cancel());
    unawaited(_meetingDetector?.dispose());
    controller.removeListener(_changed);
    controller.dispose();
    super.dispose();
  }

  @override
  void onWindowClose() async {
    // Keep the tray process alive so meeting detection and upload recovery keep
    // working after the visible window closes.
    await _window.hide();
  }

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    if (_desktop && !_floatingMode) unawaited(_applyChromeBackground());
  }

  Future<void> _applyChromeBackground() => _window.applyChromeBackground(
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'NeoRecall',
    // The chosen language, not the device's: the picker in settings has to win
    // over the platform, and it is also what the server writes memories in.
    locale: controller.language.locale,
    localizationsDelegates: AppL10n.localizationsDelegates,
    supportedLocales: AppL10n.supportedLocales,
    themeMode: controller.themeMode,
    theme: buildNeoRecallTheme(Brightness.light),
    darkTheme: buildNeoRecallTheme(Brightness.dark),
    // Signed-in visitors of the landing page are sent here; offer the way back.
    builder: (context, child) {
      final content = NeoHomeBanner(
        ready: controller.initialized && controller.authenticated,
        child: Stack(
          children: <Widget>[
            child ?? const SizedBox.shrink(),
            if (_desktop && !_floatingMode && controller.appUpdater.showBanner)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: NeoAppUpdateBanner(
                        palette: neoRecallPaletteOf(context),
                        updater: controller.appUpdater,
                        strings: neoRecallUpdateStrings(AppL10n.of(context)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
      if (_floatingMode) return content;
      return NeoFestiveOverlay(controller: controller.festive, child: content);
    },
    home: !controller.initialized
        ? const _NeoRecallSplashView()
        : controller.authenticated && !controller.requiresBackendUrlSetup
        ? _desktop && _floatingMode
              ? FloatingCaptureWindow(
                  controller: controller,
                  meetingActivity: _meetingActivity,
                  meetingEnded: _meetingEnded,
                  onOpenLibrary: () => _openLibrary(),
                  onHide: () => _hideWindow(),
                  onConsentVisibilityChanged: (visible) => visible
                      ? _window.showConsentSurface()
                      : _window.showFloating(),
                )
              : NeoRecallShell(controller: controller)
        : NeoRecallAuthScreen(controller: controller),
  );
}

class _NeoRecallSplashView extends StatelessWidget {
  const _NeoRecallSplashView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: NeoBootSplash(
        product: 'NeoRecall',
        semanticLabel: AppL10n.of(context).appLoading,
      ),
    );
  }
}
