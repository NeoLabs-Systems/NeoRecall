import 'package:material_ui/material_ui.dart';

import '../../main_controller.dart';
import '../../main_shared.dart';
import '../../main_spacing.dart';

/// The stacked body every settings section sits in inside [NeoSettingsPageView].
///
/// Cards are spaced by this column rather than by each section remembering a
/// gap after itself — the same rule the general/recording panes use, so
/// Security, Integrations and Watch line up with the rest of Settings.
class SettingsSectionList extends StatelessWidget {
  const SettingsSectionList({
    super.key,
    required this.controller,
    required this.children,
  });

  final NeoRecallController controller;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[
      if (controller.error != null)
        InlineMessage(message: controller.error!, error: true),
      ...children,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < blocks.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AppSpacing.sm + 2),
          blocks[i],
        ],
      ],
    );
  }
}
