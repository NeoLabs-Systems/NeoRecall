import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart'
    show
        NeoSettingsCard,
        NeoSettingsListTile,
        NeoSettingsNav,
        NeoSettingsNavItem,
        NeoSettingsNavSection;

import '../../main_controller.dart';
import '../../main_spacing.dart';
import '../../main_theme.dart';
import '../auth/qr_scanner_page.dart';
import '../../l10n/gen/app_l10n.dart';

/// How the Settings pages are grouped in the list. Every page names its group
/// above its title, so it is clear whether a change is about the account, how
/// audio is captured, what is written from it, or another service.
enum SettingsGroup { account, capture, memory, connections }

extension SettingsGroupLabel on SettingsGroup {
  String label(AppL10n l10n) => switch (this) {
    SettingsGroup.account => l10n.settingsGroupAccount,
    SettingsGroup.capture => l10n.settingsGroupCapture,
    SettingsGroup.memory => l10n.settingsGroupMemory,
    SettingsGroup.connections => l10n.settingsGroupConnections,
  };
}

extension SettingsSectionInfo on SettingsSection {
  SettingsGroup get group => switch (this) {
    SettingsSection.general ||
    SettingsSection.security ||
    SettingsSection.usage => SettingsGroup.account,
    SettingsSection.recording ||
    SettingsSection.speakers ||
    SettingsSection.devices ||
    SettingsSection.watch => SettingsGroup.capture,
    SettingsSection.memory ||
    SettingsSection.instructions => SettingsGroup.memory,
    SettingsSection.integrations => SettingsGroup.connections,
  };

  IconData get icon => switch (this) {
    SettingsSection.general => Icons.tune,
    SettingsSection.security => Icons.security,
    SettingsSection.usage => Icons.data_usage_outlined,
    SettingsSection.recording => Icons.graphic_eq_outlined,
    SettingsSection.speakers => Icons.record_voice_over_outlined,
    SettingsSection.devices => Icons.devices_other_outlined,
    SettingsSection.watch => Icons.watch_outlined,
    SettingsSection.memory => Icons.auto_awesome_outlined,
    SettingsSection.instructions => Icons.edit_note_outlined,
    SettingsSection.integrations => Icons.hub_outlined,
  };

  String label(AppL10n l10n) => switch (this) {
    SettingsSection.general => l10n.settingsNavGeneral,
    SettingsSection.security => l10n.settingsNavSecurity,
    SettingsSection.usage => l10n.settingsNavUsage,
    SettingsSection.recording => l10n.settingsNavRecording,
    SettingsSection.speakers => l10n.settingsNavSpeakers,
    SettingsSection.devices => l10n.settingsNavDevices,
    SettingsSection.watch => l10n.settingsNavWatch,
    SettingsSection.memory => l10n.settingsNavMemory,
    SettingsSection.instructions => l10n.settingsNavInstructions,
    SettingsSection.integrations => l10n.settingsNavIntegrations,
  };

  String description(AppL10n l10n) => switch (this) {
    SettingsSection.general => l10n.settingsNavGeneralDescription,
    SettingsSection.security => l10n.settingsNavSecurityDescription,
    SettingsSection.usage => l10n.settingsNavUsageDescription,
    SettingsSection.recording => l10n.settingsNavRecordingDescription,
    SettingsSection.speakers => l10n.settingsNavSpeakersDescription,
    SettingsSection.devices => l10n.settingsNavDevicesDescription,
    SettingsSection.watch => l10n.settingsNavWatchDescription,
    SettingsSection.memory => l10n.settingsNavMemoryDescription,
    SettingsSection.instructions => l10n.settingsNavInstructionsDescription,
    SettingsSection.integrations => l10n.settingsNavIntegrationsDescription,
  };
}

/// The pages this build shows. A watch only pairs with a phone, so offering the
/// page on a desktop would only ever answer "no watch found".
List<SettingsSection> visibleSettingsSections({required bool watchSupported}) =>
    SettingsSection.values
        .where((section) => section != SettingsSection.watch || watchSupported)
        .toList(growable: false);

/// One searchable setting and the page it lives on.
class _SettingsEntry {
  const _SettingsEntry(this.section, this.label, [this.keywords = const []]);

  final SettingsSection section;
  final String Function(AppL10n) label;

  /// Extra English terms people search for, such as "wifi" for the upload
  /// policy.
  final List<String> keywords;

  bool matches(AppL10n l10n, String query) =>
      label(l10n).toLowerCase().contains(query) ||
      keywords.any((keyword) => keyword.contains(query));
}

