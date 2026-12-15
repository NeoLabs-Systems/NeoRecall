import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../l10n/gen/app_l10n.dart';
import '../../main_controller.dart';
import '../../main_theme.dart';
import 'moment_share.dart';

/// Opens the dialog that turns picked parts of one moment, or of one memory
/// ([memoryId], which may span several moments), into a link other people can
/// open without an account. Give exactly one of [conversationId] and
/// [memoryId].
Future<void> showShareMomentDialog(
  BuildContext context, {
  required NeoRecallController controller,
  String? conversationId,
  String? memoryId,
  String? title,
}) {
  assert((conversationId == null) != (memoryId == null));
  return showDialog<void>(
    context: context,
    builder: (context) => ShareMomentDialog(
      api: MomentShareApi(controller.api),
      target: memoryId != null
          ? ShareTarget.memory(memoryId)
          : ShareTarget.moment(conversationId!),
      title: title,
    ),
  );
}

enum _Expiry { day, week, month, never }

extension on _Expiry {
  int get hours => switch (this) {
    _Expiry.day => 24,
    _Expiry.week => 24 * 7,
    _Expiry.month => 24 * 30,
    _Expiry.never => 0,
  };
}

class ShareMomentDialog extends StatefulWidget {
  const ShareMomentDialog({
    super.key,
    required this.api,
    required this.target,
    this.title,
  });

  final MomentShareApi api;
  final ShareTarget target;
  final String? title;

  @override
  State<ShareMomentDialog> createState() => _ShareMomentDialogState();
}

class _ShareMomentDialogState extends State<ShareMomentDialog> {
  bool _summary = true;
  bool _tasks = false;
  bool _hideNames = false;
  bool _requireCode = false;
  _Expiry _expiry = _Expiry.week;

  final Set<String> _pickedLines = <String>{};
  List<ShareableLine>? _lines;
  Object? _linesError;
  bool _choosingLines = false;

  List<MomentShareLink> _links = const <MomentShareLink>[];
  MomentShareLink? _created;
  bool _creating = false;
  String? _error;
  String? _copiedId;

  @override
  void initState() {
    super.initState();
    _loadLines();
    _loadLinks();
  }

  Future<void> _loadLines() async {
    setState(() {
      _linesError = null;
      _lines = null;
    });
    try {
      final lines = await widget.api.lines(widget.target);
      if (mounted) setState(() => _lines = lines);
    } catch (error) {
      if (mounted) setState(() => _linesError = error);
    }
  }

  Future<void> _loadLinks() async {
    try {
      final links = await widget.api.list(widget.target);
      if (mounted) setState(() => _links = links);
    } catch (_) {
      // The list is a convenience; creating a link still works without it.
    }
  }

  bool get _nothingPicked => !_summary && !_tasks && _pickedLines.isEmpty;

  void _changed(VoidCallback change) {
    setState(() {
      change();
      _created = null;
      _error = null;
    });
  }

