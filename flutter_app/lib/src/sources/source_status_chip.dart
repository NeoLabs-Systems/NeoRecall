import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_l10n.dart';
import '../../main_theme.dart';

enum _SourceStatusTone { connected, error, unavailable, disabled }

class SourceStatusChip extends StatelessWidget {
  const SourceStatusChip({
    super.key,
    required this.label,
    this.color,
  }) : _tone = null;

  const SourceStatusChip._({
    required this.label,
    required _SourceStatusTone tone,
  }) : color = null,
       _tone = tone;

  final String label;
  final Color? color;
  final _SourceStatusTone? _tone;

  // The label is resolved by the caller rather than stored: these factories are
  // the only place the four status words appear, and they need the translations
  // the caller's context carries.
  factory SourceStatusChip.connected(AppL10n l10n) => SourceStatusChip._(
    label: l10n.sourceStatusConnected,
    tone: _SourceStatusTone.connected,
  );

  factory SourceStatusChip.error(AppL10n l10n) => SourceStatusChip._(
    label: l10n.sourceStatusError,
    tone: _SourceStatusTone.error,
  );

  factory SourceStatusChip.unavailable(AppL10n l10n) => SourceStatusChip._(
    label: l10n.sourceStatusNotConfigured,
    tone: _SourceStatusTone.unavailable,
  );

  factory SourceStatusChip.disabled(AppL10n l10n) => SourceStatusChip._(
    label: l10n.sourceStatusPaused,
    tone: _SourceStatusTone.disabled,
  );

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final resolvedColor =
        color ??
        switch (_tone) {
          _SourceStatusTone.connected => palette.success,
          _SourceStatusTone.error => palette.danger,
          _SourceStatusTone.unavailable => palette.textMuted,
          _SourceStatusTone.disabled => palette.warning,
          null => palette.textMuted,
        };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: resolvedColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: resolvedColor.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: resolvedColor,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
