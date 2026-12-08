import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../../main_controller.dart';
import '../../main_spacing.dart';
import '../../main_theme.dart';
import '../models/memory.dart';
import '../sharing/share_moment_dialog.dart';
import '../widgets/detail_sheet_mixin.dart';
import 'memory_formatting.dart';
import 'transcript_excerpts.dart';
import '../../l10n/gen/app_l10n.dart';

/// How a memory is presented: a bottom sheet on a phone, a panel down the
/// right-hand side of a wide window.
enum MemoryDetailLayout { sheet, panel }

/// The panel's width on a wide window. Wide enough for a paragraph of summary
/// at a comfortable measure; narrow enough that the list it came from stays
/// visible beside it.
const double _panelWidth = 560;

/// Opens [memories] at [index].
///
/// From the width where the app grows its sidebar the memory opens as a panel
/// over the right of the Library, so the list stays in view and the arrows in
/// the panel's header step through it. Narrower than that it is a bottom sheet.
Future<void> showMemoryDetail(
  BuildContext context, {
  required NeoRecallController controller,
  required List<RecallMemory> memories,
  required int index,
  required Future<void> Function(RecallMemory memory) onRename,
}) {
  final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.rail;
  final list = List<RecallMemory>.unmodifiable(memories);
  if (!wide) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MemoryDetailHost(
        controller: controller,
        memories: list,
        initialIndex: index,
        onRename: onRename,
        layout: MemoryDetailLayout.sheet,
      ),
    );
  }
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.32),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (_, _, _) => Align(
      alignment: Alignment.centerRight,
      child: _MemoryDetailHost(
        controller: controller,
        memories: list,
        initialIndex: index,
        onRename: onRename,
        layout: MemoryDetailLayout.panel,
      ),
    ),
    // The one motion here is the one the reader caused: the panel slides in
    // from the edge it is anchored to, and back out when it is closed.
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

/// Keeps track of which memory of the list is open, and re-reads it from the
/// controller so a rename or a pin shows without reopening.
class _MemoryDetailHost extends StatefulWidget {
  const _MemoryDetailHost({
    required this.controller,
    required this.memories,
    required this.initialIndex,
    required this.onRename,
    required this.layout,
  });

  final NeoRecallController controller;
  final List<RecallMemory> memories;
  final int initialIndex;
  final Future<void> Function(RecallMemory memory) onRename;
  final MemoryDetailLayout layout;

  @override
  State<_MemoryDetailHost> createState() => _MemoryDetailHostState();
}

class _MemoryDetailHostState extends State<_MemoryDetailHost> {
  late int _index = widget.initialIndex.clamp(0, widget.memories.length - 1);

  void _step(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.memories.length) return;
    setState(() => _index = next);
  }

  @override
  Widget build(BuildContext context) {
    final siblings = widget.memories.length > 1;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final listed = widget.memories[_index];
        final memory = widget.controller.memories.firstWhere(
          (candidate) => candidate.id == listed.id,
          orElse: () => listed,
        );
        return MemoryDetailSheet(
          key: ValueKey<String>('memory-detail-${memory.id}'),
          controller: widget.controller,
          memory: memory,
          layout: widget.layout,
          onRename: () => widget.onRename(memory),
          onPrevious: siblings && _index > 0 ? () => _step(-1) : null,
          onNext: siblings && _index < widget.memories.length - 1
              ? () => _step(1)
              : null,
          showStepper: siblings,
        );
      },
    );
  }
}

class MemoryDetailSheet extends StatefulWidget {
  const MemoryDetailSheet({
    super.key,
    required this.controller,
    required this.memory,
    required this.onRename,
    this.layout = MemoryDetailLayout.sheet,
    this.onPrevious,
    this.onNext,
    this.showStepper = false,
  });

  final NeoRecallController controller;
  final RecallMemory memory;
  final Future<void> Function() onRename;
  final MemoryDetailLayout layout;

  /// Step to the neighbouring memory of the list the panel was opened from.
  /// Null at either end of the list.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  /// Whether the previous / next arrows are shown at all: a memory opened on
  /// its own has no list to step through.
  final bool showStepper;

  @override
  State<MemoryDetailSheet> createState() => _MemoryDetailSheetState();
}

