// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_l10n.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppL10nEn extends AppL10n {
  AppL10nEn([String locale = 'en']) : super(locale);

  @override
  String get appLoading => 'Loading NeoRecall';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsLanguageDescription =>
      'The language NeoRecall uses for the app and for the memories, summaries, and answers it writes. Recordings are still transcribed in whatever language was spoken.';

  @override
  String get settingsLanguageLabel => 'App and memory language';

  @override
  String settingsLanguageFailed(String error) {
    return 'Could not change the language: $error';
  }

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionSave => 'Save';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsDescription =>
      'Capture behaviour, memory, and account security in one place.';

  @override
  String get settingsSaved => 'Settings saved.';

  @override
  String settingsVocabularyTooMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $count terms to save.',
      one: 'Remove 1 term to save.',
    );
    return '$_temp0';
  }

  @override
  String settingsVocabularyTermTooLong(int maximum) {
    return 'Each term must be $maximum characters or fewer.';
  }

  @override
  String get settingsShortenRetentionTitle =>
      'Shorten original-file retention?';

  @override
  String settingsShortenRetentionBody(int days) {
    return 'Original photos, documents, and raw audio older than $days days will be permanently deleted during the next cleanup. Transcripts and AI descriptions remain.';
  }

  @override
  String get settingsShortenRetentionConfirm => 'Shorten retention';

  @override
  String settingsUploadPolicyFailed(String error) {
    return 'Could not update upload policy: $error';
  }

  @override
  String get settingsStopRawAudioTitle => 'Stop keeping raw audio?';

  @override
  String get settingsStopRawAudioBody =>
      'Recordings already on this device will be deleted now. Transcripts, titles, and memories stay.';

  @override
  String get settingsStopRawAudioConfirm => 'Delete raw audio';

  @override
  String settingsRawAudioFailed(String error) {
    return 'Could not update raw audio storage: $error';
  }

  @override
  String get settingsDevicesTitle => 'Signed-in devices';

  @override
  String get settingsDevicesDescription =>
      'Review access or revoke an old client. Set up, connect, and control capture hardware from Record.';

  @override
  String get settingsOpenRecord => 'Open Record';

  @override
  String get settingsSectionGeneral => 'GENERAL';

  @override
  String get settingsTimeLocaleTitle => 'Time and locale';

  @override
  String get settingsTimeLocaleDescription =>
      'Used to place recordings and generated memories on your local timeline.';

  @override
  String get settingsTimezoneLabel => 'IANA timezone';

  @override
  String get settingsSectionAlwaysOn => 'ALWAYS-ON CAPTURE';

  @override
  String get settingsUnmeteredTitle =>
      'Upload only on Wi-Fi / unmetered networks';

  @override
  String get settingsUnmeteredDescription =>
      'On by default. Recording continues to private app storage while offline or on mobile data, then uploads when an unmetered connection is available.';

  @override
  String get settingsScheduleTitle => 'Daily recording window';

  @override
  String get settingsScheduleDescription =>
      'Uses this device’s local time. Off means 24/7; overnight windows such as 22:00–06:00 are supported.';

  @override
  String settingsScheduleStart(String time) {
    return 'Start $time';
  }

  @override
  String settingsScheduleStop(String time) {
    return 'Stop $time';
  }

  @override
  String get settingsScheduleFootnote =>
      'At the end time, the current chunk is finalized to on-device storage. Android may require opening NeoRecall before the phone microphone can restart at the next start time.';

  @override
  String get settingsSilenceTitle => 'Silence handling';

  @override
  String get settingsSilenceDescription =>
      'Server-side voice activity detection marks silent chunks. The phone keeps its copy until a terminal receipt proves processing completed and server audio was deleted.';

  @override
  String get settingsSectionRecording => 'RECORDING';

  @override
  String settingsChunkDuration(int seconds) {
    return 'Chunk duration: $seconds seconds';
  }

  @override
  String settingsChunkOverlap(String seconds) {
    return 'Boundary overlap: $seconds seconds';
  }

  @override
  String get settingsSectionTranscription => 'TRANSCRIPTION';

  @override
  String get settingsVocabularyLabel => 'Words and phrases to recognize';

  @override
  String get settingsVocabularyHint =>
      'NeoRecall\nProduct or company name\nTechnical term';

  @override
  String get settingsVocabularyHelper =>
      'One entry per line. Duplicates are ignored.';

  @override
  String get settingsVocabularyCorrectionTitle =>
      'Correct close transcription misspellings';

  @override
  String settingsVocabularyCorrectionDescription(Object minimum) {
    return 'For providers without native vocabulary matching, only unambiguous single words of $minimum+ characters are corrected.';
  }

  @override
  String get settingsSpeakerVocabularyTitle =>
      'Added automatically from named speakers';

  @override
  String get settingsSectionRecordingContext => 'RECORDING CONTEXT';

  @override
  String get settingsKeepRawAudioTitle => 'Keep raw audio on this device';

  @override
  String get settingsKeepRawAudioDescription =>
      'On by default. Listen from Moments. The server still deletes its copy after transcription; only this phone keeps the file, and only until the retention period below.';

  @override
  String settingsRetentionTitle(int days) {
    return 'Keep original photos, documents, and raw audio for $days days';
  }

  @override
  String get settingsRetentionDescription =>
      'After this period NeoRecall deletes the original bytes but keeps transcripts, extracted text, image descriptions, and source links.';

  @override
  String settingsRetentionDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get settingsRetentionOneYear => '1 year';

  @override
  String get settingsRetentionWarning =>
      'Shortening retention can permanently delete existing originals on the next server cleanup.';

  @override
  String get settingsSectionMemory => 'MEMORY';

  @override
  String get settingsConsolidationTitle => 'Consolidation interval';

  @override
  String get settingsConsolidationImmediate =>
      'As soon as there is enough material';

  @override
  String settingsConsolidationWait(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Wait at least $hours hours between write-ups',
      one: 'Wait at least 1 hour between write-ups',
    );
    return '$_temp0';
  }

  @override
  String get settingsConsolidationSliderImmediate => 'Immediate';

  @override
  String settingsConsolidationSliderHours(int hours) {
    return '${hours}h';
  }

  @override
  String get settingsConsolidationFloorNone =>
      'Memories are written when enough has been said, without waiting for a conversation to end.';

  @override
  String settingsConsolidationFloor(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other:
          'This server will not write up more often than every $hours hours.',
      one: 'This server will not write up more often than every hour.',
    );
    return '$_temp0';
  }

  @override
  String settingsInstructionsTooLong(int count, int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Shorten $count instructions to $limit characters to save.',
      one: 'Shorten 1 instruction to $limit characters to save.',
    );
    return '$_temp0';
  }

  @override
  String settingsInstructionsLimit(int limit) {
    return 'At most $limit characters.';
  }

  @override
  String get settingsInstructionsIntro =>
      'These are sent with every request in their area. They shape tone, length, language, and what matters to you — they cannot change what the model is allowed to read, and evidence still comes only from your own recordings.';

  @override
  String get settingsSectionEverywhere => 'EVERYWHERE';

  @override
  String get settingsInstructionsGlobalLabel => 'Global instructions';

  @override
  String get settingsInstructionsGlobalHint =>
      'Write in German.\nUse 24-hour times.';

  @override
  String get settingsInstructionsGlobalHelper =>
      'Applied to memories, summaries, and answers alike.';

  @override
  String get settingsSectionMemories => 'MEMORIES';

  @override
  String get settingsInstructionsMemoriesLabel => 'When writing memories';

  @override
  String get settingsSectionSummaries => 'SUMMARIES';

  @override
  String get settingsInstructionsSummariesLabel => 'When writing summaries';

  @override
  String get settingsSectionAsk => 'ASK';

  @override
  String get settingsInstructionsAskLabel => 'When answering questions';

  @override
  String get settingsSectionSpeakers => 'SPEAKERS';

  @override
  String get settingsDiarizationTitle => 'Speaker diarization';

  @override
  String get settingsDiarizationDescription =>
      'Separate overlapping speakers during transcription.';

  @override
  String get settingsRecurringSpeakerTitle => 'Recurring speaker matching';

  @override
  String get settingsRecurringSpeakerDescription =>
      'Match known voiceprints across recordings.';

  @override
  String get settingsInstructionsMemoriesHint =>
      'Always name who was there.\nKeep decisions and promises separate from small talk.';

  @override
  String get settingsInstructionsMemoriesHelper =>
      'Used while an occasion is written up into a memory card, and when memories are rewritten or merged.';

  @override
  String get settingsInstructionsSummariesHint =>
      'Five lines at most.\nLead with what changed.';

  @override
  String get settingsInstructionsSummariesHelper =>
      'Used for the daily summary and for the running summary of a conversation while it is still being recorded.';

  @override
  String get settingsInstructionsAskHint =>
      'Answer in two sentences, then stop.';

  @override
  String get settingsInstructionsAskHelper =>
      'Used for every answer on the Ask tab.';

  @override
  String get settingsSpeakerIdentityUnavailable =>
      'Your server cannot tell voices apart right now, so new recordings will not be split by speaker. Running setup on the server installs what it needs. Names you have already given a speaker are kept.';

  @override
  String get settingsDeferredSpeakerTitle =>
      'Review speakers when a conversation ends';

  @override
  String get settingsDeferredSpeakerDescription =>
      'Look again at who spoke once the whole conversation can be heard, so one person is not listed several times. Speaker labels may change shortly after a recording finishes.';

  @override
  String get settingsNavGeneral => 'General';

  @override
  String get settingsNavGeneralDescription => 'Time and locale';

  @override
  String get settingsNavSecurity => 'Security';

  @override
  String get settingsNavSecurityDescription => 'Passwords and 2FA';

  @override
  String get settingsNavUsage => 'Usage';

  @override
  String get settingsNavUsageDescription => 'AI and transcription limits';

  @override
  String get usageSectionEyebrow => 'Usage & limits';

  @override
  String get usageSectionTitle => 'How much this account has used';

  @override
  String get usageSectionDescription =>
      'These are rolling 4-hour and 7-day allowances. Usage drops on its own as older work ages out. Recording keeps going if a limit is reached; the original audio stays available until it can be written up.';

  @override
  String get usageAiTitle => 'Language-model use';

  @override
  String get usageTranscriptionTitle => 'Transcription';

  @override
  String get usageWindowFourHour => 'Last 4 hours';

  @override
  String get usageWindowWeekly => 'Last 7 days';

  @override
  String get usageUnlimited => 'Unlimited';

  @override
  String get usageCustomBadge => 'Custom';

  @override
  String usageUsedOfLimit(String used, String limit) {
    return '$used of $limit';
  }

  @override
  String usageNextDrop(String when) {
    return 'Next drop $when';
  }

  @override
  String get usageUnavailable => 'Usage could not be loaded just now.';

  @override
  String get usageAskLimited =>
      'You have reached the language-model allowance for now. Try again later.';

  @override
  String get settingsNavRecording => 'Recording';

  @override
  String get settingsNavRecordingDescription => 'Schedule, network, chunks';

  @override
  String get settingsNavMemory => 'Memory';

  @override
  String get settingsNavMemoryDescription => 'Consolidation timing';

  @override
  String get settingsNavInstructions => 'Instructions';

  @override
  String get settingsNavInstructionsDescription =>
      'How the model writes for you';

  @override
  String get settingsNavSpeakers => 'Speakers';

  @override
  String get settingsNavSpeakersDescription => 'Diarization and matching';

  @override
  String get settingsNavWatch => 'Watch';

  @override
  String get settingsNavWatchDescription => 'Wear OS setup and digest';

  @override
  String get settingsNavDevices => 'Account devices';

  @override
  String get settingsNavDevicesDescription => 'Sessions and access';

  @override
  String get settingsNavIntegrations => 'Integrations';

  @override
  String get settingsNavIntegrationsDescription => 'NeoAgent and MCP';

  @override
  String get settingsNavAreaLabel => 'Settings area';

  @override
  String get settingsNavAreasHeading => 'Settings areas';

  @override
  String get navRecord => 'Record';

  @override
  String get navSources => 'Sources';

  @override
  String get navMoments => 'Moments';

  @override
  String get navMemories => 'Memories';

  @override
  String get navHighlights => 'Highlights';

  @override
  String get navSpeakers => 'Speakers';

  @override
  String get navAsk => 'Ask';

  @override
  String get navSettings => 'Settings';

  @override
  String get navCapture => 'Capture';

  @override
  String get navLibrary => 'Library';

  @override
  String get shellAccountFallback => 'Account';

  @override
  String get shellControlSurface => 'CONTROL SURFACE';

  @override
  String get shellSignOut => 'Sign out';

  @override
  String get shellBatteryWarning =>
      'Battery optimization may suspend always-on capture on this device.';

  @override
  String get shellBatteryFix => 'Fix';

  @override
  String get shellOffline =>
      'Offline — capture continues; uploads resume when reconnected.';

  @override
  String get shellRecordingActive => 'Recording is active.';

  @override
  String get shellRecordingOpen => 'Open';

  @override
  String shellSyncing(String label) {
    return 'Syncing $label';
  }

  @override
  String get authPasswordsDoNotMatch => 'Passwords do not match.';

  @override
  String get authTwoFactorTitle => 'Enter 2FA code';

  @override
  String get authRegisterTitle => 'Create your NeoRecall account';

  @override
  String get authSignInTitle => 'Sign in';

  @override
  String get authTwoFactorSubtitle =>
      'Open your authenticator app and enter the current NeoRecall code.';

  @override
  String get authRegisterSubtitle =>
      'Your first account becomes the NeoRecall administrator for this server.';

  @override
  String get authSignInSubtitle => 'Enter your NeoRecall account details.';

  @override
  String get authRetryLocalStartup => 'Retry local startup';

  @override
  String get authTwoFactorFieldLabel => '2FA or recovery code';

  @override
  String get authUsernameLabel => 'Username';

  @override
  String get authEmailLabel => 'Email (optional)';

  @override
  String get authPasswordLabel => 'Password';

  @override
  String get authConfirmPasswordLabel => 'Confirm password';

  @override
  String get authVerify => 'Verify';

  @override
  String get authCreateAccount => 'Create account';

  @override
  String get authSecurityKeySignIn => 'Sign in with a security key';

  @override
  String get authSwitchToSignIn => 'Already have an account? Sign in';

  @override
  String get authSwitchToRegister => 'Need a new account? Register';

  @override
  String get authServerButton => 'Server';

  @override
  String get authWelcomeEyebrow => 'WELCOME TO NEORECALL';

  @override
  String get authSetUpOrConnect => 'Set up or connect NeoRecall';

  @override
  String get authConnect => 'Connect NeoRecall';

  @override
  String get authSetUpOrConnectBody =>
      'Install NeoRecall on this computer without a terminal, or enter the address of a server that is already running.';

  @override
  String get authConnectBody =>
      'Enter the address of the NeoRecall server this device should use.';

  @override
  String get authInstallLocally => 'Set up NeoRecall on this computer';

  @override
  String get authOrConnectRunning => 'or connect to a running server';

  @override
  String get authServerAddressLabel => 'NeoRecall server address';

  @override
  String get authConnectToServer => 'Connect to this server';

  @override
  String get authBackToSignIn => 'Back to sign in';

  @override
  String get askNewQuestion => 'New question';

  @override
  String get askHint => 'Ask anything about your day';

  @override
  String get askFollowUpHint => 'Ask a follow-up';

  @override
  String get askStarterToday => 'What did I do today?';

  @override
  String get askStarterFollowUps =>
      'What did I say I would follow up on this week?';

  @override
  String get askStarterYesterday =>
      'Who did I talk to yesterday, and about what?';

  @override
  String get askEyebrow => 'Recall';

  @override
  String get askDescription =>
      'Your recall, in your own words. Retrieval and the answer both run wherever your NeoRecall server does — no query leaves it.';

  @override
  String get askStartWith => 'Start with';

  @override
  String askWeakMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count weaker matches were left out — they share words with the question, not meaning.',
      one: '1 weaker match was left out — it shares words with the question, not meaning.',
    );
    return '$_temp0';
  }

  @override
  String get askSourcesExpanded => 'SOURCES';

  @override
  String get askSourcesCollapsed => 'SHOW SOURCES';

  @override
  String askPeriodRead(String period) {
    return 'Read $period';
  }

  @override
  String askPeriodFrom(String time) {
    return 'from $time';
  }

  @override
  String askPeriodUntil(String time) {
    return 'until $time';
  }

  @override
  String get askNothingRecorded => 'nothing recorded';

  @override
  String get askSubmitTooltip => 'Ask';

  @override
  String get askSearching => 'Searching your recall';

  @override
  String get askRateLimited =>
      'You have asked a lot in a short time. Try again in a few minutes.';

  @override
  String get askAiNotConfigured =>
      'No answering model is configured yet, so this question cannot be answered.';

  @override
  String get askFailed => 'That question could not be answered just now.';

  @override
  String get askSourceKindTranscript => 'Transcript';

  @override
  String get askSourceKindMemory => 'Memory';

  @override
  String get askSourceKindDetail => 'Detail';

  @override
  String get askSourceKindDay => 'Day';

  @override
  String get askSourceKindSource => 'Source';

  @override
  String memoriesBulkDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count memories deleted',
      one: '1 memory deleted',
    );
    return '$_temp0';
  }

  @override
  String memoriesBulkPinned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count memories pinned',
      one: '1 memory pinned',
    );
    return '$_temp0';
  }

  @override
  String memoriesBulkUnpinned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count memories unpinned',
      one: '1 memory unpinned',
    );
    return '$_temp0';
  }

  @override
  String memoriesBulkArchived(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count memories archived',
      one: '1 memory archived',
    );
    return '$_temp0';
  }

  @override
  String memoriesBulkRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count memories restored',
      one: '1 memory restored',
    );
    return '$_temp0';
  }

  @override
  String memoriesBulkUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count memories updated',
      one: '1 memory updated',
    );
    return '$_temp0';
  }

  @override
  String memoriesBulkFailed(String error) {
    return 'Could not update memories: $error';
  }

  @override
  String memoriesRenameFailed(String error) {
    return 'Could not rename: $error';
  }

  @override
  String get memoriesMergeTitle => 'Merge memories?';

  @override
  String memoriesMergeBody(int count) {
    return 'Combine $count memories into one. Highlights and conversation evidence stay; a new title and description are written for the combined moment.';
  }

  @override
  String get memoriesMergeConfirm => 'Merge';

  @override
  String get memoriesMergedQueued =>
      'Memories merged. The description will update shortly.';

  @override
  String get memoriesMerged => 'Memories merged.';

  @override
  String memoriesMergeFailed(String error) {
    return 'Could not merge memories: $error';
  }

  @override
  String get memoriesRenameDialogTitle => 'Rename memory';

  @override
  String get memoriesTitleLabel => 'Title';

  @override
  String get actionDone => 'Done';

  @override
  String get actionSelect => 'Select';

  @override
  String get memoriesDescription =>
      'Your conversations, distilled into clear memories and actionable highlights.';

  @override
  String get memoriesRestore => 'Restore';

  @override
  String get memoriesArchive => 'Archive';

  @override
  String get memoriesEmptyFilteredTitle => 'No matching memories';

  @override
  String get memoriesEmptyTitle => 'Nothing here yet';

  @override
  String get memoriesEmptyFilteredMessage =>
      'Try another filter or clear the search.';

  @override
  String get memoriesEmptyMessage =>
      'Keep recording. When a conversation ends, NeoRecall quietly turns it into a memory.';

  @override
  String get memoriesNoActionItemsTitle => 'No action items yet';

  @override
  String get memoriesNoActionItemsMessage =>
      'Concrete assignments and commitments will appear here when a conversation creates them.';

  @override
  String momentsDeleteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count moments?',
      one: 'Delete this moment?',
    );
    return '$_temp0';
  }

  @override
  String get momentsDeleteBodyOne =>
      'This will permanently delete this conversation and its transcript. A memory that came only from this conversation will be removed too.';

  @override
  String get momentsDeleteBodyMany =>
      'This will permanently delete these conversations and their transcripts. Memories that came only from them will be removed too.';

  @override
  String get actionDelete => 'Delete';

  @override
  String momentsDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count moments deleted',
      one: '1 moment deleted',
    );
    return '$_temp0';
  }

  @override
  String momentsDeleteFailed(String error) {
    return 'Could not delete moments: $error';
  }

  @override
  String get momentsDescription =>
      'A compact stream of conversations. Expand only the ones you want to read in full.';

  @override
  String get momentsEmptyNoTranscript => 'No transcript yet';

  @override
  String get momentsEmptyNothing => 'Nothing to show yet';

  @override
  String get momentsEmptyNoTranscriptMessage =>
      'Start a recording or import audio. Persisted segments will appear here.';

  @override
  String get momentsEmptyNothingMessage =>
      'Your recordings are safe. They will appear here once the above is sorted out.';

  @override
  String get momentsToday => 'Today';

  @override
  String momentsGroupCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count moments',
      one: '1 moment',
    );
    return '$_temp0';
  }

  @override
  String get momentsStatusPending => 'Being sorted';

  @override
  String get momentsStatusSetAside => 'Waiting on a summary';

  @override
  String get momentsStatusAwaitsWriteUp => 'Summary on the way';

  @override
  String get momentsListen => 'Listen';

  @override
  String get momentsUnassignedSpeaker => 'Unassigned';

  @override
  String get momentsJustRecorded => 'Just recorded';

  @override
  String get momentsConversation => 'Conversation';

  @override
  String get momentsLoadingRest => 'Loading the rest of this moment';

  @override
  String momentsShowingFirstLines(int shown, int total) {
    return 'Showing the first $shown of $total lines.';
  }

  @override
  String get momentsShowLess => 'Show less';

  @override
  String momentsMoreLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more lines',
      one: '1 more line',
    );
    return '$_temp0';
  }

  @override
  String get momentsWritingUp => 'Writing up';

  @override
  String get momentsWriteUpAgain => 'Write up again';

  @override
  String get momentsWriteUpNow => 'Write up now';

  @override
  String get momentsRecordingBadge => 'Recording';

  @override
  String get momentsNewer => 'Newer';

  @override
  String get momentsOlder => 'Older';

  @override
  String momentsPage(int page) {
    return 'Page $page';
  }

  @override
  String get momentsSelectPrompt => 'Select moments';

  @override
  String momentsSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get momentsAllSelected => 'All moments selected';

  @override
  String get momentsSelectAll => 'Select all moments';

  @override
  String get speakersRenameTitle => 'Name recurring speaker';

  @override
  String get speakersDisplayNameLabel => 'Display name';

  @override
  String get speakersMergeIntoTitle => 'Merge another voice into this speaker';

  @override
  String get speakersUnnamed => 'Unnamed recurring speaker';

  @override
  String speakersDeleteManyTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count speakers?',
      one: 'Delete 1 speaker?',
    );
    return '$_temp0';
  }

  @override
  String get speakersDeleteManyBody =>
      'This will permanently delete these speaker profiles. Associated transcript segments will no longer identify them.';

  @override
  String speakersDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count speakers deleted',
      one: '1 speaker deleted',
    );
    return '$_temp0';
  }

  @override
  String speakersDeleteFailed(String error) {
    return 'Could not delete speakers: $error';
  }

  @override
  String get speakersCombineTargetTitle => 'Combine into which speaker?';

  @override
  String speakersCombined(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count speakers combined',
      one: '1 speaker combined',
    );
    return '$_temp0';
  }

  @override
  String speakersCombineFailed(String error) {
    return 'Could not combine speakers: $error';
  }

  @override
  String get speakersUpToDate => 'Speaker profiles are already up to date';

  @override
  String speakersMergedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matching speaker profiles merged',
      one: '1 matching speaker profile merged',
    );
    return '$_temp0';
  }

  @override
  String speakersReevaluateFailed(String error) {
    return 'Could not re-evaluate speakers: $error';
  }

  @override
  String speakersPreviewFailed(String error) {
    return 'Preview failed: $error';
  }

  @override
  String get speakersReevaluateTooltip =>
      'Re-evaluate and merge matching speakers';

  @override
  String get speakersDescription =>
      'Recognize a voice with a short clean sample, then name or merge its recurring profile.';

  @override
  String get speakersEmptyTitle => 'No recurring speakers yet';

  @override
  String get speakersEmptyMessage =>
      'A speaker appears after a full 10-second clean voice preview is available.';

  @override
  String get speakersDeleteOneTitle => 'Delete speaker?';

  @override
  String get speakersDeleteOneBody =>
      'This will permanently delete this speaker profile. Associated transcript segments will no longer identify this speaker.';

  @override
  String get speakersPausePreview => 'Pause voice preview';

  @override
  String get speakersPlayPreview => 'Play voice preview';

  @override
  String get speakersPreviewNeeded => 'A full clean voice preview is needed';

  @override
  String get speakersNameTooltip => 'Name speaker';

  @override
  String get speakersDeleteTooltip => 'Delete speaker';

  @override
  String get speakersSelectPrompt => 'Select speakers';

  @override
  String speakersSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get speakersAllSelected => 'All speakers selected';

  @override
  String get speakersSelectAll => 'Select all speakers';

  @override
  String get speakersCombineTooltip => 'Combine into one speaker';

  @override
  String get monthShort1 => 'JAN';

  @override
  String get monthShort2 => 'FEB';

  @override
  String get monthShort3 => 'MAR';

  @override
  String get monthShort4 => 'APR';

  @override
  String get monthShort5 => 'MAY';

  @override
  String get monthShort6 => 'JUN';

  @override
  String get monthShort7 => 'JUL';

  @override
  String get monthShort8 => 'AUG';

  @override
  String get monthShort9 => 'SEP';

  @override
  String get monthShort10 => 'OCT';

  @override
  String get monthShort11 => 'NOV';

  @override
  String get monthShort12 => 'DEC';

  @override
  String get weekdayLong1 => 'MONDAY';

  @override
  String get weekdayLong2 => 'TUESDAY';

  @override
  String get weekdayLong3 => 'WEDNESDAY';

  @override
  String get weekdayLong4 => 'THURSDAY';

  @override
  String get weekdayLong5 => 'FRIDAY';

  @override
  String get weekdayLong6 => 'SATURDAY';

  @override
  String get weekdayLong7 => 'SUNDAY';

  @override
  String get recordConsentTitle => 'Recording consent and visible use';

  @override
  String get recordConsentBody =>
      'NeoRecall records privately spoken words. Record only when everyone has been informed and you are legally permitted to do so. Recording always remains visibly indicated; NeoRecall has no covert mode.';

  @override
  String get recordConsentAccept => 'I understand';

  @override
  String get recordDeviceNoAnswer => 'The device did not answer.';

  @override
  String get recordFootnoteOfflineDevice =>
      'This device records by itself — there is no live capture. Use “Sync device recordings” to pull and transcribe them.';

  @override
  String get recordFootnoteEitherSide =>
      'Start from the app or the device. Either side can stop. Recordings made while you were away still sync from the device.';

  @override
  String get recordFootnoteSystemAudio =>
      'System audio uses the OS screen-recording permission and captures audio only, not video frames.';

  @override
  String get recordOffline =>
      'You are offline. Capture continues locally and queued audio uploads automatically when the connection returns.';

  @override
  String get recordSourceWearable => 'Wearable';

  @override
  String get recordSourceDesk => 'NeoRecall Desk';

  @override
  String get recordSourcePhoneMicrophone => 'Phone microphone';

  @override
  String get recordSourceMicrophoneAndDevice => 'Microphone and device audio';

  @override
  String get recordSourceDeviceAudio => 'Device audio';

  @override
  String get recordSourceMicrophone => 'Microphone';

  @override
  String get recordChangeSource => 'change';

  @override
  String get recordNoteTitle => 'Add a note';

  @override
  String get recordNoteHint =>
      'Names, context, decisions, or anything the transcript may miss…';

  @override
  String get recordNoteSave => 'Save note';

  @override
  String get recordGreetingStillUp => 'Still up';

  @override
  String get recordGreetingMorning => 'Good morning';

  @override
  String get recordGreetingAfternoon => 'Good afternoon';

  @override
  String get recordGreetingEvening => 'Good evening';

  @override
  String get recordDurationUnderMinute => 'under a minute';

  @override
  String recordDurationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get recordStateLive => 'LIVE';

  @override
  String get recordStateStandby => 'STANDBY';

  @override
  String get recordStateRecording => 'Recording';

  @override
  String get recordStateReady => 'Ready to record';

  @override
  String get recordStateDeviceSync => 'Recordings sync from the device';

  @override
  String get recordTodayLabel => 'Today';

  @override
  String get recordNothingToday => 'Nothing recorded yet today.';

  @override
  String get recordUntitledMoment => 'Untitled moment';

  @override
  String recordSegmentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count segments',
      one: '1 segment',
    );
    return '$_temp0';
  }

  @override
  String get recordAllMoments => 'All moments →';

  @override
  String get recordContextFootnote =>
      'Add context as it happens. Every item is stored locally before it is synchronized.';

  @override
  String get recordInProgressTitle => 'Recording in progress';

  @override
  String get recordInProgressDescription =>
      'Mark important moments and add notes, images, or documents without leaving the recording.';

  @override
  String get recordContextTitle => 'Recording context';

  @override
  String get recordContextDescription =>
      'These sources help NeoRecall understand what matters and improve the final memory.';

  @override
  String get recordContextHighlight => 'Highlight';

  @override
  String get recordContextNote => 'Note';

  @override
  String get recordContextPhoto => 'Photo';

  @override
  String get recordContextFile => 'File';

  @override
  String get recordContextEmpty => 'No context added yet.';

  @override
  String get recordDropTitle => 'Drop to add context';

  @override
  String get recordDropHint =>
      'The file joins the running recording and helps shape the memory.';

  @override
  String recordDropAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files added as context',
      one: '1 file added as context',
    );
    return '$_temp0';
  }

  @override
  String recordDropRejected(String name, String reason) {
    return '$name: $reason';
  }

  @override
  String recordDropUnreadable(String name) {
    return '$name could not be read. Drop single files, not folders.';
  }

  @override
  String get recordDropNoRecording =>
      'The recording ended before the file arrived, so nothing was added.';

  @override
  String get recordHighlightedMoment => 'Highlighted moment';

  @override
  String get recordVisibleAndActive => 'Recording is visible and active';

  @override
  String recordMomentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count moments',
      one: '1 moment',
    );
    return '$_temp0';
  }

  @override
  String get securitySectionEyebrow => 'SECURITY';

  @override
  String get securityTwoFactorTitle => 'Two-factor authentication';

  @override
  String get securityTwoFactorDescription =>
      'Protect your account with an authenticator app.';

  @override
  String securityTwoFactorEnabled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '2FA is enabled ($count recovery codes remaining)',
      one: '2FA is enabled (1 recovery code remaining)',
    );
    return '$_temp0';
  }

  @override
  String get securityDisableTwoFactor => 'Disable 2FA';

  @override
  String get securityRegenerateCodes => 'Regenerate codes';

  @override
  String get securityTwoFactorDisabled => '2FA is not enabled';

  @override
  String get securityEnableTwoFactor => 'Enable 2FA';

  @override
  String get securityKeysEyebrow => 'SECURITY KEYS';

  @override
  String get securityKeysTitle => 'Security keys';

  @override
  String get securityKeysDescription =>
      'Sign in with a hardware key or passkey instead of your password. A key that asks for a PIN or a fingerprint also replaces your two-factor code.';

  @override
  String get securityKeysNone => 'No security keys registered.';

  @override
  String get securityKeysAdd => 'Add security key';

  @override
  String get securityKeysUnsupported =>
      'This device cannot register security keys. Open NeoRecall in a browser over HTTPS to add one.';

  @override
  String get securityKeyFallbackName => 'Security key';

  @override
  String get securityKeyNeverUsed => 'Never used';

  @override
  String securityKeyLastUsed(String date) {
    return 'Last used $date';
  }

  @override
  String get actionRename => 'Rename';

  @override
  String get actionRemove => 'Remove';

  @override
  String get securityYourUsername => 'your username';

  @override
  String get securityExportEyebrow => 'YOUR DATA';

  @override
  String get securityExportTitle => 'Download a copy of your data';

  @override
  String get securityExportDescription =>
      'A zip of this account: transcripts, conversations, memories, summaries, notes, named speakers and settings. It does not include audio, voiceprints, other people, or server secrets.';

  @override
  String get securityExportAction => 'Download my data';

  @override
  String securityExportSaved(String name) {
    return 'Saved $name';
  }

  @override
  String get securityEraseTitle => 'Erase everything you have recorded';

  @override
  String get securityEraseIntro =>
      'This empties your library but keeps your account. There is no undo and no backup you can ask to restore from.';

  @override
  String get securityEraseItem1 =>
      'Every recording, transcript and conversation';

  @override
  String get securityEraseItem2 =>
      'All memories, highlights and daily summaries';

  @override
  String get securityEraseItem3 => 'Named speakers and their voice profiles';

  @override
  String get securityEraseItem4 =>
      'Imported audio and anything still waiting to upload';

  @override
  String get securityKeptItem1 => 'Your account, password and security keys';

  @override
  String get securityKeptItem2 => 'Your settings and paired devices';

  @override
  String get securityEraseConfirm => 'Erase my data';

  @override
  String get securityErasedNotice => 'Everything you had recorded was erased.';

  @override
  String get securityDeleteAccountTitle => 'Delete your account';

  @override
  String get securityDeleteAccountIntro =>
      'This removes everything, permanently, and closes the account. There is no undo and no backup you can ask to restore from.';

  @override
  String get securityDeleteItem1 => 'Every transcript, conversation and memory';

  @override
  String get securityDeleteItem2 =>
      'Recordings still waiting to upload on this device';

  @override
  String get securityDeleteItem3 =>
      'Connected devices, security keys and sign-in history';

  @override
  String get securityDeleteItem4 =>
      'The account itself, and your ability to sign in';

  @override
  String get securityDeleteConfirm => 'Delete permanently';

  @override
  String get securityDeletedNotice =>
      'Your account and all its data were deleted.';

  @override
  String get securityDangerZone => 'DANGER ZONE';

  @override
  String get securityEraseCardDescription =>
      'Empties your library — recordings, transcripts, memories, highlights and voice profiles — and keeps your account, settings and paired devices. This cannot be undone.';

  @override
  String get securityEraseCardAction => 'Erase my data…';

  @override
  String get securityDeleteCardDescription =>
      'Removes everything you have recorded and closes the account itself, including your sign-in, security keys and connected devices. Nothing identifying you is kept. This cannot be undone.';

  @override
  String get securityNameKeyTitle => 'Name this key';

  @override
  String get securityNameKeyMessage =>
      'Give the key a name you will recognise, for example \"YubiKey\".';

  @override
  String securityKeyDefaultName(int number) {
    return 'Security key $number';
  }

  @override
  String get securityRenameKeyTitle => 'Rename security key';

  @override
  String securityRenameKeyMessage(String name) {
    return 'Enter a new name for \"$name\".';
  }

  @override
  String get securityEnterPassword => 'Enter password';

  @override
  String get securityPasswordForDisable =>
      'Your current password is required to disable 2FA';

  @override
  String get securityPasswordRequired => 'Your current password is required.';

  @override
  String get securityEnterTwoFactorCode => 'Enter 2FA code';

  @override
  String get securityEnterAuthenticatorCode =>
      'Enter your current authenticator code.';

  @override
  String get securityScanQr => 'Scan this QR code in your authenticator app.';

  @override
  String get securityAuthenticatorCodeLabel => 'Authenticator code';

  @override
  String get actionVerify => 'Verify';

  @override
  String get securityRecoveryCodesTitle => 'Recovery Codes';

  @override
  String get securityRecoveryCodesBody =>
      'Save these codes in a secure place. They are shown only once.';

  @override
  String get destructiveYourPassword => 'Your password';

  @override
  String destructiveTypeToConfirm(String username) {
    return 'Type $username to confirm';
  }

  @override
  String get integrationsMcpEyebrow => 'MCP';

  @override
  String get integrationsMcpTitle => 'Connect Claude, ChatGPT, or Cursor';

  @override
  String get integrationsMcpDescription =>
      'Paste this MCP URL into Claude, ChatGPT (MCP), or Cursor. The client opens NeoRecall for sign-in and the same read-only consent as NeoAgent. Ask, ingest, and memory edits stay inside NeoRecall.';

  @override
  String get integrationsMcpCopied => 'MCP URL copied';

  @override
  String get integrationsMcpCopy => 'Copy MCP URL';

  @override
  String get integrationsConnectedEyebrow => 'CONNECTED APPS';

  @override
  String get integrationsNoneConnected =>
      'No apps are connected yet. After you authorize NeoAgent or an MCP client, it appears here so you can revoke it.';

  @override
  String get integrationsConnectedApp => 'Connected app';

  @override
  String get integrationsRevoke => 'Revoke';

  @override
  String get integrationsClientNeoAgent => 'NeoAgent';

  @override
  String get integrationsClientMcp => 'MCP client';

  @override
  String get integrationsClientOAuth => 'OAuth client';

  @override
  String get integrationsThisApp => 'this app';

  @override
  String get integrationsRevokeTitle => 'Revoke access?';

  @override
  String integrationsRevokeBody(String name) {
    return '$name will lose read-only access to this account until you connect it again.';
  }

  @override
  String get cloudEyebrow => 'CLOUD BACKUP';

  @override
  String get cloudTitle => 'Back up to your own cloud';

  @override
  String get cloudDescription =>
      'Connect your NeoCloud or Nextcloud. NeoRecall can copy your recordings and a backup of this account there. Copies only go out — nothing is read back or restored.';

  @override
  String get cloudProviderNeoCloud => 'NeoCloud';

  @override
  String get cloudProviderNextcloud => 'Nextcloud';

  @override
  String get cloudNeoCloudBenefits =>
      'Approve NeoRecall on your NeoCloud\'s own page — no password to copy. Every upload is checked for damage, and long recordings continue after a dropped connection.';

  @override
  String cloudInstanceUrlLabel(String provider) {
    return '$provider URL';
  }

  @override
  String get cloudInstanceUrlHint => 'https://cloud.example.com';

  @override
  String cloudSignIn(String provider) {
    return 'Sign in with $provider';
  }

  @override
  String get cloudWaiting =>
      'Finish signing in in the browser. This screen updates when Nextcloud issues an app password.';

  @override
  String get cloudNeoCloudWaiting =>
      'Approve NeoRecall in NeoCloud. Check that NeoCloud shows this code:';

  @override
  String get cloudOpenLogin => 'Open login page';

  @override
  String get cloudAudioTitle => 'Copy recordings';

  @override
  String cloudAudioDescription(String provider) {
    return 'When a recording ends, upload one audio file to $provider. NeoRecall still deletes its own copies.';
  }

  @override
  String get cloudDataTitle => 'Back up this account';

  @override
  String get cloudDataDescription =>
      'Periodically upload transcripts, memories, summaries and settings for this account only.';

  @override
  String get cloudBackupNow => 'Back up now';

  @override
  String get cloudBackupQueued => 'Backup queued';

  @override
  String get cloudDisconnect => 'Disconnect';

  @override
  String cloudDisconnectTitle(String provider) {
    return 'Disconnect $provider?';
  }

  @override
  String cloudDisconnectBody(String provider) {
    return 'NeoRecall will forget this connection and stop uploading. Files already copied to $provider are left in place.';
  }

  @override
  String get cloudNeoCloudRevokeHint =>
      'To also withdraw NeoRecall\'s access in NeoCloud, remove “NeoRecall” under Settings › Devices there.';

  @override
  String cloudQuota(String used, String limit) {
    return 'NeoCloud storage: $used of $limit used';
  }

  @override
  String cloudQuotaUnlimited(String used) {
    return 'NeoCloud storage: $used used';
  }

  @override
  String cloudLastAudio(String when) {
    return 'Last audio copy: $when';
  }

  @override
  String cloudLastData(String when) {
    return 'Last data backup: $when';
  }

  @override
  String get cloudNever => 'never';

  @override
  String get memoriesSearchHint => 'Search memories…';

  @override
  String get memoriesFilterAll => 'All';

  @override
  String get memoriesFilterPinned => 'Pinned';

  @override
  String get memoriesFilterThisWeek => 'This week';

  @override
  String get memoriesFilterMeetings => 'Meetings';

  @override
  String get memoriesFilterDecisions => 'Decisions';

  @override
  String get memoriesFilterOpenTasks => 'Open tasks';

  @override
  String memoriesFilterOpenTasksCount(int count) {
    return 'Open tasks ($count)';
  }

  @override
  String get memoriesFilterArchived => 'Archived';

  @override
  String get memoriesSelectPrompt => 'Select memories';

  @override
  String memoriesSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get memoriesMergeTooltip => 'Merge';

  @override
  String get memoriesPin => 'Pin';

  @override
  String get memoriesUnpin => 'Unpin';

  @override
  String get memoriesTodaysStory => 'Today’s story';

  @override
  String get memoriesAllHighlights => 'All highlights';

  @override
  String memoriesDue(String date) {
    return 'Due $date';
  }

  @override
  String get memoriesReopen => 'Reopen';

  @override
  String get memoriesMarkDone => 'Mark done';

  @override
  String get memoryContextDialogTitle => 'Add memory context';

  @override
  String get memoryContextDialogHint =>
      'Add details that should improve this memory…';

  @override
  String get memoryContextDialogConfirm => 'Add and update';

  @override
  String get memoryDeleteTitle => 'Delete memory?';

  @override
  String get memoryDeleteBody =>
      'This removes the memory and its highlights. Transcripts stay available on the timeline.';

  @override
  String memoryLoadFailed(String error) {
    return 'Could not load details.\n$error';
  }

  @override
  String get memoryPeopleAndThings => 'People & things';

  @override
  String get memoryEntityUnknown => 'Unknown';

  @override
  String get memoryContextHeading => 'Context';

  @override
  String get memoryNoContext =>
      'No notes or files are attached to this memory.';

  @override
  String get memoryContextUsedByAi => 'Used by AI';

  @override
  String get memoryContextReadyForAi => 'Ready for AI';

  @override
  String get memoryContextRetry => 'Retry analysis';

  @override
  String get memoryContextRemove => 'Remove context';

  @override
  String get memoryFromConversation => 'From the conversation';

  @override
  String memoryTypeLabel(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'meeting': 'Meeting',
      'lesson': 'Lesson',
      'conversation': 'Conversation',
      'project_discussion': 'Project',
      'introduction': 'Introduction',
      'decision': 'Decision',
      'experience': 'Experience',
      'other': 'Moment',
    });
    return '$_temp0';
  }

  @override
  String memoryHighlightKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'task': 'Task',
      'promise': 'Promise',
      'event': 'Event',
      'location': 'Place',
      'person': 'Person',
      'relationship': 'Relationship',
      'fact': 'Fact',
      'other': '$kind',
    });
    return '$_temp0';
  }

  @override
  String get memoryPinned => 'Pinned';

  @override
  String get memoryShare => 'Share';

  @override
  String get memoryMore => 'More';

  @override
  String get memoryMoreActions => 'More actions';

  @override
  String get memoryPrevious => 'Previous memory';

  @override
  String get memoryNext => 'Next memory';

  @override
  String get memoryTasksHeading => 'Tasks & promises';

  @override
  String memoryTasksOpen(int count) {
    return '$count open';
  }

  @override
  String memoryTaskKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'promise': 'Promise',
      'other': 'Task',
    });
    return '$_temp0';
  }

  @override
  String get memoryPeopleAndTopics => 'People & topics';

  @override
  String get memoryNotesAndFiles => 'Notes & files';

  @override
  String get memoryAddContextPrompt =>
      'Add a note or file so this memory has more context';

  @override
  String get memorySectionEmpty => 'none yet';

  @override
  String memoryLineCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '$_temp0';
  }

  @override
  String miniLoadFailed(String error) {
    return 'Could not load highlight.\n$error';
  }

  @override
  String miniFromMemory(String emoji, String title) {
    return 'From $emoji $title';
  }

  @override
  String get miniEvidence => 'Evidence';

  @override
  String get miniNoExcerpts => 'No transcript excerpts linked.';

  @override
  String get processingEtaUnderMinute => 'under a minute';

  @override
  String processingEtaMinutes(int minutes) {
    return 'about $minutes min';
  }

  @override
  String processingEtaHours(int hours) {
    return 'about $hours hr';
  }

  @override
  String processingEtaHoursMinutes(int hours, int minutes) {
    return 'about $hours hr $minutes min';
  }

  @override
  String get processingNeedsAttention => 'Processing needs attention';

  @override
  String get processingStageWatchTransfer => 'Downloading from device';

  @override
  String get processingStagePhoneQueue => 'Queued securely on this device';

  @override
  String get processingStageUpload => 'Uploading to server';

  @override
  String get processingStageServerQueue => 'Waiting in transcription queue';

  @override
  String get processingStageTranscription => 'Transcribing on server';

  @override
  String get processingStageFinalizing => 'Finalizing secure receipts';

  @override
  String get processingStageComplete => 'Everything is processed';

  @override
  String processingWatchAudioWaiting(String duration) {
    return '$duration of audio waiting';
  }

  @override
  String get processingWatchReceiving => 'Receiving encrypted audio';

  @override
  String processingWatchItemsWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items waiting',
      one: '1 item waiting',
    );
    return '$_temp0';
  }

  @override
  String get processingWatchNoBacklog => 'No device backlog';

  @override
  String get processingStepDeviceTransfer => 'Device transfer';

  @override
  String get processingStepStoredOnPhone => 'Stored on phone';

  @override
  String get processingNoLocalQueue => 'No recordings waiting locally';

  @override
  String processingReadyForUpload(int count) {
    return '$count ready for upload';
  }

  @override
  String get processingStepServerUpload => 'Server upload';

  @override
  String get processingNoUploadInFlight => 'No upload currently in flight';

  @override
  String processingUploadingNow(int count) {
    return '$count uploading now';
  }

  @override
  String get processingStepServerTranscription => 'Server transcription';

  @override
  String processingTranscribingQueued(int transcribing, int queued) {
    return '$transcribing transcribing · $queued queued';
  }

  @override
  String processingWaitingForWorker(int count) {
    return '$count waiting for a worker';
  }

  @override
  String get processingServerQueueClear => 'Server queue is clear';

  @override
  String get processingStepSafeCompletion => 'Safe completion';

  @override
  String get processingTranscriptPersisted =>
      'Transcript persisted; audio released';

  @override
  String processingVerifying(int count) {
    return '$count verifying persistence and deletion';
  }

  @override
  String get processingWaitingEarlierStages => 'Waiting for earlier stages';

  @override
  String processingPendingCount(int count) {
    return '$count pending';
  }

  @override
  String processingMbProtected(String size) {
    return '$size MB protected';
  }

  @override
  String processingEtaPrefix(String eta) {
    return 'ETA $eta';
  }

  @override
  String get processingEtaCalibrating => 'ETA calibrating';

  @override
  String get processingUploadOnMobileData => 'Upload once with mobile data';

  @override
  String get processingReviewQueued => 'Review queued audio';

  @override
  String get processingRetryFailed => 'Retry failed';

  @override
  String get processingSomethingNeedsAttention => 'Something needs attention';

  @override
  String get processingStillWorking => 'Still working on it';

  @override
  String processingDeviceHolding(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Your device is still holding $count recordings, so nothing has been lost.',
      one:
          'Your device is still holding 1 recording, so nothing has been lost.',
    );
    return '$_temp0';
  }

  @override
  String get processingUnderMinuteLeft => 'under a minute left';

  @override
  String get processingGettingAudio => 'Getting audio from your device';

  @override
  String processingUploadingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploading $count recordings',
      one: 'Uploading a recording',
    );
    return '$_temp0';
  }

  @override
  String processingTranscribingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Transcribing $count recordings',
      one: 'Transcribing a recording',
    );
    return '$_temp0';
  }

  @override
  String processingEtaMinutesLeft(int minutes) {
    return 'about $minutes min left';
  }

  @override
  String processingEtaHoursLeft(int hours) {
    return 'about $hours hr left';
  }

  @override
  String processingEtaHoursMinutesLeft(int hours, int minutes) {
    return 'about $hours hr $minutes min left';
  }

  @override
  String get deviceAddDevice => 'Add device';

  @override
  String get deviceConnected => 'Connected';

  @override
  String get deviceNotConnected => 'Not connected';

  @override
  String get deviceAddDeviceSemantics => 'Add a device';

  @override
  String deviceManageSemantics(String label) {
    return 'Manage $label';
  }

  @override
  String get deviceNoneTitle => 'No device yet';

  @override
  String get deviceNoneBody =>
      'NeoRecall records with the phone microphone until you connect a wearable or set up a Desk.';

  @override
  String get deviceScanning => 'Scanning…';

  @override
  String get deviceScanForWearables => 'Scan for wearables';

  @override
  String get deviceSetUpDesk => 'Set up a NeoRecall Desk';

  @override
  String get deviceRemembered => 'Remembered — not connected right now';

  @override
  String get deviceStatBattery => 'Battery';

  @override
  String get deviceStatSynced => 'Synced';

  @override
  String get deviceStatSyncedUnit => 'recordings';

  @override
  String get deviceStatLeft => 'Left';

  @override
  String get deviceStatQueued => 'queued';

  @override
  String get deviceOfflineFirstStreams =>
      'This device can record on its own as well. Anything it captured while you were away syncs here when it connects, or you can pull it now.';

  @override
  String get deviceOfflineFirstOnly =>
      'This device records on its own — press record and stop on the device itself. Recordings sync here when it connects, or you can pull them now.';

  @override
  String get deviceStranded =>
      'The device has recordings but no Wi-Fi. They can move to this phone over Bluetooth and upload from here later.';

  @override
  String get deviceMovingRecordings => 'Moving recordings…';

  @override
  String get deviceMoveRecordings => 'Move recordings to this phone';

  @override
  String get deviceScanAnother => 'Scan for another wearable';

  @override
  String get deviceDiagnostics => 'Device and sync diagnostics';

  @override
  String get deviceForget => 'Forget this device';

  @override
  String get sourceRecordFrom => 'Record from';

  @override
  String get sourceLockedWhileRecording =>
      'The source is locked while a recording is running.';

  @override
  String get sourceOneAtATime =>
      'Only one source records at a time. The choice sticks until you change it.';

  @override
  String get sourceThisComputer => 'This computer';

  @override
  String get sourcePhoneSubtitle => 'Always available, nothing to connect';

  @override
  String get sourceComputerSubtitle =>
      'Microphone, and system audio if you want it';

  @override
  String get sourceDeviceAudioDesktop =>
      'Device audio — everything this machine plays';

  @override
  String get sourceTabOrSystemAudio => 'Tab or system audio';

  @override
  String get sourceNoWearable => 'No wearable connected yet';

  @override
  String sourceConnectedWithBattery(Object battery) {
    return 'Connected · $battery%';
  }

  @override
  String get sourceScan => 'Scan';

  @override
  String get sourceDeskNotSetUp => 'Not set up';

  @override
  String get sourceSetUp => 'Set up';

  @override
  String get sourceDeskSubtitle => 'Records the room on its own';

  @override
  String get sourceFoundNearby => 'Found nearby';

  @override
  String sourceReadyForAudio(String type) {
    return '$type · ready for audio';
  }

  @override
  String get sourceWearableFallback => 'wearable';

  @override
  String get sourceReconnect => 'Reconnect';

  @override
  String get sourceConnect => 'Connect';

  @override
  String get sourceImportAudio => 'Import an audio file';

  @override
  String get sourceConsentNote =>
      'Recording privately spoken words may require everyone’s consent. NeoRecall never hides that it is recording.';

  @override
  String get sourceWebBluetoothNote =>
      'The browser opens its own Bluetooth chooser, and capture continues only while this tab stays active.';

  @override
  String get libraryTitle => 'Library';

  @override
  String get floatingConsentTitle => 'Before you record';

  @override
  String get floatingOpenLibrary => 'Open library';

  @override
  String get floatingHide => 'Hide';

  @override
  String get devicesEmptyTitle => 'No devices yet';

  @override
  String get devicesEmptyMessage =>
      'Apps appear here after their first recording. A NeoRecall Desk appears once you set it up.';

  @override
  String get devicesAddDesk => 'Add a NeoRecall Desk';

  @override
  String get devicesRevoked => 'REVOKED';

  @override
  String get devicesNotRecentlyConnected => 'not recently connected';

  @override
  String get devicesClockOffset =>
      'Device clock differs by more than two minutes';

  @override
  String get devicesRevokeTooltip => 'Revoke device';

  @override
  String get pendingAudioTitle => 'Review queued audio';

  @override
  String get pendingAudioSubtitle =>
      'Local playback only · upload continues normally';

  @override
  String get actionClose => 'Close';

  @override
  String get audioHeadphonesWarning =>
      'Recording is active. Use headphones to avoid recording the playback again.';

  @override
  String get actionRefresh => 'Refresh';

  @override
  String get pendingAudioEmpty =>
      'No retained audio is currently available to review.';

  @override
  String get actionPause => 'Pause';

  @override
  String get actionPlay => 'Play';

  @override
  String get diagnosticsCopied => 'Diagnostic report copied.';

  @override
  String get diagnosticsCleared => 'Diagnostic log cleared.';

  @override
  String get diagnosticsTitle => 'Device & sync diagnostics';

  @override
  String get diagnosticsDescription =>
      'Bluetooth scan/connect, device sync, and import events for this account. Passwords, tokens, audio, transcripts, and other accounts are never included.';

  @override
  String get diagnosticsPreparing => 'Preparing…';

  @override
  String get diagnosticsCopyReport => 'Copy full report';

  @override
  String get diagnosticsClearLog => 'Clear log';

  @override
  String get diagnosticsEmpty =>
      'No diagnostic events yet. Connect a device and sync to populate this log, then refresh.';

  @override
  String get trayQuickCapture => 'Quick capture';

  @override
  String get trayOpenLibrary => 'Open notes library';

  @override
  String get trayStopRecording => 'Stop recording';

  @override
  String get trayQuit => 'Quit';

  @override
  String get audioBack10 => 'Back 10 seconds';

  @override
  String get audioForward10 => 'Forward 10 seconds';

  @override
  String get importChooseAudio => 'Choose audio';

  @override
  String get importTitle => 'Import existing audio';

  @override
  String get importDescription =>
      'WAV, MP3, M4A, and other ffmpeg-supported formats use the same private transcription pipeline.';

  @override
  String syncTransferringProgress(int percent, String remaining) {
    return 'Transferring $percent% · $remaining left';
  }

  @override
  String get syncTransferring => 'Transferring from the device…';

  @override
  String syncWaitingOnDevice(String duration) {
    return '$duration waiting on the device';
  }

  @override
  String syncSyncedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recordings synced',
      one: '1 recording synced',
    );
    return '$_temp0';
  }

  @override
  String get floatingConsentBody =>
      'Tell everyone that NeoRecall is recording and make sure you are allowed to capture the conversation. Recording is always visibly indicated.';

  @override
  String sourcesLoadFailed(String error) {
    return 'Failed to load sources: $error';
  }

  @override
  String sourcesUpdateFailed(String error) {
    return 'Failed to update: $error';
  }

  @override
  String get sourcesDisconnect => 'Disconnect';

  @override
  String get sourcesDisconnectBody =>
      'Stop this source? Existing transcripts stay in NeoRecall.';

  @override
  String sourcesDisconnectFailed(String error) {
    return 'Failed to disconnect: $error';
  }

  @override
  String get sourcesDescription =>
      'Services that can feed NeoRecall audio. Wearables and a NeoRecall Desk are set up from Record.';

  @override
  String get sourcesLiveCapture => 'Live capture';

  @override
  String get sourcesEmptyTitle => 'Nothing to connect yet';

  @override
  String get sourcesEmptyMessage =>
      'Live sources appear here as they become available for your account.';

  @override
  String sourcesLastSynced(String when) {
    return 'Last synced $when';
  }

  @override
  String get sourcesHowItWorks => 'How it works';

  @override
  String get sourcesOauthNote =>
      'NeoRecall imports cloud recordings after the platform finishes them — it does not join the live call.';

  @override
  String get sourcesJustNow => 'just now';

  @override
  String sourcesMinutesAgo(int minutes) {
    return '${minutes}m ago';
  }

  @override
  String sourcesHoursAgo(int hours) {
    return '${hours}h ago';
  }

  @override
  String get sourcesSyncNow => 'Sync now';

  @override
  String get sourceStatusConnected => 'Connected';

  @override
  String get sourceStatusError => 'Error';

  @override
  String get sourceStatusNotConfigured => 'Not configured';

  @override
  String get sourceStatusPaused => 'Paused';

  @override
  String get discordDefaultName => 'My Discord Bot';

  @override
  String discordError(String error) {
    return 'Error: $error';
  }

  @override
  String get discordTitle => 'Connect Discord';

  @override
  String get discordDescription =>
      'NeoRecall joins voice channels as a bot and records the people you list. Create a bot in the Discord Developer Portal, invite it to your server, then paste its token here.';

  @override
  String get discordUsersLabel => 'Users to record';

  @override
  String get discordUsersHelper => 'Comma-separated Discord usernames';

  @override
  String get discordTokenLabel => 'Bot token';

  @override
  String get discordTokenHelper => 'Stored only on your NeoRecall server';

  @override
  String get discordHowTo => 'How to create the bot';

  @override
  String get discordIntentsNote =>
      'No privileged intents are required. The bot only listens — it never speaks.';

  @override
  String get discordConnect => 'Connect Account';

  @override
  String get discordSteps =>
      '1. Open the Discord Developer Portal and create an application.\n2. Open the \"Bot\" tab, then \"Reset Token\" and copy the token into the field above.\n3. In \"OAuth2 → URL Generator\", tick the \"bot\" scope and the \"View Channels\", \"Connect\", and \"Speak\" permissions.\n4. Open the generated URL and invite the bot to your server.\n\nNo privileged intents are required. The bot only listens — it never speaks.';

  @override
  String get apiRequestTimeout =>
      'The server did not respond in time. Check that it is running and reachable, then try again.';

  @override
  String get apiServerUnreachable =>
      'NeoRecall could not connect to the server. Check that it is online and that this device can reach it.';

  @override
  String apiInvalidResponse(int status) {
    return 'The server returned a response NeoRecall could not read (HTTP $status).';
  }

  @override
  String apiServerUnavailable(int status) {
    return 'The NeoRecall server is unavailable (HTTP $status). Try again shortly or check the server.';
  }

  @override
  String apiRequestRejected(int status) {
    return 'The NeoRecall server rejected the request (HTTP $status).';
  }

  @override
  String get apiUploadInterrupted =>
      'The connection was interrupted while uploading. It will retry automatically.';

  @override
  String get apiContextUploadInterrupted =>
      'The context upload was interrupted. It remains stored locally and will retry.';

  @override
  String get apiImportInterrupted =>
      'The connection was interrupted while uploading. Try the import again.';

  @override
  String get controllerSecurityKeyAdded => 'Security key added.';

  @override
  String get controllerWrongPassword => 'That password is not correct.';

  @override
  String get controllerInvalidTwoFactor =>
      'That authentication code is not valid. Codes expire quickly — try the current one.';

  @override
  String get controllerTwoFactorRequired =>
      'This account needs an authenticator code to confirm.';

  @override
  String controllerNoNewRecordings(String device) {
    return 'No new recordings on $device to sync.';
  }

  @override
  String controllerSyncFailed(String device, String message) {
    return 'Sync of $device failed: $message';
  }

  @override
  String get controllerIncompleteUrl =>
      'Enter a complete server URL including http:// or https://.';

  @override
  String get controllerUnreachableServer =>
      'NeoRecall could not reach that server. Check the address and that the server is running.';

  @override
  String get controllerPublicHttpWarning =>
      'This address uses unencrypted HTTP on a public host. Prefer HTTPS unless you trust the network.';

  @override
  String get controllerWidgetStopped =>
      'Recording stopped from the home-screen widget.';

  @override
  String get controllerWidgetSignIn =>
      'Sign in to complete highlights from the home screen.';

  @override
  String get controllerWidgetStarted =>
      'Phone recording started from the home-screen widget.';

  @override
  String controllerWidgetStartFailed(String error) {
    return 'The home-screen widget could not start recording: $error';
  }

  @override
  String get controllerScheduleWaiting =>
      'Recording is waiting for the next configured daily window.';

  @override
  String controllerRecoveryWaiting(String error) {
    return 'Background recording recovery is waiting: $error';
  }

  @override
  String controllerSourceRecoveryFailed(String error) {
    return 'Audio source recovery failed: $error';
  }

  @override
  String get controllerCaptureRecovered =>
      'Audio capture recovered after an interruption.';

  @override
  String get controllerTimelineLoadFailed =>
      'That part of the timeline could not be loaded just now.';

  @override
  String get controllerMomentLoadFailed =>
      'The rest of this moment could not be loaded just now.';

  @override
  String get controllerRewriteQueued =>
      'Writing this moment up again. It will update here when ready.';

  @override
  String get controllerImportQueued =>
      'Import uploaded. Local transcription has been queued.';

  @override
  String get controllerWearableScanEmpty =>
      'No supported device found. Check that the wearable is switched on, close by, and not already connected to another app or phone.';

  @override
  String get controllerWearableScanChooserEmpty =>
      'No device was selected in the browser chooser.';

  @override
  String get controllerNoteEmpty => 'Write a note before saving it.';

  @override
  String controllerNoteTooLong(int maximum) {
    return 'Notes may contain at most $maximum characters.';
  }

  @override
  String get controllerFileTooLarge =>
      'This file is larger than the server limit.';

  @override
  String get controllerContextWhileRecording =>
      'Context can only be added while recording is active.';

  @override
  String get controllerContextStorageUnavailable =>
      'Recording context storage is unavailable.';

  @override
  String get controllerContextIntegrity =>
      'The locally stored context file failed its integrity check.';

  @override
  String get controllerMergeTooFew => 'Select at least two memories to merge.';

  @override
  String controllerMergeTooMany(int maximum) {
    return 'Select at most $maximum memories to merge.';
  }

  @override
  String get controllerStorageFull => 'Storage full — recording stopped';

  @override
  String get controllerStartupFailed =>
      'NeoRecall could not finish local startup. Your queued audio was not deleted. Retry to recover safely.';

  @override
  String get controllerStorageWriteFailed =>
      'Device storage is full. Recording stopped; all previously queued audio remains protected.';

  @override
  String get controllerAudioStoreFailed =>
      'Local audio could not be stored. Recording is stopping without deleting queued audio.';

  @override
  String get controllerPartialStoreFailed =>
      'The active audio block could not be written to durable storage.';

  @override
  String get controllerBluetoothRequired =>
      'Connect a supported Bluetooth device before starting capture.';

  @override
  String get controllerBluetoothConnectFailed =>
      'The Bluetooth device could not be connected. Keep it nearby and try again.';

  @override
  String get controllerSelectCaptureSource =>
      'Select at least one capture source.';

  @override
  String get controllerOutsideRecordingWindow =>
      'Recording is outside the configured daily recording window.';

  @override
  String get controllerSignInToRecord => 'Sign in before starting a recording.';

  @override
  String get controllerSchedulePaused =>
      'Recording paused at the end of its daily window. Android may require NeoRecall to be opened before phone-microphone recording resumes.';

  @override
  String get controllerBluetoothNotConfigured =>
      'Background capture could not resume because its Bluetooth device is not configured.';

  @override
  String get controllerMicrophoneNeedsOpen =>
      'Phone-microphone recording is waiting for NeoRecall to be opened. Bluetooth capture and device sync continue in the background.';

  @override
  String get controllerBackgroundRecovered =>
      'Background recording recovered after the app process restarted.';

  @override
  String get controllerBluetoothDisconnected =>
      'The Bluetooth audio source disconnected. Reconnect the device or stop the recording to finalize it.';

  @override
  String get controllerNoQueuedAudio =>
      'There is no queued audio ready to upload.';

  @override
  String controllerUploadingQueuedAudio(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploading $count queued recordings using mobile data.',
      one: 'Uploading 1 queued recording using mobile data.',
    );
    return '$_temp0';
  }

  @override
  String get controllerBackgroundPaused =>
      'Background recording and device sync are paused. Open NeoRecall to resume them.';

  @override
  String get controllerRefreshFailed =>
      'Could not reach NeoRecall. Showing what was loaded last.';

  @override
  String get controllerReprocessAiUnavailable =>
      'Summaries are not available right now, so this moment was left as it is.';

  @override
  String get controllerReprocessStillRecording =>
      'This conversation is still being recorded.';

  @override
  String get controllerReprocessFailed =>
      'This moment could not be written up again just now.';

  @override
  String get controllerWidgetRecordSignIn =>
      'Sign in before starting recording from the home-screen widget.';

  @override
  String controllerWidgetActionFailed(String error) {
    return 'A home-screen widget action could not be completed: $error';
  }

  @override
  String get controllerCaptureMovedToBluetooth =>
      'Recording moved back to the reconnected Bluetooth device.';

  @override
  String get controllerCaptureMovedToPhone =>
      'Bluetooth disconnected; recording continues with the phone microphone.';

  @override
  String controllerInterruptedFinalizeFailed(String error) {
    return 'Interrupted recording could not be finalized safely: $error';
  }

  @override
  String controllerCaptureRetrying(String reason, int seconds) {
    return 'Audio capture was interrupted ($reason). The durable tail was saved; capture will retry in $seconds seconds.';
  }

  @override
  String controllerDeviceRecordFailed(String error) {
    return 'The device requested recording, but capture could not start: $error';
  }

  @override
  String controllerBatteryOptimizationFailed(String error) {
    return 'Android could not open the battery-optimization request: $error';
  }

  @override
  String liveEtaLeft(String duration) {
    return 'about $duration left';
  }

  @override
  String get liveStorageFullDetail =>
      'Free device storage, then reopen NeoRecall to resume safely.';

  @override
  String get liveStorageFullIssue =>
      'No local space remains for another durable audio block.';

  @override
  String get liveSourceBluetooth => 'Bluetooth device';

  @override
  String liveRecordingFrom(String source) {
    return 'Recording from $source';
  }

  @override
  String get liveRecordingUploading =>
      'Recording safely · uploading in background';

  @override
  String get liveRecordingSafely => 'Recording safely to this device';

  @override
  String get liveWatchTransferDetail =>
      'Audio is moving into protected phone storage';

  @override
  String get liveUploadingTitle => 'Uploading recordings';

  @override
  String get liveUploadingDetail =>
      'Local originals stay protected until processing is verified';

  @override
  String get liveTranscribingDetail =>
      'Audio is safely stored while the transcript is created';

  @override
  String get liveFinalizingTitle => 'Finalizing transcript';

  @override
  String get liveFinalizingDetail =>
      'Waiting for verified persistence and server audio deletion';

  @override
  String get liveQueuedTitle => 'Recordings safely queued';

  @override
  String get liveQueuedDetail => 'Waiting for the next processing step';

  @override
  String get liveIdleTitle => 'NeoRecall is ready';

  @override
  String get liveIdleDetail => 'No recording or processing is active';

  @override
  String liveBytesQueued(String size) {
    return '$size queued';
  }

  @override
  String get widgetIdleTitle => 'Ready to record';

  @override
  String get widgetIdleDetail => 'Nothing is capturing or waiting.';

  @override
  String get statusManualRetry => 'A recording needs a manual upload retry.';

  @override
  String get statusUploadFailed =>
      'A recording upload failed and will retry automatically.';

  @override
  String get statusOffline =>
      'Offline — audio remains safely stored on this device.';

  @override
  String get statusWaitingForWifi =>
      'Waiting for Wi‑Fi because mobile-data uploads are disabled.';

  @override
  String get watchDigestSent => 'Today was sent to the watch.';

  @override
  String get watchCheckAgain => 'Check again';

  @override
  String get watchTitle => 'Record from your wrist';

  @override
  String get watchDescription =>
      'The watch records on its own and holds every clip until this phone confirms it was transcribed and the server copy deleted. Today’s transcript, memories and commitments are sent back to the watch so they can be read without the phone.';

  @override
  String get watchLooking => 'Looking for paired watches…';

  @override
  String get watchSending => 'Sending…';

  @override
  String get watchSendToday => 'Send today now';

  @override
  String get watchNotInstalled => 'NeoRecall not installed';

  @override
  String get watchOutOfRange => 'Installed · out of range';

  @override
  String get watchConnected => 'Installed · connected';

  @override
  String get watchReady => 'READY';

  @override
  String get watchSetUp => 'SET UP';

  @override
  String get watchNonePaired =>
      'No paired watch found. Pair the watch with this phone in the Wear OS app first — NeoRecall can only see watches Android has already paired.';

  @override
  String get watchInstallEyebrow => 'Installing on the watch';

  @override
  String get watchInstallIntro =>
      'NeoRecall for Wear OS ships as its own APK, signed with the same key as this app, and is sideloaded once. It is not on the Play Store, so the watch needs developer options turned on for the install and nothing after that.';

  @override
  String get watchStep1Title => 'Download the watch APK';

  @override
  String get watchStep1Detail =>
      'Take NeoRecall-WearOS-<version>.apk from the latest release, onto a computer that is on the same network as the watch.';

  @override
  String get watchReleasesLabel => 'Releases';

  @override
  String get watchStep2Title => 'Turn on wireless debugging on the watch';

  @override
  String get watchStep2Detail =>
      'Settings → System → About → tap Build number seven times, then Settings → Developer options → ADB debugging and Wireless debugging. The watch shows its IP address there.';

  @override
  String get watchStep3Title => 'Install it over Wi-Fi';

  @override
  String get watchStep3Detail =>
      'From the computer holding the APK, with the watch IP from the previous step:';

  @override
  String get watchConnectLabel => 'Connect';

  @override
  String get watchInstallLabel => 'Install';

  @override
  String get watchStep4Title => 'Open it once on the watch';

  @override
  String get watchStep4Detail =>
      'Allow the microphone, and this page turns to Installed. Add the NeoRecall tiles by long-pressing the watch face, and the complications from the watch face editor.';

  @override
  String get watchInstallFootnote =>
      'Developer options can be turned back off afterwards — the app stays installed and keeps working.';

  @override
  String providerChoose(String workload) {
    return 'Choose a $workload provider.';
  }

  @override
  String providerNeedsBaseUrl(String provider) {
    return '$provider needs a base URL.';
  }

  @override
  String get providerSaved =>
      'Saved. The server uses these services from now on.';

  @override
  String get providerLoadFailed => 'The provider settings could not be loaded.';

  @override
  String get providerTryAgain => 'Try again';

  @override
  String get providerIntro =>
      'NeoRecall does the speech detection and speaker matching itself, but the words and the written memories come from services you choose.';

  @override
  String get providerTesting => 'Testing…';

  @override
  String get providerSaving => 'Saving…';

  @override
  String get providerSaveAndTest => 'Save and test';

  @override
  String get providerSaveOnly => 'Save only';

  @override
  String get providerKeyStored => 'key stored';

  @override
  String get providerServiceLabel => 'Service';

  @override
  String get providerBaseUrlLabel => 'Base URL';

  @override
  String get providerApiKeyStoredLabel =>
      'API key (leave empty to keep the stored one)';

  @override
  String get providerApiKeyLabel => 'API key';

  @override
  String get providerModelOptionalLabel => 'Model (optional)';

  @override
  String get providerModelLabel => 'Model';

  @override
  String get providerFindModels => 'Find models';

  @override
  String get providerLegTranscription => 'Transcription';

  @override
  String get providerLegSpeakerIdentity => 'Speaker identity';

  @override
  String get providerLegMemoryWriting => 'Memory writing';

  @override
  String get providerTranscriptionSubtitle =>
      'Turns recorded speech into words. Speaker identity stays on this machine.';

  @override
  String get providerMemorySubtitle =>
      'Writes titles, summaries, and memories from the transcript.';

  @override
  String installFailed(String error) {
    return 'NeoRecall setup could not finish: $error';
  }

  @override
  String get installFailedShort => 'NeoRecall setup could not finish.';

  @override
  String get actionBack => 'Back';

  @override
  String get installEyebrow => 'LOCAL SETUP';

  @override
  String get installIntro =>
      'NeoRecall will be downloaded from GitHub, installed as a background service, and connected to this app. Both channels can be switched later.';

  @override
  String get installChannelStable => 'Stable';

  @override
  String get installChannelStableDescription =>
      'Released versions only. Recommended for daily use.';

  @override
  String get installChannelRecommended => 'Recommended';

  @override
  String get installChannelBeta => 'Beta';

  @override
  String get installChannelBetaDescription =>
      'New features first, with the rough edges that come with them.';

  @override
  String installStart(String channel) {
    return 'Install the $channel channel';
  }

  @override
  String get installPreparing => 'Preparing NeoRecall…';

  @override
  String get installCancelling => 'Finishing cancellation…';

  @override
  String get installModelsNote =>
      'The first install downloads about 165 MB of local models, so this can take a few minutes.';

  @override
  String get installDetails => 'Setup details';

  @override
  String installLocationAt(String url) {
    return ' at $url';
  }

  @override
  String get installCreateAccount => 'Create your account';

  @override
  String installDone(String version) {
    return 'NeoRecall is installed and running$version.';
  }

  @override
  String installVersionSuffix(String version) {
    return ' ($version)';
  }

  @override
  String get actionRetry => 'Retry';

  @override
  String get installChangeOptions => 'Change options';

  @override
  String get installTitle => 'Set up NeoRecall on this computer';

  @override
  String get wifiPasswordLabel => 'Network password';

  @override
  String get wifiShowPassword => 'Show password';

  @override
  String get wifiHidePassword => 'Hide password';

  @override
  String get wifiJoin => 'Join';

  @override
  String get applianceOpen => 'Open';

  @override
  String applianceRecordingElapsed(String elapsed) {
    return 'Recording · $elapsed';
  }

  @override
  String get applianceRecording => 'Recording';

  @override
  String get applianceNotSeenYet => 'Not seen yet';

  @override
  String get applianceReady => 'Ready';

  @override
  String applianceLastSeenMinutes(int minutes) {
    return 'Last seen $minutes minutes ago';
  }

  @override
  String applianceLastSeenHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Last seen $hours hours ago',
      one: 'Last seen 1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String applianceLastSeenDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Last seen $days days ago',
      one: 'Last seen 1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get applianceConnecting => 'Connecting…';

  @override
  String get applianceSettingsTooltip => 'Device settings';

  @override
  String get applianceRecordingBadge => 'RECORDING';

  @override
  String get applianceReadyBadge => 'READY';

  @override
  String get applianceOutOfRangeBadge => 'OUT OF RANGE';

  @override
  String get applianceOutOfRangeBody =>
      'Out of range. This page shows what the device last reported. A recording already running is not affected — the device keeps recording and sending on its own.';

  @override
  String get applianceSoundEyebrow => 'SOUND';

  @override
  String get appliancePlaysOutOf => 'Plays out of';

  @override
  String get applianceSpeaker => 'Speaker';

  @override
  String get applianceHeadphones => 'Headphones';

  @override
  String get applianceRecordsWith => 'Records with';

  @override
  String get applianceOwnMicrophones => 'Its own microphones';

  @override
  String get applianceHeadset => 'Headset';

  @override
  String get applianceHeadsetQualityNote =>
      'While recording, what you hear drops in quality — that is how Bluetooth headsets work.';

  @override
  String get applianceHeadphonesEyebrow => 'HEADPHONES';

  @override
  String get applianceLooking => 'Looking…';

  @override
  String get applianceFind => 'Find';

  @override
  String get applianceNoHeadphones =>
      'No headphones yet. Put yours in pairing mode and tap Find.';

  @override
  String get applianceHeadphonePaired => 'Paired';

  @override
  String get applianceHeadphoneInRange => 'In range';

  @override
  String get applianceDisconnect => 'Disconnect';

  @override
  String get applianceConnect => 'Connect';

  @override
  String get applianceNotSetUp => 'Not set up yet';

  @override
  String applianceSending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sending $count recordings',
      one: 'Sending 1 recording',
    );
    return '$_temp0';
  }

  @override
  String applianceWaitingToSend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recordings waiting to be sent',
      one: '1 recording waiting to be sent',
    );
    return '$_temp0';
  }

  @override
  String applianceReadyWithHeadset(String headset) {
    return 'Ready · $headset';
  }

  @override
  String get applianceSettingsTitle => 'Device settings';

  @override
  String get applianceNameEyebrow => 'NAME';

  @override
  String get applianceNameHint => 'Desk in the study';

  @override
  String get applianceNetworkEyebrow => 'NETWORK';

  @override
  String get applianceChange => 'Change';

  @override
  String get applianceNetworkOnline =>
      'Connected. Recordings are sent when you stop recording.';

  @override
  String get applianceNetworkOffline =>
      'Not connected. Recordings are kept on the device until it is.';

  @override
  String get applianceSoundCheckEyebrow => 'SOUND CHECK';

  @override
  String get applianceSoundCheckLabel =>
      'Have the device play a tone and listen for it.';

  @override
  String get applianceCheck => 'Check';

  @override
  String get applianceSoftwareEyebrow => 'SOFTWARE';

  @override
  String get applianceVersionUnknown => 'Version unknown';

  @override
  String applianceVersion(String version) {
    return 'Version $version';
  }

  @override
  String get applianceCheckNow => 'Check now';

  @override
  String get applianceAutoUpdateTitle => 'Keep this device up to date';

  @override
  String get applianceAutoUpdateDescription =>
      'Checks once a day and installs new versions by itself. It never interrupts a recording — an update waits until you have stopped.';

  @override
  String get applianceRemoveEyebrow => 'REMOVE';

  @override
  String get applianceRemoveDescription =>
      'Takes this device off your account. Recordings already sent stay in NeoRecall; anything still waiting on the device is lost.';

  @override
  String get applianceRemoveAction => 'Remove this device';

  @override
  String get applianceRemoveTitle => 'Remove this device?';

  @override
  String applianceRemovePending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'It still has $count recordings that have not been sent. Removing it now loses them.',
      one: 'It still has 1 recording that has not been sent. Removing it now loses it.',
    );
    return '$_temp0';
  }

  @override
  String get applianceRemoveBody =>
      'You can set it up again at any time by holding its button for five seconds.';

  @override
  String get applianceKeepIt => 'Keep it';

  @override
  String get applianceBluetoothOff => 'Turn Bluetooth on to set up a device.';

  @override
  String get applianceBluetoothUnsupported =>
      'This device cannot use Bluetooth.';

  @override
  String get appliancePairFailed =>
      'Could not pair. Hold the button on the device for five seconds until it beeps three times, then try again.';

  @override
  String get applianceNoAnswer =>
      'The device did not answer. Check the network and try again.';

  @override
  String get applianceAddTitle => 'Add a NeoRecall Desk';

  @override
  String get applianceLookingIntro =>
      'Plug the device in and wait for its short rising tone. If it has been set up before, hold its button for five seconds first.';

  @override
  String get applianceNothingFound => 'Nothing found yet';

  @override
  String get applianceNothingFoundMessage =>
      'Hold the button on the device for five seconds, then look again.';

  @override
  String get applianceSetUpAction => 'Set up';

  @override
  String get applianceLookAgain => 'Look again';

  @override
  String appliancePressButton(String device) {
    return 'Press the button on $device';
  }

  @override
  String get applianceTheDevice => 'the device';

  @override
  String get appliancePressButtonWhy =>
      'The device has no screen, so pressing its button is how it knows the request came from someone standing next to it.';

  @override
  String get applianceLookingForNetworks => 'Looking for networks…';

  @override
  String get applianceNoNetworks => 'No networks found yet.';

  @override
  String get applianceSettingUp => 'Setting the device up…';

  @override
  String get applianceSettingUpDetail =>
      'It is joining your network and signing in.';

  @override
  String get applianceDoneTitle => 'Ready';

  @override
  String applianceDoneBody(String name) {
    return 'Choose \"$name\" as the speaker and microphone on your computer, then press its button to record.';
  }

  @override
  String get actionOk => 'OK';

  @override
  String watchCopyLabel(String label) {
    return 'Copy $label';
  }

  @override
  String watchCopied(String label) {
    return '$label copied';
  }

  @override
  String backgroundRuntimeFailed(String error) {
    return 'Background runtime could not start: $error';
  }

  @override
  String backgroundStatusFailed(String error) {
    return 'Background status could not be updated: $error';
  }

  @override
  String backgroundHostUnavailable(String error) {
    return 'Android background host is temporarily unavailable: $error';
  }

  @override
  String get controllerWearableAudioStalled =>
      'Your recording device stopped sending audio. Recording is still open and waiting for it.';

  @override
  String get controllerWearableAudioLost =>
      'No audio is arriving from your recording device. Anything said now is not being recorded — reconnect it or record with the phone.';

  @override
  String controllerCaptureIncomplete(int minutes) {
    return 'Only part of this recording was captured; about $minutes minutes of audio never arrived from the recording device.';
  }

  @override
  String get navAdmin => 'Admin';

  @override
  String get adminTitle => 'Admin';

  @override
  String get adminDescription =>
      'Run this server: accounts, processing, backups and the services it transcribes and writes with.';

  @override
  String get adminAreaOverview => 'Overview';

  @override
  String get adminAreaUsers => 'Users';

  @override
  String get adminAreaJobs => 'Jobs';

  @override
  String get adminAreaAiRequests => 'AI requests';

  @override
  String get adminAreaAudit => 'Audit log';

  @override
  String get adminAreaBackups => 'Backups';

  @override
  String get adminAreaProviders => 'Providers';

  @override
  String get adminAreaProcessing => 'Processing';

  @override
  String get adminSearchHint => 'Search admin';

  @override
  String get adminSearchClear => 'Clear';

  @override
  String get adminSearchNothing => 'Nothing matches';

  @override
  String get adminSearchNothingHint =>
      'Try a service name, “limits”, “backup”, “jobs” or “speakers”.';

  @override
  String adminSearchWhere(String area) {
    return 'Admin › $area';
  }

  @override
  String get adminSearchStatus => 'Server status';

  @override
  String get adminSearchStatusKeywords =>
      'version queue queued recordings users devices vector search index tokens temporary audio cleanup health';

  @override
  String get adminSearchWorkers => 'Workers and processing times';

  @override
  String get adminSearchWorkersKeywords =>
      'worker heartbeat model metrics throughput speed';

  @override
  String get adminSearchAccounts => 'Accounts';

  @override
  String get adminSearchAccountsKeywords =>
      'users people email username devices recordings';

  @override
  String get adminSearchDisable => 'Disable or enable an account';

  @override
  String get adminSearchDisableKeywords => 'block lock suspend sign out enable';

  @override
  String get adminSearchAccountLimits => 'Usage limits for one account';

  @override
  String get adminSearchAccountLimitsKeywords =>
      'limits quota tokens transcription seconds override user';

  @override
  String get adminSearchAdmins => 'Add or remove an admin';

  @override
  String get adminSearchAdminsKeywords =>
      'admin grant revoke role cli operator';

  @override
  String get adminSearchInstallLimits => 'Usage limits for everyone';

  @override
  String get adminSearchInstallLimitsKeywords =>
      'default limits quota tokens transcription 4 hours weekly unlimited';

  @override
  String get adminSearchJobs => 'Processing jobs';

  @override
  String get adminSearchJobsKeywords => 'queue retry cancel failed stuck job';

  @override
  String get adminSearchAiRequests => 'AI requests';

  @override
  String get adminSearchAiRequestsKeywords =>
      'language model llm tokens usage failures';

  @override
  String get adminSearchAudit => 'Audit log';

  @override
  String get adminSearchAuditKeywords =>
      'history security changes who changed login';

  @override
  String get adminSearchBackUpNow => 'Back up now';

  @override
  String get adminSearchBackUpNowKeywords => 'backup snapshot database copy';

  @override
  String get adminSearchBackupSchedule => 'Backup schedule and destination';

  @override
  String get adminSearchBackupScheduleKeywords =>
      'interval retention destination next last';

  @override
  String get adminSearchBackupHistory => 'Backup history';

  @override
  String get adminSearchBackupHistoryKeywords =>
      'failures artifacts pruned runs';

  @override
  String get adminSearchTranscription => 'Transcription service';

  @override
  String get adminSearchTranscriptionKeywords =>
      'speech to text whisper deepgram assemblyai api key model language';

  @override
  String get adminSearchLanguageModel => 'Language model';

  @override
  String get adminSearchLanguageModelKeywords =>
      'llm openai anthropic gemini ollama memory writing api key model';

  @override
  String get adminSearchTestServices => 'Test the services end to end';

  @override
  String get adminSearchTestServicesKeywords => 'test sample check works';

  @override
  String get adminSearchSkipThinking => 'Skip the model’s thinking step';

  @override
  String get adminSearchSkipThinkingKeywords =>
      'reasoning thinking truncated extra json request';

  @override
  String get adminSearchProviderReset => 'Use the server’s own configuration';

  @override
  String get adminSearchProviderResetKeywords =>
      'reset env environment overrides';

  @override
  String get adminSearchSpeakersKeywords =>
      'voice diarization speakers threshold match enroll';

  @override
  String get adminSearchAudioKeywords => 'noise denoise high-pass gain filter';

  @override
  String get adminSearchTranscriptKeywords =>
      'dedupe duplicate repetition words per second';

  @override
  String get adminSearchConversationsKeywords =>
      'gap split conversation length preview boundary';

  @override
  String get adminSearchMemoriesKeywords =>
      'consolidation memories evidence occasion duplicates merge';

  @override
  String get adminRefresh => 'Refresh';

  @override
  String get adminRetry => 'Try again';

  @override
  String get adminLoadFailed => 'This could not be loaded.';

  @override
  String adminLoadFailedBecause(String reason) {
    return 'This could not be loaded: $reason';
  }

  @override
  String get adminNone => 'None';

  @override
  String get adminNever => 'Never';

  @override
  String get adminReserved => 'Reserved';

  @override
  String get adminUnlimited => 'unlimited';

  @override
  String adminWhyItFailed(String reason) {
    return 'Why it failed: $reason';
  }

  @override
  String get adminOverviewStatus => 'Server status';

  @override
  String get adminOverviewWorkers => 'Workers and processing';

  @override
  String get adminStatVersion => 'Version';

  @override
  String get adminStatUsers => 'Accounts';

  @override
  String get adminStatDevices => 'Devices';

  @override
  String get adminStatRecordings => 'Recordings';

  @override
  String get adminStatQueued => 'Queued work';

  @override
  String get adminStatOldestQueued => 'Oldest queued';

  @override
  String get adminStatTemporaryAudio => 'Temporary audio';

  @override
  String get adminStatCleanupPending => 'Cleanup pending';

  @override
  String get adminStatSearchIndex => 'Search index';

  @override
  String get adminStatAiTokens => 'AI tokens';

  @override
  String adminSearchIndexReady(String version) {
    return 'Ready · $version';
  }

  @override
  String get adminSearchIndexUnavailable => 'Unavailable';

  @override
  String get adminNoWorkers =>
      'No worker has reported in. Recordings wait until one does.';

  @override
  String adminWorkerHeartbeat(String time) {
    return 'Last seen $time';
  }

  @override
  String get adminProcessingLastDay => 'Processing times, last 24 hours';

  @override
  String get adminNoProcessingSamples =>
      'Nothing was processed in the last 24 hours.';

  @override
  String adminProcessingMetric(
    String metric,
    String average,
    String maximum,
    String unit,
  ) {
    return '$metric: $average $unit on average, $maximum at most';
  }

  @override
  String get adminAccounts => 'Accounts';

  @override
  String get adminAccountsDescription =>
      'Everyone with an account on this server. Each account only ever sees its own recordings.';

  @override
  String get adminFilterAccounts => 'Filter by name or email';

  @override
  String get adminNoAccounts => 'No account matches.';

  @override
  String get adminRoleAdmin => 'Admin';

  @override
  String get adminYou => 'You';

  @override
  String get adminAccountDisabled => 'Disabled';

  @override
  String adminAccountActivity(int devices, int recordings) {
    String _temp0 = intl.Intl.pluralLogic(
      devices,
      locale: localeName,
      other: '$devices devices',
      one: '1 device',
    );
    String _temp1 = intl.Intl.pluralLogic(
      recordings,
      locale: localeName,
      other: '$recordings recordings',
      one: '1 recording',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String adminAccountDates(String joined, String lastLogin) {
    return 'Joined $joined · last sign-in $lastLogin';
  }

  @override
  String get adminLimits => 'Limits';

  @override
  String get adminDisable => 'Disable';

  @override
  String get adminEnable => 'Enable';

  @override
  String get adminCannotDisableAdmin =>
      'Admin accounts can’t be disabled here. Revoke admin on the server first.';

  @override
  String adminDisableTitle(String username) {
    return 'Disable $username?';
  }

  @override
  String get adminDisableBody =>
      'The account is signed out everywhere and can’t sign in until it is enabled again. Its recordings and memories are kept.';

  @override
  String adminDisabledNotice(String username) {
    return '$username is disabled.';
  }

  @override
  String adminEnabledNotice(String username) {
    return '$username can sign in again.';
  }

  @override
  String get adminGrantHint =>
      'The first account on a server is its admin. Whoever runs the server adds or removes admins with “neorecall admin grant <username>” and “neorecall admin revoke <username>”, or lists them in NEORECALL_ADMIN_USERS.';

  @override
  String get adminInstallLimits => 'Usage limits for everyone';

  @override
  String get adminInstallLimitsDescription =>
      'Rolling caps over the last 4 hours and 7 days. 0 means unlimited. An account’s own limits replace these.';

  @override
  String get adminLimitAi4h => 'AI tokens per 4 hours';

  @override
  String get adminLimitAiWeek => 'AI tokens per 7 days';

  @override
  String get adminLimitSpeech4h => 'Transcription seconds per 4 hours';

  @override
  String get adminLimitSpeechWeek => 'Transcription seconds per 7 days';

  @override
  String get adminSaveInstallLimits => 'Save limits';

  @override
  String get adminInstallLimitsSaved => 'Usage limits saved.';

  @override
  String adminUserLimitsTitle(String username) {
    return 'Limits for $username';
  }

  @override
  String get adminUserLimitsHelp =>
      'Leave a field empty to use the limit for everyone. 0 means unlimited.';

  @override
  String get adminInheritDefault => 'Same as everyone';

  @override
  String adminUsageWindow(String used, String limit) {
    return '$used of $limit';
  }

  @override
  String adminUsageAi(String fourHour, String weekly) {
    return 'AI tokens: $fourHour in 4 hours, $weekly in 7 days';
  }

  @override
  String adminUsageSpeech(String fourHour, String weekly) {
    return 'Transcription seconds: $fourHour in 4 hours, $weekly in 7 days';
  }

  @override
  String adminLimitsSaved(String username) {
    return 'Limits for $username saved.';
  }

  @override
  String get adminJobs => 'Processing jobs';

  @override
  String adminJobsDescription(int count) {
    return 'The latest $count jobs. Run a failed one again, or stop one that should not continue.';
  }

  @override
  String get adminNoJobs => 'No jobs yet.';

  @override
  String adminJobAttempts(int attempts, int maxAttempts, String created) {
    return '$attempts of $maxAttempts attempts · created $created';
  }

  @override
  String get adminRetryJob => 'Retry';

  @override
  String get adminCancelJob => 'Cancel';

  @override
  String get adminJobRetried => 'The job is queued again.';

  @override
  String get adminJobCancelled => 'The job is cancelled.';

  @override
  String get adminAiRequests => 'AI requests';

  @override
  String adminAiRequestsDescription(int count) {
    return 'The latest $count requests to the language model.';
  }

  @override
  String get adminNoAiRequests => 'No requests yet.';

  @override
  String adminAiRequestDetail(String model, String tokens, String sent) {
    return '$model · $tokens tokens · $sent';
  }

  @override
  String get adminAudit => 'Audit log';

  @override
  String adminAuditDescription(int count) {
    return 'The latest $count administrative and security-sensitive changes.';
  }

  @override
  String get adminNoAudit => 'Nothing recorded yet.';

  @override
  String adminAuditBy(String actor, String time) {
    return '$actor · $time';
  }

  @override
  String adminAuditAffected(String username) {
    return 'Affects $username';
  }

  @override
  String get adminActorSystem => 'The server';

  @override
  String get adminActorApiKey => 'An API key';

  @override
  String get adminActorDeleted => 'A deleted account';

  @override
  String get adminBackups => 'Backups';

  @override
  String get adminBackupsDescription =>
      'Encrypted snapshots of the database, written to the configured destination.';

  @override
  String get adminBackupSchedule => 'Schedule';

  @override
  String adminBackupEvery(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'Every $hours hours',
      one: 'Every hour',
    );
    return '$_temp0';
  }

  @override
  String get adminBackupDisabled => 'Off';

  @override
  String get adminBackupLast => 'Last backup';

  @override
  String get adminBackupNext => 'Next due';

  @override
  String get adminBackupRunningNow => 'Running now';

  @override
  String get adminBackupNextWorker => 'As soon as a worker runs';

  @override
  String get adminBackupRetained => 'Kept';

  @override
  String adminBackupRetainedValue(int count, int retain, String size) {
    return '$count of $retain · $size';
  }

  @override
  String adminBackupDestination(String destination, String location) {
    return 'Written to $destination · $location. Encrypted with this server’s key before it is written.';
  }

  @override
  String adminBackupUnreachable(String destination, String reason) {
    return 'The backup destination $destination can’t be reached: $reason';
  }

  @override
  String get adminBackUpNow => 'Back up now';

  @override
  String get adminBackingUp => 'Backing up…';

  @override
  String get adminBackupAlreadyRunning => 'A backup is already running.';

  @override
  String adminBackupDone(String size) {
    return 'Backup complete · $size';
  }

  @override
  String get adminBackupHistory => 'History';

  @override
  String get adminNoBackups => 'No backup has run yet.';

  @override
  String adminBackupPruned(String key) {
    return '$key · removed after the retention limit';
  }

  @override
  String get adminServices => 'Services';

  @override
  String get adminProcessingDescription =>
      'How recordings are split into conversations, matched to speakers and written up. The server checks every value; until one is saved here, its own configuration applies.';

  @override
  String get adminSettingsGroupOther => 'Other';

  @override
  String get adminSettingNotANumber => 'Enter a number.';

  @override
  String get adminSaveProcessing => 'Save changes';

  @override
  String get adminSettingsUnchanged => 'Nothing has changed.';

  @override
  String adminSettingsSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count settings saved.',
      one: '1 setting saved.',
    );
    return '$_temp0';
  }

  @override
  String providerNeedsApiKey(String provider) {
    return '$provider needs an API key.';
  }

  @override
  String providerNeedsModel(String provider) {
    return '$provider needs a model.';
  }

  @override
  String get providerAdvanced => 'Advanced';

  @override
  String get providerTranscriptionEndpointLabel =>
      'Base URL or full transcription endpoint';

  @override
  String get providerLanguageLabel => 'Language (optional)';

  @override
  String get providerLanguageHelp =>
      'A language code the service understands, such as de or en.';

  @override
  String get providerResponseFormatLabel => 'Response format';

  @override
  String get providerSkipThinking => 'Skip the model’s thinking step';

  @override
  String get providerSkipThinkingHelp =>
      'Faster, and avoids a reply cut off before it starts.';

  @override
  String get providerExtraBodyLabel => 'Extra request JSON';

  @override
  String get providerExtraBodyHelp =>
      'Merged into every request, for provider fields NeoRecall does not set itself.';

  @override
  String get providerExtraBodyInvalid => 'This must be a JSON object.';

  @override
  String get providerClearKey => 'Remove the key saved here';

  @override
  String get providerKeySourceSaved =>
      'The key was saved here and is stored encrypted on the server.';

  @override
  String get providerKeySourceServer =>
      'A key is set in the server’s own configuration. One entered here is used instead.';

  @override
  String get providerReset => 'Use the server’s own configuration';

  @override
  String get providerResetTitle => 'Use the server’s own configuration?';

  @override
  String get providerResetBody =>
      'Everything saved here — services, models, addresses and keys — is removed, and the server goes back to what its .env file says.';

  @override
  String get providerResetConfirm => 'Remove and use .env';

  @override
  String get providerResetDone =>
      'The server uses its own configuration again.';

  @override
  String get installNextAccount =>
      'Next, create your account. The first account on this server is its admin, and the app then asks which services transcribe your recordings and write your memories.';

  @override
  String get securityDeleteAdminBlocked =>
      'Admin accounts can’t delete themselves, so this server always has someone who can run it. Whoever runs the server revokes admin first with “neorecall admin revoke <username>”.';

  @override
  String get adminSettingVoiceMatchThreshold => 'Voice match threshold';

  @override
  String get adminSettingVoiceMatchMargin => 'Voice runner-up margin';

  @override
  String get adminSettingVoiceEnrollFloor => 'New-person enrollment floor';

  @override
  String get adminSettingVoiceEnrollMinimumMs =>
      'Speech required to enroll a person (ms)';

  @override
  String get adminSettingVoiceRepairThreshold =>
      'Duplicate-repair threshold (re-detect)';

  @override
  String get adminSettingSpeakerClusterThreshold =>
      'Speaker match threshold (higher = more speakers)';

  @override
  String get adminSettingSpeakerClusterMergeThreshold =>
      'Merge two speakers when this alike';

  @override
  String get adminSettingSpeakerMinimumTurnMs =>
      'Shortest speech that may create a speaker (ms)';

  @override
  String get adminSettingDiarizationClusterDistance =>
      'Diarization grouping distance (higher = fewer speakers)';

  @override
  String get adminSettingSpeakerClusterMargin =>
      'Speaker cluster runner-up margin';

  @override
  String get adminSettingSpeakerContinuityGapMs =>
      'Speaker continuity gap (ms)';

  @override
  String get adminSettingSpeakerClusterContinuityThreshold =>
      'Speaker continuity threshold';

  @override
  String get adminSettingAudioPreprocessEnabled =>
      'Condition audio before transcription';

  @override
  String get adminSettingAudioPreprocessHighpassHz =>
      'High-pass filter (Hz, 0 = off)';

  @override
  String get adminSettingAudioPreprocessDenoiseDb => 'Noise reduction (dB)';

  @override
  String get adminSettingAudioPreprocessMaxGain => 'Maximum level gain';

  @override
  String get adminSettingDedupeTokenSimilarity => 'Token dedupe similarity';

  @override
  String get adminSettingDedupeTimeToleranceMs => 'Dedupe time tolerance (ms)';

  @override
  String get adminSettingTranscriptRepetitionMinimumRepeats =>
      'ASR repetition minimum repeats';

  @override
  String get adminSettingTranscriptRepetitionMaximumPatternWords =>
      'ASR repetition maximum pattern words';

  @override
  String get adminSettingTranscriptRepetitionMinimumCoverage =>
      'ASR repetition minimum coverage';

  @override
  String get adminSettingTranscriptMaximumWordsPerSecond =>
      'ASR maximum credible words per second';

  @override
  String get adminSettingConversationHardGapMs => 'Conversation hard gap (ms)';

  @override
  String get adminSettingConversationSoftGapMs => 'Conversation soft gap (ms)';

  @override
  String get adminSettingConversationMinimumMs => 'Minimum conversation (ms)';

  @override
  String get adminSettingConversationQuietCloseMs => 'Quiet close delay (ms)';

  @override
  String get adminSettingConversationValleyQuantile =>
      'Embedding valley quantile';

  @override
  String get adminSettingConversationSemanticSimilarityThreshold =>
      'Semantic similarity threshold';

  @override
  String get adminSettingConversationSemanticValleyProminence =>
      'Semantic valley prominence';

  @override
  String get adminSettingConversationSemanticContextSegments =>
      'Semantic context segments';

  @override
  String get adminSettingConversationMaximumMs =>
      'Maximum conversation duration (ms)';

  @override
  String get adminSettingConversationMaximumCharacters =>
      'Maximum conversation characters';

  @override
  String get adminSettingConversationPreviewMinCharacters =>
      'Characters before a live preview';

  @override
  String get adminSettingConversationPreviewRefreshCharacters =>
      'New characters before a preview refresh';

  @override
  String get adminSettingConversationPreviewMinIntervalMs =>
      'Minimum time between previews (ms)';

  @override
  String get adminSettingConversationPreviewFullCharacters =>
      'Characters read in full for a preview';

  @override
  String get adminSettingMinAiAudioMs =>
      'Shortest recording sent to the model (ms)';

  @override
  String get adminSettingMinNewMaterialChars => 'Minimum new characters';

  @override
  String get adminSettingMinMemoryEvidenceMs => 'Minimum memory evidence (ms)';

  @override
  String get adminSettingMinMemoryEvidenceChars =>
      'Minimum memory evidence characters';

  @override
  String get adminSettingMaxConsolidationInputChars =>
      'Maximum consolidation characters';

  @override
  String get adminSettingMaxConsolidationConversations =>
      'Maximum conversations per occasion';

  @override
  String get adminSettingMaxMemoryContinuationCandidates =>
      'Earlier memories considered for continuing';

  @override
  String get adminSettingMemoryContinuationLookbackMs =>
      'Cross-recording memory continuation lookback (ms)';

  @override
  String get adminSettingMaxConsolidationLatencyMs =>
      'Longest wait before writing a memory (ms)';

  @override
  String get adminSettingMemoryOccasionGapMs => 'Occasion gap (ms)';

  @override
  String get adminSettingMemorySettleMs => 'Occasion settle delay (ms)';

  @override
  String get adminSettingMemoryOccasionMaxWaitMs =>
      'Maximum occasion wait (ms)';

  @override
  String get adminSettingMemoryDedupeEnabled =>
      'Merge duplicate memories automatically';

  @override
  String get adminSettingMemoryDedupeSimilarityThreshold =>
      'Duplicate memory similarity threshold';

  @override
  String get adminSettingMemoryDedupeWindowMs =>
      'Duplicate memory time window (ms)';

  @override
  String get adminSettingMemoryDedupeMaxPairsPerRun =>
      'Duplicate memory questions per sweep';

  @override
  String get adminSettingMemoryDedupeNeighbours =>
      'Duplicate memory neighbours considered';

  @override
  String get adminSettingConsolidationMaxFailures =>
      'Attempts before giving up on a memory';

  @override
  String get adminSettingsGroupSpeakers => 'Speakers and voices';

  @override
  String get adminSettingsGroupAudio => 'Audio conditioning';

  @override
  String get adminSettingsGroupTranscript => 'Transcript clean-up';

  @override
  String get adminSettingsGroupConversations => 'Conversation boundaries';

  @override
  String get adminSettingsGroupMemories => 'Memory writing';

  @override
  String get adminServerTooOld =>
      'This server is older than the app and has no Admin page yet. Update the server, then open Admin again.';

  @override
  String adminAccountJoined(String joined) {
    return 'Joined $joined';
  }

  @override
  String get adminStateQueued => 'waiting';

  @override
  String get adminStateRunning => 'running';

  @override
  String get adminStateDone => 'done';

  @override
  String get adminStateFailed => 'failed';

  @override
  String get adminStateCancelled => 'cancelled';

  @override
  String get adminStateReserved => 'reserved';

  @override
  String get adminStateSent => 'sent';

  @override
  String get adminStateStarting => 'starting';

  @override
  String get adminStateReady => 'ready';

  @override
  String get adminStateNotReady => 'not ready';

  @override
  String get adminTriggerManual => 'manual';

  @override
  String get adminTriggerScheduled => 'scheduled';

  @override
  String get adminJobsFilterFailed => 'Failed';

  @override
  String get adminJobsFilterQueued => 'Waiting';

  @override
  String get adminJobsFilterAll => 'All';

  @override
  String get adminNoFailedJobs => 'No failed jobs.';

  @override
  String get adminNoQueuedJobs => 'Nothing is waiting.';

  @override
  String get adminStatFailedJobs => 'Failed jobs';

  @override
  String get adminActorEarlierAdmin => 'An earlier admin';

  @override
  String get providerLanguageInvalid =>
      'Use a language code of at least two letters, such as de or en.';

  @override
  String get settingsGroupAccount => 'Account';

  @override
  String get settingsGroupCapture => 'Capture';

  @override
  String get settingsGroupMemory => 'Memory & AI';

  @override
  String get settingsGroupConnections => 'Connections';

  @override
  String get settingsSearchHint => 'Search all settings';

  @override
  String get settingsSaving => 'Saving…';

  @override
  String get settingsSavedAutomatically => 'Changes save automatically';

  @override
  String get settingsSignOutDescription =>
      'Signs you out of NeoRecall on this device only.';

  @override
  String settingsSearchNoMatch(String query) {
    return 'No setting matches “$query”.';
  }

  @override
  String settingsSearchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count matches',
      one: '1 match',
    );
    return '$_temp0';
  }

  @override
  String settingsSaveFailed(String error) {
    return 'Could not save the change: $error';
  }

  @override
  String get adminUpdatesTitle => 'Updates';

  @override
  String get adminUpdatesHint =>
      'NeoRecall updates itself from GitHub. Your recordings, memories and settings are kept.';

  @override
  String get adminUpdateChannel => 'Channel';

  @override
  String get adminUpdateChannelHint =>
      'Stable follows main. Beta gets new features first.';

  @override
  String get adminUpdateChannelStable => 'Stable';

  @override
  String get adminUpdateChannelBeta => 'Beta';

  @override
  String get adminUpdateCheckNow => 'Check now';

  @override
  String get adminUpdateNeverChecked => 'Not checked yet';

  @override
  String get adminUpdateUpToDate => 'You have the latest version';

  @override
  String get adminUpdateCheckFailed =>
      'Couldn\'t reach GitHub. Showing the last result.';

  @override
  String get adminUpdateContainerTitle => 'Runs from a container image';

  @override
  String get adminUpdateContainerHint =>
      'Update the image instead of the code inside it. Data on the volume is kept.';

  @override
  String get adminUpdateNotGitTitle => 'Can\'t update itself';

  @override
  String get adminUpdateNotGitHint =>
      'This install did not come from Git. Run neorecall update in a terminal.';

  @override
  String get adminUpdateDetails => 'Details of the last update';

  @override
  String adminUpdateChecked(String time) {
    return 'Checked $time';
  }

  @override
  String adminUpdateReadyTitle(String version) {
    return 'Version $version is ready';
  }

  @override
  String adminUpdateReadySubtitle(String current, String channel) {
    return 'You have $current · $channel channel';
  }

  @override
  String get adminUpdateNow => 'Update now';

  @override
  String get adminUpdateWhatsNew => 'What\'s new';

  @override
  String adminUpdateConfirmTitle(String version) {
    return 'Update to $version?';
  }

  @override
  String get adminUpdateConfirmMessage =>
      'NeoRecall saves a backup, installs the new version and restarts. This takes a few minutes, and recording uploads wait until it is back. If anything fails, it goes back to the current version.';

  @override
  String get adminUpdatingTitle => 'Updating NeoRecall';

  @override
  String adminUpdatingToTitle(String version) {
    return 'Updating to $version';
  }

  @override
  String get adminUpdateReconnecting => 'Restarting NeoRecall…';

  @override
  String get adminUpdateHandsOff =>
      'Nothing to do here. This page reconnects by itself when NeoRecall is back.';

  @override
  String adminUpdateDoneTitle(String version) {
    return 'Updated to $version';
  }

  @override
  String get adminUpdateDoneReloading =>
      'Reloading the app to load the new version…';

  @override
  String get adminUpdateReload => 'Reload';

  @override
  String get adminUpdateFailedTitle => 'The update did not finish';

  @override
  String get adminSearchUpdates => 'Updates';

  @override
  String get adminSearchUpdatesKeywords =>
      'update upgrade version channel beta stable github release new aktualisieren';

  @override
  String get neoRouterTitle => 'NeoRouter';

  @override
  String get neoRouterIntro =>
      'Connect NeoRecall to your NeoRouter once, and it can use every model the router offers for summaries and chat, speech to text and search.';

  @override
  String get neoRouterConnect => 'Connect NeoRouter';

  @override
  String get neoRouterConnectBody =>
      'NeoRouter opens in your browser. Approve NeoRecall there and this server receives its own key. The key is never shown in the app.';

  @override
  String get neoRouterAddressLabel => 'NeoRouter address';

  @override
  String get neoRouterContinue => 'Continue';

  @override
  String neoRouterWaiting(String code) {
    return 'Waiting for your approval in NeoRouter. It should show the code $code.';
  }

  @override
  String get neoRouterOpenAgain => 'Open NeoRouter again';

  @override
  String get neoRouterConnected => 'NeoRouter is connected.';

  @override
  String neoRouterConnectedTo(String address) {
    return 'Connected to $address';
  }

  @override
  String neoRouterUnreachable(String address) {
    return 'NeoRouter at $address cannot be reached right now. Search keeps answering from keywords; summaries and transcription wait and try again.';
  }

  @override
  String get neoRouterRoleLlm => 'Summaries and chat';

  @override
  String get neoRouterRoleTranscription => 'Speech to text';

  @override
  String get neoRouterRoleEmbeddings => 'Search embeddings';

  @override
  String neoRouterModelCount(int models, int auto) {
    String _temp0 = intl.Intl.pluralLogic(
      models,
      locale: localeName,
      other: '$models models',
      one: '1 model',
    );
    String _temp1 = intl.Intl.pluralLogic(
      auto,
      locale: localeName,
      other: '$auto auto models',
      one: '1 auto model',
    );
    return '$_temp0 and $_temp1 available';
  }

  @override
  String neoRouterNotAllowed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more models are not allowed for this key',
      one: '1 more model is not allowed for this key',
    );
    return '$_temp0';
  }

  @override
  String get neoRouterNoModels => 'NeoRouter has no models for this yet.';

  @override
  String neoRouterRoleFailed(String reason) {
    return 'NeoRouter refused this kind of work: $reason';
  }

  @override
  String get neoRouterEmbeddingsNote =>
      'Changing this rebuilds the search index in the background.';

  @override
  String get neoRouterDisconnect => 'Disconnect';

  @override
  String get neoRouterDisconnectTitle => 'Disconnect NeoRouter?';

  @override
  String get neoRouterDisconnectBody =>
      'NeoRecall forgets the key and goes back to the services in the server\'s own configuration.';

  @override
  String neoRouterSignInFailed(String reason) {
    return 'Connecting to NeoRouter failed: $reason';
  }

  @override
  String get neoRouterSignInTimedOut =>
      'NeoRouter was not approved in time. Start again.';

  @override
  String get serviceEmailTitle => 'Email';

  @override
  String get serviceEmailIntro =>
      'Password resets and email confirmations are sent this way.';

  @override
  String get serviceEmailSendWith => 'Send service email with';

  @override
  String get serviceEmailServerSettings =>
      'Server settings (SMTP from the environment)';

  @override
  String get serviceEmailUnavailableMailbox =>
      'A mailbox NeoRouter no longer allows';

  @override
  String get serviceEmailChosenMailbox => 'The chosen NeoRouter mailbox';

  @override
  String get serviceEmailOff =>
      'Email is turned off in NeoRouter. To send from a mailbox, turn it on there under Extensions.';

  @override
  String get serviceEmailOffUsingServer =>
      'Email is turned off in NeoRouter, so service email is sent with the server settings. To use the mailbox again, turn email on in NeoRouter under Extensions.';

  @override
  String get serviceEmailOffNotSent =>
      'Email is turned off in NeoRouter, so no service email is sent. Turn it on there under Extensions.';

  @override
  String get serviceEmailNoMailbox =>
      'To use a NeoRouter mailbox, allow this app to send from it in NeoRouter under API keys → Email access.';

  @override
  String get serviceEmailSaved => 'Service email setting saved.';

  @override
  String get serviceEmailSendTest => 'Send test email';

  @override
  String serviceEmailTestSent(String address) {
    return 'Test email sent to $address.';
  }

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authResetTitle => 'Reset password';

  @override
  String get authResetDescription =>
      'Enter your username or account email. A reset link is sent to the email on the account.';

  @override
  String get authResetAccountLabel => 'Username or email';

  @override
  String get authResetAccountMissing => 'Enter your username or email.';

  @override
  String get authResetSubmit => 'Send link';

  @override
  String get authResetSent =>
      'If that account has an email address, a reset link is on its way.';

  @override
  String qrSignInWaiting(String device) {
    return 'Approve the sign-in on $device.';
  }

  @override
  String get qrSignInNewCode => 'New code';

  @override
  String get qrSignInDeclined => 'The sign-in was declined on the phone.';

  @override
  String get qrSignInUnavailable => 'The server sent no usable sign-in code.';

  @override
  String get qrApproveEyebrow => 'QR SIGN-IN';

  @override
  String get qrApproveCardTitle => 'Sign in another device';

  @override
  String get qrApproveCardDescription =>
      'Scan the QR code on the sign-in screen of a computer or browser to sign it in to your account.';

  @override
  String get qrApproveScanAction => 'Scan QR code';

  @override
  String get qrApproveDialogTitle => 'Approve this sign-in?';

  @override
  String qrApproveRequestedAt(String time) {
    return 'Requested at $time';
  }

  @override
  String get qrApproveWarning =>
      'This device gets full access to your account. Approve only a code you opened yourself.';

  @override
  String get qrApproveAction => 'Approve';

  @override
  String get qrApproveDecline => 'Decline';

  @override
  String get qrApproveDone => 'The other device is signing in.';

  @override
  String get qrScanTitle => 'Scan QR code';

  @override
  String get qrScanPrimeTitle => 'Camera access';

  @override
  String get qrScanPrimeBody =>
      'NeoRecall uses the camera only to read the sign-in code. Nothing is recorded.';

  @override
  String get qrScanPrimeAllow => 'Open camera';

  @override
  String get qrScanHint =>
      'Point the camera at the code on the sign-in screen.';

  @override
  String get qrScanWrongCode => 'That is not a NeoRecall sign-in code.';

  @override
  String get qrScanDeniedTitle => 'Camera access is off';

  @override
  String get qrScanDeniedBodyIos =>
      'Allow camera access for NeoRecall in Settings.';

  @override
  String get qrScanDeniedBodyAndroid =>
      'Allow camera access in Android settings: Apps, NeoRecall, Permissions.';

  @override
  String get qrScanOpenSettings => 'Open Settings';

  @override
  String get qrScanFailedTitle => 'The camera could not start';

  @override
  String get qrScanFailedBody =>
      'Close other apps that use the camera and try again.';

  @override
  String get authSignInHeading => 'Sign in to NeoRecall';

  @override
  String get authSignInWithPhoneSubtitle =>
      'Scan with your phone or use your password.';

  @override
  String get authOrUsePassword => 'or use your password';

  @override
  String get authUsernameOrEmailLabel => 'Username or email';

  @override
  String authSigningInTo(String host) {
    return 'Signing in to $host';
  }

  @override
  String get authChangeServer => 'Change server';

  @override
  String get authForgotAskAdmin =>
      'Forgot your password? Ask your server administrator.';

  @override
  String get qrScanOnPhoneTitle => 'Scan with NeoRecall on your phone';

  @override
  String get qrScanOnPhoneInstructions =>
      'On a signed-in phone, open Settings › Security, tap Scan QR code and approve the sign-in.';

  @override
  String qrRefreshesIn(int seconds) {
    return 'Refreshes in $seconds s';
  }

  @override
  String get qrWaitingForCode => 'Waiting for a code';

  @override
  String get qrShowCode => 'Show QR code';

  @override
  String get securityExportConfirmTitle => 'Download a copy of your data';

  @override
  String get securitySessionsEyebrow => 'SIGNED-IN DEVICES';

  @override
  String get securitySessionsDescription =>
      'Every app and browser signed in to this account.';

  @override
  String get securitySessionsCurrent => 'This device';

  @override
  String get securitySessionsRevoke => 'Sign out';

  @override
  String get securitySessionsSignOutEverywhere => 'Sign out everywhere';

  @override
  String get securitySessionsEmpty => 'No devices are signed in.';

  @override
  String get securitySessionsUnknownDevice => 'Unknown device';

  @override
  String securitySessionsSince(String date) {
    return 'Signed in $date';
  }

  @override
  String get securitySessionsConfirmTitle => 'Sign out everywhere?';

  @override
  String get securitySessionsConfirmBody =>
      'Every device, this one included, is signed out and has to sign in again.';

  @override
  String get securityEmailEyebrow => 'EMAIL';

  @override
  String get securityEmailNone => 'No email address';

  @override
  String get securityEmailUnconfirmed => 'Not confirmed yet';

  @override
  String securityEmailPending(String email) {
    return 'Waiting for confirmation: $email';
  }

  @override
  String get securityEmailChange => 'Change email';

  @override
  String get securityEmailResend => 'Send the link again';

  @override
  String get securityEmailNewTitle => 'New email address';

  @override
  String get securityEmailNewMessage =>
      'A confirmation link goes to the new address. The current one stays until that link is opened.';

  @override
  String securityEmailConfirmMessage(String email) {
    return 'Change the account email to $email.';
  }

  @override
  String securityEmailSent(String email) {
    return 'Confirmation link sent to $email.';
  }

  @override
  String securityEmailChanged(String email) {
    return 'The account email is now $email.';
  }

  @override
  String get adminDelete => 'Delete';

  @override
  String adminDeleteTitle(String username) {
    return 'Delete $username?';
  }

  @override
  String adminDeleteBody(String username) {
    return 'This permanently deletes $username with every recording, transcript, memory, file and signed-in session. It cannot be undone.';
  }

  @override
  String adminDeletedNotice(String username) {
    return '$username was deleted.';
  }

  @override
  String get adminCannotDeleteSelf =>
      'Delete your own account from Settings › Security.';

  @override
  String get adminCannotDeleteAdmin =>
      'Revoke admin first with “neorecall admin revoke <username>”.';

  @override
  String get shareMomentAction => 'Share';

  @override
  String get shareMomentTitle => 'Share a moment';

  @override
  String get shareMomentWhat => 'What they will see';

  @override
  String get shareMomentPartSummary => 'Title and summary';

  @override
  String get shareMomentPartSummaryDetail =>
      'What the moment was about, with its topics';

  @override
  String get shareMomentPartTasks => 'Tasks and promises';

  @override
  String get shareMomentPartTasksDetail => 'Ones you finished show as done';

  @override
  String get shareMomentPartLines => 'Transcript lines';

  @override
  String shareMomentLinesPicked(int picked, int total) {
    return '$picked of $total lines picked';
  }

  @override
  String get shareMomentLinesLoading => 'Loading lines…';

  @override
  String get shareMomentChooseLines => 'Choose lines';

  @override
  String get shareMomentHideNames => 'Hide names';

  @override
  String get shareMomentHideNamesDetail =>
      'Speakers show as Speaker 1, Speaker 2, and your name isn’t shown';

  @override
  String get shareMomentExpiry => 'Link works for';

  @override
  String get shareMomentExpiry1d => '1 day';

  @override
  String get shareMomentExpiry7d => '7 days';

  @override
  String get shareMomentExpiry30d => '30 days';

  @override
  String get shareMomentExpiryNever => 'Until I stop it';

  @override
  String get shareMomentAccess => 'Who can open it';

  @override
  String get shareMomentAccessAnyone => 'Anyone with the link';

  @override
  String get shareMomentAccessCode => 'Needs a code';

  @override
  String get shareMomentCreate => 'Create link';

  @override
  String get shareMomentNothingPicked => 'Pick at least one part to share.';

  @override
  String get shareMomentReady => 'Link ready';

  @override
  String get shareMomentCopy => 'Copy';

  @override
  String get shareMomentCopied => 'Copied';

  @override
  String shareMomentCode(String code) {
    return 'Code: $code. Send it separately from the link.';
  }

  @override
  String get shareMomentSnapshotNote =>
      'Only what you picked is in the link. Later changes to the moment don’t change it.';

  @override
  String get shareMomentLocalOnly =>
      'This address may only work on your own network. To share with people elsewhere, give NeoRecall a public address.';

  @override
  String shareMomentLinks(int count) {
    return 'Your links for this moment ($count)';
  }

  @override
  String get shareMomentStop => 'Stop sharing';

  @override
  String get shareMomentStopConfirm =>
      'Anyone who opens this link will see that it no longer works.';

  @override
  String shareMomentStatusUntil(String date) {
    return 'Works until $date';
  }

  @override
  String get shareMomentStatusNoExpiry => 'Works until you stop it';

  @override
  String get shareMomentStatusStopped => 'Stopped';

  @override
  String get shareMomentStatusExpired => 'Expired';

  @override
  String get shareMomentStatusLocked => 'Locked after too many wrong codes';

  @override
  String shareMomentViews(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Opened $count times',
      one: 'Opened once',
      zero: 'Not opened yet',
    );
    return '$_temp0';
  }

  @override
  String get shareMomentLoadFailed => 'Couldn’t load this moment’s lines.';

  @override
  String get appUpdateTitle => 'APP UPDATES';

  @override
  String appUpdateAvailable(String version) {
    return 'NeoRecall $version is available.';
  }

  @override
  String get appUpdateUpToDate => 'NeoRecall is up to date.';

  @override
  String get appUpdateNow => 'Update now';

  @override
  String get appUpdateNotNow => 'Not now';

  @override
  String get appUpdateRetry => 'Retry';

  @override
  String get appUpdateCheckNow => 'Check now';

  @override
  String get appUpdateDownloading => 'Downloading update…';

  @override
  String get appUpdateVerifying => 'Checking the download…';

  @override
  String get appUpdateInstalling => 'Installing update…';

  @override
  String appUpdateStatus(String installed, String checked) {
    return 'Installed $installed · checked $checked';
  }

  @override
  String get appUpdateNeverChecked => 'not yet';

  @override
  String get appUpdateStable => 'Stable';

  @override
  String get appUpdateBeta => 'Beta';

  @override
  String get appUpdateCheckAutomatically => 'Check for updates automatically';

  @override
  String get appUpdateCheckFailed =>
      'Couldn’t check for updates. Try again in a moment.';

  @override
  String get appUpdateNotSigned =>
      'This release has no signed manifest, so it can’t be installed from here.';

  @override
  String get appUpdateVerificationFailed =>
      'The download didn’t match the signed release and was discarded.';

  @override
  String appUpdateDownloadFailed(int status) {
    return 'The update couldn’t be downloaded (HTTP $status).';
  }

  @override
  String appUpdateInstallFailed(String detail) {
    return 'The update couldn’t be installed: $detail';
  }

  @override
  String get appUpdateInstallFailedPlain => 'The update couldn’t be installed.';

  @override
  String get settingsAppearanceTitle => 'Appearance';

  @override
  String get settingsAppearanceDescription =>
      'Match your device or keep the interface light or dark.';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsFestiveThemesTitle => 'Festive themes';

  @override
  String get settingsFestiveThemesDescription =>
      'Show subtle seasonal effects during holidays and winter.';

  @override
  String get securityRemoveKeyTitle => 'Remove security key';

  @override
  String securityRemoveKeyMessage(String label) {
    return 'Remove \"$label\"? You will no longer be able to sign in with it.';
  }

  @override
  String get dongleUsbActive => 'USB audio active';

  @override
  String get dongleUsbIdle => 'USB ready';

  @override
  String get dongleModeEyebrow => 'AUDIO ROUTING';

  @override
  String get dongleModeAuto => 'Auto';

  @override
  String get dongleModeA2dp => 'Stereo';

  @override
  String get dongleModeHfp => 'Call';

  @override
  String get dongleModeAutoNote =>
      'Stereo playback by default; switches to hands-free automatically when your computer opens the microphone.';

  @override
  String get dongleHeadphonesEmpty =>
      'Put your Bluetooth headphones in pairing mode, then tap Find.';

  @override
  String get dongleHeadphonesForget => 'Forget saved headphones';

  @override
  String get dongleFirmwareEyebrow => 'FIRMWARE';

  @override
  String dongleFirmwareVersion(String version) {
    return 'Version $version';
  }

  @override
  String get dongleFirmwareInstall => 'Install local file (.bin)';

  @override
  String get dongleFirmwareCheck => 'Check for updates';

  @override
  String get dongleFirmwareChecking => 'Checking for updates…';

  @override
  String get dongleFirmwareUpToDate => 'Your dongle is up to date.';

  @override
  String dongleFirmwareInstallVersion(String version) {
    return 'Update to v$version';
  }

  @override
  String get dongleFirmwarePreparing => 'Preparing update…';

  @override
  String dongleFirmwareUploading(int percent) {
    return 'Transferring update ($percent%)…';
  }

  @override
  String get dongleFirmwareVerifying => 'Verifying checksum and restarting…';

  @override
  String get dongleFirmwareComplete =>
      'Update installed. The dongle is restarting.';

  @override
  String dongleFirmwareFailed(String error) {
    return 'Update failed: $error';
  }
}