  Future<void> _create() async {
    if (_creating || _nothingPicked) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final link = await widget.api.create(
        widget.target,
        includeSummary: _summary,
        includeTasks: _tasks,
        segmentIds: _lines == null
            ? _pickedLines.toList()
            : <String>[
                for (final line in _lines!)
                  if (_pickedLines.contains(line.id)) line.id,
              ],
        hideNames: _hideNames,
        expiresInHours: _expiry.hours,
        requireCode: _requireCode,
      );
      if (!mounted) return;
      setState(() {
        _created = link;
        _links = <MomentShareLink>[link, ..._links];
        _choosingLines = false;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _copy(MomentShareLink link) async {
    final url = absoluteShareUrl(link, widget.api.baseUrl);
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) setState(() => _copiedId = link.id);
  }

  Future<void> _stop(MomentShareLink link) async {
    final strings = AppL10n.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.shareMomentStop),
        content: Text(strings.shareMomentStopConfirm),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.shareMomentStop),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.revoke(link.id);
      if (!mounted) return;
      setState(() {
        if (_created?.id == link.id) _created = null;
      });
      await _loadLinks();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppL10n.of(context);
    final palette = neoRecallPaletteOf(context);
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      key: const ValueKey<String>('share-moment-dialog'),
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 40,
        vertical: compact ? 16 : 32,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 10, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          strings.shareMomentTitle,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if ((widget.title ?? '').trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              widget.title!.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: strings.actionClose,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _eyebrow(strings.shareMomentWhat, palette),
                    _PartTile(
                      key: const ValueKey<String>('share-part-summary'),
                      title: strings.shareMomentPartSummary,
                      detail: strings.shareMomentPartSummaryDetail,
                      selected: _summary,
                      onChanged: (v) => _changed(() => _summary = v),
                    ),
                    _PartTile(
                      key: const ValueKey<String>('share-part-tasks'),
                      title: strings.shareMomentPartTasks,
                      detail: strings.shareMomentPartTasksDetail,
                      selected: _tasks,
                      onChanged: (v) => _changed(() => _tasks = v),
                    ),
                    _linesPart(strings, palette),
                    const SizedBox(height: 4),
                    SwitchListTile.adaptive(
                      key: const ValueKey<String>('share-hide-names'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      value: _hideNames,
                      onChanged: (v) => _changed(() => _hideNames = v),
                      title: Text(
                        strings.shareMomentHideNames,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        strings.shareMomentHideNamesDetail,
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _eyebrow(strings.shareMomentExpiry, palette),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final option in _Expiry.values)
                          ChoiceChip(
                            label: Text(_expiryLabel(strings, option)),
                            selected: _expiry == option,
                            onSelected: (_) => _changed(() => _expiry = option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _eyebrow(strings.shareMomentAccess, palette),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        ChoiceChip(
                          label: Text(strings.shareMomentAccessAnyone),
                          selected: !_requireCode,
                          onSelected: (_) =>
                              _changed(() => _requireCode = false),
                        ),
                        ChoiceChip(
                          key: const ValueKey<String>('share-needs-code'),
                          label: Text(strings.shareMomentAccessCode),
                          selected: _requireCode,
                          onSelected: (_) =>
                              _changed(() => _requireCode = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _error!,
                          style: TextStyle(color: palette.danger, fontSize: 13),
                        ),
                      ),
                    if (_created == null)
                      _createButton(strings, palette)
                    else
                      _readyPanel(_created!, strings, palette),
                    if (_links.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 22),
                      _eyebrow(
                        strings.shareMomentLinks(_links.length),
                        palette,
                      ),
                      for (final link in _links)
                        _linkRow(link, strings, palette),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _eyebrow(String text, NeoRecallPalette palette) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text.toUpperCase(), style: sectionEyebrowStyle(palette)),
  );

  String _expiryLabel(AppL10n strings, _Expiry e) => switch (e) {
    _Expiry.day => strings.shareMomentExpiry1d,
    _Expiry.week => strings.shareMomentExpiry7d,
    _Expiry.month => strings.shareMomentExpiry30d,
    _Expiry.never => strings.shareMomentExpiryNever,
  };

  Widget _linesPart(AppL10n strings, NeoRecallPalette palette) {
    final lines = _lines;
    final String detail;
    if (_linesError != null) {
      detail = strings.shareMomentLoadFailed;
    } else if (lines == null) {
      detail = strings.shareMomentLinesLoading;
    } else {
      detail = strings.shareMomentLinesPicked(
        _pickedLines.length,
        lines.length,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _PartTile(
          key: const ValueKey<String>('share-part-lines'),
          title: strings.shareMomentPartLines,
          detail: detail,
          selected: _pickedLines.isNotEmpty,
          // The box shares every line, or none; "Choose lines" picks some.
          onChanged: lines == null || lines.isEmpty
              ? null
              : (all) => _changed(() {
                  if (all) {
                    _pickedLines.addAll(lines.map((line) => line.id));
                  } else {
                    _pickedLines.clear();
                  }
                }),
          trailing: _linesError != null
              ? TextButton(
                  onPressed: _loadLines,
                  child: Text(strings.actionRetry),
                )
              : lines == null || lines.isEmpty
              ? null
              : TextButton(
                  key: const ValueKey<String>('share-choose-lines'),
                  onPressed: () =>
                      setState(() => _choosingLines = !_choosingLines),
                  child: Text(
                    _choosingLines
                        ? strings.actionDone
                        : strings.shareMomentChooseLines,
                  ),
                ),
        ),
        if (_choosingLines && lines != null)
          Container(
            constraints: const BoxConstraints(maxHeight: 280),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              border: Border.all(color: palette.border),
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: lines.length,
              itemBuilder: (context, index) {
                final line = lines[index];
                final picked = _pickedLines.contains(line.id);
                return CheckboxListTile(
                  key: ValueKey<String>('share-line-${line.id}'),
                  dense: true,
                  value: picked,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (v) => _changed(() {
                    if (v == true) {
                      _pickedLines.add(line.id);
                    } else {
                      _pickedLines.remove(line.id);
                    }
                  }),
                  title: Text(
                    line.text,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                  subtitle: line.speaker == null
                      ? null
                      : Text(
                          line.speaker!,
                          style: monoMetricStyle(palette, size: 11),
                        ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _createButton(AppL10n strings, NeoRecallPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FilledButton.icon(
          key: const ValueKey<String>('share-create'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          onPressed: _nothingPicked || _creating ? null : _create,
          icon: _creating
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.link_rounded, size: 18),
          label: Text(strings.shareMomentCreate),
        ),
        if (_nothingPicked)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              strings.shareMomentNothingPicked,
              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
            ),
          ),
      ],
    );
  }

  Widget _readyPanel(
    MomentShareLink link,
    AppL10n strings,
    NeoRecallPalette palette,
  ) {
    final url = absoluteShareUrl(link, widget.api.baseUrl);
    final copied = _copiedId == link.id;
    return Container(
      key: const ValueKey<String>('share-ready'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.bgSecondary,
        border: Border.all(color: palette.borderLight),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: palette.accentAlt,
              ),
              const SizedBox(width: 8),
              Text(
                strings.shareMomentReady,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.bgPrimary,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.border),
                  ),
                  child: SelectableText(
                    url,
                    maxLines: 1,
                    style: monoMetricStyle(
                      palette,
                      size: 12.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const ValueKey<String>('share-copy'),
                onPressed: () => _copy(link),
                icon: Icon(
                  copied ? Icons.check_rounded : Icons.copy_rounded,
                  size: 16,
                ),
                label: Text(
                  copied ? strings.shareMomentCopied : strings.shareMomentCopy,
                ),
              ),
            ],
          ),
          if (link.code != null) ...<Widget>[
            const SizedBox(height: 10),
            SelectableText(
              strings.shareMomentCode(link.code!),
              style: TextStyle(color: palette.textPrimary, fontSize: 13.5),
            ),
          ],
          if (link.url == null && looksLocalOnly(url)) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              strings.shareMomentLocalOnly,
              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            strings.shareMomentSnapshotNote,
            style: TextStyle(color: palette.textMuted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _linkRow(
    MomentShareLink link,
    AppL10n strings,
    NeoRecallPalette palette,
  ) {
    final localizations = MaterialLocalizations.of(context);
    final String status;
    if (link.revokedAt != null) {
      status = strings.shareMomentStatusStopped;
    } else if (link.locked) {
      status = strings.shareMomentStatusLocked;
    } else if (!link.active) {
      status = strings.shareMomentStatusExpired;
    } else if (link.expiresAt != null) {
      status = strings.shareMomentStatusUntil(
        localizations.formatMediumDate(link.expiresAt!.toLocal()),
      );
    } else {
      status = strings.shareMomentStatusNoExpiry;
    }
    final copied = _copiedId == link.id;
    return Container(
      key: ValueKey<String>('share-link-${link.id}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            link.code != null ? Icons.lock_outline_rounded : Icons.link_rounded,
            size: 18,
            color: link.active ? palette.accent : palette.textMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  status,
                  style: TextStyle(
                    color: link.active
                        ? palette.textPrimary
                        : palette.textMuted,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  strings.shareMomentViews(link.viewCount),
                  style: TextStyle(color: palette.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (link.active) ...<Widget>[
            IconButton(
              tooltip: copied
                  ? strings.shareMomentCopied
                  : strings.shareMomentCopy,
              onPressed: () => _copy(link),
              icon: Icon(
                copied ? Icons.check_rounded : Icons.copy_rounded,
                size: 18,
              ),
            ),
            TextButton(
              onPressed: () => _stop(link),
              style: TextButton.styleFrom(foregroundColor: palette.danger),
              child: Text(strings.shareMomentStop),
            ),
          ],
        ],
      ),
    );
  }
}

class _PartTile extends StatelessWidget {
  const _PartTile({
    super.key,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onChanged,
    this.trailing,
  });

  final String title;
  final String detail;
  final bool selected;
  final ValueChanged<bool>? onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = neoRecallPaletteOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? palette.bgSecondary : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? palette.borderLight : palette.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged!(!selected),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              child: Row(
                children: <Widget>[
                  Checkbox(
                    value: selected,
                    onChanged: onChanged == null
                        ? null
                        : (v) => onChanged!(v ?? false),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Whether [url] points at an address people elsewhere usually can't reach.
@visibleForTesting
bool looksLocalOnly(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  if (host.isEmpty || host == 'localhost' || host.endsWith('.local')) {
    return true;
  }
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((p) => p == null)) return false;
  final a = parts[0]!, b = parts[1]!;
  return a == 10 ||
      a == 127 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 100 && b >= 64 && b <= 127);
}

/// The full address to hand out for [link].
String absoluteShareUrl(MomentShareLink link, String baseUrl) {
  if (link.url != null && link.url!.isNotEmpty) return link.url!;
  if (baseUrl.isNotEmpty) return '$baseUrl${link.path}';
  if (kIsWeb) return '${Uri.base.origin}${link.path}';
  return link.path;
}
