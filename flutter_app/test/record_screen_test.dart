import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neorecall/main_controller.dart';
import 'package:neorecall/main_record.dart';
import 'package:neorecall/main_theme.dart';
import 'package:neorecall/src/capture/capture_defaults.dart';
import 'package:neorecall/src/devices/audio_device_adapter.dart';
import 'package:neorecall/src/recording/audio_frame.dart';
import 'package:neorecall/src/recording/recorder.dart';
import 'package:neorecall/src/sync/processing_status.dart';
import 'package:neorecall/src/sync/pending_audio_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';

/// The record screen animates and samples audio levels only while recording, so
/// the live state needs its own coverage: the idle screen must settle, the live
/// screen must show elapsed time driven by its own clock (not by audio
/// callbacks), and leaving the screen must stop the ticker.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppL10n.localizationsDelegates,
    supportedLocales: AppL10n.supportedLocales,
    theme: buildNeoRecallTheme(Brightness.dark),
    home: Scaffold(body: child),
  );

  NeoRecallController recordingController() {
    final controller = _PlaybackController(recorder: _FakeRecorder())
      ..recordingStartedAt = DateTime.now().toUtc().subtract(
        const Duration(minutes: 3, seconds: 5),
      )
      ..audioLevel = 0.7
      ..pendingAudioBytes = 3 * 1048576
      ..processingLedgerStatus = const ProcessingStatusSnapshot(
        pendingBytes: 3 * 1048576,
        pendingAudioDuration: Duration(hours: 1, minutes: 12),
        phoneQueued: 2,
        uploading: 1,
        totalPending: 3,
        eta: Duration(minutes: 2),
      );
    return controller;
  }

  testWidgets('the live stage shows elapsed time and the stop control', (
    tester,
  ) async {
    final controller = recordingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('Recording is visible and active'), findsOneWidget);
    expect(find.text('00:03:05'), findsOneWidget);
    expect(find.text('Stop and finalize'), findsOneWidget);
    expect(find.byTooltip('Start recording'), findsNothing);
    expect(find.text('CAPTURE SOURCE'), findsNothing);
    expect(find.text('CAPTURE SOURCES'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('recording-context-highlight')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('recording-context-note')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('recording-context-photo')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('recording-context-file')),
      findsOneWidget,
    );
    expect(find.text('Uploading to server'), findsOneWidget);
    expect(find.textContaining('3.0 MB protected'), findsOneWidget);
    expect(find.textContaining('1h 12m audio'), findsOneWidget);
    expect(find.textContaining('ETA about 2 min'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tearing the screen down must cancel the sampler; a leaked periodic timer
    // fails the test binding at the end of the test.
    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    await tester.pump();
  });

  testWidgets('processing status expands into the full interactive pipeline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = recordingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('No device backlog'), findsOneWidget);
    expect(
      tester
          .widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade))
          .crossFadeState,
      CrossFadeState.showFirst,
    );

    await tester.ensureVisible(find.text('Uploading to server'));
    await tester.tap(find.text('Uploading to server'));
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      tester
          .widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade))
          .crossFadeState,
      CrossFadeState.showSecond,
    );
    expect(find.text('Device transfer'), findsOneWidget);
    expect(find.text('Stored on phone'), findsOneWidget);
    expect(find.text('Server upload'), findsOneWidget);
    expect(find.text('Server transcription'), findsOneWidget);
    expect(find.text('Safe completion'), findsOneWidget);
    expect(find.text('Review queued audio'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final reviewButton = find.byKey(
      const ValueKey<String>('pending-audio-review'),
    );
    tester.widget<OutlinedButton>(reviewButton).onPressed!.call();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(
      find.text('Local playback only · upload continues normally'),
      findsOneWidget,
    );
    expect(find.text('On this device'), findsOneWidget);
    expect(find.textContaining('part'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    await tester.pump();
  });

  testWidgets('Wi-Fi wait exposes a one-time mobile-data upload action', (
    tester,
  ) async {
    final controller = recordingController()
      ..processingLedgerStatus = const ProcessingStatusSnapshot(
        pendingBytes: 1048576,
        phoneQueued: 1,
        totalPending: 1,
        waitingForUnmeteredNetwork: true,
        issues: <ProcessingIssue>[
          ProcessingIssue(
            message:
                'Waiting for Wi-Fi because mobile-data uploads are disabled.',
          ),
        ],
      );
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));

    final action = find.byKey(
      const ValueKey<String>('upload-with-mobile-data'),
    );
    expect(action, findsOneWidget);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pump();

    expect(
      (controller as _PlaybackController).mobileDataUploadRequested,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a silent source still reads as live for hours', (tester) async {
    // The fake recorder emits no level events at all, so nothing here depends
    // on audio callbacks arriving — the stage drives itself.
    final controller = NeoRecallController(recorder: _FakeRecorder())
      ..recordingStartedAt = DateTime.now().toUtc().subtract(
        const Duration(hours: 2, minutes: 7, seconds: 9),
      )
      ..audioLevel = 0;
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('02:07:09'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    await tester.pump();
  });

  testWidgets('the idle screen settles instead of animating forever', (
    tester,
  ) async {
    final controller = NeoRecallController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    // Would time out if the orb kept a repeating animation running while idle.
    await tester.pumpAndSettle();

    expect(find.text('STANDBY'), findsOneWidget);
    expect(find.text('Ready to record'), findsOneWidget);
    expect(find.byTooltip('Start recording'), findsOneWidget);
    // The page names its source in one line; the picker itself is behind the
    // sheet rather than laid out on the page.
    expect(find.text('WHERE TO RECORD'), findsNothing);
    expect(find.text('Record from'), findsNothing);
    expect(find.text('change'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone microphone hides the offline wearable sync card', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = NeoRecallController();
    await controller.audioDeviceSessions.bindAccount('account-1');
    controller.audioDeviceSessions.preferredDevice =
        const AudioDeviceDescriptor(
          adapterId: 'omi_family',
          deviceKey: 'pocket-1',
          displayName: 'Pocket recorder',
          transport: 'bluetooth_le',
          metadata: <String, Object?>{'type': 'heyPocket'},
        );
    controller.preferBluetoothCapture = true;
    controller.preferredDeviceLabel = 'Pocket recorder';
    controller.audioDeviceSessions.state =
        DeviceTransportState.connectedStandby;
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();
    // The chip and the source line carry the device; the page has no banner
    // repeating the same sentence back.
    expect(find.text('Pocket recorder'), findsWidgets);
    expect(find.textContaining('records on its own'), findsNothing);
    expect(find.byTooltip('Start recording'), findsNothing);
    expect(find.text('Recordings sync from the device'), findsOneWidget);
    expect(find.textContaining('Preferred device:'), findsNothing);

    await tester.tap(find.text('change'));
    await tester.pumpAndSettle();
    final phoneMicrophone = find.text('Phone microphone');
    await tester.ensureVisible(phoneMicrophone);
    await tester.tap(phoneMicrophone);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(RecordScreen))).pop();
    await tester.pumpAndSettle();
    // Back on the phone, the record control returns.
    expect(find.byTooltip('Start recording'), findsOneWidget);
    expect(controller.preferBluetoothCapture, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Memoket keeps live record next to device sync', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = NeoRecallController(
      recorder: _IdleRecorder(),
      audioDeviceRegistry: AudioDeviceAdapterRegistry(),
    );
    await controller.audioDeviceSessions.bindAccount('account-1');
    controller.audioDeviceSessions.preferredDevice =
        const AudioDeviceDescriptor(
          adapterId: 'omi_family',
          deviceKey: 'gem-1',
          displayName: 'Memoket Gem',
          transport: 'bluetooth_le',
          metadata: <String, Object?>{'type': 'memoket'},
        );
    controller.preferBluetoothCapture = true;
    controller.preferredDeviceLabel = 'Memoket Gem';
    controller.audioDeviceSessions.state =
        DeviceTransportState.connectedStandby;
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Start recording'), findsOneWidget);
    expect(find.text('Memoket Gem'), findsWidgets);
    expect(find.textContaining('records on its own'), findsNothing);
    expect(find.textContaining('Preferred device:'), findsNothing);
    expect(
      find.textContaining('Start from the app or the device'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a remembered wearable does not show sync until it is linked', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = NeoRecallController(
      recorder: _IdleRecorder(),
      audioDeviceRegistry: AudioDeviceAdapterRegistry(),
    );
    await controller.audioDeviceSessions.bindAccount('account-1');
    controller.audioDeviceSessions.preferredDevice =
        const AudioDeviceDescriptor(
          adapterId: 'omi_family',
          deviceKey: 'pocket-1',
          displayName: 'PKT01_BLUE',
          transport: 'bluetooth_le',
          metadata: <String, Object?>{'type': 'heyPocket'},
        );
    controller.preferBluetoothCapture = true;
    controller.preferredDeviceLabel = 'PKT01';
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();

    expect(find.textContaining('records on its own'), findsNothing);
    expect(find.textContaining('Preferred device:'), findsNothing);
    // The device chip is the honest report: remembered, not connected.
    expect(find.text('PKT01'), findsWidgets);
    expect(find.text('Not connected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Desk is one of the sources, not a section of its own', (
    tester,
  ) async {
    // Reported after the first real setup: the page read as two products in one
    // card — a picker for "this app", and below it a parallel block for the
    // Desk with its own heading, its own status and its own device rows. The
    // Desk is another answer to "where does this recording come from", so it
    // belongs in the same list as the phone and a wearable.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = NeoRecallController();
    addTearDown(controller.dispose);
    controller.devices = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'desk-1',
        'kind': 'appliance',
        'name': 'NeoRecall Desk',
        'platform': 'appliance',
        'revoked_at': null,
      },
    ];

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();

    // The phone is where the page starts, because it always works.
    expect(find.text('Phone microphone'), findsOneWidget);
    // A Desk is a device, so the header chip stands for it even before it is
    // the chosen source — an owner with only a Desk does not have "no device".
    expect(find.text('NeoRecall Desk'), findsOneWidget);

    await tester.tap(find.text('change'));
    await tester.pumpAndSettle();

    // A peer in the list, not a parallel block with its own heading. Reached
    // by its supporting line, which only the sheet's tile carries.
    final Finder deskOption = find.text('Records the room on its own');
    expect(deskOption, findsOneWidget);
    await tester.ensureVisible(deskOption);
    await tester.tap(deskOption);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(RecordScreen))).pop();
    await tester.pumpAndSettle();

    // The page now records from the Desk: the chip and the source line agree.
    expect(find.text('NeoRecall Desk'), findsNWidgets(2));
    expect(find.text('Phone microphone'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chosen source is remembered and reopened', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = NeoRecallController()..accountId = 'account-1';
    addTearDown(controller.dispose);
    controller.devices = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'desk-1',
        'kind': 'appliance',
        'name': 'Studio Desk',
        'platform': 'appliance',
        'revoked_at': null,
      },
    ];

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();
    expect(find.text('Phone microphone'), findsOneWidget);

    await tester.tap(find.text('change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Records the room on its own'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(RecordScreen))).pop();
    await tester.pumpAndSettle();

    expect(controller.rememberedCaptureSource, CaptureSource.desk);
    expect(controller.rememberedCaptureDeskId, 'desk-1');

    // Leaving the page and coming back reopens on the Desk, not the phone.
    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    await tester.pump();
    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();
    expect(find.text('Studio Desk'), findsNWidgets(2));
    expect(find.text('Phone microphone'), findsNothing);
  });

  testWidgets('a remembered source that no longer exists falls back', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = NeoRecallController()..accountId = 'account-1';
    addTearDown(controller.dispose);
    // The Desk was removed from the account since the choice was made.
    await controller.rememberCaptureSource(
      CaptureSource.desk,
      deskId: 'desk-gone',
    );

    await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
    await tester.pumpAndSettle();

    // Falls back rather than opening on a source that cannot record.
    expect(find.text('Phone microphone'), findsOneWidget);
    expect(find.byTooltip('Start recording'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // flutter_test reports Android by default, so every other test here exercises
  // the two-option mobile picker. Desktop gets a third source and, once wide
  // enough, a two-column layout — neither of which mobile ever renders.
  testWidgets('desktop offers all three sources side by side', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(1180, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    try {
      final controller = NeoRecallController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
      await tester.pumpAndSettle();

      // Desktop names both of its inputs in the one source line.
      expect(find.text('Microphone and device audio'), findsOneWidget);
      expect(find.text('Phone microphone'), findsNothing);

      await tester.tap(find.text('change'));
      await tester.pumpAndSettle();

      // Desktop can mix inputs, so the two toggles belong to the computer
      // option rather than being separate entries in the list.
      expect(find.text('This computer'), findsOneWidget);
      expect(find.text('Microphone'), findsOneWidget);
      expect(
        find.text('Device audio — everything this machine plays'),
        findsOneWidget,
      );
      expect(find.byType(Switch), findsNWidgets(2));
      expect(find.text('Wearable'), findsOneWidget);
      expect(find.text('No wearable connected yet'), findsOneWidget);
      expect(find.text('Scan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final size in <Size>[const Size(390, 844), const Size(1180, 780)]) {
    testWidgets('the live record screen lays out at ${size.width.toInt()}px', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = recordingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(RecordScreen(controller: controller)));
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        tester.takeException(),
        isNull,
        reason: 'the live record screen overflowed at ${size.width}px',
      );

      await tester.pumpWidget(wrap(const SizedBox.shrink()));
      await tester.pump();
    });
  }

  testWidgets('typing a live note survives the audio-level rebuilds', (
    tester,
  ) async {
    final controller = recordingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => wrap(RecordScreen(controller: controller)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('recording-context-note')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('recording-context-note')),
    );
    await tester.pump();
    expect(find.text('Add a note'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Alice was in the room');
    expect(find.text('Alice was in the room'), findsOneWidget);

    // The live app rebuilds MaterialApp on every audio-level tick. A dialog
    // that allocates a new TextEditingController in its builder loses focus
    // and the draft, which looked like the take restarting.
    controller.audioLevel = 0.4;
    controller.notifyListeners();
    await tester.pump();
    controller.audioLevel = 0.9;
    controller.notifyListeners();
    await tester.pump();

    expect(find.text('Add a note'), findsOneWidget);
    expect(find.text('Alice was in the room'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    await tester.pump();
  });
}

class _PlaybackController extends NeoRecallController {
  _PlaybackController({required super.recorder});

  bool mobileDataUploadRequested = false;

  @override
  String? get activeRecordingSessionId => 'session-live';

  @override
  Future<void> uploadQueuedAudioOnMobileDataOnce() async {
    mobileDataUploadRequested = true;
  }

  @override
  Future<List<PendingAudioRecording>> loadPendingAudioRecordings() async =>
      <PendingAudioRecording>[
        PendingAudioRecording(
          id: 'session:source',
          startedAt: DateTime.utc(2026, 8, 25, 7, 30),
          duration: const Duration(minutes: 1, seconds: 12),
          byteSize: 3 * 1048576,
          stage: PendingAudioPlaybackStage.onDevice,
          parts: const <PendingAudioPart>[
            PendingAudioPart(
              id: 'part-1',
              duration: Duration(minutes: 1, seconds: 12),
              mimeType: 'audio/wav',
            ),
          ],
        ),
      ];

  @override
  Future<Uint8List> readPendingAudioPart(String partId) async => Uint8List(44);
}

/// Reports an active recording without touching any platform channel.
class _FakeRecorder implements RecallRecorder {
  @override
  Stream<RecordedAudioChunk> get chunks =>
      const Stream<RecordedAudioChunk>.empty();
  @override
  Stream<RecordedAudioChunk> get partials =>
      const Stream<RecordedAudioChunk>.empty();
  @override
  Stream<String> get warnings => const Stream<String>.empty();
  @override
  Stream<double> get levels => const Stream<double>.empty();

  @override
  bool get isRecording => true;

  @override
  Future<RecorderCapability> start({
    required bool microphone,
    required bool systemAudio,
    required int chunkMs,
    required int overlapMs,
    ExternalAudioCaptureDevice? externalDevice,
  }) async => const RecorderCapability(
    microphone: true,
    systemAudio: false,
    persistentStorage: false,
    sampleRate: 16000,
    sourceKind: 'microphone',
  );

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _IdleRecorder implements RecallRecorder {
  @override
  Stream<RecordedAudioChunk> get chunks =>
      const Stream<RecordedAudioChunk>.empty();
  @override
  Stream<RecordedAudioChunk> get partials =>
      const Stream<RecordedAudioChunk>.empty();
  @override
  Stream<String> get warnings => const Stream<String>.empty();
  @override
  Stream<double> get levels => const Stream<double>.empty();

  @override
  bool get isRecording => false;

  @override
  Future<RecorderCapability> start({
    required bool microphone,
    required bool systemAudio,
    required int chunkMs,
    required int overlapMs,
    ExternalAudioCaptureDevice? externalDevice,
  }) async => const RecorderCapability(
    microphone: true,
    systemAudio: false,
    persistentStorage: false,
    sampleRate: 16000,
    sourceKind: 'microphone',
  );

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}
