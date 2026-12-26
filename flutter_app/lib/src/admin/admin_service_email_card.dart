import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_l10n.dart';
import '../../main_controller.dart';
import '../../main_shared.dart';
import '../../main_theme.dart';
import 'admin_neorouter_client.dart';
import 'admin_widgets.dart';

/// "Email": which way the server sends its own mail (password resets, email
/// confirmations). Shown only while NeoRouter is connected; without it the
/// server settings are the only way, so there is nothing to choose.
class AdminServiceEmailCard extends StatefulWidget {
  const AdminServiceEmailCard({
    super.key,
    required this.controller,
    required this.client,
  });

  final NeoRecallController controller;
  final AdminNeoRouterClient client;

  @override
  State<AdminServiceEmailCard> createState() => _AdminServiceEmailCardState();
}

class _AdminServiceEmailCardState extends State<AdminServiceEmailCard> {
  /// The dropdown value standing for the server settings.
  static const String _server = '';

  ServiceEmailState? _state;
  String? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final state = await widget.client.loadEmail();
      if (mounted) setState(() => _state = state);
    } catch (error) {
      // The NeoRouter card above already says when the server cannot be
      // reached; this section just stays out of the way.
      noteAdminFailure(widget.controller, error);
    }
  }

  Future<void> _choose(String value) async {
    final strings = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.client.setMailbox(value == _server ? null : value);
      messenger.showSnackBar(
        SnackBar(content: Text(strings.serviceEmailSaved)),
      );
      await _load();
    } catch (error) {
      noteAdminFailure(widget.controller, error);
      if (mounted) setState(() => _problem = adminErrorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendTest() async {
    final strings = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final address = await widget.client.sendTestEmail();
      messenger.showSnackBar(
        SnackBar(content: Text(strings.serviceEmailTestSent(address))),
      );
    } catch (error) {
      noteAdminFailure(widget.controller, error);
      if (mounted) setState(() => _problem = adminErrorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null || !state.connected) return const SizedBox.shrink();
    final palette = neoRecallPaletteOf(context);
    final strings = AppL10n.of(context);
    final chosen = state.mailbox ?? _server;
    final listed = state.mailboxes.any((box) => box.id == chosen);
    final children = <Widget>[
      Text(
        strings.serviceEmailIntro,
        style: TextStyle(color: palette.textSecondary, height: 1.5),
      ),
      DropdownButtonFormField<String>(
        key: ValueKey<String>(chosen),
        initialValue: chosen,
        isExpanded: true,
        decoration: InputDecoration(labelText: strings.serviceEmailSendWith),
        items: <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(
            value: _server,
            child: Text(
              strings.serviceEmailServerSettings,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          for (final box in state.mailboxes)
            DropdownMenuItem<String>(
              value: box.id,
              child: Text(box.label, overflow: TextOverflow.ellipsis),
            ),
          // Still chosen, but not in the list: NeoRouter did not list any, or
          // no longer lets this key send from it.
          if (chosen != _server && !listed)
            DropdownMenuItem<String>(
              value: chosen,
              child: Text(
                state.error != null
                    ? strings.serviceEmailChosenMailbox
                    : strings.serviceEmailUnavailableMailbox,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _busy
            ? null
            : (value) {
                if (value != null && value != chosen) _choose(value);
              },
      ),
      if (state.mailOff)
        InlineMessage(
          message: chosen == _server
              ? strings.serviceEmailOff
              : state.smtpConfigured
              ? strings.serviceEmailOffUsingServer
              : strings.serviceEmailOffNotSent,
        )
      else if (state.error != null)
        InlineMessage(message: state.error!)
      else if (state.mailboxes.isEmpty)
        Text(
          strings.serviceEmailNoMailbox,
          style: TextStyle(color: palette.textSecondary, height: 1.4),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: _busy ? null : _sendTest,
          child: Text(strings.serviceEmailSendTest),
        ),
      ),
      if (_problem != null) InlineMessage(message: _problem!, error: true),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AdminCard(
        id: 'email',
        eyebrow: strings.serviceEmailTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var index = 0; index < children.length; index++) ...<Widget>[
              if (index > 0) const SizedBox(height: 10),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}