final List<_SettingsEntry> _settingsEntries = <_SettingsEntry>[
  _SettingsEntry(SettingsSection.general, (l) => l.settingsAppearanceTitle, [
    'appearance',
    'theme',
    'dark',
    'light',
  ]),
  _SettingsEntry(SettingsSection.general, (l) => l.settingsTimezoneLabel, [
    'timezone',
    'clock',
  ]),
  _SettingsEntry(SettingsSection.general, (l) => l.settingsLanguageTitle, [
    'deutsch',
    'english',
  ]),
  _SettingsEntry(SettingsSection.security, (l) => l.securityTwoFactorTitle, [
    '2fa',
    'authenticator',
    'passkey',
    'security key',
    'password',
    'sign out',
    'logout',
  ]),
  if (qrScannerSupported)
    _SettingsEntry(SettingsSection.security, (l) => l.qrApproveCardTitle, [
      'qr',
      'scan',
    ]),
  _SettingsEntry(SettingsSection.recording, (l) => l.settingsUnmeteredTitle, [
    'wifi',
    'wi-fi',
    'mobile data',
    'upload',
  ]),
  _SettingsEntry(SettingsSection.recording, (l) => l.settingsScheduleTitle, [
    'schedule',
    'hours',
  ]),
  _SettingsEntry(SettingsSection.recording, (l) => l.settingsSectionRecording, [
    'chunk',
    'overlap',
  ]),
  _SettingsEntry(SettingsSection.recording, (l) => l.settingsVocabularyLabel, [
    'vocabulary',
    'names',
    'spelling',
  ]),
  _SettingsEntry(
    SettingsSection.recording,
    (l) => l.settingsVocabularyCorrectionTitle,
  ),
  _SettingsEntry(
    SettingsSection.recording,
    (l) => l.settingsKeepRawAudioTitle,
    ['raw audio', 'retention', 'delete'],
  ),
  _SettingsEntry(SettingsSection.speakers, (l) => l.settingsDiarizationTitle, [
    'diarization',
  ]),
  _SettingsEntry(
    SettingsSection.speakers,
    (l) => l.settingsRecurringSpeakerTitle,
  ),
  _SettingsEntry(
    SettingsSection.speakers,
    (l) => l.settingsDeferredSpeakerTitle,
  ),
  _SettingsEntry(SettingsSection.memory, (l) => l.settingsConsolidationTitle, [
    'consolidation',
    'interval',
  ]),
  _SettingsEntry(
    SettingsSection.instructions,
    (l) => l.settingsInstructionsGlobalLabel,
    ['prompt', 'instructions'],
  ),
  _SettingsEntry(
    SettingsSection.instructions,
    (l) => l.settingsInstructionsMemoriesLabel,
  ),
  _SettingsEntry(
    SettingsSection.instructions,
    (l) => l.settingsInstructionsSummariesLabel,
  ),
  _SettingsEntry(
    SettingsSection.instructions,
    (l) => l.settingsInstructionsAskLabel,
  ),
  _SettingsEntry(SettingsSection.devices, (l) => l.settingsDevicesTitle, [
    'bluetooth',
    'wearable',
    'pendant',
  ]),
  _SettingsEntry(
    SettingsSection.integrations,
    (l) => l.settingsNavIntegrations,
    ['mcp', 'neocloud', 'nextcloud', 'cloud', 'claude', 'backup'],
  ),
];

/// The Settings page list: a rail beside the open page on wide screens, the
/// whole screen on a phone. A search replaces the list with matching settings.
class SettingsNavigation extends StatelessWidget {
  const SettingsNavigation({
    super.key,
    required this.selected,
    required this.compact,
    required this.onSelected,
    required this.searchController,
    required this.onSearchChanged,
    this.watchSupported = false,
  });

  /// Highlighted in the rail; null while a search is showing.
  final SettingsSection? selected;
  final bool compact;
  final ValueChanged<SettingsSection> onSelected;
  final TextEditingController searchController;
  final VoidCallback onSearchChanged;
  final bool watchSupported;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final palette = neoRecallPaletteOf(context);
    final query = searchController.text.trim();
    final sections = visibleSettingsSections(watchSupported: watchSupported);
    return NeoSettingsNav(
      palette: palette,
      title: l10n.settingsTitle,
      compact: compact,
      selectedId: selected?.name,
      onSelect: (id) {
        final match = sections.where((section) => section.name == id).firstOrNull;
        if (match != null) onSelected(match);
      },
      searchController: searchController,
      searchHint: l10n.settingsSearchHint,
      onSearchChanged: (_) => onSearchChanged(),
      compactSearchResults: query.isEmpty
          ? null
          : SettingsSearchResults(
              query: query,
              watchSupported: watchSupported,
              onSelected: onSelected,
            ),
      sections: <NeoSettingsNavSection>[
        for (final group in SettingsGroup.values)
          NeoSettingsNavSection(
            label: group.label(l10n),
            items: <NeoSettingsNavItem>[
              for (final section in sections)
                if (section.group == group)
                  NeoSettingsNavItem(
                    id: section.name,
                    label: section.label(l10n),
                    icon: section.icon,
                    subtitle: section.description(l10n),
                  ),
            ],
          ),
      ],
    );
  }
}

/// Pages and settings matching a search. Each opens the page it lives on.
class SettingsSearchResults extends StatelessWidget {
  const SettingsSearchResults({
    super.key,
    required this.query,
    required this.watchSupported,
    required this.onSelected,
  });

  final String query;
  final bool watchSupported;
  final ValueChanged<SettingsSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final palette = neoRecallPaletteOf(context);
    final needle = query.toLowerCase();
    final sections = visibleSettingsSections(watchSupported: watchSupported);
    final pageHits = sections
        .where((section) => section.label(l10n).toLowerCase().contains(needle))
        .toList();
    final entryHits = _settingsEntries
        .where(
          (entry) =>
              sections.contains(entry.section) && entry.matches(l10n, needle),
        )
        .toList();
    final total = pageHits.length + entryHits.length;
    if (total == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(
          l10n.settingsSearchNoMatch(query),
          style: TextStyle(color: palette.textSecondary, height: 1.45),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            l10n.settingsSearchResultCount(total),
            style: TextStyle(color: palette.textSecondary, fontSize: 13),
          ),
        ),
        NeoSettingsCard(
          palette: palette,
          children: <Widget>[
            for (final section in pageHits)
              NeoSettingsListTile(
                palette: palette,
                icon: section.icon,
                title: section.label(l10n),
                subtitle: section.group.label(l10n),
                onTap: () => onSelected(section),
              ),
            for (final entry in entryHits)
              NeoSettingsListTile(
                palette: palette,
                icon: entry.section.icon,
                title: entry.label(l10n),
                subtitle:
                    '${entry.section.group.label(l10n)} › '
                    '${entry.section.label(l10n)}',
                onTap: () => onSelected(entry.section),
              ),
          ],
        ),
      ],
    );
  }
}