enum _Section { tasks, highlights, people, conversation, context }

class _MemoryDetailSheetState extends State<MemoryDetailSheet>
    with DetailSheetMixin<MemoryDetailSheet> {
  @override
  Future<Map<String, dynamic>> fetchDetail() =>
      widget.controller.loadMemoryDetail(widget.memory.id);

  List<Map<String, dynamic>> get contextItems => listField('contextItems');

  /// Answered locally while the server catches up, so the button changes the
  /// moment it is pressed.
  late bool _pinned = widget.memory.pinned;
  bool _pinBusy = false;

  /// Task states the reader changed here, keyed by highlight id.
  final Map<String, String> _taskStatus = <String, String>{};

  /// The phone's open section. Null until the reader picks one; until then the
  /// first section shown is the open one.
  _Section? _openSection;
  bool _sectionPicked = false;

  bool get _panel => widget.layout == MemoryDetailLayout.panel;

  @override
  void didUpdateWidget(MemoryDetailSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_pinBusy && oldWidget.memory.pinned != widget.memory.pinned) {
      _pinned = widget.memory.pinned;
    }
  }

  /// The conversation this memory was distilled from: what Share shares.
  String? get _conversationId {
    for (final source in listField('sources')) {
      final id = source['conversation_id'];
      if (id is String && id.isNotEmpty) return id;
    }
    return null;
  }

  List<MiniMemory> get _minis {
    final parsed = <MiniMemory>[];
    for (final row in miniMemories) {
      if (row['public_id'] is! String) continue;
      try {
        parsed.add(MiniMemory.fromJson(row));
      } catch (_) {
        // One malformed highlight must not take the rest of the sheet down.
      }
    }
    return parsed;
  }

  List<MiniMemory> get _tasks =>
      _minis.where((mini) => mini.isActionable).toList();

  List<MiniMemory> get _otherHighlights =>
      _minis.where((mini) => !mini.isActionable).toList();

  String _taskState(MiniMemory mini) =>
      _taskStatus[mini.id] ?? mini.status ?? 'open';

  void _showFailure(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(AppL10n.of(context).memoriesBulkFailed('$error'))),
    );
  }

  Future<void> _togglePin() async {
    if (_pinBusy) return;
    final next = !_pinned;
    setState(() {
      _pinned = next;
      _pinBusy = true;
    });
    try {
      await widget.controller.updateMemory(widget.memory.id, pinned: next);
    } catch (error) {
      if (mounted) setState(() => _pinned = !next);
      _showFailure(error);
    } finally {
      if (mounted) setState(() => _pinBusy = false);
    }
  }

  Future<void> _toggleTask(MiniMemory mini) async {
    final current = _taskState(mini);
    final next = current == 'completed' ? 'open' : 'completed';
    setState(() => _taskStatus[mini.id] = next);
    try {
      await widget.controller.updateMiniMemory(mini.id, next);
    } catch (error) {
      if (mounted) setState(() => _taskStatus[mini.id] = current);
      _showFailure(error);
    }
  }

  Future<void> _share() async {
    final id = _conversationId;
    if (id == null) return;
    await showShareMomentDialog(
      context,
      controller: widget.controller,
      conversationId: id,
      title: widget.memory.title,
    );
  }

  Future<void> _onMenu(String value) async {
    final navigator = Navigator.of(context);
    final memory = widget.memory;
    try {
      switch (value) {
        case 'rename':
          await widget.onRename();
        case 'archive':
          await widget.controller.updateMemory(
            memory.id,
            archived: !memory.archived,
          );
          if (mounted) navigator.pop();
        case 'delete':
          final ok = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(AppL10n.of(dialogContext).memoryDeleteTitle),
              content: Text(AppL10n.of(dialogContext).memoryDeleteBody),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(AppL10n.of(dialogContext).actionCancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(AppL10n.of(dialogContext).actionDelete),
                ),
              ],
            ),
          );
          if (ok == true) {
            await widget.controller.deleteMemory(memory.id);
            if (mounted) navigator.pop();
          }
      }
    } catch (error) {
      _showFailure(error);
    }
  }

  List<PopupMenuEntry<String>> _menuItems(BuildContext context) {
    final strings = AppL10n.of(context);
    return <PopupMenuEntry<String>>[
      PopupMenuItem(value: 'rename', child: Text(strings.actionRename)),
      PopupMenuItem(
        value: 'archive',
        child: Text(
          widget.memory.archived
              ? strings.memoriesRestore
              : strings.memoriesArchive,
        ),
      ),
      PopupMenuItem(value: 'delete', child: Text(strings.actionDelete)),
    ];
  }

  Future<void> _addNote() async {
    final input = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppL10n.of(dialogContext).memoryContextDialogTitle),
        content: TextField(
          controller: input,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          decoration: InputDecoration(
            hintText: AppL10n.of(dialogContext).memoryContextDialogHint,
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppL10n.of(dialogContext).actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, input.text),
            child: Text(AppL10n.of(dialogContext).memoryContextDialogConfirm),
          ),
        ],
      ),
    );
    if (text?.trim().isEmpty ?? true) return;
    await widget.controller.addMemoryNoteContext(widget.memory.id, text!);
    await loadDetail();
  }

  Future<void> _addFile() async {
    final selection = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.any,
    );
    final file = selection?.files.single;
    if (file?.bytes == null) return;
    final extension = (file!.extension ?? '').toLowerCase();
    final contentType = switch (extension) {
      'pdf' => 'application/pdf',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'txt' => 'text/plain',
      'md' => 'text/markdown',
      'csv' => 'text/csv',
      'json' => 'application/json',
      'png' ||
      'jpg' ||
      'jpeg' ||
      'webp' => 'image/${extension == 'jpg' ? 'jpeg' : extension}',
      _ => 'application/octet-stream',
    };
    await widget.controller.addMemoryFileContext(
      widget.memory.id,
      file.bytes!,
      file.name,
      contentType,
    );
    await loadDetail();
  }

  Future<void> _removeContext(String id) async {
    await widget.controller.deleteMemoryContext(widget.memory.id, id);
    await loadDetail();
  }

  Future<void> _retryContext(String id) async {
    await widget.controller.retryMemoryContext(widget.memory.id, id);
    await loadDetail();
  }

  // ---------------------------------------------------------------------------
  // Layout

  @override
  Widget build(BuildContext context) =>
      _panel ? _buildPanel(context) : _buildSheet(context);

  Widget _buildPanel(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final strings = AppL10n.of(context);
    final memory = widget.memory;
    final width = math.min(_panelWidth, MediaQuery.sizeOf(context).width);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
        if (widget.onPrevious != null)
          const SingleActivator(LogicalKeyboardKey.arrowLeft):
              widget.onPrevious!,
        if (widget.onNext != null)
          const SingleActivator(LogicalKeyboardKey.arrowRight): widget.onNext!,
      },
      child: Focus(
        autofocus: true,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: memory.title,
          child: Material(
            key: const ValueKey<String>('memory-detail-panel'),
            color: palette.bgPrimary,
            elevation: 0,
            child: Container(
              width: width,
              height: double.infinity,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: palette.borderLight)),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 48,
                    offset: const Offset(-24, 0),
                  ),
                ],
              ),
              child: SafeArea(
                left: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: palette.border),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              _TypePill(
                                label: strings.memoryTypeLabel(memory.type),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _dateRange(memory, long: true),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              if (widget.showStepper) ...<Widget>[
                                _SquareIconButton(
                                  key: const ValueKey<String>(
                                    'memory-detail-previous',
                                  ),
                                  icon: Icons.chevron_left_rounded,
                                  tooltip: strings.memoryPrevious,
                                  onPressed: widget.onPrevious,
                                ),
                                const SizedBox(width: 8),
                                _SquareIconButton(
                                  key: const ValueKey<String>(
                                    'memory-detail-next',
                                  ),
                                  icon: Icons.chevron_right_rounded,
                                  tooltip: strings.memoryNext,
                                  onPressed: widget.onNext,
                                ),
                                const SizedBox(width: 8),
                              ],
                              _SquareIconButton(
                                key: const ValueKey<String>(
                                  'memory-detail-close',
                                ),
                                icon: Icons.close_rounded,
                                tooltip: strings.actionClose,
                                emphasized: true,
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            memory.title,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              letterSpacing: -0.24,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              _pinPill(context),
                              _sharePill(context),
                              _morePill(context),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: _body(context)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSheet(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final strings = AppL10n.of(context);
    final memory = widget.memory;
    final height = MediaQuery.sizeOf(context).height * 0.88;

    return Container(
      key: const ValueKey<String>('memory-detail-sheet'),
      height: height,
      decoration: BoxDecoration(
        color: palette.bgPrimary,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: palette.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: palette.borderLight,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    _TypePill(label: strings.memoryTypeLabel(memory.type)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _dateRange(memory, long: false),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey<String>('memory-detail-close'),
                      tooltip: strings.actionClose,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(
                        Icons.close_rounded,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    memory.title,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      height: 1.22,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            key: const ValueKey<String>('memory-action-grid'),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.border)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(child: _pinTile(context)),
                const SizedBox(width: 8),
                Expanded(child: _shareTile(context)),
                const SizedBox(width: 8),
                Expanded(child: _moreTile(context)),
              ],
            ),
          ),
          Expanded(child: _body(context)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions

  String _pinLabel(AppL10n strings) =>
      _pinned ? strings.memoryPinned : strings.memoriesPin;

  String _pinTooltip(AppL10n strings) =>
      _pinned ? strings.memoriesUnpin : strings.memoriesPin;

  IconData get _pinIcon =>
      _pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined;

  /// Share needs the conversation the memory came from. Until the detail has
  /// loaded it is simply not ready; once loaded without one, it says why.
  String? _shareUnavailableReason(AppL10n strings) =>
      loading || _conversationId != null
      ? null
      : strings.memoryShareUnavailable;

  Widget _pinPill(BuildContext context) {
    final strings = AppL10n.of(context);
    return _PillButton(
      key: const ValueKey<String>('memory-action-pin'),
      icon: _pinIcon,
      label: _pinLabel(strings),
      tooltip: _pinTooltip(strings),
      active: _pinned,
      onPressed: _togglePin,
    );
  }

  Widget _sharePill(BuildContext context) {
    final strings = AppL10n.of(context);
    final ready = _conversationId != null;
    return _PillButton(
      key: const ValueKey<String>('memory-action-share'),
      icon: Icons.ios_share_rounded,
      label: strings.memoryShare,
      tooltip: _shareUnavailableReason(strings),
      primary: true,
      onPressed: ready ? _share : null,
    );
  }

  Widget _morePill(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return PopupMenuButton<String>(
      key: const ValueKey<String>('memory-action-more'),
      tooltip: AppL10n.of(context).memoryMoreActions,
      onSelected: _onMenu,
      itemBuilder: _menuItems,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: palette.borderLight),
        ),
        child: Icon(
          Icons.more_horiz_rounded,
          size: 18,
          color: palette.textSecondary,
        ),
      ),
    );
  }

  Widget _pinTile(BuildContext context) {
    final strings = AppL10n.of(context);
    return _GridTile(
      key: const ValueKey<String>('memory-action-pin'),
      icon: _pinIcon,
      label: _pinLabel(strings),
      tooltip: _pinTooltip(strings),
      active: _pinned,
      onPressed: _togglePin,
    );
  }

  Widget _shareTile(BuildContext context) {
    final strings = AppL10n.of(context);
    return _GridTile(
      key: const ValueKey<String>('memory-action-share'),
      icon: Icons.ios_share_rounded,
      label: strings.memoryShare,
      tooltip: _shareUnavailableReason(strings),
      primary: true,
      onPressed: _conversationId != null ? _share : null,
    );
  }

  Widget _moreTile(BuildContext context) {
    final strings = AppL10n.of(context);
    return PopupMenuButton<String>(
      key: const ValueKey<String>('memory-action-more'),
      tooltip: strings.memoryMoreActions,
      onSelected: _onMenu,
      itemBuilder: _menuItems,
      child: _GridTile(
        icon: Icons.more_horiz_rounded,
        label: strings.memoryMore,
        // The menu button underneath handles the press.
        onPressed: null,
        passive: true,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Body

  Widget _body(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppL10n.of(context).memoryLoadFailed('$loadError'),
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.textMuted),
          ),
        ),
      );
    }

    final sections = _sections(context);
    final summary = Text(
      widget.memory.summary,
      style: TextStyle(
        color: palette.textPrimary,
        height: _panel ? 1.6 : 1.55,
        fontSize: _panel ? 15 : 14.5,
      ),
    );

    if (_panel) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
        children: <Widget>[
          summary,
          for (final section in sections) ...<Widget>[
            const SizedBox(height: 22),
            if (section.id != _Section.context) ...<Widget>[
              _SectionHeading(title: section.title, count: section.count),
              const SizedBox(height: 10),
            ],
            section.child,
          ],
        ],
      );
    }

    final open = _sectionPicked
        ? _openSection
        : (sections.isEmpty ? null : sections.first.id);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: <Widget>[
        summary,
        const SizedBox(height: 16),
        for (final section in sections)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CollapsibleSection(
              key: ValueKey<String>('memory-section-${section.id.name}'),
              title: section.title,
              count: section.count,
              expanded: open == section.id,
              onToggle: () => setState(() {
                _sectionPicked = true;
                _openSection = open == section.id ? null : section.id;
              }),
              child: section.child,
            ),
          ),
      ],
    );
  }

  List<_SectionData> _sections(BuildContext context) {
    final strings = AppL10n.of(context);
    final tasks = _tasks;
    final highlights = _otherHighlights;
    final chips = _peopleAndTopics(context);
    final items = contextItems;
    final openTasks = tasks
        .where((task) => _taskState(task) != 'completed')
        .length;

    return <_SectionData>[
      if (tasks.isNotEmpty)
        _SectionData(
          id: _Section.tasks,
          title: strings.memoryTasksHeading,
          count: strings.memoryTasksOpen(openTasks),
          child: Column(
            children: <Widget>[
              for (final task in tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _taskRow(context, task),
                ),
            ],
          ),
        ),
      if (highlights.isNotEmpty)
        _SectionData(
          id: _Section.highlights,
          title: strings.navHighlights,
          count: '${highlights.length}',
          child: Column(
            children: <Widget>[
              for (final mini in highlights)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _highlightRow(context, mini),
                ),
            ],
          ),
        ),
      if (chips.isNotEmpty)
        _SectionData(
          id: _Section.people,
          title: strings.memoryPeopleAndTopics,
          count: '${chips.length}',
          child: Wrap(spacing: 6, runSpacing: 6, children: chips),
        ),
      _SectionData(
        id: _Section.conversation,
        title: strings.memoryFromConversation,
        count: sources.isEmpty ? null : strings.memoryLineCount(sources.length),
        child: TranscriptExcerpts(sources: sources),
      ),
      _SectionData(
        id: _Section.context,
        title: strings.memoryNotesAndFiles,
        count: items.isEmpty ? strings.memorySectionEmpty : '${items.length}',
        child: _contextSection(context, items),
      ),
    ];
  }

  Widget _taskRow(BuildContext context, MiniMemory task) {
    final palette = neoRecallPaletteOf(context);
    final strings = AppL10n.of(context);
    final done = _taskState(task) == 'completed';
    final meta = <String>[
      strings.memoryTaskKind(task.kind),
      if (task.dueAt != null && !done)
        strings.memoriesDue(formatShortDate(task.dueAt!)),
    ].join(' · ');

    return Material(
      key: ValueKey<String>('memory-task-${task.id}'),
      color: palette.bgCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: InkWell(
          onTap: () => _toggleTask(task),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Tooltip(
                    message: done
                        ? strings.memoriesReopen
                        : strings.memoriesMarkDone,
                    child: Checkbox(
                      value: done,
                      activeColor: palette.accentAlt,
                      onChanged: (_) => _toggleTask(task),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            task.text,
                            style: TextStyle(
                              color: done
                                  ? palette.textMuted
                                  : palette.textPrimary,
                              fontSize: 14,
                              height: 1.4,
                              decoration: done
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            meta,
                            style: TextStyle(
                              color: palette.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _highlightRow(BuildContext context, MiniMemory mini) {
    final palette = neoRecallPaletteOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.bgCard,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: palette.border),
      ),
      child: Text(
        mini.text,
        style: TextStyle(color: palette.textPrimary, height: 1.4),
      ),
    );
  }

  /// People first, tinted, then everything else the memory is about, outlined.
  /// A topic that repeats an entity's name is shown once.
  List<Widget> _peopleAndTopics(BuildContext context) {
    final strings = AppL10n.of(context);
    final seen = <String>{};
    final people = <Widget>[];
    final things = <Widget>[];
    for (final entity in entities) {
      final name =
          (entity['display_name'] as String?) ??
          (entity['canonical_name_en'] as String?) ??
          strings.memoryEntityUnknown;
      if (!seen.add(name.trim().toLowerCase())) continue;
      final kind = entity['kind'] as String? ?? '';
      if (kind == 'person') {
        people.add(_Chip(label: name, person: true));
        continue;
      }
      final emoji = switch (kind) {
        'organization' => '🏢',
        'project' => '📁',
        'location' => '📍',
        _ => '🏷️',
      };
      things.add(_Chip(label: '$emoji $name'));
    }
    for (final topic in widget.memory.topics) {
      if (!seen.add(topic.trim().toLowerCase())) continue;
      things.add(_Chip(label: topic));
    }
    return <Widget>[...people, ...things];
  }

  Widget _contextSection(
    BuildContext context,
    List<Map<String, dynamic>> items,
  ) {
    final palette = neoRecallPaletteOf(context);
    final strings = AppL10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_panel && items.isNotEmpty) ...<Widget>[
          _SectionHeading(
            title: strings.memoryNotesAndFiles,
            count: '${items.length}',
          ),
          const SizedBox(height: 10),
        ],
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _contextItem(context, item),
          ),
        CustomPaint(
          painter: _DashedBorderPainter(
            color: palette.borderLight,
            radius: AppRadius.card,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: <Widget>[
                Icon(Icons.add_rounded, size: 18, color: palette.textMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    strings.memoryAddContextPrompt,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13.5,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _SmallOutlineButton(
                  key: const ValueKey<String>('memory-context-note'),
                  icon: Icons.edit_note_rounded,
                  label: strings.recordContextNote,
                  onPressed: _addNote,
                  tall: !_panel,
                ),
                const SizedBox(width: 6),
                _SmallOutlineButton(
                  key: const ValueKey<String>('memory-context-file'),
                  icon: Icons.attach_file_rounded,
                  label: strings.recordContextFile,
                  onPressed: _addFile,
                  tall: !_panel,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _contextItem(BuildContext context, Map<String, dynamic> item) {
    final palette = neoRecallPaletteOf(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.bgCard,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            item['kind'] == 'image'
                ? Icons.image_outlined
                : item['kind'] == 'note'
                ? Icons.edit_note_rounded
                : item['kind'] == 'highlight'
                ? Icons.flag_outlined
                : Icons.description_outlined,
            color: palette.accentHover,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  (item['noteText'] ??
                          item['originalName'] ??
                          AppL10n.of(context).recordHighlightedMoment)
                      .toString(),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if ((item['analysisText'] as String?)?.trim().isNotEmpty ==
                    true) ...<Widget>[
                  const SizedBox(height: 5),
                  _ExpandableText(
                    text: item['analysisText'] as String,
                    style: TextStyle(color: palette.textSoft, height: 1.4),
                  ),
                ],
                const SizedBox(height: 5),
                Text(
                  item['analysisState'] == 'ready'
                      ? (item['usedByAi'] == true
                            ? AppL10n.of(context).memoryContextUsedByAi
                            : AppL10n.of(context).memoryContextReadyForAi)
                      : (item['analysisErrorMessage'] ?? item['analysisState'])
                            .toString(),
                  style: TextStyle(color: palette.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          if (item['originalAvailable'] == true &&
              (item['analysisState'] == 'failed' ||
                  item['analysisState'] == 'skipped'))
            IconButton(
              tooltip: AppL10n.of(context).memoryContextRetry,
              onPressed: () => _retryContext(item['id'] as String),
              icon: const Icon(Icons.refresh_rounded, size: 18),
            ),
          IconButton(
            tooltip: AppL10n.of(context).memoryContextRemove,
            onPressed: () => _removeContext(item['id'] as String),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

/// "Dec 6, 2026 · 5:43 – 5:48 PM": one day, one clock range, the shared
/// AM/PM said once.
String _dateRange(RecallMemory memory, {required bool long}) {
  final start = memory.startedAt.toLocal();
  final end = memory.endedAt?.toLocal();
  final day = long ? formatDay(start) : formatShortDate(start);
  final from = formatTime(start);
  if (end == null || !end.isAfter(start)) return '$day · $from';
  final sameDay =
      start.year == end.year &&
      start.month == end.month &&
      start.day == end.day;
  if (!sameDay) return '$day · $from – ${formatDateTime(end)}';
  final to = formatTime(end);
  if (from == to) return '$day · $from';
  final fromPeriod = from.substring(from.length - 2);
  final toPeriod = to.substring(to.length - 2);
  if (fromPeriod == toPeriod) {
    return '$day · ${from.substring(0, from.length - 3)} – $to';
  }
  return '$day · $from – $to';
}

class _SectionData {
  const _SectionData({
    required this.id,
    required this.title,
    required this.child,
    this.count,
  });

  final _Section id;
  final String title;
  final String? count;
  final Widget child;
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.accentMuted,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label.toUpperCase(),
        style: monoMetricStyle(
          palette,
          size: 11,
          color: palette.accent,
          weight: FontWeight.w500,
        ).copyWith(letterSpacing: 0.9),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.count});

  final String title;
  final String? count;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          Flexible(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          if (count != null) ...<Widget>[
            const SizedBox(width: 8),
            Text(count!, style: monoMetricStyle(palette, size: 12)),
          ],
        ],
      ),
    );
  }
}

/// One of the phone's sections: a card whose header opens and closes it.
class _CollapsibleSection extends StatelessWidget {
  const _CollapsibleSection({
    super.key,
    required this.title,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.count,
  });

  final String title;
  final String? count;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return Material(
      color: palette.bgCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (count != null) ...<Widget>[
                        const SizedBox(width: 8),
                        Text(count!, style: monoMetricStyle(palette, size: 12)),
                      ],
                      const Spacer(),
                      Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: palette.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: child,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.person = false});

  final String label;
  final bool person;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: person
            ? palette.accentAlt.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: person ? null : Border.all(color: palette.borderLight),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: person ? palette.accentAlt : palette.textSecondary,
          fontSize: 13,
          fontWeight: person ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }
}

/// The panel's header actions: a 38-high pill with an icon and a word.
class _PillButton extends StatelessWidget {
  const _PillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
    this.primary = false,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool primary;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final enabled = onPressed != null;
    final (Color background, Color foreground, Color? border) = primary
        ? enabled
              ? (palette.accent, palette.onAccent, null)
              : (palette.bgTertiary, palette.textMuted, null)
        : active
        ? (palette.accentMuted, palette.accent, palette.accent)
        : (Colors.transparent, palette.textPrimary, palette.borderLight);
    final button = Material(
      color: background,
      shape: StadiumBorder(
        side: border == null ? BorderSide.none : BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 16, color: foreground),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontSize: 13,
                  fontWeight: primary ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final semantic = Semantics(
      button: true,
      enabled: enabled,
      toggled: primary ? null : active,
      child: button,
    );
    return tooltip == null
        ? semantic
        : Tooltip(message: tooltip!, child: semantic);
  }
}

/// The phone's action grid: a tall tile, icon over label, easy to hit.
class _GridTile extends StatelessWidget {
  const _GridTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
    this.primary = false,
    this.active = false,
    this.passive = false,
  });

  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool primary;
  final bool active;

  /// Drawn as enabled but handled by a parent, such as a menu button.
  final bool passive;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final enabled = onPressed != null || passive;
    final (Color background, Color foreground, Color? border) = primary
        ? enabled
              ? (palette.accent, palette.onAccent, null)
              : (palette.bgTertiary, palette.textMuted, null)
        : active
        ? (palette.accentMuted, palette.accent, palette.accent)
        : (Colors.transparent, palette.textPrimary, palette.borderLight);
    final content = SizedBox(
      height: 62,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 20, color: foreground),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground,
              fontSize: 11.5,
              fontWeight: primary ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: border == null ? BorderSide.none : BorderSide(color: border),
    );
    final tile = Material(
      color: background,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: passive ? content : InkWell(onTap: onPressed, child: content),
    );
    if (passive) return tile;
    final semantic = Semantics(
      button: true,
      enabled: enabled,
      toggled: primary ? null : active,
      child: tile,
    );
    return tooltip == null
        ? semantic
        : Tooltip(message: tooltip!, child: semantic);
  }
}

/// The panel header's square icon buttons: previous, next, close.
class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.emphasized = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
            side: BorderSide(color: palette.borderLight),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                icon,
                size: 18,
                color: !enabled
                    ? palette.textMuted.withValues(alpha: 0.45)
                    : emphasized
                    ? palette.textPrimary
                    : palette.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallOutlineButton extends StatelessWidget {
  const _SmallOutlineButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tall = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// Phone touch targets are 44 high; the panel's can sit tighter.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.textPrimary,
        side: BorderSide(color: palette.borderLight),
        shape: const StadiumBorder(),
        minimumSize: Size(0, tall ? 44 : 32),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        tapTargetSize: tall
            ? MaterialTapTargetSize.padded
            : MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

/// A dashed rounded outline: the "nothing here yet, add something" frame.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(0.5),
      );
    const dash = 5.0;
    const gap = 4.0;
    for (final PathMetric metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// A document's analysis, which can run to several paragraphs.
///
/// Attaching a file to a memory adds the model's reading of it to the card. In
/// full that is often longer than the memory itself, and it sits between the
/// reader and the transcript below. Three lines is enough to recognise which
/// file this is; the rest is one tap away.
class _ExpandableText extends StatefulWidget {
  const _ExpandableText({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      behavior: HitTestBehavior.opaque,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Text(
          widget.text,
          style: widget.style,
          maxLines: _expanded ? null : 3,
          overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class MiniDetailSheet extends StatefulWidget {
  const MiniDetailSheet({
    super.key,
    required this.controller,
    required this.mini,
  });

  final NeoRecallController controller;
  final MiniMemory mini;

  @override
  State<MiniDetailSheet> createState() => _MiniDetailSheetState();
}

class _MiniDetailSheetState extends State<MiniDetailSheet>
    with DetailSheetMixin<MiniDetailSheet> {
  @override
  Future<Map<String, dynamic>> fetchDetail() =>
      widget.controller.loadMiniMemoryDetail(widget.mini.id);

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    final mini = widget.mini;
    final height = MediaQuery.sizeOf(context).height * 0.72;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: palette.bgPrimary,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: palette.borderLight),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: palette.borderLight,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(
              children: <Widget>[
                Text(mini.kindEmoji, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        mini.kindLabel,
                        style: TextStyle(
                          color: palette.accentHover,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        mini.text,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                if (mini.isActionable)
                  IconButton(
                    tooltip: mini.isCompleted
                        ? AppL10n.of(context).memoriesReopen
                        : AppL10n.of(context).memoriesMarkDone,
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      final next = mini.isCompleted ? 'open' : 'completed';
                      await widget.controller.updateMiniMemory(mini.id, next);
                      if (mounted) navigator.pop();
                    },
                    icon: Icon(
                      mini.isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: mini.isCompleted
                          ? palette.success
                          : palette.textMuted,
                    ),
                  ),
                IconButton(
                  tooltip: AppL10n.of(context).actionDelete,
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    await widget.controller.deleteMiniMemory(mini.id);
                    if (mounted) navigator.pop();
                  },
                  icon: Icon(Icons.delete_outline, color: palette.danger),
                ),
              ],
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : loadError != null
                ? Center(
                    child: Text(
                      AppL10n.of(context).miniLoadFailed('$loadError'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.textMuted),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
                    children: <Widget>[
                      if (mini.memoryTitle != null) ...<Widget>[
                        Text(
                          AppL10n.of(context).miniFromMemory(
                            mini.memoryEmoji ?? '💭',
                            mini.memoryTitle!,
                          ),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (mini.dueAt != null) ...<Widget>[
                        Text(
                          AppL10n.of(
                            context,
                          ).memoriesDue(formatFullDateTime(mini.dueAt!)),
                          style: TextStyle(
                            color: palette.warning,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        AppL10n.of(context).miniEvidence,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TranscriptExcerpts(
                        sources: sources,
                        emptyLabel: AppL10n.of(context).miniNoExcerpts,
                        // A highlight cites one moment, so a clock down the
                        // side would repeat what its own timestamp says.
                        showTimes: false,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
