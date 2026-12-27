import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart'
    show
        NeoAccountApi,
        NeoAppUpdater,
        NeoAuthClient,
        NeoFestiveController,
        NeoQrPolling,
        QrChallengeAction,
        encodeNeoThemeMode,
        parseNeoFestiveEnabled,
        parseNeoThemeMode,
        stampedAppVersion;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import 'l10n/gen/app_l10n.dart';
import 'src/api_client.dart';
import 'src/app_update_source.dart';
import 'src/settings/account_transport.dart';
import 'src/auth/auth_transport.dart';
import 'src/auth/qr_login.dart';
import 'src/auth/webauthn_client.dart';
import 'src/background/background_capture_service.dart';
import 'src/capture/capture_defaults.dart';
import 'src/capture/capture_pipeline.dart';
import 'src/capture/capture_coverage.dart';
import 'src/desktop/startup.dart';
import 'src/diagnostics/client_diagnostic_log.dart';
import 'src/devices/audio_device_adapter.dart';
import 'src/devices/dongle/dongle_connector.dart';
import 'src/devices/audio_codec_decoder.dart';
import 'src/devices/device_registry_bootstrap.dart';
import 'src/devices/device_session_controller.dart';
import 'src/devices/device_storage_sync_scheduler.dart';
import 'src/devices/plaud/plaud_session.dart';
import 'src/devices/omi/device_adapter.dart';
import 'src/devices/omi/memoket_e2e.dart';
import 'src/devices/omi/offline_sync.dart';
import 'src/models/ask.dart';
import 'src/models/chunk.dart';
import 'src/models/memory.dart';
import 'src/models/recording.dart';
import 'src/models/recording_context.dart';
import 'src/models/speaker.dart';
import 'src/models/timeline_moment.dart';
import 'src/devices/appliance/appliance_controller.dart';
import 'src/devices/appliance/appliance_link.dart';
import 'src/devices/ble/gatt_transport.dart';
import 'src/l10n/app_language.dart';
import 'src/models/transcript.dart';
import 'src/network/network_state.dart';
import 'src/recording/audio_frame.dart';
import 'src/recording/audio_level_scale.dart';
import 'src/recording/recorder.dart';
import 'src/recording/recorder_mobile.dart';
import 'src/recording/recording_schedule.dart';
import 'src/sync/chunk_store.dart';
import 'src/sync/pending_audio_preview.dart';
import 'src/background/home_widget_publisher.dart';
import 'src/sync/processing_status.dart';
import 'src/sync/storage_capacity_error.dart';
import 'src/settings/usage_section.dart';
import 'src/sync/retained_audio_store.dart';
import 'src/sync/sync_coordinator.dart';
import 'src/watch/paired_watch.dart';
import 'src/watch/watch_inbox_audio.dart';
import 'src/watch/watch_digest.dart';
import 'src/watch/watch_digest_publisher.dart';

part 'src/controller/auth_controller.dart';
part 'src/controller/sign_in_controller.dart';
part 'src/controller/ask_controller.dart';
part 'src/controller/diagnostics_controller.dart';
part 'src/controller/device_sync_controller.dart';
part 'src/controller/library_controller.dart';
part 'src/controller/context_controller.dart';
part 'src/controller/integrations_controller.dart';
part 'src/controller/cloud_controller.dart';
part 'src/controller/memoket_e2e_controller.dart';

enum RecallPage { record, library, search, sources, settings, admin }

/// The pages of Settings. Held by the controller, like [LibraryTab], so the page
/// on screen survives the shell rebuilding Settings and something outside it
/// (the devices widget) can open one.
enum SettingsSection {
  general,
  security,
  usage,
  recording,
  speakers,
  devices,
  watch,
  memory,
  instructions,
  integrations,
}

/// The three lists inside Library.
///
/// Moments, memories and speakers were three sidebar entries over three lists
/// that already shared a shape. They are one page with a segmented control now,
/// so the section a deep link wants is a tab, not a page.
enum LibraryTab { moments, memories, highlights, speakers }

/// The areas of the Admin page. Held by the controller, like [LibraryTab], so
/// something outside the page (the end of a local install) can open one.
enum AdminArea {
  overview,
  users,
  jobs,
  aiRequests,
  audit,
  backups,
  providers,
  processing,
}

bool canRestoreSessionForBackend({
  required bool web,
  required String baseUrl,
}) => web || baseUrl.trim().isNotEmpty;

