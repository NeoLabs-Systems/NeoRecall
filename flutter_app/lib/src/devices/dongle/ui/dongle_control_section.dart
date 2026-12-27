import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/gen/app_l10n.dart';
import '../../../../main_shared.dart';
import '../../../../main_spacing.dart';
import '../../../../main_theme.dart';
import '../../../record/record_controls.dart';
import '../../../record/source_picker.dart';
import '../dongle_connector.dart';
import '../dongle_protocol.dart';

/// Modular control & BLE OTA section embedded inside the shared Device Sheet
/// whenever the connected wearable is a NeoRecall Dongle.
///
/// Reuses [SectionCard], [DeviceRow], [CaptureStatusPill], [InlineMessage],
/// and [SegmentedButton] so the Dongle matches the rest of NeoRecall without
/// duplicating any wearable discovery, connection, or recording flow.
class DongleControlSection extends StatelessWidget {
  const DongleControlSection({
    super.key,
    required this.dongle,
    this.pickFirmwareFile,
  });

  final DongleControlController dongle;

  /// Optional override for picking a `.bin` firmware image (used in widget tests).
  final Future<Uint8List?> Function()? pickFirmwareFile;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final l10n = AppL10n.of(context);
    return AnimatedBuilder(
      animation: dongle,
      builder: (BuildContext context, _) {
        final status = dongle.status;
        final ota = dongle.ota;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _statusPills(palette, l10n, status),
            if (dongle.error.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              InlineMessage(message: dongle.error, error: true),
            ],
            const SizedBox(height: AppSpacing.md),
            _routingCard(l10n, status),
            const SizedBox(height: AppSpacing.sm),
            _headphonesCard(palette, l10n, status),
            const SizedBox(height: AppSpacing.sm),
            _firmwareCard(palette, l10n, status, ota),
          ],
        );
      },
    );
  }

  Widget _statusPills(
    NeoRecallPalette palette,
    AppL10n l10n,
    DongleStatus? status,
  ) {
    final usbActive = status?.usbAudioActive ?? false;
    final hfp = status?.hfpActive ?? false;
    final a2dp = status?.a2dpStreaming ?? false;
    final fw = status?.firmwareVersion ?? '';

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        CaptureStatusPill(
          tint: usbActive ? palette.success : palette.textMuted,
          label: usbActive ? l10n.dongleUsbActive : l10n.dongleUsbIdle,
        ),
        if (hfp)
          CaptureStatusPill(tint: palette.secondary, label: 'HFP')
        else if (a2dp)
          CaptureStatusPill(tint: palette.accent, label: 'A2DP'),
        if (fw.isNotEmpty)
          CaptureStatusPill(tint: palette.textMuted, label: 'v$fw'),
      ],
    );
  }

  Widget _routingCard(AppL10n l10n, DongleStatus? status) {
    final mode = status?.mode ?? DongleAudioMode.auto;
    final interactive = !dongle.isBusy && !dongle.ota.isActive;
    return SectionCard(
      eyebrow: l10n.dongleModeEyebrow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SegmentedButton<DongleAudioMode>(
            segments: <ButtonSegment<DongleAudioMode>>[
              ButtonSegment<DongleAudioMode>(
                value: DongleAudioMode.auto,
                label: Text(l10n.dongleModeAuto),
                icon: const Icon(Icons.auto_mode_rounded, size: 17),
              ),
              ButtonSegment<DongleAudioMode>(
                value: DongleAudioMode.a2dp,
                label: Text(l10n.dongleModeA2dp),
                icon: const Icon(Icons.headphones_rounded, size: 17),
              ),
              ButtonSegment<DongleAudioMode>(
                value: DongleAudioMode.hfp,
                label: Text(l10n.dongleModeHfp),
                icon: const Icon(Icons.headset_mic_rounded, size: 17),
              ),
            ],
            selected: <DongleAudioMode>{mode},
            showSelectedIcon: false,
            onSelectionChanged: interactive
                ? (Set<DongleAudioMode> sel) =>
                      unawaited(dongle.setMode(sel.first))
                : null,
          ),
          if (mode == DongleAudioMode.auto) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Footnote(l10n.dongleModeAutoNote),
          ],
        ],
      ),
    );
  }

  Widget _headphonesCard(
    NeoRecallPalette palette,
    AppL10n l10n,
    DongleStatus? status,
  ) {
    final scanning = dongle.isScanningHeadphones;
    final list = dongle.headphones;
    final busy = dongle.ota.isActive;

    return SectionCard(
      eyebrow: l10n.applianceHeadphonesEyebrow,
      trailing: TextButton.icon(
        onPressed: busy
            ? null
            : () => unawaited(
                scanning
                    ? dongle.stopHeadphoneScan()
                    : dongle.startHeadphoneScan(),
              ),
        icon: scanning
            ? const ButtonSpinner()
            : const Icon(Icons.search_rounded, size: 18),
        label: Text(scanning ? l10n.applianceLooking : l10n.applianceFind),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                l10n.dongleHeadphonesEmpty,
                style: TextStyle(color: palette.textMuted, fontSize: 13),
              ),
            )
          else
            for (final DongleHeadphone hp in list)
              DeviceRow(
                name: hp.displayName,
                detail: hp.connected ? l10n.deviceConnected : hp.mac,
                connected: hp.connected,
                actionLabel: l10n.applianceConnect,
                connectedActionLabel: l10n.applianceDisconnect,
                onAction: busy
                    ? null
                    : () => unawaited(
                        hp.connected
                            ? dongle.disconnectHeadphone()
                            : dongle.connectHeadphone(hp.mac),
                      ),
              ),
          if (status?.hasSavedHeadset ?? false) ...<Widget>[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy
                    ? null
                    : () => unawaited(dongle.forgetHeadphone()),
                icon: const Icon(Icons.link_off_rounded, size: 16),
                label: Text(l10n.dongleHeadphonesForget),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _firmwareCard(
    NeoRecallPalette palette,
    AppL10n l10n,
    DongleStatus? status,
    DongleOtaProgress ota,
  ) {
    final fw = status?.firmwareVersion ?? '';
    return SectionCard(
      eyebrow: l10n.dongleFirmwareEyebrow,
      trailing: fw.isNotEmpty
          ? Text(
              l10n.dongleFirmwareVersion(fw),
              style: monoMetricStyle(palette, size: 11.5),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (ota.isActive) ...<Widget>[
            LinearProgressIndicator(value: ota.fraction),
            const SizedBox(height: AppSpacing.sm),
            Text(
              switch (ota.phase) {
                DongleOtaPhase.preparing => l10n.dongleFirmwarePreparing,
                DongleOtaPhase.uploading => l10n.dongleFirmwareUploading(
                  ((ota.fraction ?? 0) * 100).round(),
                ),
                DongleOtaPhase.verifying => l10n.dongleFirmwareVerifying,
                _ => '',
              },
              style: TextStyle(color: palette.textSecondary, fontSize: 12.5),
            ),
          ] else ...<Widget>[
            if (ota.phase == DongleOtaPhase.complete) ...<Widget>[
              InlineMessage(message: l10n.dongleFirmwareComplete),
              const SizedBox(height: AppSpacing.sm),
            ] else if (ota.phase == DongleOtaPhase.failed &&
                ota.error.isNotEmpty) ...<Widget>[
              InlineMessage(
                message: l10n.dongleFirmwareFailed(ota.error),
                error: true,
              ),
              const SizedBox(height: AppSpacing.sm),
            ] else if (dongle.isUpToDate) ...<Widget>[
              InlineMessage(message: l10n.dongleFirmwareUpToDate),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (dongle.availableUpdate != null)
              FilledButton.icon(
                onPressed: () => unawaited(dongle.downloadAndInstallUpdate()),
                icon: const Icon(Icons.system_update_alt_rounded, size: 18),
                label: Text(
                  l10n.dongleFirmwareInstallVersion(
                    dongle.availableUpdate!.version,
                  ),
                ),
              )
            else
              FilledButton.tonalIcon(
                onPressed: dongle.isCheckingUpdate
                    ? null
                    : () => unawaited(dongle.checkForUpdate()),
                icon: dongle.isCheckingUpdate
                    ? const ButtonSpinner()
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  dongle.isCheckingUpdate
                      ? l10n.dongleFirmwareChecking
                      : l10n.dongleFirmwareCheck,
                ),
              ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => unawaited(_pickAndInstall()),
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: Text(l10n.dongleFirmwareInstall),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickAndInstall() async {
    Uint8List? bytes;
    if (pickFirmwareFile != null) {
      bytes = await pickFirmwareFile!();
    } else {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['bin'],
        withData: true,
      );
      bytes = result?.files.single.bytes;
    }
    if (bytes == null || bytes.isEmpty) return;
    await dongle.installFirmware(bytes);
  }
}
