import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/main_controller.dart';
import 'package:neorecall/src/admin/admin_neorouter_client.dart';
import 'package:neorecall/src/admin/admin_service_email_card.dart';
import 'package:neorecall/src/api_client.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json'},
);

Map<String, dynamic> _email({
  bool connected = true,
  String? mailbox,
  bool withMailbox = true,
  bool mailOff = false,
  bool smtp = false,
}) => <String, dynamic>{
  'connected': connected,
  'mailbox': mailbox,
  'mailboxes': withMailbox
      ? <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'mb_send',
            'name': 'Service',
            'emailAddress': 'service@example.com',
            'displayName': 'NeoRecall',
          },
        ]
      : <Map<String, dynamic>>[],
  'mailOff': mailOff,
  'error': mailOff ? 'Email is turned off in NeoRouter.' : null,
  'smtpConfigured': smtp,
};

Future<void> _pump(WidgetTester tester, MockClient mock) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: AdminServiceEmailCard(
            controller: NeoRecallController(),
            client: AdminNeoRouterClient(
              NeoRecallApiClient(
                baseUrl: 'http://server.test',
                token: 'session-token',
                client: mock,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('stays hidden while NeoRouter is not connected', (tester) async {
    await _pump(
      tester,
      MockClient((_) async => _json(_email(connected: false))),
    );
    expect(find.text('Send service email with'), findsNothing);
  });

  testWidgets('choosing a mailbox saves it', (tester) async {
    String? chosen;
    final mock = MockClient((request) async {
      final path = request.url.path;
      if (path != '/api/v1/admin/neorouter/email') {
        return http.Response('{}', 404);
      }
      if (request.method == 'PUT') {
        chosen = jsonDecode(request.body)['mailbox'] as String?;
        return _json(<String, dynamic>{'mailbox': chosen});
      }
      return _json(_email(mailbox: chosen));
    });
    await _pump(tester, mock);

    expect(find.text('Send service email with'), findsOneWidget);
    expect(
      find.text('Server settings (SMTP from the environment)'),
      findsOneWidget,
    );
    expect(find.textContaining('allow this app to send'), findsNothing);

    await tester.tap(find.text('Server settings (SMTP from the environment)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('NeoRecall <service@example.com>').last);
    await tester.pumpAndSettle();
    expect(chosen, 'mb_send');
    expect(find.text('NeoRecall <service@example.com>'), findsOneWidget);
  });

  testWidgets('without an allowed mailbox it says where to allow one', (
    tester,
  ) async {
    await _pump(
      tester,
      MockClient((_) async => _json(_email(withMailbox: false))),
    );
    expect(
      find.text(
        'To use a NeoRouter mailbox, allow this app to send from it in NeoRouter under API keys → Email access.',
      ),
      findsOneWidget,
    );
  });

  for (final (mailbox, smtp, message) in <(String?, bool, String)>[
    (null, true, 'To send from a mailbox, turn it on there'),
    ('mb_send', true, 'so service email is sent with the server settings'),
    ('mb_send', false, 'so no service email is sent'),
  ]) {
    testWidgets('email off in NeoRouter: $message', (tester) async {
      await _pump(
        tester,
        MockClient(
          (_) async => _json(
            _email(
              mailbox: mailbox,
              withMailbox: false,
              mailOff: true,
              smtp: smtp,
            ),
          ),
        ),
      );
      expect(find.textContaining(message), findsOneWidget);
      expect(find.textContaining('allow this app to send'), findsNothing);
      expect(find.text('A mailbox NeoRouter no longer allows'), findsNothing);
      expect(
        find.text('The chosen NeoRouter mailbox'),
        mailbox == null ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('sends a test email to the admin', (tester) async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/email/test')) {
        return _json(<String, dynamic>{'sentTo': 'admin@example.com'});
      }
      return _json(_email(mailbox: 'mb_send'));
    });
    await _pump(tester, mock);
    await tester.tap(find.text('Send test email'));
    await tester.pumpAndSettle();
    expect(find.text('Test email sent to admin@example.com.'), findsOneWidget);
  });
}