class NeoRecallController extends ChangeNotifier
    with
        AuthController,
        SignInController,
        AskController,
        DeviceSyncController,
        DiagnosticsController,
        LibraryController,
        ContextController,
        IntegrationsController,
        CloudController,
        MemoketE2eController {
  NeoRecallController({
    NeoRecallApiClient? api,
    ChunkStore? store,
    RetainedAudioStore? retainedAudio,
    RecallRecorder? recorder,
    AudioDeviceAdapterRegistry? audioDeviceRegistry,
    DeviceSessionController? audioDeviceSessions,
  }) : api = api ?? NeoRecallApiClient(baseUrl: _defaultBackendUrl),
       store = store ?? createChunkStore(),
       retainedAudio = retainedAudio ?? createRetainedAudioStore(),
       recorder = recorder ?? createRecorder() {
    final mobileRecorder = this.recorder;
    if (mobileRecorder is MobileRecallRecorder) {
      this.audioDeviceRegistry = mobileRecorder.registry;
      this.audioDeviceSessions = mobileRecorder.devices;
    } else {
      this.audioDeviceRegistry =
          audioDeviceRegistry ?? createDefaultDeviceRegistry();
      this.audioDeviceSessions =
          audioDeviceSessions ??
          DeviceSessionController(registry: this.audioDeviceRegistry);
    }
    bindPlaudSessionFetcher(this.audioDeviceRegistry, _fetchPlaudSession);
  }

  Future<PlaudEmbeddedSession?> _fetchPlaudSession() => api.fetchPlaudSession();

  static const String _configuredBackendUrl = String.fromEnvironment(
    'NEORECALL_API_URL',
  );
  static const Map<String, dynamic> _fallbackSettings = <String, dynamic>{
    'consolidationIntervalMs': 3600000,
    'effectiveConsolidationIntervalMs': 3600000,
    'timezone': 'UTC',
    'recurringSpeakerMatching': true,
    'deferredSpeakerResolution': true,
    'diarizationEnabled': true,
    'chunkTargetMs': 30000,
    'chunkOverlapMs': 2000,
    'chunkMinMs': 15000,
    'chunkMaxMs': 120000,
    'uploadOnlyOnUnmetered': true,
    'recordingScheduleEnabled': false,
    'recordingStartMinute': 0,
    'recordingEndMinute': 0,
    'customVocabulary': <String>[],
    'customVocabularyMaxTerms': 100,
    'customVocabularyMaxTermLength': 120,
    'vocabularyCorrectionMinimumLength': 8,
    'vocabularyCorrectionEnabled': true,
    'automaticSpeakerVocabulary': <String>[],
    'contextOriginalRetentionDays': 7,
    'keepRawAudio': true,
  };

  static String get _defaultBackendUrl {
    final configured = _configuredBackendUrl.trim();
    if (kIsWeb) {
      // Web is always served by NeoRecall itself under /app, so same-origin is
      // the correct default. An empty base URL keeps API calls relative.
      if (configured.isEmpty) return '';
      final configuredUri = Uri.tryParse(configured);
      final configuredHost = configuredUri?.host ?? '';
      if (_isLoopbackHost(configuredHost) && !_isLoopbackHost(Uri.base.host)) {
        return '';
      }
      return configured.replaceFirst(RegExp(r'/$'), '');
    }
    if (configured.isNotEmpty) {
      return configured.replaceFirst(RegExp(r'/$'), '');
    }
    // Native clients can run on a different device than the server. Falling
    // back to localhost silently points Android/iOS at the phone itself and
    // skips the required backend setup flow.
    return '';
  }

  static String get _sameOriginBackendUrl {
    final base = Uri.base;
    if (base.host.isEmpty) return '';
    return Uri(
      scheme: base.scheme.isEmpty ? 'http' : base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
    ).toString().replaceFirst(RegExp(r'/$'), '');
  }

  static bool _isPrivateOrLocalHost(String host) {
    if (_isLoopbackHost(host)) return true;
    final normalized = host.trim().toLowerCase();
    if (normalized.endsWith('.local')) return true;
    final ipv4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');
    final match = ipv4.firstMatch(normalized);
    if (match == null) return false;
    final parts = List<int>.generate(4, (i) => int.parse(match.group(i + 1)!));
    if (parts.any((octet) => octet > 255)) return false;
    if (parts[0] == 10) return true;
    if (parts[0] == 192 && parts[1] == 168) return true;
    if (parts[0] == 172 && parts[1] >= 16 && parts[1] <= 31) return true;
    if (parts[0] == 169 && parts[1] == 254) return true;
    return false;
  }

  static bool _isLoopbackHost(String host) {
    final normalized = host.trim().toLowerCase();
    return normalized.isEmpty ||
        normalized == 'localhost' ||
        normalized == '127.0.0.1' ||
        normalized == '::1' ||
        normalized == '[::1]';
  }

  static bool _shouldPreferSameOrigin(String candidate) {
    if (!kIsWeb) return false;
    final uri = Uri.tryParse(candidate.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return true;
    if (_isLoopbackHost(uri.host) && !_isLoopbackHost(Uri.base.host)) {
      return true;
    }
    // If the page is served by NeoRecall and the saved backend points at a
    // different host only because of an old default, keep same-origin.
    return false;
  }

  @override
  final NeoRecallApiClient api;
  @override
  final ChunkStore store;
  @override
  final RetainedAudioStore retainedAudio;
  @override
  final RecallRecorder recorder;
  @override
  late final AudioDeviceAdapterRegistry audioDeviceRegistry;
  @override
  late final DeviceSessionController audioDeviceSessions;
  @override
  final WebAuthnClient _webAuthn = createWebAuthnClient();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  @override
  final Uuid _uuid = const Uuid();
  final AudioLevelScale _audioLevelScale = const AudioLevelScale();
  @override
  late final SyncCoordinator sync = SyncCoordinator(
    store: store,
    api: api,
    onChanged: _refreshPending,
  );
  StreamSubscription<RecordedAudioChunk>? _chunkSubscription;
  StreamSubscription<RecordedAudioChunk>? _partialSubscription;
  StreamSubscription<String>? _warningSubscription;
  StreamSubscription<double>? _levelSubscription;
  StreamSubscription<NetworkState>? _networkSubscription;
  StreamSubscription<dynamic>? _deviceStateSubscription;
  StreamSubscription<DeviceControlEvent>? _deviceControlSubscription;
  StreamSubscription<BackgroundCaptureEvent>? _backgroundSubscription;
  StreamSubscription<CapturePipelineInterruption>?
  _mobileInterruptionSubscription;
  @override
  SharedPreferences? _preferences;
  @override
  bool initialized = false;
  @override
  bool loading = false;
  @override
  bool online = true;
  bool consentAccepted = false;
  bool _stoppingRecording = false;
  bool _startingRecording = false;
  bool _resumingMobileCapture = false;
  bool _switchingMobileSource = false;
  Future<bool>? _widgetPhoneRecordingOperation;
  Future<void> _watchImport = Future<void>.value();
  Timer? _mobileCaptureRecoveryTimer;

  // Capture coverage for the running take. A wearable whose live stream dies
  // keeps the session open while delivering nothing, so the only trustworthy
  // measure of what was actually recorded is what reached durable storage.
  DateTime? _lastCapturedAudioAt;
  int _capturedAudioMs = 0;
  Timer? _wearableStallTimer;
  bool _wearableStallRestarted = false;

  /// How long a stalled wearable stream is given to resume before the take is
  /// restarted. Long enough that a brief BLE hiccup recovers on its own, short
  /// enough that a dead stream cannot swallow a whole conversation.
  static const Duration _wearableStallGrace = Duration(seconds: 45);

  Timer? _recordingScheduleTimer;
  int _mobileCaptureRecoveryAttempts = 0;
  Map<String, dynamic> _cachedSettings = Map<String, dynamic>.from(
    _fallbackSettings,
  );
  bool cachedData = false;
  bool autostartEnabled = false;

  /// The language the interface is drawn in and the server writes memories in.
  ///
  /// Held here rather than read from settings at the point of use because it is
  /// needed before there is an account to read settings for: the sign-in screen
  /// and the server-setup screen are both drawn in it.
  AppLanguage language = AppLanguage.fallback;
  bool preferBluetoothCapture = true;
  String? preferredDeviceLabel;
  // Latest battery percentage reported by the connected wearable, if any.
  // Cleared whenever the link drops or a different device is preferred, since
  // a stale reading would otherwise linger in the UI.
  int? preferredDeviceBatteryLevel;
  @override
  String? error;
  String? _notice;
  Timer? _noticeTimer;
  bool _liveStatusScheduled = false;

  /// What the last digest sent to a paired watch was built from.
  String? _publishedWatchFingerprint;
  bool _storageExhausted = false;
  static const Duration _noticeLifetime = Duration(seconds: 5);

  @override
  void notifyListeners() {
    super.notifyListeners();
    _scheduleLiveStatusUpdate();
  }

  void _scheduleLiveStatusUpdate() {
    if (!isMobileCapturePlatform || recorder is! MobileRecallRecorder) return;
    if (_liveStatusScheduled) return;
    _liveStatusScheduled = true;
    scheduleMicrotask(() {
      _liveStatusScheduled = false;
      unawaited(_pushLiveStatus());
    });
  }

  Future<void> _pushLiveStatus() async {
    if (recorder is! MobileRecallRecorder) return;
    final mobile = recorder as MobileRecallRecorder;
    final status = _buildLiveStatus(mobile);
    await mobile.background.updateLiveStatus(status);
    // Home-screen widgets read the same state the ongoing notification does,
    // so the two surfaces are updated from one place and cannot disagree.
    final snapshot = buildHomeWidgetSnapshot(status);
    await mobile.background.publishWidgetSnapshot(snapshot);
    // A paired watch is fed from the same snapshot, plus the transcript no
    // widget shows. Encoding it costs more than a preferences write, so it is
    // only rebuilt when something the watch actually displays has moved.
    final fingerprint = _watchDigestFingerprint(snapshot);
    if (fingerprint != _publishedWatchFingerprint) {
      _publishedWatchFingerprint = fingerprint;
      await mobile.background.publishWatchDigest(buildWatchDigest(snapshot));
    }
  }

  /// The Wear OS devices paired with this phone, for the watch setup screen.
  Future<List<PairedWatch>> loadPairedWatches() async {
    final active = recorder;
    if (active is! MobileRecallRecorder) return const <PairedWatch>[];
    return active.background.pairedWatches();
  }

  /// Re-sends the digest even when nothing about it has changed.
  ///
  /// The automatic path deliberately skips unchanged content; a watch that was
  /// just installed, or reset, has nothing to compare against and needs the
  /// current day pushed to it once.
  Future<void> resendWatchDigest() async {
    final active = recorder;
    if (active is! MobileRecallRecorder) return;
    _publishedWatchFingerprint = null;
    await active.background.publishWatchDigest(buildWatchDigest(), force: true);
  }

  /// The newest conversation, which is the one the watch shows.
  TimelineMoment? get latestMoment {
    if (moments.isEmpty) return null;
    var newest = moments.first;
    for (final moment in moments) {
      if (moment.startedAt.isAfter(newest.startedAt)) newest = moment;
    }
    return newest;
  }

  /// The digest a paired Wear OS watch renders.
  ///
  /// Exposed rather than private for the same reason as
  /// [buildHomeWidgetSnapshot]: what the watch is allowed to see, and how much
  /// of a conversation it is given, should be readable without a running app.
  WatchDigest buildWatchDigest([HomeWidgetSnapshot? snapshot]) {
    final moment = latestMoment;
    return const WatchDigestPublisher().build(
      snapshot: snapshot ?? buildHomeWidgetSnapshot(),
      now: DateTime.now(),
      moment: moment,
      fullTranscript: moment?.id == null ? null : momentTranscripts[moment!.id],
    );
  }

  /// Everything the watch draws, reduced to a string that is cheap to compare.
  ///
  /// Deliberately coarse: it tracks what changed, not what it changed to, so a
  /// running clock in the capture line cannot make every frame look like new
  /// content worth sending over a Bluetooth link.
  String _watchDigestFingerprint(HomeWidgetSnapshot snapshot) {
    final moment = latestMoment;
    final transcript = moment?.id == null
        ? null
        : momentTranscripts[moment!.id];
    return <Object?>[
      snapshot.signedIn,
      snapshot.capture.phase,
      snapshot.capture.recording,
      snapshot.capture.issue,
      snapshot.today.talkSeconds,
      snapshot.today.memories,
      snapshot.today.highlights,
      snapshot.today.openTasks,
      snapshot.today.dueToday,
      snapshot.today.overdue,
      snapshot.dayInReview,
      snapshot.memories.isEmpty ? null : snapshot.memories.first.id,
      snapshot.memories.length,
      snapshot.highlights.isEmpty ? null : snapshot.highlights.first.id,
      snapshot.highlights.length,
      moment?.key,
      moment?.state,
      moment?.titleEn,
      moment?.summaryEn,
      moment?.segmentCount,
      moment?.segments.length,
      transcript?.length,
    ].join('|');
  }

  /// Today's day summary, and only today's.
  ///
  /// Daily summaries arrive newest first, but the newest one can be days old on
  /// a quiet week, and a widget line reading like today's account of a day that
  /// is not today would be worse than no line at all.
  String? _todaysSummary() {
    if (dailySummaries.isEmpty) return null;
    final now = DateTime.now();
    final today =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final newest = dailySummaries.first;
    if (newest['local_date']?.toString() != today) return null;
    final summary = newest['summary_en']?.toString().trim();
    return summary?.isNotEmpty == true ? summary : null;
  }

  /// The snapshot the Android home-screen widgets render.
  ///
  /// Exposed rather than private so the shaping rules can be exercised directly:
  /// what today covers, which commitments are open, what a widget may see.
  HomeWidgetSnapshot buildHomeWidgetSnapshot([BackgroundLiveStatus? status]) {
    final live =
        status ??
        (recorder is MobileRecallRecorder
            ? _buildLiveStatus(recorder as MobileRecallRecorder)
            : null);
    if (live == null) return HomeWidgetSnapshot.signedOut(strings);
    final device = audioDeviceSessions.preferredDevice;
    return const HomeWidgetPublisher().build(
      strings: strings,
      signedIn: authenticated,
      status: live,
      recording: isRecording,
      recordingStartedAt: recordingStartedAt,
      memories: memories,
      miniMemories: miniMemories,
      now: DateTime.now(),
      deviceLabel: preferredDeviceLabel ?? device?.displayName,
      deviceConnected: deviceConnected,
      deviceBatteryPercent: preferredDeviceBatteryLevel,
      devicePendingSeconds: deviceStoragePendingSeconds,
      dayInReview: _todaysSummary(),
    );
  }

  BackgroundLiveStatus _buildLiveStatus(MobileRecallRecorder mobile) {
    final processing = processingStatus;
    final issue = processing.issues.isEmpty
        ? null
        : processing.issues.first.message;
    final etaSeconds = processing.eta?.inSeconds;
    final facts = <String>[
      if (processing.pendingBytes > 0) _compactBytes(processing.pendingBytes),
      if (processing.totalAudioDuration > Duration.zero)
        _compactDuration(processing.totalAudioDuration),
      if (etaSeconds != null && etaSeconds > 0)
        strings.liveEtaLeft(_compactDuration(processing.eta!)),
    ];
    String detail(String fallback) =>
        facts.isEmpty ? fallback : '$fallback · ${facts.join(' · ')}';

    if (_storageExhausted) {
      return BackgroundLiveStatus(
        phase: BackgroundLivePhase.storageFull,
        title: strings.controllerStorageFull,
        detail: strings.liveStorageFullDetail,
        pendingBytes: processing.pendingBytes,
        pendingAudioSeconds: processing.totalAudioDuration.inSeconds,
        issue: strings.liveStorageFullIssue,
      );
    }
    if (isRecording) {
      final source = capability?.sourceKind == 'wearable'
          ? preferredDeviceLabel ?? strings.liveSourceBluetooth
          : strings.recordSourcePhoneMicrophone;
      return BackgroundLiveStatus(
        phase: BackgroundLivePhase.recording,
        title: strings.liveRecordingFrom(source),
        detail: detail(
          processing.uploading > 0
              ? strings.liveRecordingUploading
              : strings.liveRecordingSafely,
        ),
        recordingStartedAt: recordingStartedAt,
        pendingBytes: processing.pendingBytes,
        pendingAudioSeconds: processing.totalAudioDuration.inSeconds,
        etaSeconds: etaSeconds,
        issue: issue,
      );
    }

    final (phase, title, fallback) = switch (processing.activeStage) {
      ProcessingPipelineStage.watchTransfer => (
        BackgroundLivePhase.watchTransfer,
        strings.processingStageWatchTransfer,
        strings.liveWatchTransferDetail,
      ),
      ProcessingPipelineStage.upload => (
        BackgroundLivePhase.uploading,
        strings.liveUploadingTitle,
        strings.liveUploadingDetail,
      ),
      ProcessingPipelineStage.transcription => (
        BackgroundLivePhase.transcribing,
        strings.processingStageTranscription,
        strings.liveTranscribingDetail,
      ),
      ProcessingPipelineStage.finalizing => (
        BackgroundLivePhase.finalizing,
        strings.liveFinalizingTitle,
        strings.liveFinalizingDetail,
      ),
      ProcessingPipelineStage.phoneQueue ||
      ProcessingPipelineStage.serverQueue => (
        BackgroundLivePhase.queued,
        strings.liveQueuedTitle,
        issue ?? strings.liveQueuedDetail,
      ),
      ProcessingPipelineStage.complete =>
        mobile.background.active.isNotEmpty
            ? (
                BackgroundLivePhase.connected,
                mobile.background.active.notificationTitle,
                mobile.background.active.statusDetail,
              )
            : (
                BackgroundLivePhase.idle,
                strings.liveIdleTitle,
                strings.liveIdleDetail,
              ),
    };
    return BackgroundLiveStatus(
      phase: phase,
      title: title,
      detail: detail(fallback),
      progress: processing.watchFraction,
      pendingBytes: processing.pendingBytes,
      pendingAudioSeconds: processing.totalAudioDuration.inSeconds,
      etaSeconds: etaSeconds,
      issue: issue,
    );
  }

  static String _compactBytes(int bytes) {
    if (bytes < 1024) return '$bytes B queued';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB queued';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB queued';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB queued';
  }

  static String _compactDuration(Duration value) {
    if (value.inHours > 0) {
      final minutes = value.inMinutes.remainder(60);
      return minutes == 0
          ? '${value.inHours}h'
          : '${value.inHours}h ${minutes}m';
    }
    if (value.inMinutes > 0) return '${value.inMinutes}m';
    return '${value.inSeconds.clamp(1, 59)}s';
  }

  @override
  String? get notice => _notice;
  @override
  set notice(String? value) {
    _noticeTimer?.cancel();
    _notice = value;
    if (value == null) return;
    _noticeTimer = Timer(_noticeLifetime, () {
      if (_notice != value) return;
      _notice = null;
      notifyListeners();
    });
  }

  String? warning;
  RecallPage page = RecallPage.record;

  /// The open Settings page. Null on a phone means the page list is showing;
  /// wider layouts show General in its place.
  SettingsSection? settingsSection;

  /// Which area the Admin page shows.
  AdminArea adminArea = AdminArea.overview;
  bool _openProvidersAfterSignIn = false;

  /// Which list Library opens on. Deep links and home-screen widgets set this
  /// alongside [page]; the screen itself keeps it in step when the reader taps
  /// a segment, so returning to Library lands where they left it.
  LibraryTab libraryTab = LibraryTab.moments;
  List<RecordingSession> recordings = <RecordingSession>[];

  /// The timeline reads as moments: one conversation with everything said in
  /// it. A page holds a handful of them, and each page remembers the cursor it
  /// was reached by, so moving back towards today is a lookup rather than a
  /// refetch from the start of the history.
  static const int momentPageSize = 8;
  @override
  List<TimelineMoment> moments = <TimelineMoment>[];
  final List<String?> _momentPageCursors = <String?>[null];
  String? _momentNextCursor;
  int momentPage = 0;
  bool isPagingMoments = false;
  String? reprocessingMomentId;

  /// Full transcripts for moments the reader has opened. A timeline refresh
  /// carries only a preview of each moment, so opening one fetches the rest
  /// once and keeps it for as long as the page is on screen.
  @override
  final Map<String, List<TranscriptSegment>> momentTranscripts =
      <String, List<TranscriptSegment>>{};
  final Set<String> loadingMomentTranscripts = <String>{};

  /// Moments that still have raw audio on this device.
  final Set<String> momentsWithRetainedAudio = <String>{};

  bool get keepRawAudio => _cachedSettings['keepRawAudio'] as bool? ?? true;

  int get contextOriginalRetentionDays =>
      _cachedSettings['contextOriginalRetentionDays'] as int? ?? 7;

  bool get hasOlderMoments => _momentNextCursor != null;
  bool get hasNewerMoments => momentPage > 0;

  String _momentPath([String? cursor]) {
    final path = '/api/v1/conversations/timeline?limit=$momentPageSize';
    return cursor == null
        ? path
        : '$path&before=${Uri.encodeQueryComponent(cursor)}';
  }

  @override
  List<RecallMemory> memories = <RecallMemory>[];
  @override
  List<MiniMemory> miniMemories = <MiniMemory>[];
  @override
  List<RecallSpeaker> speakers = <RecallSpeaker>[];
  List<Map<String, dynamic>> devices = <Map<String, dynamic>>[];

  /// Why the timeline looks the way it does. Empty means nothing is wrong; an
  /// entry means something is holding recordings up and the user should be told
  /// rather than left staring at a screen that says there is nothing here.
  List<Map<String, dynamic>> processingIssues = <Map<String, dynamic>>[];
  String processingSummary = '';
  int audioStillOnDevice = 0;
  List<Map<String, dynamic>> dailySummaries = <Map<String, dynamic>>[];
  AccountUsageSnapshot? accountUsage;
  bool accountUsageLoading = false;
  @override
  int pendingAudioBytes = 0;
  // Recording sessions containing a chunk parked after repeated server-side
  // permanent failures; surfaced without exposing transport chunk counts.
  @override
  int needsAttentionCount = 0;
  // Recording sessions with a transiently failing chunk; still auto-retried.
  int failedUploadCount = 0;
  ProcessingStatusSnapshot processingLedgerStatus =
      const ProcessingStatusSnapshot();
  int _watchImportingCount = 0;
  int _watchDownloadingCount = 0;
  String? _watchTransferError;

  ProcessingStatusSnapshot get processingStatus {
    final progress = deviceStorageSyncProgress;
    final remainingTransferUnits = progress == null
        ? 0
        : (progress.total - progress.transferred)
              .clamp(0, progress.total)
              .toInt();
    final transferIssues = <ProcessingIssue>[
      ...processingLedgerStatus.issues,
      if (deviceStorageSyncError?.trim().isNotEmpty == true)
        ProcessingIssue(message: deviceStorageSyncError!),
      if (_watchTransferError?.trim().isNotEmpty == true)
        ProcessingIssue(message: _watchTransferError!),
    ];
    final nativeWatchPending = _watchDownloadingCount > _watchImportingCount
        ? _watchDownloadingCount
        : _watchImportingCount;
    return processingLedgerStatus.copyWithTransfer(
      active:
          deviceStorageSyncing ||
          _watchDownloadingCount > 0 ||
          _watchImportingCount > 0,
      pending: nativeWatchPending + remainingTransferUnits,
      pendingSeconds: deviceStoragePendingSeconds,
      transferred: progress?.transferred ?? 0,
      total: progress?.total ?? 0,
      completeFraction: progress?.fraction,
      issues: transferIssues,
    );
  }

  // True when Android/OEM battery optimization may suspend always-on capture.
  bool backgroundCaptureAtRisk = false;

  // Automatic on-device recording sync. It runs on every platform (web
  // included), needs no user action, and keeps sweeping for as long as the
  // process lives — which on Android is for as long as the wearable link hold
  // keeps the foreground host alive, i.e. also while the app is swiped away.
  @override
  late final DeviceStorageSyncScheduler deviceStorageSync =
      DeviceStorageSyncScheduler(
        isEligible: _canSyncDeviceStorage,
        runSync: _runDeviceStorageSync,
      );
  double audioLevel = 0;
  @override
  DateTime? recordingStartedAt;
  RecorderCapability? capability;
  LocalRecordingDeclaration? _activeSession;
  int _sequence = 0;
  Future<void> _chunkWrite = Future<void>.value();
  Future<void> _partialWrite = Future<void>.value();
  bool _initializing = false;
  bool _syncInitialized = false;
  bool _deviceRuntimeInitialized = false;
  bool _runtimeSubscriptionsReady = false;
  String? initializationError;

  static const Duration _mobileCaptureRecoveryInitialDelay = Duration(
    seconds: 2,
  );
  static const Duration _mobileCaptureRecoveryMaximumDelay = Duration(
    minutes: 2,
  );

  @override
  bool get authenticated => api.token != null && accountId != null;
  @override
  bool get isRecording => recorder.isRecording;
  String? get activeRecordingSessionId => _activeSession?.id;

  RecordingSchedule get _recordingSchedule => RecordingSchedule(
    enabled: _cachedSettings['recordingScheduleEnabled'] as bool? ?? false,
    startMinute:
        _cachedSettings['recordingStartMinute'] as int? ??
        _fallbackSettings['recordingStartMinute']! as int,
    endMinute:
        _cachedSettings['recordingEndMinute'] as int? ??
        _fallbackSettings['recordingEndMinute']! as int,
  );

  Future<bool> _uploadsAllowed() async {
    if (!(_cachedSettings['uploadOnlyOnUnmetered'] as bool? ?? true)) {
      return true;
    }
    final state = await currentNetworkState();
    return state.connected && state.unmetered;
  }

  String _settingsCacheKey(String ownerAccountId) =>
      'userSettings:$ownerAccountId';

  Future<void> _loadCachedSettings(String? ownerAccountId) async {
    _cachedSettings = Map<String, dynamic>.from(_fallbackSettings);
    if (ownerAccountId == null || _preferences == null) return;
    final encoded = _preferences!.getString(_settingsCacheKey(ownerAccountId));
    if (encoded == null) return;
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is Map) {
        _cachedSettings.addAll(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Corrupt preferences must not block capture; server defaults remain.
    }
  }

  @override
  Future<void> _cacheSettings(Map<String, dynamic> value) async {
    _cachedSettings = <String, dynamic>{..._fallbackSettings, ...value};
    await _reconcileLanguage(value);
    final ownerAccountId = accountId;
    if (ownerAccountId != null && _preferences != null) {
      await _preferences!.setString(
        _settingsCacheKey(ownerAccountId),
        jsonEncode(_cachedSettings),
      );
    }
  }

  // Devices that record on-device (button-triggered) rather than streaming live;
  // for these, pulling stored recordings is the primary action, not live capture.
  static const Set<String> _offlineFirstDeviceTypes = <String>{
    'heyPocket',
    'memoket',
    'plaud',
  };

  /// True when a dropped wearable live stream should continue on the phone mic.
  ///
  /// Offline-first devices keep the take on flash. Switching to the microphone
  /// sends stop, and the later Bluetooth resume sends start — one recording
  /// becomes many, including when the app is in the background.
  bool get shouldFailoverWearableToPhoneMicrophone =>
      !preferredDeviceIsOfflineFirst;

  /// True when the connected wearable is an offline-first (button-record-on-
  /// device) type, so the UI can present "sync recordings" as the primary flow.
  bool get preferredDeviceIsOfflineFirst {
    final type = audioDeviceSessions.preferredDevice?.metadata['type'];
    return type is String && _offlineFirstDeviceTypes.contains(type);
  }

  /// True when that wearable also streams live audio (Memoket), so the record
  /// button stays available next to sync. HeyPocket and Plaud do not stream.
  bool get preferredDeviceStreamsLive {
    final type = audioDeviceSessions.preferredDevice?.metadata['type'];
    return type is String &&
        const <String>{'omi', 'omiGlass', 'memoket'}.contains(type);
  }

  /// True when the preferred wearable is actually connected right now — not
  /// merely saved as the preference. The device list must use this (rather than a
  /// name match) so its "connected" indicator never contradicts the sync card.
  @override
  bool get deviceConnected =>
      audioDeviceSessions.state == DeviceTransportState.connectedStandby ||
      audioDeviceSessions.state == DeviceTransportState.recording;

  /// True when a connected wearable exposes on-board storage that can be synced,
  /// so the UI can offer a manual "sync device recordings" action.
  @override
  bool get deviceStorageSyncAvailable {
    final adapter = audioDeviceSessions.activeAdapter;
    if (adapter is! StorageSyncCapableAdapter) {
      // No wearable with storage — but a Desk with stranded recordings is the
      // same situation wearing a different radio, and uses the same sweep.
      return _appliance?.hasStrandedRecordings ?? false;
    }
    if ((adapter as StorageSyncCapableAdapter).offlineSyncConnector == null) {
      return _appliance?.hasStrandedRecordings ?? false;
    }
    // A drain may run during live capture only where the device keeps the two on
    // independent channels (Omi does; HeyPocket does not). Everywhere else the
    // action stays idle-only, because a concurrent drain there would corrupt
    // both streams.
    final state = audioDeviceSessions.state;
    if (state == DeviceTransportState.connectedStandby) return true;
    return state == DeviceTransportState.recording &&
        (adapter as StorageSyncCapableAdapter)
            .offlineSyncConnector!
            .supportsConcurrentCapture;
  }

  @override
  WearableOfflineSync? get applianceOfflineSource =>
      (_appliance?.hasStrandedRecordings ?? false)
      ? _appliance!.offlineSync
      : null;

  /// Control & BLE OTA controller when the active wearable is a NeoRecall Dongle.
  DongleControlController? get activeDongle {
    final adapter = audioDeviceSessions.activeAdapter;
    return adapter is DeviceAdapter ? adapter.activeDongle : null;
  }

  ApplianceController? _appliance;

  /// The controller for a NeoRecall Desk appliance, created on first use.
  ///
  /// It is deliberately not part of the capture stack. The appliance records and
  /// uploads on its own, so this is a remote control for a device that already
  /// works without the app, not another source of audio the app has to manage.
  ApplianceController get appliance => _appliance ??= ApplianceController(
    link: ApplianceLink(transport: createGattTransport()),
    mintApiKey: _mintApplianceKey,
    backendUrl: () => backendUrl,
    timezone: () => _cachedSettings['timezone'] as String? ?? 'UTC',
    rememberedDevice: () => _preferences?.getString(_applianceKey()),
    rememberDevice: (String? id) async {
      _preferences ??= await SharedPreferences.getInstance();
      if (id == null) {
        await _preferences!.remove(_applianceKey());
      } else {
        await _preferences!.setString(_applianceKey(), id);
      }
    },
  );

  /// Per account, so signing in as somebody else does not inherit their device.
  String _applianceKey() => 'applianceDeviceId:${accountId ?? ''}';

  String _captureSourceKey() => 'captureSource:${accountId ?? ''}';
  String _captureDeskKey() => 'captureDeskId:${accountId ?? ''}';

  /// What the record button acted on last, and which Desk if it was a Desk.
  ///
  /// Null until a choice has been made, so the first run still falls back to
  /// the platform default rather than to an arbitrary source.
  CaptureSource? rememberedCaptureSource;
  String? rememberedCaptureDeskId;

  void _loadRememberedCaptureSource() {
    rememberedCaptureSource = CaptureSource.fromName(
      _preferences?.getString(_captureSourceKey()),
    );
    rememberedCaptureDeskId = _preferences?.getString(_captureDeskKey());
  }

  /// Remembers the chosen source so reopening Record — or the app — comes back
  /// to the same one instead of resetting to the phone.
  Future<void> rememberCaptureSource(
    CaptureSource source, {
    String? deskId,
  }) async {
    if (rememberedCaptureSource == source &&
        rememberedCaptureDeskId == deskId) {
      return;
    }
    rememberedCaptureSource = source;
    rememberedCaptureDeskId = deskId;
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setString(_captureSourceKey(), source.name);
    if (deskId == null) {
      await _preferences!.remove(_captureDeskKey());
    } else {
      await _preferences!.setString(_captureDeskKey(), deskId);
    }
  }

  /// Create the access key the appliance will use, scoped to ingest alone.
  ///
  /// Doing this here is what removes the last thing a user would otherwise have
  /// to type into a device with no keyboard. `ingest:write` also covers the
  /// one-time device registration, so nothing broader is needed.
  Future<String> _mintApplianceKey(String name) async {
    final response = await api.request(
      'POST',
      '/api/v1/api-keys',
      body: <String, Object?>{
        'name': name,
        'scopes': <String>['ingest:write'],
      },
    );
    final token = response is Map ? response['token'] : null;
    if (token is! String || token.isEmpty) {
      throw StateError('the server did not return an access key');
    }
    return token;
  }

  @override
  String get backendUrl {
    if (api.baseUrl.isNotEmpty) return api.baseUrl;
    if (kIsWeb) return _sameOriginBackendUrl;
    return api.baseUrl;
  }

  /// Web is always same-origin. Native builds only expose server configuration
  /// when no backend URL was baked in at compile time.
  bool get allowsBackendUrlConfiguration =>
      !kIsWeb && _configuredBackendUrl.trim().isEmpty;

  bool get requiresBackendUrlSetup =>
      allowsBackendUrlConfiguration && api.baseUrl.trim().isEmpty;
  bool get initializing => _initializing;

  /// The translated strings for the current language.
  ///
  /// Widgets should prefer `AppL10n.of(context)`; this exists for the text the
  /// controller itself produces — errors and notices that reach the user
  /// through fields on this object, with no BuildContext anywhere in reach.
  @override
  AppL10n get strings => lookupAppL10n(language.locale);

  ThemeMode themeMode = ThemeMode.system;

  static const String _themeModeKey = 'appThemeMode';
  static const String _festiveThemesKey = 'appFestiveThemes';

  late final NeoFestiveController festive = NeoFestiveController(
    onPersist: (enabled) async {
      _preferences ??= await SharedPreferences.getInstance();
      await _preferences!.setBool(_festiveThemesKey, enabled);
    },
  )..addListener(notifyListeners);

  /// This app's own releases: the update banner and the settings card follow
  /// it, and it notifies through this controller.
  late final NeoAppUpdater appUpdater = NeoAppUpdater(neoRecallUpdateSource)
    ..addListener(notifyListeners);

  /// A beta build follows beta until the user picks a channel.
  String appUpdateChannel = stampedAppVersion.contains('-beta')
      ? 'beta'
      : 'stable';
  bool appUpdateAutoCheck = true;

  Future<void> setAppUpdateChannel(String channel) async {
    final normalized = channel == 'beta' ? 'beta' : 'stable';
    if (appUpdateChannel == normalized) return;
    appUpdateChannel = normalized;
    notifyListeners();
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setString('appUpdateChannel', normalized);
    unawaited(appUpdater.check(channel: normalized));
  }

  Future<void> setAppUpdateAutoCheck(bool enabled) async {
    appUpdateAutoCheck = enabled;
    notifyListeners();
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setBool('appUpdateAutoCheck', enabled);
    _scheduleAppUpdateChecks();
  }

  /// Checks now and every few hours after: the desktop app stays in the tray.
  void _scheduleAppUpdateChecks() {
    if (appUpdateAutoCheck) {
      appUpdater.checkAutomatically(() => appUpdateChannel);
    } else {
      appUpdater.stopAutomaticChecks();
    }
  }

  void _loadAppUpdates() {
    appUpdateChannel =
        _preferences!.getString('appUpdateChannel') ?? appUpdateChannel;
    appUpdateAutoCheck = _preferences!.getBool('appUpdateAutoCheck') ?? true;
    _scheduleAppUpdateChecks();
  }

  /// Switches the interface theme (system / light / dark) and persists it.
  Future<void> setThemeMode(ThemeMode value) async {
    if (themeMode == value) return;
    themeMode = value;
    notifyListeners();
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setString(_themeModeKey, encodeNeoThemeMode(value));
  }

  /// Reads the stored language and theme mode, or picks defaults on first launch.
  ///
  /// Detection happens exactly once and is then written down, so that a person
  /// who chose English on a German phone still gets English after an update
  /// changes what the platform reports.
  Future<void> _loadLanguage() async {
    _preferences ??= await SharedPreferences.getInstance();
    themeMode = parseNeoThemeMode(_preferences!.getString(_themeModeKey));
    festive.hydrateEnabled(
      parseNeoFestiveEnabled(_preferences!.getBool(_festiveThemesKey)),
    );
    final stored = AppLanguage.fromCode(_preferences!.getString(_languageKey));
    if (stored != null) {
      language = stored;
      currentAppLanguage = stored;
      return;
    }
    language = AppLanguage.detect(
      PlatformDispatcher.instance.locales.isEmpty
          ? <Locale>[PlatformDispatcher.instance.locale]
          : PlatformDispatcher.instance.locales,
    );
    currentAppLanguage = language;
    await _preferences!.setString(_languageKey, language.code);
  }

  static const String _languageKey = 'appLanguage';

  /// Switches the interface and, when signed in, the language the server writes
  /// memories, summaries and answers in.
  ///
  /// The local write happens first and unconditionally: the interface must
  /// change even when the server is unreachable, and the next successful
  /// settings read will carry the choice up.
  Future<void> setLanguage(AppLanguage value) async {
    if (language == value) return;
    language = value;
    currentAppLanguage = value;
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setString(_languageKey, value.code);
    notifyListeners();
    if (!authenticated || !online) return;
    try {
      await updateSettings(<String, dynamic>{'language': value.code});
    } catch (_) {
      // The interface is already in the new language and the choice is stored.
      // A server that could not be told will be told by the next settings save.
    }
  }

  /// Reconciles the account's language with this device's after a settings read.
  ///
  /// An account that has chosen is authoritative — that is how the choice
  /// follows somebody to a second device. An account that has never chosen
  /// adopts what this device detected, which is what makes a German phone's
  /// first sign-in produce German memories without anyone visiting settings.
  Future<void> _reconcileLanguage(Map<String, dynamic> settings) async {
    if (!settings.containsKey('language')) return;
    final stored = AppLanguage.fromCode(settings['language'] as String?);
    if (stored == null) {
      if (!authenticated || !online) return;
      unawaited(
        api
            .request(
              'PUT',
              '/api/v1/settings',
              body: <String, dynamic>{'language': language.code},
            )
            .catchError((Object _) => <String, dynamic>{}),
      );
      _cachedSettings['language'] = language.code;
      return;
    }
    if (stored == language) return;
    language = stored;
    currentAppLanguage = stored;
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setString(_languageKey, stored.code);
    notifyListeners();
  }

  Future<void> initialize() async {
    if (_initializing) return;
    _initializing = true;
    if (error == initializationError) error = null;
    initializationError = null;
    notifyListeners();
    try {
      _preferences ??= await SharedPreferences.getInstance();
      await _loadLanguage();
      _loadAppUpdates();
      final savedBackendUrl =
          _preferences!.getString('backendUrl')?.trim() ?? '';
      if (!allowsBackendUrlConfiguration) {
        api.baseUrl = _defaultBackendUrl;
        if (savedBackendUrl.isNotEmpty) {
          await _preferences!.remove('backendUrl');
        }
      } else if (savedBackendUrl.isNotEmpty &&
          !_shouldPreferSameOrigin(savedBackendUrl)) {
        api.baseUrl = savedBackendUrl.replaceFirst(RegExp(r'/$'), '');
      } else {
        api.baseUrl = _defaultBackendUrl;
        if (savedBackendUrl.isNotEmpty) {
          await _preferences!.remove('backendUrl');
        }
      }
      if (requiresBackendUrlSetup && !initialized) {
        // Match NeoAgent's bootstrap behavior: show server setup as soon as
        // preferences are loaded. Local audio recovery continues without
        // holding the entire app behind a blank spinner.
        initialized = true;
        notifyListeners();
      }
      final backendIsConfigured = canRestoreSessionForBackend(
        web: kIsWeb,
        baseUrl: api.baseUrl,
      );
      if (backendIsConfigured) {
        api.token = await _secureStorage.read(key: 'sessionToken');
        accountId = _preferences!.getString('accountId');
        username = _preferences!.getString('username');
        isAdmin = _preferences!.getBool('isAdmin') ?? false;
      } else {
        // A token is valid only for the server that issued it. Never attach a
        // cached native session to a backend selected later by the user.
        api.token = null;
        accountId = null;
        username = null;
        isAdmin = false;
      }
      consentAccepted =
          _preferences!.getBool('recordingConsentAccepted') ?? false;
      await _loadCachedSettings(accountId);
      sync.pump.uploadAllowed = _uploadsAllowed;
      sync.pump.onUploadActivity = _setBackgroundUploadActive;
      sync.pump.onTerminalReceipt = _forwardWatchTerminalReceipt;
      sync.pump.onRetainAudio = _retainProcessedChunk;
      try {
        autostartEnabled = await startupEnabled();
      } catch (_) {
        // Autostart is a desktop convenience and must never block mobile boot.
        autostartEnabled = false;
      }
      if (!_syncInitialized) {
        await sync.initialize();
        await retainedAudio.initialize();
        await applyRawAudioRetention();
        _syncInitialized = true;
      }
      await initializeRecordingContext();
      if (api.token != null && backendIsConfigured) {
        try {
          final payload = await api.request('GET', '/api/v1/auth/me') as Map;
          final user = payload['user'] as Map;
          accountId = user['id'] as String;
          _rememberBrowserSession();
          username = user['username'] as String;
          isAdmin = user['role'] == 'admin';
          await _preferences!.setBool('isAdmin', isAdmin);
          await api.discoverServerCapabilities();
          await _loadCachedSettings(accountId);
          sync.pump.accountId = accountId;
          // Databases created before account ownership was added can only be
          // claimed by the still-authenticated session present during upgrade.
          await store.claimLegacySessions(accountId!);
          await applyRawAudioRetention();
          await _preferences!.setString('accountId', accountId!);
        } on ApiException catch (exception) {
          if (exception.status != 401 && exception.status != 403) {
            sync.pump.accountId = accountId;
            if (accountId != null) await store.claimLegacySessions(accountId!);
          } else {
            api.token = null;
            accountId = null;
            username = null;
            isAdmin = false;
            sync.pump.accountId = null;
            await _secureStorage.delete(key: 'sessionToken');
            await _preferences!.remove('accountId');
            await _preferences!.remove('username');
            await _preferences!.remove('isAdmin');
          }
        } catch (_) {
          // Offline startup keeps the last server-proven account binding. The
          // token is not discarded merely because this device cannot reach the
          // server; queued audio remains account-scoped and upload stays paused.
          sync.pump.accountId = accountId;
          if (accountId != null) await store.claimLegacySessions(accountId!);
        }
        if (accountId == null) {
          api.token = null;
          username = null;
          isAdmin = false;
          sync.pump.accountId = null;
          await _secureStorage.delete(key: 'sessionToken');
          await _preferences!.remove('accountId');
          await _preferences!.remove('username');
          await _preferences!.remove('isAdmin');
        }
      }
      await ClientDiagnosticLog.instance.bindAccount(accountId);
      ClientDiagnosticLog.instance.record(
        'application',
        'startup_completed',
        details: <String, Object?>{
          'authenticated': authenticated,
          'platform': _platform,
          'backendMode': kIsWeb ? 'same_origin' : 'configured',
        },
      );
      if (authenticated) {
        // In the background: the Desk is meant to be reachable from the app
        // without anybody setting it up again, and a device that is simply
        // switched off must not delay sign-in.
        unawaited(appliance.reconnectToRemembered());
      }
      if (!_deviceRuntimeInitialized) {
        if (recorder is MobileRecallRecorder) {
          await (recorder as MobileRecallRecorder).initialize(
            accountId: accountId,
          );
        } else {
          // Desktop Bluetooth is permission-gated and optional. Initializing
          // every adapter here made an ordinary sign-in touch CoreBluetooth,
          // which can terminate a native process before Flutter can recover
          // from a packaging/TCC problem. Adapters initialize themselves when
          // the user scans or reconnects a selected wearable.
          await audioDeviceSessions.bindAccount(accountId);
        }
        _deviceRuntimeInitialized = true;
        preferBluetoothCapture = audioDeviceSessions.preferBluetooth;
        _loadRememberedCaptureSource();
        preferredDeviceLabel = audioDeviceSessions.preferredDevice?.displayName;
        _deviceStateSubscription = audioDeviceSessions.states.listen((state) {
          preferredDeviceLabel =
              audioDeviceSessions.preferredDevice?.displayName;
          _handleDeviceTransportState(state);
          notifyListeners();
        });
        _deviceControlSubscription = audioDeviceSessions.controlEvents.listen(
          _handleDeviceControlEvent,
        );
        if (recorder is MobileRecallRecorder) {
          final mobile = recorder as MobileRecallRecorder;
          _mobileInterruptionSubscription = mobile.interruptions.listen(
            (event) => unawaited(_recoverInterruptedMobileCapture(event)),
          );
          _backgroundSubscription = mobile.background.events.listen((event) {
            switch (event.type) {
              case BackgroundCaptureEventType.stopRequested:
                // The notification's Stop releases everything the background
                // host was holding — capture and the wearable link — until the
                // app is opened again.
                unawaited(_releaseBackgroundRuntime(mobile));
              case BackgroundCaptureEventType.batteryOptimizationActive:
                backgroundCaptureAtRisk = true;
                notifyListeners();
              case BackgroundCaptureEventType.microphoneUnavailable:
                warning = event.message;
                notifyListeners();
              case BackgroundCaptureEventType.phoneRecordingRequested:
                unawaited(_startPhoneRecordingFromWidget());
              case BackgroundCaptureEventType.widgetActionRequested:
                unawaited(applyPendingWidgetActions());
              case BackgroundCaptureEventType.watchTransferStarted:
                _watchDownloadingCount += 1;
                _watchTransferError = null;
                notifyListeners();
              case BackgroundCaptureEventType.watchTransferFinished:
                _watchDownloadingCount = (_watchDownloadingCount - 1)
                    .clamp(0, _watchDownloadingCount)
                    .toInt();
                if (event.message?.trim().isNotEmpty == true) {
                  _watchTransferError =
                      'Watch download failed: ${event.message!.trim()}';
                }
                notifyListeners();
              case BackgroundCaptureEventType.watchRecordingAvailable:
                _queueWatchImport(mobile.background);
              case BackgroundCaptureEventType.memoketE2eRequested:
                unawaited(consumePendingMemoketE2eRequest());
              case BackgroundCaptureEventType.message:
                break;
            }
          });
          // A host restored after a reboot reports a dropped microphone hold
          // before anything can listen; read it once subscriptions are live.
          if (mobile.background.state.microphoneUnavailable) {
            warning = backgroundMicrophoneUnavailableMessage;
          }
        }
      }
      if (!_runtimeSubscriptionsReady) {
        _attachRuntimeSubscriptions();
        _runtimeSubscriptionsReady = true;
      }
      // Automatic device-storage sync needs no user action and no open UI.
      deviceStorageSync.start();
      // Recover interrupted offline sessions/chunks before new capture starts.
      unawaited(sync.pump.pump());
      await _refreshPending();
      if (authenticated) {
        await _settings();
        unawaited(sync.pump.pump());
        await refreshAll(silent: true);
      }
      if (_supportsDurableMobileResume) {
        // A widget tap is persisted natively before the Activity launches, so
        // claiming it here also covers a cold Flutter engine whose event was
        // emitted before this subscription existed.
        unawaited(_resumeMobileCaptureAfterWidgetCheck());
      }
      if (recorder is MobileRecallRecorder) {
        _queueWatchImport((recorder as MobileRecallRecorder).background);
      }
    } catch (exception) {
      initializationError = strings.controllerStartupFailed;
      error = initializationError;
      debugPrint('NeoRecall initialization failed: $exception');
    } finally {
      initialized = true;
      _initializing = false;
      notifyListeners();
      unawaited(consumePendingMemoketE2eRequest());
    }
  }

  /// Handles audio that could not reach durable storage.
  ///
  /// Recording stops either way: continuing would run a timer over audio that
  /// is not being kept. A full disk gets its own wording because it is the one
  /// cause the user can act on, and in both cases already-queued audio is left
  /// untouched — losing the backlog to save the current block would be the
  /// wrong trade.
  void Function(Object) _onDurableWriteFailed(String genericWarning) {
    return (Object exception) {
      error = exception.toString();
      _storageExhausted = isStorageCapacityError(exception);
      warning = _storageExhausted
          ? strings.controllerStorageWriteFailed
          : genericWarning;
      if (recorder.isRecording) {
        unawaited(
          Future<void>.delayed(Duration.zero).then((_) => stopRecording()),
        );
      }
      notifyListeners();
    };
  }

  void _attachRuntimeSubscriptions() {
    _chunkSubscription = recorder.chunks.listen((chunk) {
      _lastCapturedAudioAt = DateTime.now();
      _capturedAudioMs += chunk.durationMs - chunk.overlapMs;
      _chunkWrite = _chunkWrite
          .then((_) => _storeRecordedChunk(chunk))
          .catchError(
            _onDurableWriteFailed(strings.controllerAudioStoreFailed),
          );
    });
    _partialSubscription = recorder.partials.listen((partial) {
      _partialWrite = _partialWrite
          .then((_) => _storeCapturePartial(partial))
          .catchError(
            _onDurableWriteFailed(strings.controllerPartialStoreFailed),
          );
    });
    _warningSubscription = recorder.warnings.listen((value) {
      warning = value;
      notifyListeners();
    });
    _levelSubscription = recorder.levels.listen((value) {
      audioLevel = _audioLevelScale.smooth(
        audioLevel,
        _audioLevelScale.normalizeRms(value),
      );
      notifyListeners();
    });
    _networkSubscription = networkAvailability().listen((state) {
      online = state.connected;
      if (state.connected) {
        sync.pump.pump();
        unawaited(syncRecordingContext());
      }
      unawaited(_refreshPending());
      notifyListeners();
    });
  }

  void _queueWatchImport(BackgroundCaptureService background) {
    _watchImport = _watchImport
        .then((_) => _importPendingWatchRecordings(background))
        .catchError((Object exception) {
          debugPrint('Wear OS inbox import deferred: $exception');
        });
  }

  Future<void> _importPendingWatchRecordings(
    BackgroundCaptureService background,
  ) async {
    final owner = accountId;
    if (owner == null) return;
    // Drain in bounded native batches. Each row is claimed only after both the
    // session declaration and audio are durable in ChunkStore.
    try {
      while (true) {
        final recordings = await background.takePendingWatchRecordings();
        if (recordings.isEmpty) break;
        _watchImportingCount = recordings.length;
        notifyListeners();
        for (final row in recordings) {
          final recordingId = row['recordingId'] as String;
          final sessionId = row['sessionId'] as String;
          final sourceId = row['sourceId'] as String;
          final watchDeviceId = row['watchDeviceId'] as String;
          final watchName = row['watchName'] as String;
          final sequence = (row['sequence'] as num).toInt();
          final sessionStartedAt = DateTime.fromMillisecondsSinceEpoch(
            (row['sessionStartedAtMs'] as num).toInt(),
            isUtc: true,
          );
          final startedAt = DateTime.fromMillisecondsSinceEpoch(
            (row['startedAtMs'] as num).toInt(),
            isUtc: true,
          );
          final durationMs = (row['durationMs'] as num).toInt();
          final isFinal = row['isFinal'] as bool;
          final digest = row['sha256'] as String;
          final bytes = await readWatchInboxAudio(row);
          await store.putSession(
            LocalRecordingDeclaration(
              id: sessionId,
              accountId: owner,
              sourceId: sourceId,
              deviceId: watchDeviceId,
              deviceClientUuid: watchDeviceId,
              deviceName: watchName,
              platform: 'wearos',
              startedAt: sessionStartedAt,
              timezone: _cachedSettings['timezone'] as String? ?? 'UTC',
              // Pressing Start on the watch is the user's direct attestation.
              consentAttestedAt: sessionStartedAt,
              sourceKind: 'microphone',
              channelLayout: 'mono',
              sampleRate: (row['sampleRate'] as num).toInt(),
              endedAt: isFinal
                  ? startedAt.add(Duration(milliseconds: durationMs))
                  : null,
              finalSequence: isFinal ? sequence : null,
            ),
          );
          final alreadyStored = await store.hasMatchingChunk(
            recordingId,
            digest,
          );
          if (!alreadyStored) {
            await store.put(
              AudioChunk(
                id: recordingId,
                sessionId: sessionId,
                sourceId: sourceId,
                sequence: sequence,
                startedAt: startedAt,
                monotonicOffsetMs: (row['monotonicOffsetMs'] as num).toInt(),
                durationMs: durationMs,
                overlapMs: 0,
                channelLayout: 'mono',
                container: row['container'] as String,
                codec: row['codec'] as String,
                sha256: digest,
                state: LocalChunkState.ready,
                createdAt: DateTime.now().toUtc(),
                isFinal: isFinal,
              ),
              bytes,
            );
          }
          await background.markWatchRecordingImported(recordingId);
          _watchImportingCount = (_watchImportingCount - 1)
              .clamp(0, recordings.length)
              .toInt();
          notifyListeners();
        }
        await _refreshPending();
        unawaited(sync.pump.pump());
        if (recordings.length < 20) break;
      }
    } finally {
      _watchImportingCount = 0;
      notifyListeners();
    }
  }

  Future<bool> _forwardWatchTerminalReceipt(
    AudioChunk chunk,
    Map<String, dynamic> receipt,
  ) async {
    if (recorder is! MobileRecallRecorder) return true;
    return (recorder as MobileRecallRecorder).background
        .acknowledgeWatchRecording(chunk.id, receipt);
  }

  Future<bool> setBackendUrl(String value) async {
    if (!allowsBackendUrlConfiguration) {
      // Web and compile-time configured clients keep their fixed backend target.
      api.baseUrl = kIsWeb ? '' : _defaultBackendUrl;
      await _preferences?.remove('backendUrl');
      notifyListeners();
      return true;
    }
    final normalized = value.trim().replaceFirst(RegExp(r'/$'), '');
    if (kIsWeb &&
        (normalized.isEmpty ||
            normalized == _sameOriginBackendUrl ||
            _shouldPreferSameOrigin(normalized))) {
      api.baseUrl = '';
      await _preferences?.remove('backendUrl');
      notifyListeners();
      return true;
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      error = strings.controllerIncompleteUrl;
      notifyListeners();
      return false;
    }
    if (uri.scheme == 'http' && !_isPrivateOrLocalHost(uri.host)) {
      notice = strings.controllerPublicHttpWarning;
    }
    final previous = api.baseUrl;
    loading = true;
    error = null;
    notifyListeners();
    try {
      api.baseUrl = normalized;
      final health = await api.request('GET', '/health');
      if (health is! Map || health['status'] != 'ok') {
        throw const FormatException(
          'The address did not return a NeoRecall health response.',
        );
      }
      _preferences ??= await SharedPreferences.getInstance();
      await _preferences!.setString('backendUrl', normalized);
      // A code and the sign-in options belong to the server that issued them.
      _resetQrLogin();
      passwordResetAvailable = false;
      registrationOpen = true;
      return true;
    } on ApiException catch (exception) {
      api.baseUrl = previous;
      error = exception.message;
      return false;
    } catch (_) {
      api.baseUrl = previous;
      error = strings.controllerUnreachableServer;
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  @override
  Future<void> _acceptSession(Map payload) async {
    final session = payload['session'] as Map;
    final user = payload['user'] as Map;
    _resetQrLogin();
    api.token = session['token'] as String;
    accountId = user['id'] as String;
    username = user['username'] as String;
    adoptSignedInRole(user['role']);
    _rememberBrowserSession();
    await api.discoverServerCapabilities();
    await _loadCachedSettings(accountId);
    sync.pump.accountId = accountId;
    await audioDeviceSessions.bindAccount(accountId);
    await ClientDiagnosticLog.instance.bindAccount(accountId);
    ClientDiagnosticLog.instance.record(
      'authentication',
      'session_started',
      details: <String, Object?>{'platform': _platform},
    );
    preferBluetoothCapture = audioDeviceSessions.preferBluetooth;
    _loadRememberedCaptureSource();
    preferredDeviceLabel = audioDeviceSessions.preferredDevice?.displayName;
    await _secureStorage.write(key: 'sessionToken', value: api.token);
    await _preferences?.setString('accountId', accountId!);
    await _preferences?.setString('username', username!);
    await _preferences?.setBool('isAdmin', isAdmin);
    await _settings();
    sync.pump.start();
    await _refreshPending();
    unawaited(syncRecordingContext());
    if (recorder is MobileRecallRecorder) {
      _queueWatchImport((recorder as MobileRecallRecorder).background);
    }
  }

  /// The web client this server serves itself, on the same origin.
  bool get _servesThisBrowser => kIsWeb && api.baseUrl.isEmpty;

  /// Signed-in visitors of the landing page go straight to the app; the server
  /// learns this browser's session through a cookie only the landing page reads.
  void _rememberBrowserSession() {
    if (!_servesThisBrowser) return;
    unawaited(
      api.request('PUT', '/api/v1/auth/browser-session').catchError((_) {}),
    );
  }

  Future<void> logout() async {
    final signingOutAccountId = accountId;
    _cancelMobileCaptureRecovery();
    _recordingScheduleTimer?.cancel();
    _recordingScheduleTimer = null;
    if (isRecording) await stopRecording();
    if (_supportsDurableMobileResume && signingOutAccountId != null) {
      await _preferences?.remove(_mobileCaptureIntentKey(signingOutAccountId));
    }
    await audioDeviceSessions.bindAccount(null);
    await ClientDiagnosticLog.instance.bindAccount(null);
    preferredDeviceLabel = null;
    preferredDeviceBatteryLevel = null;
    try {
      await api.request('POST', '/api/v1/auth/logout');
    } catch (_) {}
    if (_servesThisBrowser) {
      unawaited(
        api.request('DELETE', '/api/v1/auth/browser-session').catchError((_) {}),
      );
    }
    _stopForegroundRefresh();
    sync.pump.accountId = null;
    api.token = null;
    accountId = null;
    username = null;
    isAdmin = false;
    if (page == RecallPage.admin) page = RecallPage.record;
    _cachedSettings = Map<String, dynamic>.from(_fallbackSettings);
    pendingAudioBytes = 0;
    needsAttentionCount = 0;
    failedUploadCount = 0;
    processingLedgerStatus = const ProcessingStatusSnapshot();
    accountUsage = null;
    await _secureStorage.delete(key: 'sessionToken');
    await _preferences?.remove('accountId');
    await _preferences?.remove('username');
    await _preferences?.remove('isAdmin');
    accountTwoFactor = const <String, dynamic>{};
    securityKeys = const <Map<String, dynamic>>[];
    integrations = const <Map<String, dynamic>>[];
    notifyListeners();
  }

  /// The shared account routes (export, deletion, email, sessions) over this
  /// client's session.
  NeoAccountApi get accountApi => NeoAccountApi(
    RecallAccountTransport(api),
    routes: recallAccountRoutes,
    fields: recallAccountFields,
  );

  /// Erases everything this device still holds for an account the server
  /// has just deleted, then signs out.
  ///
  /// The server call came first because it is the one that can fail — on a
  /// wrong password, a missing code, or no network — and a local wipe before a
  /// failed request would destroy recordings that still belong to a live
  /// account. Once the server has cascaded, the local spool is the only
  /// remaining copy of anything, so it is cleared unconditionally: a failure to
  /// erase one file must not leave the user signed in to an account that no
  /// longer exists.
  Future<void> forgetDeletedAccount() async {
    try {
      if (isRecording) await stopRecording();
      await store.purgeAll();
      if (accountId != null) await retainedAudio.purgeAccount(accountId!);
    } catch (_) {
      // Best effort. The account is already gone; being unable to unlink one
      // spooled file is not a reason to keep the session alive.
    }
    await ClientDiagnosticLog.instance.clear();
    await logout();
  }

  /// Erases everything this account has recorded, keeping the account itself.
  ///
  /// Errors are returned for the confirmation dialog rather than raised into a
  /// snackbar behind it. The session survives, so the local spool and the
  /// in-memory library are cleared and reloaded.
  Future<String?> eraseContent({
    required String password,
    String? twoFactorCode,
  }) async {
    try {
      if (isRecording) await stopRecording();
      await api.request(
        'POST',
        '/api/v1/auth/account/erase-content',
        body: {'password': password, 'twoFactorCode': ?twoFactorCode},
      );
    } catch (e) {
      return describeAccountError(e);
    }
    try {
      await store.purgeAll();
      if (accountId != null) await retainedAudio.purgeAccount(accountId!);
    } catch (_) {
      // Best effort: the server copy is already gone, and a spooled file that
      // cannot be unlinked must not leave the account looking un-erased.
    }
    moments = <TimelineMoment>[];
    memories = <RecallMemory>[];
    miniMemories = <MiniMemory>[];
    speakers = <RecallSpeaker>[];
    dailySummaries = <Map<String, dynamic>>[];
    askTurns = <AskTurn>[];
    askBusy = false;
    notifyListeners();
    await refreshAll();
    return null;
  }

  @override
  Future<bool> _run(
    Future<void> Function() operation, {
    void Function()? onTwoFactor,
  }) async {
    loading = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      await operation();
      needsTwoFactor = false;
      return true;
    } on ApiException catch (exception) {
      if (exception.code == 'TWO_FACTOR_REQUIRED') {
        onTwoFactor?.call();
        error = strings.controllerTwoFactorRequired;
      } else {
        error = exception.message;
      }
      return false;
    } on WebAuthnException catch (exception) {
      _securityKeyDismissed = exception.cancelled;
      error = exception.message;
      return false;
    } catch (exception) {
      error = exception.toString();
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> acceptConsent() async {
    consentAccepted = true;
    await _preferences?.setBool('recordingConsentAccepted', true);
    notifyListeners();
  }

  Future<void> setAutostart(bool enabled) async {
    final changed = await setStartupEnabled(enabled);
    if (!changed) throw StateError('Desktop autostart could not be changed.');
    autostartEnabled = enabled;
    notifyListeners();
  }

  @override
  String get _platform => kIsWeb
      ? 'web'
      : switch (defaultTargetPlatform) {
          TargetPlatform.macOS => 'macos',
          TargetPlatform.windows => 'windows',
          TargetPlatform.android => 'android',
          TargetPlatform.iOS => 'ios',
          TargetPlatform.linux => 'linux',
          _ => defaultTargetPlatform.name,
        };
  @override
  String get _deviceName => kIsWeb
      ? 'Web browser'
      : switch (defaultTargetPlatform) {
          TargetPlatform.macOS => 'Mac',
          TargetPlatform.windows => 'Windows PC',
          TargetPlatform.android => 'Android phone',
          TargetPlatform.iOS => 'iPhone',
          TargetPlatform.linux => 'Linux desktop',
          _ => 'Device',
        };

  bool get isMobileCapturePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _supportsDurableMobileResume =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get hasPreferredBluetoothDevice =>
      audioDeviceSessions.hasPreferredDevice;

  Future<void> setPreferBluetoothCapture(bool enabled) async {
    preferBluetoothCapture = enabled;
    await audioDeviceSessions.setPreferBluetooth(enabled);
    if (enabled && audioDeviceSessions.hasPreferredDevice) {
      await audioDeviceSessions.connectPreferred();
    }
    preferredDeviceLabel = audioDeviceSessions.preferredDevice?.displayName;
    notifyListeners();
  }

  Future<void> preferBluetoothDevice(AudioDeviceDescriptor device) async {
    await audioDeviceSessions.prefer(device);
    preferBluetoothCapture = true;
    preferredDeviceLabel = device.displayName;
    // The freshly connected device hasn't pushed a battery reading yet.
    preferredDeviceBatteryLevel = null;
    notifyListeners();
  }

  Future<void> clearPreferredBluetoothDevice() async {
    await audioDeviceSessions.clearPreferred();
    preferredDeviceLabel = null;
    preferredDeviceBatteryLevel = null;
    notifyListeners();
  }

  List<AudioDeviceDescriptor> discoveredWearables = <AudioDeviceDescriptor>[];
  bool scanningWearables = false;

  /// Last empty-scan explanation, kept until the next scan. The shell [notice]
  /// expires after a few seconds, which is too short if the sheet that started
  /// the scan is still open.
  String? wearableScanNotice;

  Future<void> scanForWearables({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (scanningWearables) return;
    if (audioDeviceRegistry.adapters.isEmpty) {
      throw StateError(
        'No validated Bluetooth device protocol is installed yet.',
      );
    }
    scanningWearables = true;
    discoveredWearables = <AudioDeviceDescriptor>[];
    // Each scan reports its own outcome; a leftover notice from the previous one
    // would otherwise stay on screen and contradict this run.
    wearableScanNotice = null;
    notice = null;
    notifyListeners();
    final subs = <StreamSubscription<dynamic>>[];
    final firstWebDiscovery = Completer<void>();
    try {
      for (final adapter in audioDeviceRegistry.adapters) {
        subs.add(
          adapter.discoveries.listen((device) {
            if (discoveredWearables.any(
              (item) => item.deviceKey == device.deviceKey,
            )) {
              discoveredWearables = discoveredWearables
                  .map(
                    (item) =>
                        item.deviceKey == device.deviceKey ? device : item,
                  )
                  .toList(growable: false);
            } else {
              discoveredWearables = <AudioDeviceDescriptor>[
                ...discoveredWearables,
                device,
              ];
            }
            if (kIsWeb && !firstWebDiscovery.isCompleted) {
              firstWebDiscovery.complete();
            }
            notifyListeners();
          }),
        );
        await adapter.startScan(timeout: timeout);
      }
      if (kIsWeb) {
        await Future.any<void>(<Future<void>>[
          Future<void>.delayed(timeout),
          firstWebDiscovery.future,
        ]);
      } else {
        await Future<void>.delayed(timeout);
      }
    } finally {
      for (final adapter in audioDeviceRegistry.adapters) {
        await adapter.stopScan();
      }
      for (final sub in subs) {
        await sub.cancel();
      }
      scanningWearables = false;
      // A scan that finds nothing looks identical to a broken scan, so say which
      // it was instead of leaving an empty list on screen. Every cause here is
      // actionable by the user.
      if (discoveredWearables.isEmpty) {
        final message = kIsWeb
            ? strings.controllerWearableScanChooserEmpty
            : strings.controllerWearableScanEmpty;
        wearableScanNotice = message;
        notice = message;
      }
      notifyListeners();
    }
  }

  Future<void> startRecording({
    required bool microphone,
    required bool systemAudio,
    bool? bluetooth,
  }) async {
    // Consent is attested per session (`consentAttestedAt`), not gated on a
    // stored flag. Starting a take is itself the user's direct attestation —
    // the same reading the watch already applies to its Start button — and a
    // device, widget, or reconnect start has no UI to raise a notice on. A
    // blocker there is silent: the recorder looks like it is running while the
    // phone refuses every press. The in-app notice still shows on a manual
    // start, and a recording stays visibly indicated wherever it began.
    // Stop must win: a late hardware-start or durable-resume must not reopen
    // a take the user just finalized. A second start while one is running is
    // the "Recorder is already active" loop.
    if (_stoppingRecording || _startingRecording || isRecording) return;
    _startingRecording = true;
    try {
      final useBluetooth =
          bluetooth ?? (!microphone && !systemAudio && preferBluetoothCapture);
      ExternalAudioCaptureDevice? externalDevice;
      if (useBluetooth) {
        final descriptor = audioDeviceSessions.preferredDevice;
        final adapter =
            audioDeviceSessions.activeAdapter ??
            (descriptor == null
                ? null
                : audioDeviceRegistry[descriptor.adapterId]);
        if (descriptor == null || adapter == null) {
          error = strings.controllerBluetoothRequired;
          notifyListeners();
          return;
        }
        final transportReady =
            audioDeviceSessions.state ==
                DeviceTransportState.connectedStandby ||
            audioDeviceSessions.state == DeviceTransportState.recording ||
            await audioDeviceSessions.connectPreferred();
        if (!transportReady) {
          error = strings.controllerBluetoothConnectFailed;
          notifyListeners();
          return;
        }
        // A live capture and an offline drain must never run together (they share
        // the BLE channel/buffer on several wearables). If a device-storage sync
        // is in flight, stop it before taking the stream over for live capture.
        await _stopDeviceStorageSyncForCapture(adapter);
        externalDevice = ExternalAudioCaptureDevice(
          adapter: adapter,
          descriptor: descriptor,
        );
        microphone = false;
        systemAudio = false;
      }
      if (isMobileCapturePlatform) {
        // Mobile never uses desktop system-audio capture.
        systemAudio = false;
        if (!useBluetooth) microphone = true;
      }
      if (!microphone && !systemAudio && externalDevice == null) {
        error = strings.controllerSelectCaptureSource;
        notifyListeners();
        return;
      }
      error = null;
      warning = null;
      notifyListeners();
      var ledgerStored = false;
      try {
        final settings = await _settings();
        final schedule = RecordingSchedule(
          enabled: settings['recordingScheduleEnabled'] as bool? ?? false,
          startMinute: settings['recordingStartMinute'] as int? ?? 0,
          endMinute: settings['recordingEndMinute'] as int? ?? 0,
        );
        if (!schedule.allows(DateTime.now())) {
          _armRecordingSchedule();
          throw StateError(strings.controllerOutsideRecordingWindow);
        }
        final recordingAccountId = accountId;
        if (recordingAccountId == null) {
          throw StateError(strings.controllerSignInToRecord);
        }
        final identity = await _deviceIdentity(recordingAccountId);
        final deviceId = identity.id;
        final clientUuid = identity.clientUuid;
        final now = DateTime.now().toUtc();
        recordingStartedAt = now;
        _resetCaptureCoverage(forgetEscalation: !_switchingMobileSource);
        final sessionId = _uuid.v4();
        final sourceId = _uuid.v4();
        final requestedKind = microphone && systemAudio
            ? 'combined'
            : systemAudio
            ? 'system'
            : useBluetooth
            ? 'wearable'
            : 'microphone';
        _activeSession = LocalRecordingDeclaration(
          id: sessionId,
          accountId: recordingAccountId,
          sourceId: sourceId,
          deviceId: deviceId,
          deviceClientUuid: clientUuid,
          deviceName: _deviceName,
          platform: _platform,
          startedAt: now,
          timezone: settings['timezone'] as String? ?? 'UTC',
          consentAttestedAt: now,
          sourceKind: requestedKind,
          channelLayout: microphone && systemAudio
              ? 'microphone_left_system_right'
              : 'mono',
          // This reservation is not eligible for upload. Capture negotiation
          // replaces it with the actual device sample rate and source layout.
          synced: true,
        );
        _sequence = 0;
        await store.putSession(_activeSession!);
        ledgerStored = true;
        capability = await recorder.start(
          microphone: microphone,
          systemAudio: systemAudio,
          chunkMs:
              settings['chunkTargetMs'] as int? ??
              _fallbackSettings['chunkTargetMs']! as int,
          overlapMs:
              settings['chunkOverlapMs'] as int? ??
              _fallbackSettings['chunkOverlapMs']! as int,
          externalDevice: externalDevice,
        );
        warning = capability!.warning;
        final layout = capability!.systemAudio && capability!.microphone
            ? 'microphone_left_system_right'
            : 'mono';
        _activeSession = LocalRecordingDeclaration(
          id: sessionId,
          accountId: recordingAccountId,
          sourceId: sourceId,
          deviceId: deviceId,
          deviceClientUuid: clientUuid,
          deviceName: _deviceName,
          platform: _platform,
          startedAt: now,
          timezone: settings['timezone'] as String? ?? 'UTC',
          consentAttestedAt: now,
          sourceKind: capability!.sourceKind,
          channelLayout: layout,
          sampleRate: capability!.sampleRate,
        );
        await store.putSession(_activeSession!);
        await activateRecordingContext(sessionId);
        if (_supportsDurableMobileResume) {
          await _preferences!.setString(
            _mobileCaptureIntentKey(recordingAccountId),
            capability!.sourceKind == 'wearable' ? 'bluetooth' : 'microphone',
          );
        }
        unawaited(sync.pump.pump());
        _armRecordingSchedule();
      } catch (exception) {
        error = exception is StateError
            ? exception.message
            : exception.toString();
        // Capture never took the device, so release the claim — otherwise a failed
        // start would silently disable automatic sync for the rest of the session.
        _deviceClaimedForCapture = false;
        if (recorder.isRecording) await recorder.stop();
        await _partialWrite;
        await Future<void>.delayed(Duration.zero);
        await _chunkWrite;
        if (ledgerStored && _activeSession != null) {
          try {
            await store.putSession(
              _activeSession!.copyWith(
                endedAt: DateTime.now().toUtc(),
                finalSequence: _sequence - 1,
                interrupted: true,
                synced: false,
              ),
            );
            unawaited(sync.pump.pump());
          } catch (_) {
            // Preserve the original capture failure. Startup recovery will close
            // the already-durable session on the next application launch.
          }
        }
        _activeSession = null;
        deactivateRecordingContext();
        recordingStartedAt = null;
        audioLevel = 0;
        if (recorder is MobileRecallRecorder && !_switchingMobileSource) {
          await (recorder as MobileRecallRecorder).finishBackgroundHost();
        }
        rethrow;
      } finally {
        notifyListeners();
      }
    } finally {
      _startingRecording = false;
    }
  }

  Future<void> _storeRecordedChunk(RecordedAudioChunk recorded) async {
    final session = _activeSession;
    if (session == null) return;
    final sequence = _sequence;
    final digest = sha256.convert(recorded.bytes).toString();
    final chunk = AudioChunk(
      id: _uuid.v4(),
      sessionId: session.id,
      sourceId: session.sourceId,
      sequence: sequence,
      startedAt: recorded.startedAt,
      monotonicOffsetMs: recorded.monotonicOffsetMs,
      durationMs: recorded.durationMs,
      overlapMs: recorded.overlapMs,
      channelLayout: recorded.channelLayout,
      container: 'wav',
      codec: 'pcm_s16le',
      sha256: digest,
      state: LocalChunkState.ready,
      createdAt: DateTime.now().toUtc(),
      isFinal: recorded.isFinal,
    );
    await _partialWrite;
    await store.put(chunk, recorded.bytes);
    if (_storageExhausted) _storageExhausted = false;
    _sequence = sequence + 1;
    // Opening the audio API is not enough to prove recovery. A full scheduled
    // chunk durably stored on disk is; a short final tail from another failure
    // must not reset exponential retry delay.
    if (!recorded.isFinal) _mobileCaptureRecoveryAttempts = 0;
    await store.clearPartial(session.sourceId);
    await _refreshPending();
    unawaited(sync.pump.pump());
  }

  Future<void> _storeCapturePartial(RecordedAudioChunk recorded) async {
    final session = _activeSession;
    if (session == null || recorded.bytes.isEmpty) return;
    final chunk = AudioChunk(
      id: _uuid.v4(),
      sessionId: session.id,
      sourceId: session.sourceId,
      sequence: _sequence,
      startedAt: recorded.startedAt,
      monotonicOffsetMs: recorded.monotonicOffsetMs,
      durationMs: recorded.durationMs,
      overlapMs: recorded.overlapMs,
      channelLayout: recorded.channelLayout,
      container: 'wav',
      codec: 'pcm_s16le',
      sha256: sha256.convert(recorded.bytes).toString(),
      state: LocalChunkState.capturing,
      createdAt: DateTime.now().toUtc(),
      isFinal: true,
    );
    await store.putPartial(chunk, recorded.bytes);
    if (_storageExhausted) _storageExhausted = false;
    await _refreshPending();
  }

  @override
  Future<void> stopRecording({
    bool interrupted = false,
    bool preserveMobileIntent = false,
  }) async {
    if (_stoppingRecording) return;
    _stoppingRecording = true;
    // The wearable is free again; automatic sweeps may resume.
    _deviceClaimedForCapture = false;
    try {
      await recorder.stop();
      await _partialWrite;
      await Future<void>.delayed(Duration.zero);
      await _chunkWrite;
      final session = _activeSession;
      if (session != null) {
        _activeSession = session.copyWith(
          endedAt: DateTime.now().toUtc(),
          finalSequence: _sequence - 1,
          interrupted: interrupted,
          synced: false,
        );
        await store.putSession(_activeSession!);
      }
      final stoppingAccountId = session?.accountId ?? accountId;
      if (_supportsDurableMobileResume &&
          stoppingAccountId != null &&
          !_switchingMobileSource &&
          !preserveMobileIntent) {
        await _preferences!.remove(_mobileCaptureIntentKey(stoppingAccountId));
      }
      _activeSession = null;
      deactivateRecordingContext();
      // Judged before the switch flag is cleared: moving a take between sources
      // finalizes one take and opens another, and neither half should be
      // measured as if it were the whole recording.
      if (!_switchingMobileSource && !interrupted) {
        _reportCaptureCoverage(recordingStartedAt);
      }
      if (!_switchingMobileSource) _resetCaptureCoverage();
      recordingStartedAt = null;
      audioLevel = 0;
      // The background battery warning is only meaningful during active capture.
      backgroundCaptureAtRisk = false;
      unawaited(sync.pump.pump());
      if (recorder is MobileRecallRecorder && !_switchingMobileSource) {
        await (recorder as MobileRecallRecorder).finishBackgroundHost();
      }
      _armRecordingSchedule();
      notifyListeners();
    } finally {
      _stoppingRecording = false;
    }
  }

  @override
  void _applyRecordingSchedule() {
    final schedule = _recordingSchedule;
    if (isRecording && !schedule.allows(DateTime.now())) {
      unawaited(_pauseRecordingForSchedule());
      return;
    }
    _armRecordingSchedule();
  }

  void _armRecordingSchedule() {
    _recordingScheduleTimer?.cancel();
    _recordingScheduleTimer = null;
    final schedule = _recordingSchedule;
    if (!schedule.enabled || schedule.startMinute == schedule.endMinute) return;
    final now = DateTime.now();
    final boundary = schedule.nextBoundary(now);
    final delay = boundary.difference(now);
    _recordingScheduleTimer = Timer(delay, () {
      _recordingScheduleTimer = null;
      if (_recordingSchedule.allows(DateTime.now())) {
        unawaited(_resumeMobileCaptureIfRequested());
      } else if (isRecording) {
        unawaited(_pauseRecordingForSchedule());
      } else {
        _armRecordingSchedule();
      }
    });
  }

  Future<void> _pauseRecordingForSchedule() async {
    if (!isRecording || _recordingSchedule.allows(DateTime.now())) {
      _armRecordingSchedule();
      return;
    }
    await stopRecording(preserveMobileIntent: _supportsDurableMobileResume);
    warning = strings.controllerSchedulePaused;
    notifyListeners();
  }

  String _mobileCaptureIntentKey(String ownerAccountId) =>
      'mobileCaptureIntent:$ownerAccountId';

  Future<void> _resumeMobileCaptureAfterWidgetCheck() async {
    await applyPendingWidgetActions();
    if (!await _startPhoneRecordingFromWidget()) {
      await _resumeMobileCaptureIfRequested();
    }
  }

  /// Where a home-screen widget asked the app to go, claimed once by the page
  /// that can act on it. Null means the app was opened normally.
  String? pendingWidgetMemoryId;
  String? pendingWidgetHighlightId;

  /// True when a widget asked for the highlights list rather than the memories
  /// list. The two live on one page behind a tab.
  bool pendingWidgetHighlightsTab = false;

  String? takePendingWidgetMemoryId() {
    final id = pendingWidgetMemoryId;
    pendingWidgetMemoryId = null;
    return id;
  }

  String? takePendingWidgetHighlightId() {
    final id = pendingWidgetHighlightId;
    pendingWidgetHighlightId = null;
    return id;
  }

  bool takePendingWidgetHighlightsTab() {
    final wanted = pendingWidgetHighlightsTab;
    pendingWidgetHighlightsTab = false;
    return wanted;
  }

  /// Applies every home-screen widget tap the app has not served yet.
  ///
  /// Taps are recorded natively before anything is launched, so this covers the
  /// cold-start case as well as a tap that arrived while the app was running.
  /// One failure never discards the rest of the queue: a commitment the server
  /// refuses must not take a navigation request down with it.
  Future<void> applyPendingWidgetActions() async {
    if (recorder is! MobileRecallRecorder) return;
    final mobile = recorder as MobileRecallRecorder;
    final actions = await mobile.background.takePendingWidgetActions();
    if (actions.isEmpty) return;
    var changed = false;
    for (final action in actions) {
      try {
        changed = await _applyWidgetAction(action) || changed;
      } catch (exception) {
        warning = strings.controllerWidgetActionFailed('$exception');
        ClientDiagnosticLog.instance.record(
          'widget_capture',
          'action_failed',
          details: <String, Object?>{
            'type': action.type,
            'error': exception.toString(),
          },
        );
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<bool> _applyWidgetAction(HomeWidgetAction action) async {
    switch (action.type) {
      case HomeWidgetAction.stopRecording:
        if (!isRecording) return false;
        await stopRecording();
        notice = strings.controllerWidgetStopped;
        return true;
      case HomeWidgetAction.completeHighlight:
        final id = action.targetId;
        if (id == null || id.isEmpty) return false;
        if (!authenticated) {
          warning = strings.controllerWidgetSignIn;
          return true;
        }
        // Answered locally first so the list is right immediately; the refresh
        // inside updateMiniMemory then replaces it with the server's word.
        miniMemories = miniMemories
            .map(
              (mini) => mini.id == id && mini.status != 'completed'
                  ? MiniMemory(
                      id: mini.id,
                      kind: mini.kind,
                      text: mini.text,
                      importance: mini.importance,
                      status: 'completed',
                      occurredAt: mini.occurredAt,
                      dueAt: mini.dueAt,
                      createdAt: mini.createdAt,
                      timelineAt: mini.timelineAt,
                      memoryId: mini.memoryId,
                      memoryTitle: mini.memoryTitle,
                      memoryEmoji: mini.memoryEmoji,
                    )
                  : mini,
            )
            .toList();
        await updateMiniMemory(id, 'completed');
        return true;
      case HomeWidgetAction.openMemory:
        page = RecallPage.library;
        libraryTab = LibraryTab.memories;
        pendingWidgetHighlightsTab = false;
        pendingWidgetMemoryId = action.targetId;
        return true;
      case HomeWidgetAction.openHighlight:
        page = RecallPage.library;
        libraryTab = LibraryTab.memories;
        pendingWidgetHighlightsTab = true;
        pendingWidgetHighlightId = action.targetId;
        return true;
      case HomeWidgetAction.openPage:
        if (action.targetId == 'devices') {
          settingsSection = SettingsSection.devices;
          page = RecallPage.settings;
          return true;
        }
        final target = _widgetPage(action.targetId);
        if (target == null) return false;
        page = target;
        final tab = _widgetLibraryTab(action.targetId);
        if (tab != null) libraryTab = tab;
        pendingWidgetHighlightsTab = action.targetId == 'highlights';
        return true;
      default:
        return false;
    }
  }

  RecallPage? _widgetPage(String? id) => switch (id) {
    'record' => RecallPage.record,
    'timeline' || 'memories' || 'highlights' => RecallPage.library,
    'search' => RecallPage.search,
    _ => null,
  };

  /// Which Library list a widget target wants. Null for targets that are not
  /// Library pages at all.
  LibraryTab? _widgetLibraryTab(String? id) => switch (id) {
    'timeline' => LibraryTab.moments,
    'memories' || 'highlights' => LibraryTab.memories,
    _ => null,
  };

  Future<bool> _startPhoneRecordingFromWidget() {
    final current = _widgetPhoneRecordingOperation;
    if (current != null) return current;
    final operation = _consumeWidgetPhoneRecordingRequest();
    _widgetPhoneRecordingOperation = operation;
    return operation.whenComplete(() {
      if (identical(_widgetPhoneRecordingOperation, operation)) {
        _widgetPhoneRecordingOperation = null;
      }
    });
  }

  Future<bool> _consumeWidgetPhoneRecordingRequest() async {
    if (recorder is! MobileRecallRecorder) return false;
    final mobile = recorder as MobileRecallRecorder;
    if (!await mobile.background.takePendingWidgetPhoneRecordingRequest()) {
      return false;
    }
    final wasAlreadyRecording = isRecording;
    try {
      if (!authenticated) {
        warning = strings.controllerWidgetRecordSignIn;
        notifyListeners();
        return true;
      }
      await setPreferBluetoothCapture(false);
      if (isRecording) {
        if (capability?.sourceKind != 'microphone') {
          await _restartMobileCapture(useBluetooth: false);
        }
      } else {
        await startRecording(
          microphone: true,
          systemAudio: false,
          bluetooth: false,
        );
      }
      notice = strings.controllerWidgetStarted;
      ClientDiagnosticLog.instance.record(
        'widget_capture',
        'phone_recording_started',
        details: <String, Object?>{'alreadyRecording': wasAlreadyRecording},
      );
      notifyListeners();
      return true;
    } catch (exception) {
      warning = strings.controllerWidgetStartFailed('$exception');
      ClientDiagnosticLog.instance.record(
        'widget_capture',
        'phone_recording_failed',
        level: 'warning',
        details: <String, Object?>{'error': exception.toString()},
      );
      notifyListeners();
      return true;
    }
  }

  /// Whether linking a known wearable should start live capture by itself, so
  /// the user does not have to open the app and press record on every reconnect.
  ///
  /// Deliberately narrow, because starting a recording unprompted is not a
  /// neutral act: only on mobile (the always-on host), only when the user
  /// already chose Bluetooth as their capture source, and only for devices that
  /// actually stream live — an offline-first
  /// recorder has nothing to stream, and its sync is the whole point. Recording
  /// stays visibly indicated exactly as a manual start does. The offline drain
  /// is unaffected and keeps running alongside on devices that support it, so a
  /// reconnect resumes the present and recovers the gap at the same time.
  bool get shouldAutoStartLiveCapture {
    if (!isMobileCapturePlatform) return false;
    if (_memoketHardwareProbeActive) return false;
    if (!authenticated) return false;
    if (!preferBluetoothCapture) return false;
    if (isRecording ||
        _stoppingRecording ||
        _startingRecording ||
        _resumingMobileCapture ||
        _switchingMobileSource) {
      return false;
    }
    // Offline-first wearables record on the device itself; there is no live
    // stream to start, and claiming the channel would only stall their sync.
    if (preferredDeviceIsOfflineFirst) return false;
    return hasPreferredBluetoothDevice;
  }

  /// Guards the window between deciding to auto-start and the recorder actually
  /// reporting isRecording: a flapping link can deliver two connectedStandby
  /// events inside it, and two concurrent starts would fight over the device.
  bool _autoStartingLiveCapture = false;

  /// Last transport state already handled, so recording → standby is not treated
  /// as a fresh link (that used to start an offline sweep on the control
  /// characteristic the Gem had just used for stop).
  DeviceTransportState? _lastHandledDeviceTransportState;

  Future<void> _startLiveCaptureOnLink() async {
    if (_autoStartingLiveCapture) return;
    if (!shouldAutoStartLiveCapture) return;
    _autoStartingLiveCapture = true;
    try {
      await startRecording(
        microphone: false,
        systemAudio: false,
        bluetooth: true,
      );
      ClientDiagnosticLog.instance.record(
        'device_capture',
        'live_autostarted_on_link',
        details: <String, Object?>{
          'device': audioDeviceSessions.preferredDevice?.displayName,
        },
      );
    } catch (error) {
      // A failed auto-start must never look like a crash: the user can still
      // press record, and the device keeps syncing regardless.
      ClientDiagnosticLog.instance.record(
        'device_capture',
        'live_autostart_failed',
        level: 'warning',
        details: <String, Object?>{'error': error.toString()},
      );
    } finally {
      // The flag guards the window until the recorder reports isRecording, and
      // that window is now closed. Leaving it set latched auto-start off for
      // the rest of the process: every later reconnect returned here and did
      // nothing, so a device that dropped once never resumed on its own again.
      _autoStartingLiveCapture = false;
    }
  }

  Future<void> _resumeMobileCaptureIfRequested() async {
    if (_resumingMobileCapture) return;
    final ownerAccountId = accountId;
    if (ownerAccountId == null ||
        !authenticated ||
        _memoketHardwareProbeActive ||
        isRecording ||
        _stoppingRecording ||
        _startingRecording) {
      return;
    }
    final mode = _preferences?.getString(
      _mobileCaptureIntentKey(ownerAccountId),
    );
    if (mode == null) return;
    if (!_recordingSchedule.allows(DateTime.now())) {
      warning = strings.controllerScheduleWaiting;
      _armRecordingSchedule();
      notifyListeners();
      return;
    }
    _resumingMobileCapture = true;
    try {
      if (mode == 'bluetooth' && !hasPreferredBluetoothDevice) {
        warning = strings.controllerBluetoothNotConfigured;
        notifyListeners();
        return;
      }
      if (mode == 'microphone' &&
          recorder is MobileRecallRecorder &&
          !await (recorder as MobileRecallRecorder).hasAttachedUi()) {
        // The system started this process on its own (reboot or a sticky
        // restart) and denies microphone access to a process with no UI.
        // Keep the durable intent and resume when the app is opened, rather
        // than starting a capture that would record silence.
        warning = strings.controllerMicrophoneNeedsOpen;
        notifyListeners();
        return;
      }
      await startRecording(
        microphone: mode == 'microphone',
        systemAudio: false,
        bluetooth: mode == 'bluetooth',
      );
      notice = strings.controllerBackgroundRecovered;
      if (recorder is MobileRecallRecorder) {
        _handleDeviceTransportState(
          (recorder as MobileRecallRecorder).devices.state,
        );
      }
    } catch (exception) {
      warning = strings.controllerRecoveryWaiting('$exception');
      notifyListeners();
    } finally {
      _resumingMobileCapture = false;
    }
  }

  void _handleDeviceControlEvent(DeviceControlEvent event) {
    switch (event.type) {
      case DeviceControlEventType.startRecording:
        ClientDiagnosticLog.instance.record(
          'device_capture',
          'hardware_start_requested',
          details: <String, Object?>{
            'isRecording': isRecording,
            'starting': _startingRecording,
            'stopping': _stoppingRecording,
          },
        );
        if (!isRecording &&
            !_startingRecording &&
            !_stoppingRecording &&
            !_memoketHardwareProbeActive &&
            authenticated) {
          unawaited(_startFromDeviceControl());
        }
      case DeviceControlEventType.stopRecording:
      case DeviceControlEventType.standby:
      case DeviceControlEventType.powerOff:
        if (isRecording && !_memoketHardwareProbeActive) {
          ClientDiagnosticLog.instance.record(
            'device_capture',
            'hardware_stop_requested',
            details: <String, Object?>{
              'type': event.type.name,
              'session': _activeSession?.id,
            },
          );
          unawaited(stopRecording());
        }
      case DeviceControlEventType.powerOn:
      case DeviceControlEventType.wake:
        unawaited(audioDeviceSessions.connectPreferred());
      case DeviceControlEventType.battery:
        final level = event.payload['level'];
        if (level is int && level >= 0) {
          preferredDeviceBatteryLevel = level.clamp(0, 100);
          notifyListeners();
        }
      case DeviceControlEventType.singlePress:
      case DeviceControlEventType.doublePress:
      case DeviceControlEventType.longPress:
      case DeviceControlEventType.buttonRelease:
      case DeviceControlEventType.custom:
        break;
    }
  }

  void _handleDeviceTransportState(DeviceTransportState state) {
    final previous = _lastHandledDeviceTransportState;
    _lastHandledDeviceTransportState = state;
    // A radio that keeps failing re-announces the state it is already in. The
    // event is still handled — the side effects below are what keep a dropped
    // link tidy — but recording "faulted -> faulted" over and over only pushes
    // the entries that explain a problem out of the diagnostic ring.
    if (previous != state) {
      ClientDiagnosticLog.instance.record(
        'device_transport',
        'state_changed',
        level: state == DeviceTransportState.faulted ? 'warning' : 'info',
        details: <String, Object?>{
          'state': state.name,
          'previous': previous?.name,
          'device': audioDeviceSessions.preferredDevice?.displayName,
          'type': audioDeviceSessions.preferredDevice?.metadata['type'],
        },
      );
    }
    if (state == DeviceTransportState.disconnected ||
        state == DeviceTransportState.faulted) {
      // Keep the last percentage across a brief radio drop. The record sheet
      // only shows it while connected, and a reconnect will refresh it.
      deviceStorageSync.onDeviceUnlinked();
    } else if (state == DeviceTransportState.connectedStandby) {
      // A live stop also lands here. Sweeping then writes list/delete on the
      // same control characteristic the Gem just used for stop, and the
      // follow-up start notify reopened a take the user did not start.
      final becameLinked =
          previous == null ||
          previous == DeviceTransportState.disconnected ||
          previous == DeviceTransportState.connecting ||
          previous == DeviceTransportState.faulted ||
          previous == DeviceTransportState.unknown;
      if (becameLinked && !_memoketHardwareProbeActive) {
        // §9: after each (re)connect, pull anything the device recorded
        // offline, then keep sweeping while it stays linked so later
        // recordings arrive on their own — with or without the app open.
        deviceStorageSync.onDeviceLinked();
        // Show what the device is holding as soon as it links, so the amount
        // is known before the user decides to sync.
        unawaited(refreshDeviceStoragePending());
        unawaited(_startLiveCaptureOnLink());
      }
    }
    final connected =
        state == DeviceTransportState.connectedStandby ||
        state == DeviceTransportState.recording;
    if (!isRecording) {
      if (_supportsDurableMobileResume &&
          connected &&
          !_stoppingRecording &&
          !_startingRecording) {
        unawaited(_resumeMobileCaptureIfRequested());
      }
      return;
    }
    if (!isMobileCapturePlatform) {
      if ((state == DeviceTransportState.disconnected ||
              state == DeviceTransportState.faulted) &&
          capability?.sourceKind == 'wearable') {
        warning = strings.controllerBluetoothDisconnected;
        notifyListeners();
      }
      return;
    }
    final activeKind = capability?.sourceKind;
    if ((state == DeviceTransportState.disconnected ||
            state == DeviceTransportState.faulted) &&
        activeKind == 'wearable') {
      if (!shouldFailoverWearableToPhoneMicrophone) {
        ClientDiagnosticLog.instance.record(
          'device_capture',
          'wearable_link_dropped_kept_take',
          details: <String, Object?>{
            'device': audioDeviceSessions.preferredDevice?.displayName,
            'type': audioDeviceSessions.preferredDevice?.metadata['type'],
          },
        );
      } else {
        unawaited(_restartMobileCapture(useBluetooth: false));
      }
    } else if (connected &&
        preferBluetoothCapture &&
        activeKind == 'microphone') {
      unawaited(_restartMobileCapture(useBluetooth: true));
    }
  }

  /// Keeps a stalled wearable take honest.
  ///
  /// Holding the take is right while the device is still recording to its own
  /// flash: the audio arrives later as a file. It is wrong when nothing arrives
  /// at all — the session then stays open for as long as the user believes it
  /// is recording, and everything said in that time is simply gone. So the
  /// stall is now said out loud immediately, and if no audio has reached
  /// storage by the end of the grace period the take is restarted (once), then
  /// moved to the phone microphone if the user permits it.
  void _watchWearableStall() {
    _wearableStallTimer?.cancel();
    final capturedAtStall = _capturedAudioMs;
    warning = strings.controllerWearableAudioStalled;
    notifyListeners();
    _wearableStallTimer = Timer(_wearableStallGrace, () async {
      _wearableStallTimer = null;
      if (!isRecording || _switchingMobileSource || _stoppingRecording) return;
      if (_capturedAudioMs > capturedAtStall) {
        // Audio came back on its own; nothing was lost and nothing to say.
        _wearableStallRestarted = false;
        if (warning == strings.controllerWearableAudioStalled) warning = null;
        notifyListeners();
        return;
      }
      final canUseWearable = !_wearableStallRestarted;
      if (!canUseWearable && !shouldFailoverWearableToPhoneMicrophone) {
        // The device is unreachable and the user has asked to keep recordings
        // on the wearable only. Nothing more can be done than to be honest.
        warning = strings.controllerWearableAudioLost;
        ClientDiagnosticLog.instance.record(
          'device_capture',
          'wearable_stall_unrecovered',
          level: 'warn',
          details: <String, Object?>{
            'device': audioDeviceSessions.preferredDevice?.displayName,
            'silentSeconds': _wearableStallGrace.inSeconds * 2,
          },
        );
        notifyListeners();
        return;
      }
      _wearableStallRestarted = true;
      ClientDiagnosticLog.instance.record(
        'device_capture',
        'wearable_stall_recovering',
        level: 'warn',
        details: <String, Object?>{
          'device': audioDeviceSessions.preferredDevice?.displayName,
          'usingBluetooth': canUseWearable,
        },
      );
      await _restartMobileCapture(useBluetooth: canUseWearable);
      // A restarted wearable take that stays silent has to be caught too.
      if (canUseWearable && isRecording) _watchWearableStall();
    });
  }

  /// Clears what is measured per take. The escalation memory is deliberately
  /// not part of it: a take restarted *because* the wearable went silent must
  /// remember that, or a dead device restarts the same doomed take every grace
  /// period instead of moving capture to the phone.
  void _resetCaptureCoverage({bool forgetEscalation = true}) {
    _wearableStallTimer?.cancel();
    _wearableStallTimer = null;
    if (forgetEscalation) _wearableStallRestarted = false;
    _lastCapturedAudioAt = null;
    _capturedAudioMs = 0;
  }

  /// Reports a finished take that captured far less audio than it ran for.
  ///
  /// A stalled source, a device that stopped handing audio over, a link that
  /// died mid-conversation: all of them end with a session whose transcript
  /// covers a fraction of the time the user was recording. Saying so is the
  /// difference between a short transcript and a silently incomplete one.
  void _reportCaptureCoverage(DateTime? startedAt) {
    final start = startedAt;
    if (start == null) return;
    final elapsedMs = DateTime.now().toUtc().difference(start).inMilliseconds;
    final missing = captureShortfall(
      elapsedMs: elapsedMs,
      capturedMs: _capturedAudioMs,
    );
    if (missing == null) return;
    warning = strings.controllerCaptureIncomplete(missing.inMinutes);
    ClientDiagnosticLog.instance.record(
      'device_capture',
      'capture_coverage_gap',
      level: 'warn',
      details: <String, Object?>{
        'elapsedMs': elapsedMs,
        'capturedMs': _capturedAudioMs,
        'device': audioDeviceSessions.preferredDevice?.displayName,
        'lastAudioAt': _lastCapturedAudioAt?.toIso8601String(),
      },
    );
  }

  Future<void> _restartMobileCapture({required bool useBluetooth}) async {
    if (_switchingMobileSource || !isRecording) return;
    _switchingMobileSource = true;
    try {
      await stopRecording();
      await startRecording(
        microphone: !useBluetooth,
        systemAudio: false,
        bluetooth: useBluetooth,
      );
      notice = useBluetooth
          ? strings.controllerCaptureMovedToBluetooth
          : strings.controllerCaptureMovedToPhone;
      notifyListeners();
    } catch (exception) {
      warning = strings.controllerSourceRecoveryFailed('$exception');
      notifyListeners();
      _scheduleMobileCaptureRecovery(
        useBluetooth: useBluetooth,
        reason: exception.toString(),
      );
    } finally {
      if (_mobileCaptureRecoveryTimer == null) {
        _switchingMobileSource = false;
      }
    }
  }

  Future<void> _recoverInterruptedMobileCapture(
    CapturePipelineInterruption interruption,
  ) async {
    if (_switchingMobileSource || _stoppingRecording || !isRecording) return;
    // A Gem still recording on flash must not be stopped to open a new take
    // just because the live BLE stream stalled for a few seconds.
    if (interruption.sourceKind == 'wearable' &&
        !shouldFailoverWearableToPhoneMicrophone) {
      ClientDiagnosticLog.instance.record(
        'device_capture',
        'wearable_stall_kept_take',
        details: <String, Object?>{
          'reason': interruption.reason,
          'device': audioDeviceSessions.preferredDevice?.displayName,
        },
      );
      _watchWearableStall();
      return;
    }
    final useBluetooth = capability?.sourceKind == 'wearable';
    _switchingMobileSource = true;
    try {
      // Finalize the already-buffered tail before retrying. While switching,
      // stopRecording deliberately preserves both the durable capture intent
      // and the foreground-service hold across the retry delay.
      await stopRecording(interrupted: true);
      _scheduleMobileCaptureRecovery(
        useBluetooth: useBluetooth,
        reason: interruption.reason,
      );
    } catch (exception) {
      _switchingMobileSource = false;
      warning = strings.controllerInterruptedFinalizeFailed('$exception');
      notifyListeners();
    }
  }

  void _scheduleMobileCaptureRecovery({
    required bool useBluetooth,
    required String reason,
  }) {
    _mobileCaptureRecoveryTimer?.cancel();
    final mobile = recorder is MobileRecallRecorder
        ? recorder as MobileRecallRecorder
        : null;
    if (!authenticated || mobile == null || mobile.backgroundPaused) {
      _switchingMobileSource = false;
      return;
    }
    final ownerAccountId = accountId!;
    final intent = _preferences?.getString(
      _mobileCaptureIntentKey(ownerAccountId),
    );
    if (intent == null) {
      _switchingMobileSource = false;
      return;
    }

    var delayMs = _mobileCaptureRecoveryInitialDelay.inMilliseconds;
    for (
      var step = 0;
      step < _mobileCaptureRecoveryAttempts &&
          delayMs < _mobileCaptureRecoveryMaximumDelay.inMilliseconds;
      step += 1
    ) {
      delayMs = (delayMs * 2).clamp(
        _mobileCaptureRecoveryInitialDelay.inMilliseconds,
        _mobileCaptureRecoveryMaximumDelay.inMilliseconds,
      );
    }
    _mobileCaptureRecoveryAttempts += 1;
    final delay = Duration(milliseconds: delayMs);
    warning = strings.controllerCaptureRetrying(reason, delay.inSeconds);
    notifyListeners();
    _mobileCaptureRecoveryTimer = Timer(delay, () async {
      _mobileCaptureRecoveryTimer = null;
      if (!authenticated ||
          accountId != ownerAccountId ||
          mobile.backgroundPaused) {
        _switchingMobileSource = false;
        return;
      }
      try {
        await startRecording(
          microphone: !useBluetooth,
          systemAudio: false,
          bluetooth: useBluetooth,
        );
        _switchingMobileSource = false;
        notice = strings.controllerCaptureRecovered;
        notifyListeners();
      } catch (exception) {
        _scheduleMobileCaptureRecovery(
          useBluetooth: useBluetooth,
          reason: exception.toString(),
        );
      }
    });
  }

  void _cancelMobileCaptureRecovery() {
    _mobileCaptureRecoveryTimer?.cancel();
    _mobileCaptureRecoveryTimer = null;
    _mobileCaptureRecoveryAttempts = 0;
    _switchingMobileSource = false;
  }

  Future<void> _startFromDeviceControl() async {
    try {
      await setPreferBluetoothCapture(true);
      await startRecording(
        microphone: false,
        systemAudio: false,
        bluetooth: true,
      );
    } catch (exception) {
      warning = strings.controllerDeviceRecordFailed('$exception');
      notifyListeners();
    }
  }

  @override
  Future<Map<String, dynamic>> _settings() async {
    if (!authenticated || !online) {
      return Map<String, dynamic>.from(_cachedSettings);
    }
    try {
      final payload = await api.request('GET', '/api/v1/settings') as Map;
      final value = Map<String, dynamic>.from(payload['settings'] as Map);
      await _cacheSettings(value);
      return Map<String, dynamic>.from(_cachedSettings);
    } catch (_) {
      return Map<String, dynamic>.from(_cachedSettings);
    }
  }

  @override
  Future<void> _refreshPending() async {
    final ownerAccountId = accountId;
    if (ownerAccountId == null) {
      pendingAudioBytes = 0;
      needsAttentionCount = 0;
      failedUploadCount = 0;
      processingLedgerStatus = const ProcessingStatusSnapshot();
      accountUsage = null;
      notifyListeners();
      return;
    }
    pendingAudioBytes = await store.pendingBytes(ownerAccountId);
    try {
      final chunks = await store.pending(ownerAccountId, limit: 2000);
      needsAttentionCount = chunks
          .where((chunk) => chunk.state == LocalChunkState.needsAttention)
          .map((chunk) => chunk.sessionId)
          .toSet()
          .length;
      failedUploadCount = chunks
          .where((chunk) => chunk.state == LocalChunkState.failed)
          .map((chunk) => chunk.sessionId)
          .toSet()
          .length;
      final byteCounts = await Future.wait(chunks.map(store.storedBytes));
      var localUploadBytes = 0;
      for (var index = 0; index < chunks.length; index += 1) {
        if (<LocalChunkState>{
          LocalChunkState.ready,
          LocalChunkState.uploading,
          LocalChunkState.failed,
        }.contains(chunks[index].state)) {
          localUploadBytes += byteCounts[index];
        }
      }
      var connected = online;
      var unmetered = true;
      try {
        final network = await currentNetworkState();
        connected = network.connected;
        unmetered = network.unmetered;
      } catch (_) {
        // The status remains conservative when Android cannot classify the
        // active network: upload policy still performs its own authoritative check.
      }
      processingLedgerStatus = ProcessingStatusSnapshot.fromChunks(
        strings: strings,
        chunks: chunks,
        pendingBytes: pendingAudioBytes,
        localUploadBytes: localUploadBytes,
        uploadEta: sync.pump.estimateUploadDuration(localUploadBytes),
        offline: !connected,
        unmeteredOnly:
            (_cachedSettings['uploadOnlyOnUnmetered'] as bool? ?? true) &&
            !sync.pump.meteredUploadOverrideActive,
        networkUnmetered: unmetered,
        deviceIssue: sync.pump.processingIssue,
      );
    } catch (_) {
      // Counts are best-effort UI hints; never block on them.
    }
    notifyListeners();
  }

  /// Re-queues every chunk parked as needsAttention and kicks the pump. Used by
  /// the "retry failed uploads" action so the user can recover a stuck queue.
  Future<void> retryFailedUploads() async {
    final ownerAccountId = accountId;
    if (ownerAccountId == null) return;
    final chunks = await store.pending(ownerAccountId, limit: 500);
    for (final chunk in chunks.where(
      (chunk) => chunk.state == LocalChunkState.needsAttention,
    )) {
      await sync.pump.retry(chunk);
    }
    await _refreshPending();
    unawaited(sync.pump.pump());
  }

  /// Drains only the uploadable audio that is queued at the moment of the
  /// request over the current metered network. The saved Wi-Fi-only preference
  /// remains unchanged, so later recordings continue to wait for Wi-Fi.
  Future<void> uploadQueuedAudioOnMobileDataOnce() async {
    final ownerAccountId = accountId;
    final recordingCount = ownerAccountId == null
        ? 0
        : (await store.pending(ownerAccountId, limit: 2000))
              .where(
                (chunk) => <LocalChunkState>{
                  LocalChunkState.ready,
                  LocalChunkState.uploading,
                  LocalChunkState.failed,
                }.contains(chunk.state),
              )
              .map((chunk) => chunk.sessionId)
              .toSet()
              .length;
    final chunkCount = await sync.pump.uploadQueuedAudioOnMeteredOnce();
    notice = chunkCount == 0
        ? strings.controllerNoQueuedAudio
        : strings.controllerUploadingQueuedAudio(recordingCount);
    await _refreshPending();
    notifyListeners();
  }

  static const int _pendingAudioReviewPartLimit = 2000;

  Future<List<PendingAudioRecording>> loadPendingAudioRecordings() async {
    final ownerAccountId = accountId;
    if (ownerAccountId == null) return const <PendingAudioRecording>[];
    final chunks =
        (await store.pending(
          ownerAccountId,
          limit: _pendingAudioReviewPartLimit,
        )).where(
          (chunk) =>
              chunk.state != LocalChunkState.capturing &&
              chunk.state != LocalChunkState.released,
        );
    final grouped = <String, List<AudioChunk>>{};
    for (final chunk in chunks) {
      grouped.putIfAbsent(chunk.sessionId, () => <AudioChunk>[]).add(chunk);
    }

    final recordings = await Future.wait(
      grouped.entries.map((entry) async {
        final parts = entry.value
          ..sort((a, b) => a.sequence.compareTo(b.sequence));
        final sizes = await Future.wait(parts.map(store.storedBytes));
        final durationMs = parts.fold<int>(
          0,
          (total, chunk) => total + chunk.durationMs,
        );
        return PendingAudioRecording(
          id: entry.key,
          startedAt: parts.first.startedAt,
          duration: Duration(milliseconds: durationMs),
          byteSize: sizes.fold<int>(0, (total, size) => total + size),
          stage: _pendingPlaybackStage(parts),
          parts: parts
              .map(
                (chunk) => PendingAudioPart(
                  id: chunk.id,
                  duration: Duration(milliseconds: chunk.durationMs),
                  mimeType: _audioMimeType(chunk.container),
                ),
              )
              .toList(growable: false),
        );
      }),
    );
    recordings.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return recordings;
  }

  PendingAudioPlaybackStage _pendingPlaybackStage(List<AudioChunk> chunks) {
    if (chunks.any(
      (chunk) =>
          chunk.state == LocalChunkState.needsAttention ||
          chunk.state == LocalChunkState.failed,
    )) {
      return PendingAudioPlaybackStage.needsAttention;
    }
    if (chunks.any((chunk) => chunk.state == LocalChunkState.ready)) {
      return PendingAudioPlaybackStage.onDevice;
    }
    if (chunks.any((chunk) => chunk.state == LocalChunkState.uploading)) {
      return PendingAudioPlaybackStage.uploading;
    }
    if (chunks.any((chunk) => chunk.state == LocalChunkState.uploaded)) {
      return PendingAudioPlaybackStage.serverProcessing;
    }
    return PendingAudioPlaybackStage.finalizing;
  }

  String _audioMimeType(String container) => switch (container.toLowerCase()) {
    'wav' => 'audio/wav',
    'mp3' || 'mpeg' => 'audio/mpeg',
    'm4a' || 'mp4' => 'audio/mp4',
    'aac' || 'adts' => 'audio/aac',
    'webm' => 'audio/webm',
    'ogg' || 'opus' => 'audio/ogg',
    _ => 'application/octet-stream',
  };

  @override
  Future<void> retainImportedAudio({
    required String importId,
    required Uint8List bytes,
    required String contentType,
    required String filename,
    DateTime? capturedAt,
  }) async {
    if (!keepRawAudio) return;
    final owner = accountId;
    if (owner == null) return;
    try {
      await retainedAudio.retain(
        accountId: owner,
        id: 'import-$importId',
        bytes: bytes,
        mimeType: contentType,
        filename: filename,
        capturedAt: capturedAt ?? DateTime.now().toUtc(),
        importId: importId,
      );
      await _refreshRetainedAudioAvailability();
      notifyListeners();
    } catch (error) {
      ClientDiagnosticLog.instance.record(
        'audio',
        'retain_import_failed',
        level: 'warning',
        details: <String, Object?>{
          'importId': importId,
          'error': error.toString(),
        },
      );
    }
  }

  Future<void> _retainProcessedChunk(AudioChunk chunk) async {
    if (!keepRawAudio) return;
    final owner = accountId;
    if (owner == null) return;
    final bytes = await store.readBytes(chunk);
    await retainedAudio.retain(
      accountId: owner,
      id: chunk.id,
      bytes: bytes,
      mimeType: _audioMimeType(chunk.container),
      filename: '${chunk.id}.${chunk.container}',
      capturedAt: chunk.startedAt,
      sessionId: chunk.sessionId,
      sequence: chunk.sequence,
      duration: Duration(milliseconds: chunk.durationMs),
    );
    await _refreshRetainedAudioAvailability();
    notifyListeners();
  }

  @override
  Future<void> applyRawAudioRetention({bool purgeAll = false}) async {
    final owner = accountId;
    if (owner == null) return;
    try {
      if (purgeAll || !keepRawAudio) {
        await retainedAudio.purgeAccount(owner);
      } else {
        await retainedAudio.purgeExpired(
          accountId: owner,
          keep: Duration(days: contextOriginalRetentionDays),
        );
      }
      await _refreshRetainedAudioAvailability();
    } catch (error) {
      ClientDiagnosticLog.instance.record(
        'audio',
        'retain_purge_failed',
        level: 'warning',
        details: <String, Object?>{'error': error.toString()},
      );
    }
  }

  Future<void> _refreshRetainedAudioAvailability() async {
    final owner = accountId;
    momentsWithRetainedAudio.clear();
    if (owner == null || !keepRawAudio) return;
    for (final moment in moments) {
      if (await retainedAudio.hasClips(
        accountId: owner,
        importIds: moment.importIds,
        sessionIds: moment.sessionIds,
      )) {
        momentsWithRetainedAudio.add(moment.key);
      }
    }
  }

  Future<List<PendingAudioPart>> loadMomentAudio(TimelineMoment moment) async {
    final owner = accountId;
    if (owner == null) {
      throw StateError('Sign in to listen to a recording.');
    }
    final clips = await retainedAudio.lookup(
      accountId: owner,
      importIds: moment.importIds,
      sessionIds: moment.sessionIds,
    );
    if (clips.isEmpty) {
      throw StateError('This recording is no longer kept on this device.');
    }
    return [
      for (final clip in clips)
        PendingAudioPart(
          id: clip.id,
          duration: clip.duration,
          mimeType: clip.mimeType,
        ),
    ];
  }

  Future<Uint8List> readRetainedAudioPart(String partId) async {
    final owner = accountId;
    if (owner == null) {
      throw StateError('Sign in to listen to a recording.');
    }
    final match = await retainedAudio.getClip(owner, partId);
    if (match == null) {
      throw StateError('This recording is no longer kept on this device.');
    }
    return retainedAudio.readBytes(match);
  }

  Future<Uint8List> readPendingAudioPart(String partId) async {
    final ownerAccountId = accountId;
    if (ownerAccountId == null) {
      throw StateError('Sign in to review retained audio.');
    }
    final chunks = await store.pending(
      ownerAccountId,
      limit: _pendingAudioReviewPartLimit,
    );
    final matches = chunks.where(
      (chunk) =>
          chunk.id == partId &&
          chunk.state != LocalChunkState.capturing &&
          chunk.state != LocalChunkState.released,
    );
    if (matches.isEmpty) {
      throw StateError(
        'This audio finished processing and is no longer retained locally.',
      );
    }
    return store.readBytes(matches.first);
  }

  /// Opens OS settings so the user can lift battery restrictions that would
  /// otherwise let the system suspend always-on background capture.
  Future<void> openBatterySettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final mobile = recorder;
    if (mobile is! MobileRecallRecorder) return;
    final background = mobile.background;
    if (background is! BatteryOptimizationControl) return;
    final battery = background as BatteryOptimizationControl;
    try {
      if (!await battery.batteryOptimizationExempt()) {
        await battery.requestBatteryOptimizationExemption();
      }
      await _refreshBatteryOptimizationRisk(mobile);
    } catch (error) {
      warning = strings.controllerBatteryOptimizationFailed('$error');
      notifyListeners();
    }
  }

  Future<void> _refreshBatteryOptimizationRisk(
    MobileRecallRecorder mobile,
  ) async {
    final background = mobile.background;
    if (background is! BatteryOptimizationControl) return;
    final battery = background as BatteryOptimizationControl;
    try {
      final exempt = await battery.batteryOptimizationExempt();
      if (exempt && backgroundCaptureAtRisk) {
        backgroundCaptureAtRisk = false;
        notifyListeners();
      }
    } catch (_) {
      // Advisory only. A failed status read must not affect capture or upload.
    }
  }

  /// Called when the app returns to the foreground. Proactively resumes sync and
  /// refreshes data instead of waiting for the periodic timer.
  Future<void> onAppResumed() async {
    unawaited(consumePendingMemoketE2eRequest());
    if (recorder is MobileRecallRecorder) {
      final mobile = recorder as MobileRecallRecorder;
      // Re-arm a runtime the user released from the notification, and retry a
      // microphone capture that could not resume while no UI was attached.
      await mobile.resumeBackgroundRuntime();
      await _refreshBatteryOptimizationRisk(mobile);
      if (_supportsDurableMobileResume) {
        unawaited(_resumeMobileCaptureIfRequested());
      }
    }
    if (!authenticated) return;
    unawaited(sync.pump.pump());
    await _refreshPending();
    await refreshAll(silent: true);
    // Pull anything the wearable recorded while the app was backgrounded.
    unawaited(syncDeviceStorage());
  }

  /// Releases every background hold after the user tapped Stop on the
  /// notification: capture ends, the wearable is unlinked, and the host stops.
  Future<void> _releaseBackgroundRuntime(MobileRecallRecorder mobile) async {
    _cancelMobileCaptureRecovery();
    if (isRecording) await stopRecording();
    await mobile.pauseBackgroundRuntime();
    notice = strings.controllerBackgroundPaused;
    notifyListeners();
  }

  /// How often an open, authenticated app re-reads server-side results.
  ///
  /// A recording can run for hours, and its transcript, live conversation
  /// insight and memories all appear while it is still going. Without a
  /// foreground poll the screen would only change when the user pulled to
  /// refresh or returned to the app, which is exactly the case this exists for.
  static const Duration _foregroundRefreshInterval = Duration(seconds: 60);
  Timer? _foregroundRefreshTimer;
  bool _refreshing = false;

  void _startForegroundRefresh() {
    if (_foregroundRefreshTimer != null || !authenticated) return;
    _foregroundRefreshTimer = Timer.periodic(
      _foregroundRefreshInterval,
      (_) => unawaited(refreshAll(silent: true)),
    );
  }

  void _stopForegroundRefresh() {
    _foregroundRefreshTimer?.cancel();
    _foregroundRefreshTimer = null;
  }

  /// Stops foreground polling when the app leaves the screen. Capture, upload
  /// and device sync are owned by the background runtime and keep running.
  void onAppPaused() => _stopForegroundRefresh();

  @override
  Future<void> refreshAll({bool silent = false}) async {
    if (!authenticated) {
      _stopForegroundRefresh();
      return;
    }
    _startForegroundRefresh();
    // Eight requests go out per refresh. On a slow or distant server one can
    // outlast the interval, and a periodic timer would then stack refreshes
    // until they starve everything else the app is doing.
    if (_refreshing) return;
    _refreshing = true;
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    try {
      // Each section is fetched independently on purpose. These used to share a
      // single Future.wait, so one endpoint failing threw away every
      // response and the whole app came up empty — a day of recordings could
      // be perfectly safe on the server and still show as nothing at all.
      //
      // What you have should never depend on what you cannot have: if writing up
      // memories is broken, the transcripts are still there and still worth
      // showing.
      final failures = <String>[];
      Future<Map<String, dynamic>?> section(String path) async {
        try {
          return Map<String, dynamic>.from(
            await api.request('GET', path) as Map,
          );
        } catch (exception) {
          failures.add(path);
          return null;
        }
      }

      final results = await Future.wait<Map<String, dynamic>?>(
        <Future<Map<String, dynamic>?>>[
          section('/api/v1/recordings'),
          section('/api/v1/memories?archived=all&limit=200'),
          section('/api/v1/mini-memories?limit=200'),
          section('/api/v1/speakers'),
          section('/api/v1/devices'),
          // Each timeline moment already carries its conversation, so the
          // conversation list is no longer fetched alongside it.
          section(_momentPath(_momentPageCursors[momentPage])),
          section('/api/v1/daily-summaries?limit=100'),
          section('/api/v1/processing-status'),
          // The account's role, so admin granted or revoked by the operator
          // shows up without signing in again.
          section('/api/v1/auth/me'),
        ],
      );
      List<Map<String, dynamic>> rows(int index, String key) =>
          ((results[index]?[key] as List?) ?? <dynamic>[])
              .cast<Map>()
              .map(Map<String, dynamic>.from)
              .toList();
      // A section that failed keeps whatever it had rather than being blanked.
      if (results[0] != null) {
        recordings = rows(0, 'items').map(RecordingSession.fromJson).toList();
      }
      if (results[1] != null) {
        memories = rows(1, 'items').map(RecallMemory.fromJson).toList();
      }
      if (results[2] != null) {
        miniMemories = rows(2, 'items').map(MiniMemory.fromJson).toList();
      }
      if (results[3] != null) {
        speakers = rows(3, 'speakers').map(RecallSpeaker.fromJson).toList();
      }
      if (results[4] != null) devices = rows(4, 'devices');
      if (results[5] != null) {
        moments = rows(5, 'moments').map(TimelineMoment.fromJson).toList();
        _momentNextCursor = results[5]?['nextCursor']?.toString();
        await _refreshRetainedAudioAvailability();
      }
      if (results[6] != null) dailySummaries = rows(6, 'items');
      final processing = results[7];
      if (processing != null) {
        processingIssues = rows(7, 'issues');
        processingSummary = processing['summary']?.toString() ?? '';
        audioStillOnDevice =
            ((processing['audio'] as Map?)?['stillOnYourDevice'] as num?)
                ?.toInt() ??
            0;
      }
      final me = results[8]?['user'];
      if (me is Map) _applyRole(me['role']);
      unawaited(refreshAccountUsage(silent: true));
      cachedData = failures.isNotEmpty;
      // Only worth interrupting for when nothing at all came back. A partial
      // refresh has already shown what it could, and the status card explains
      // anything genuinely wrong far better than a failed request URL would.
      error = (!silent && failures.length == results.length)
          ? strings.controllerRefreshFailed
          : null;
    } catch (exception) {
      cachedData = true;
      error = silent ? null : exception.toString();
    } finally {
      _refreshing = false;
      loading = false;
      notifyListeners();
    }
  }

  /// Moves one page further back in time. The cursor names the oldest moment
  /// already shown, so a page that arrives while reading does not open a gap
  /// or repeat what is on screen.
  Future<void> showOlderMoments() =>
      _switchMomentPage(momentPage + 1, _momentNextCursor);

  /// Returns the timeline to its newest page.
  ///
  /// Called whenever the moments list is opened. Someone who left the list
  /// three pages into last week and comes back to it is looking for what has
  /// happened since, not for the page they stopped reading on — and a list
  /// that silently opens in the middle of the history reads as a list that
  /// has lost today's recordings.
  Future<void> showNewestMoments() async {
    if (momentPage == 0 || isPagingMoments) return;
    _momentPageCursors
      ..clear()
      ..add(null);
    await _switchMomentPage(0, null);
  }

  /// Moves one page back towards today.
  Future<void> showNewerMoments() => _switchMomentPage(
    momentPage - 1,
    momentPage - 1 >= 0 ? _momentPageCursors[momentPage - 1] : null,
  );

  Future<void> _switchMomentPage(int page, String? cursor) async {
    if (page < 0 || isPagingMoments) return;
    if (page > momentPage && cursor == null) return;
    isPagingMoments = true;
    notifyListeners();
    try {
      final payload = Map<String, dynamic>.from(
        await api.request('GET', _momentPath(cursor)) as Map,
      );
      moments = ((payload['moments'] as List?) ?? <dynamic>[])
          .cast<Map>()
          .map((row) => TimelineMoment.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      await _refreshRetainedAudioAvailability();
      if (page < _momentPageCursors.length) {
        _momentPageCursors[page] = cursor;
      } else {
        _momentPageCursors.add(cursor);
      }
      momentPage = page;
      _momentNextCursor = payload['nextCursor']?.toString();
    } catch (exception) {
      // Reaching further back is a convenience; losing what is already on
      // screen to fetch it would be a poor trade.
      warning = strings.controllerTimelineLoadFailed;
    } finally {
      isPagingMoments = false;
      notifyListeners();
    }
  }

  /// Fetches everything said in one moment, the first time it is opened.
  Future<void> openMomentTranscript(TimelineMoment moment) async {
    final id = moment.id;
    if (id == null) return;
    if (momentTranscripts.containsKey(id) ||
        loadingMomentTranscripts.contains(id)) {
      return;
    }
    if (moment.segments.length >= moment.segmentCount) return;
    loadingMomentTranscripts.add(id);
    notifyListeners();
    try {
      final payload = Map<String, dynamic>.from(
        await api.request('GET', '/api/v1/conversations/$id/segments') as Map,
      );
      momentTranscripts[id] = ((payload['segments'] as List?) ?? <dynamic>[])
          .cast<Map>()
          .map(
            (row) => TranscriptSegment.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList();
    } catch (exception) {
      // The preview stays on screen; only the rest is missing.
      warning = strings.controllerMomentLoadFailed;
    } finally {
      loadingMomentTranscripts.remove(id);
      notifyListeners();
    }
  }

  /// Asks for one moment to be written up again.
  ///
  /// The transcript is never part of this: what gets rebuilt is the title,
  /// summary and memory the model derived from it.
  Future<void> reprocessMoment(String conversationId) async {
    if (reprocessingMomentId != null) return;
    reprocessingMomentId = conversationId;
    notifyListeners();
    try {
      await api.request(
        'POST',
        '/api/v1/conversations/$conversationId/reprocess',
      );
      momentTranscripts.remove(conversationId);
      notice = strings.controllerRewriteQueued;
      await refreshAll(silent: true);
    } catch (exception) {
      warning = _describeReprocessFailure(exception);
    } finally {
      reprocessingMomentId = null;
      notifyListeners();
    }
  }

  /// What went wrong, in the reader's terms. Nobody pressing this button is
  /// looking at a server, so the message never quotes one.
  String _describeReprocessFailure(Object exception) {
    final detail = exception.toString();
    if (detail.contains('AI_NOT_CONFIGURED')) {
      return strings.controllerReprocessAiUnavailable;
    }
    if (detail.contains('CONVERSATION_OPEN')) {
      return strings.controllerReprocessStillRecording;
    }
    return strings.controllerReprocessFailed;
  }

  @override
  Future<void> refreshAccountUsage({bool silent = false}) async {
    if (api.token == null) return;
    if (!silent) {
      accountUsageLoading = true;
      notifyListeners();
    }
    try {
      accountUsage = AccountUsageSnapshot.fromJson(
        await api.fetchAccountUsage(),
      );
    } catch (_) {
      if (!silent) accountUsage = null;
    } finally {
      accountUsageLoading = false;
      notifyListeners();
    }
  }

  Future<void> importAudio(
    List<int> bytes,
    String filename,
    String contentType,
  ) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final contentHash = sha256.convert(bytes).toString();
      final importId = _uuid.v5(
        Namespace.url.value,
        '$backendUrl:${username ?? ''}:$contentHash:${bytes.length}',
      );
      ClientDiagnosticLog.instance.record(
        'file_import',
        'import_started',
        details: <String, Object?>{
          'importId': importId,
          'bytes': bytes.length,
          'mime': contentType,
          'filename': filename,
          'source': 'file',
        },
      );
      final payload = Uint8List.fromList(bytes);
      await api.importAudio(
        importId: importId,
        bytes: payload,
        filename: filename,
        contentType: contentType,
      );
      await retainImportedAudio(
        importId: importId,
        bytes: payload,
        contentType: contentType,
        filename: filename,
      );
      ClientDiagnosticLog.instance.record(
        'file_import',
        'import_accepted',
        details: <String, Object?>{'importId': importId, 'bytes': bytes.length},
      );
      notice = strings.controllerImportQueued;
    } catch (exception) {
      ClientDiagnosticLog.instance.record(
        'file_import',
        'import_failed',
        level: 'error',
        details: <String, Object?>{'error': exception.toString()},
      );
      error = exception.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Aborts an in-flight device-storage drain so a live capture can take over
  /// the wearable's BLE channel. Returns once the connector has stopped routing
  /// stored audio (so a subsequent live subscription can never be cross-fed).
  /// Safe to call when nothing is syncing.

  void selectPage(RecallPage value) {
    page = value;
    notifyListeners();
  }

  /// Opens Settings on [section].
  void openSettings(SettingsSection section) {
    settingsSection = section;
    page = RecallPage.settings;
    notifyListeners();
  }

  void selectSettingsSection(SettingsSection? section) {
    if (settingsSection == section) return;
    settingsSection = section;
    notifyListeners();
  }

  /// Opens the Admin page on [area].
  void selectAdminArea(AdminArea area) {
    adminArea = area;
    page = RecallPage.admin;
    notifyListeners();
  }

  /// Asks for Admin › Providers once the next account signs in, if that
  /// account is the admin. Set when this app has just installed the server.
  void openProvidersAfterSignIn() => _openProvidersAfterSignIn = true;

  /// Takes the role of an account that just signed in or registered. The first
  /// account on a server this app just installed is its admin, and the
  /// services that server transcribes and writes with are still unset, so it
  /// lands on Admin › Providers. The request lasts for one sign-in only.
  @visibleForTesting
  void adoptSignedInRole(Object? role) {
    isAdmin = role == 'admin';
    if (_openProvidersAfterSignIn && isAdmin) {
      adminArea = AdminArea.providers;
      page = RecallPage.admin;
    }
    _openProvidersAfterSignIn = false;
  }

  /// The server said this account is no longer an admin (revoked while the
  /// page was open). The flag only decides what the app shows; the server has
  /// already refused the request.
  void adminAccessRevoked() {
    if (!isAdmin) return;
    _applyRole('user');
    notifyListeners();
  }

  /// Follows the role the server reported. Leaving the Admin page when admin
  /// is gone keeps the app from showing a page every request would refuse.
  void _applyRole(Object? role) {
    final admin = role == 'admin';
    if (admin == isAdmin) return;
    isAdmin = admin;
    unawaited(_preferences?.setBool('isAdmin', admin));
    if (!admin && page == RecallPage.admin) page = RecallPage.settings;
  }

  /// Moves Library to one of its lists, selecting the page if it is not the
  /// one on screen. One call so a caller cannot set the tab and forget the page.
  void selectLibraryTab(LibraryTab tab) {
    libraryTab = tab;
    page = RecallPage.library;
    notifyListeners();
  }

  Future<void> _disposeExternalDeviceRuntime() async {
    await audioDeviceSessions.dispose();
    await audioDeviceRegistry.disposeAll();
  }

  @override
  void dispose() {
    festive.dispose();
    appUpdater.dispose();
    _stopForegroundRefresh();
    _cancelMobileCaptureRecovery();
    _recordingScheduleTimer?.cancel();
    _noticeTimer?.cancel();
    _chunkSubscription?.cancel();
    _partialSubscription?.cancel();
    _warningSubscription?.cancel();
    _levelSubscription?.cancel();
    _networkSubscription?.cancel();
    _deviceStateSubscription?.cancel();
    _deviceControlSubscription?.cancel();
    _backgroundSubscription?.cancel();
    _mobileInterruptionSubscription?.cancel();
    _syncProgressSub?.cancel();
    _appliance?.dispose();
    deviceStorageSync.dispose();
    sync.close();
    disposeRecordingContext();
    disposeCloud();
    disposeSignIn();
    recorder.dispose();
    if (recorder is! MobileRecallRecorder) {
      unawaited(_disposeExternalDeviceRuntime());
    }
    super.dispose();
  }
}
