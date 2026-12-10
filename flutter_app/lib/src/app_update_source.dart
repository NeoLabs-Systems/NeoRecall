import 'package:intl/intl.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart'
    show NeoAppUpdateSource, NeoAppUpdateStrings;

import '../l10n/gen/app_l10n.dart';
import 'install/local_runtime_app.dart';

/// Where NeoRecall's app releases live, for the shared NeoLabs updater. The
/// Android app has no native installer channel, so only desktop builds update
/// themselves.
final NeoAppUpdateSource neoRecallUpdateSource = NeoAppUpdateSource(
  repository: 'NeoLabs-Systems/NeoRecall',
  manifestPrefix: 'neorecall-release-manifest-',
  publicKey: neoRecallRuntimeApp.publicKey,
);

NeoAppUpdateStrings neoRecallUpdateStrings(AppL10n strings) =>
    NeoAppUpdateStrings(
      available: strings.appUpdateAvailable,
      upToDate: strings.appUpdateUpToDate,
      updateNow: strings.appUpdateNow,
      notNow: strings.appUpdateNotNow,
      retry: strings.appUpdateRetry,
      checkNow: strings.appUpdateCheckNow,
      downloading: strings.appUpdateDownloading,
      verifying: strings.appUpdateVerifying,
      installing: strings.appUpdateInstalling,
      status: strings.appUpdateStatus,
      neverChecked: strings.appUpdateNeverChecked,
      checkedAt: (time) =>
          DateFormat.yMMMd(strings.localeName).add_Hm().format(time.toLocal()),
      stable: strings.appUpdateStable,
      beta: strings.appUpdateBeta,
      checkAutomatically: strings.appUpdateCheckAutomatically,
      checkFailed: (status, detail) => strings.appUpdateCheckFailed,
      notSigned: strings.appUpdateNotSigned,
      verificationFailed: strings.appUpdateVerificationFailed,
      downloadFailed: strings.appUpdateDownloadFailed,
      installFailed: (detail) => detail == null
          ? strings.appUpdateInstallFailedPlain
          : strings.appUpdateInstallFailed(detail),
      allowUnknownApps: strings.appUpdateInstallFailedPlain,
    );
