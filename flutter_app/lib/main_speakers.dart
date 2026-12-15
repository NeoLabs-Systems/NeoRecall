import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

import 'main_controller.dart';
import 'main_shared.dart';
import 'main_spacing.dart';
import 'main_theme.dart';
import 'src/models/speaker.dart';
import 'src/widgets/selection_mixin.dart';
import 'l10n/gen/app_l10n.dart';

class SpeakersScreen extends StatefulWidget {
  const SpeakersScreen({
    super.key,
    required this.controller,
    this.embedded = false,
  });

  /// True when Library owns the page title and padding.
  final bool embedded;

  final NeoRecallController controller;

  @override
  State<SpeakersScreen> createState() => _SpeakersScreenState();
}

class _SpeakersScreenState extends State<SpeakersScreen>
    with SelectionMixin<SpeakersScreen> {
  AudioPlayer? _player;
  StreamSubscription<void>? _completeSubscription;
  String? _playingSpeakerId;
  bool _loadingPreview = false;
  bool _reevaluating = false;

  NeoRecallController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _completeSubscription?.cancel();
    final player = _player;
    if (player != null) unawaited(player.dispose());
    super.dispose();
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    _completeSubscription = player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingSpeakerId = null);
    });
    return player;
  }

  Future<void> _rename(BuildContext context, String id, String current) async {
    final field = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppL10n.of(context).speakersRenameTitle),
        content: TextField(
          controller: field,
          autofocus: true,
          decoration: InputDecoration(
            labelText: AppL10n.of(context).speakersDisplayNameLabel,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppL10n.of(context).actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text.trim()),
            child: Text(AppL10n.of(context).actionSave),
          ),
        ],
      ),
    );
    field.dispose();
    if (value?.isNotEmpty ?? false) await controller.renameSpeaker(id, value!);
  }

  Future<void> _merge(
    BuildContext context,
    String targetId,
    List<RecallSpeaker> speakers,
  ) async {
    final sourceId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(AppL10n.of(context).speakersMergeIntoTitle),
        children: speakers
            .where((speaker) => speaker.id != targetId)
            .map(
              (speaker) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, speaker.id),
                child: Text(
                  speaker.name ?? AppL10n.of(context).speakersUnnamed,
                ),
              ),
            )
            .toList(),
      ),
    );
    if (sourceId != null) await controller.mergeSpeaker(targetId, sourceId);
  }

  Future<void> _deleteSelected() async {
    final ids = selectedIds;
    if (ids.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppL10n.of(context).speakersDeleteManyTitle(ids.length)),
        content: Text(AppL10n.of(context).speakersDeleteManyBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppL10n.of(context).actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppL10n.of(context).actionDelete),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final strings = AppL10n.of(context);
    await runBulkAction(
      controller.bulkDeleteSpeakers,
      success: (deleted) => strings.speakersDeleted(deleted.length),
      failure: (error) => strings.speakersDeleteFailed(error.toString()),
    );
  }

  Future<void> _mergeSelected() async {
    final ids = selectedIds;
    if (ids.length < 2) return;
    final selectedSpeakers = controller.speakers
        .where((speaker) => ids.contains(speaker.id))
        .toList();
    final targetId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(AppL10n.of(context).speakersCombineTargetTitle),
        children: selectedSpeakers
            .map(
              (speaker) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, speaker.id),
                child: Text(
                  speaker.name ?? AppL10n.of(context).speakersUnnamed,
                ),
              ),
            )
            .toList(),
      ),
    );
    if (targetId == null || !mounted) return;
    final sourceIds = ids.where((id) => id != targetId).toList();
    final strings = AppL10n.of(context);
    await runBulkAction(
      (_) => controller.mergeSpeakers(targetId, sourceIds),
      success: (_) => strings.speakersCombined(sourceIds.length + 1),
      failure: (error) => strings.speakersCombineFailed(error.toString()),
    );
  }

  Future<void> _reevaluateSpeakers() async {
    if (_reevaluating) return;
    setState(() => _reevaluating = true);
    try {
      final result = await controller.reevaluateSpeakers();
      if (!mounted) return;
      final merged = result['mergedCount'] as int? ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            merged == 0
                ? AppL10n.of(context).speakersUpToDate
                : AppL10n.of(context).speakersMergedCount(merged),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppL10n.of(context).speakersReevaluateFailed(error.toString()),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _reevaluating = false);
    }
  }

  Future<void> _togglePreview(RecallSpeaker speaker) async {
    if (_loadingPreview || !speaker.hasPreview) return;
    final player = _ensurePlayer();
    if (_playingSpeakerId == speaker.id) {
      if (player.state == PlayerState.playing) {
        await player.pause();
        if (mounted) setState(() {});
        return;
      }
      if (player.state == PlayerState.paused) {
        await player.resume();
        if (mounted) setState(() {});
        return;
      }
    }
    setState(() {
      _loadingPreview = true;
      _playingSpeakerId = speaker.id;
    });
    try {
      await player.stop();
      await player.play(
        BytesSource(
          await controller.api.speakerPreview(speaker.id),
          mimeType: 'audio/wav',
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _playingSpeakerId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppL10n.of(context).speakersPreviewFailed(error.toString()),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  /// Re-evaluate and multi-select — the two things this page can do, kept in
  /// one place so the standalone header and Library's row cannot diverge.
  Widget _actions() => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Tooltip(
        message: AppL10n.of(context).speakersReevaluateTooltip,
        child: IconButton.filledTonal(
          onPressed: selecting || _reevaluating ? null : _reevaluateSpeakers,
          icon: _reevaluating
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome_rounded, size: 18),
        ),
      ),
      const SizedBox(width: 6),
      if (selecting)
        TextButton(
          onPressed: exitSelect,
          child: Text(AppL10n.of(context).actionDone),
        )
      else
        TextButton.icon(
          onPressed: controller.speakers.isEmpty ? null : () => enterSelect(),
          icon: const Icon(Icons.checklist_rounded, size: 18),
          label: Text(AppL10n.of(context).actionSelect),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final visibleSpeakers = controller.speakers;
    final allSpeakersSelected =
        visibleSpeakers.isNotEmpty &&
        visibleSpeakers.every((speaker) => isSelected(speaker.id));
    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: ListView(
        padding: widget.embedded
            ? const EdgeInsets.only(bottom: 40)
            : const EdgeInsets.fromLTRB(24, 24, 24, 48),
        children: <Widget>[
          if (widget.embedded)
            Align(alignment: Alignment.centerRight, child: _actions())
          else
            ScreenHeader(
              title: AppL10n.of(context).navSpeakers,
              description: AppL10n.of(context).speakersDescription,
              trailing: _actions(),
            ),
          const SizedBox(height: 12),
          if (selecting) ...<Widget>[
            _SpeakerSelectionBar(
              count: selectedCount,
              onSelectAll: allSpeakersSelected
                  ? null
                  : () =>
                        selectAll(visibleSpeakers.map((speaker) => speaker.id)),
              onDelete: _deleteSelected,
              onMerge: selectedCount >= 2 ? _mergeSelected : null,
            ),
            const SizedBox(height: 14),
          ],
          if (visibleSpeakers.isEmpty)
            AppPanel(
              child: EmptyState(
                icon: Icons.record_voice_over_outlined,
                title: AppL10n.of(context).speakersEmptyTitle,
                message: AppL10n.of(context).speakersEmptyMessage,
              ),
            )
          else
            AppPanel(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.panel - 1),
                child: Column(
                  children: <Widget>[
                    for (
                      var index = 0;
                      index < visibleSpeakers.length;
                      index++
                    ) ...<Widget>[
                      _SpeakerRow(
                        speaker: visibleSpeakers[index],
                        palette: palette,
                        selecting: selecting,
                        selected: isSelected(visibleSpeakers[index].id),
                        onTap: selecting
                            ? () => toggleSelect(visibleSpeakers[index].id)
                            : null,
                        onLongPress: () =>
                            enterSelect(visibleSpeakers[index].id),
                        playing:
                            _playingSpeakerId == visibleSpeakers[index].id &&
                            _player?.state == PlayerState.playing,
                        loading:
                            _loadingPreview &&
                            _playingSpeakerId == visibleSpeakers[index].id,
                        onPreview: () => _togglePreview(visibleSpeakers[index]),
                        onMatchingChanged: (value) =>
                            controller.setSpeakerMatching(
                              visibleSpeakers[index].id,
                              value,
                            ),
                        onRename: () => _rename(
                          context,
                          visibleSpeakers[index].id,
                          visibleSpeakers[index].name ?? '',
                        ),
                        onMerge: visibleSpeakers.length > 1
                            ? () => _merge(
                                context,
                                visibleSpeakers[index].id,
                                visibleSpeakers,
                              )
                            : null,
                        onDelete: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(
                                AppL10n.of(context).speakersDeleteOneTitle,
                              ),
                              content: Text(
                                AppL10n.of(context).speakersDeleteOneBody,
                              ),
                              actions: <Widget>[
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: Text(AppL10n.of(context).actionCancel),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: Text(AppL10n.of(context).actionDelete),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            await controller.deleteSpeaker(
                              visibleSpeakers[index].id,
                            );
                          }
                        },
                      ),
                      if (index < visibleSpeakers.length - 1)
                        Divider(height: 1, color: palette.border),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpeakerRow extends StatelessWidget {
  const _SpeakerRow({
    required this.speaker,
    required this.palette,
    required this.selecting,
    required this.selected,
    this.onTap,
    required this.onLongPress,
    required this.playing,
    required this.loading,
    required this.onPreview,
    required this.onMatchingChanged,
    required this.onRename,
    this.onMerge,
    required this.onDelete,
  });

  final RecallSpeaker speaker;
  final NeoRecallPalette palette;
  final bool selecting;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback onLongPress;
  final bool playing;
  final bool loading;
  final VoidCallback onPreview;
  final ValueChanged<bool> onMatchingChanged;
  final VoidCallback onRename;
  final VoidCallback? onMerge;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final label = speaker.name ?? AppL10n.of(context).speakersUnnamed;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final identity = Row(
          children: <Widget>[
            if (selecting) ...<Widget>[
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? palette.accent : palette.textMuted,
                size: 22,
              ),
              const SizedBox(width: 13),
            ],
            CircleAvatar(
              radius: 20,
              backgroundColor: palette.accentSoft,
              child: Text(
                label.characters.first.toUpperCase(),
                style: TextStyle(
                  color: palette.accentHover,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    speaker.hasPreview
                        ? '${speaker.occurrences} stored turns · ${(speaker.previewDurationMs! / 1000).toStringAsFixed(1)} s clean preview'
                        : '${speaker.occurrences} stored turns · Preview pending a clean sample',
                    style: TextStyle(color: palette.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        );
        final actions = selecting
            ? <Widget>[]
            : <Widget>[
                Tooltip(
                  message: speaker.hasPreview
                      ? (playing
                            ? AppL10n.of(context).speakersPausePreview
                            : AppL10n.of(context).speakersPlayPreview)
                      : AppL10n.of(context).speakersPreviewNeeded,
                  child: IconButton.filledTonal(
                    onPressed: speaker.hasPreview ? onPreview : null,
                    icon: loading
                        ? const SizedBox.square(
                            dimension: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                  ),
                ),
                Switch(
                  value: speaker.matchingEnabled,
                  onChanged: onMatchingChanged,
                ),
                IconButton(
                  tooltip: AppL10n.of(context).speakersNameTooltip,
                  onPressed: onRename,
                  icon: const Icon(Icons.edit_outlined),
                ),
                if (onMerge != null)
                  IconButton(
                    tooltip: AppL10n.of(context).speakersMergeIntoTitle,
                    onPressed: onMerge,
                    icon: const Icon(Icons.merge_outlined),
                  ),
                IconButton(
                  tooltip: AppL10n.of(context).speakersDeleteTooltip,
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                ),
              ];
        return Material(
          color: selected
              ? palette.accentSoft.withValues(alpha: 0.25)
              : Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
              child: compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        identity,
                        if (actions.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: actions,
                            ),
                          ),
                        ],
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        Expanded(child: identity),
                        const SizedBox(width: 10),
                        ...actions,
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _SpeakerSelectionBar extends StatelessWidget {
  const _SpeakerSelectionBar({
    required this.count,
    required this.onSelectAll,
    required this.onDelete,
    this.onMerge,
  });

  final int count;
  final VoidCallback? onSelectAll;
  final VoidCallback onDelete;
  final VoidCallback? onMerge;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final enabled = count > 0;
    return AppPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              count == 0
                  ? AppL10n.of(context).speakersSelectPrompt
                  : AppL10n.of(context).speakersSelectedCount(count),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          _SpeakerSelectionAction(
            tooltip: onSelectAll == null
                ? AppL10n.of(context).speakersAllSelected
                : AppL10n.of(context).speakersSelectAll,
            icon: Icons.select_all_rounded,
            onPressed: onSelectAll,
          ),
          _SpeakerSelectionAction(
            tooltip: AppL10n.of(context).speakersCombineTooltip,
            icon: Icons.merge_type_rounded,
            onPressed: onMerge,
          ),
          _SpeakerSelectionAction(
            tooltip: AppL10n.of(context).actionDelete,
            icon: Icons.delete_outline_rounded,
            danger: true,
            onPressed: enabled ? onDelete : null,
          ),
        ],
      ),
    );
  }
}

class _SpeakerSelectionAction extends StatelessWidget {
  const _SpeakerSelectionAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.danger = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 20,
        color: onPressed == null
            ? palette.textMuted.withValues(alpha: 0.4)
            : danger
            ? palette.danger
            : palette.textSecondary,
      ),
    );
  }
}
