import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/src/api_client.dart';
import 'package:neorecall/src/sharing/moment_share.dart';
import 'package:neorecall/src/sharing/share_moment_dialog.dart';

void main() {
  testWidgets('picks lines, creates a coded link and shows it', (tester) async {
    Map<String, dynamic>? sent;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'GET' && path.endsWith('/segments')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'segments': <Object?>[
              <String, Object?>{
                'public_id': 'seg-1',
                'text': 'We ship on Friday.',
                'voiceprint_name': 'Alex',
              },
              <String, Object?>{'public_id': 'seg-2', 'text': 'Private.'},
            ],
          }),
          200,
        );
      }
      if (request.method == 'GET' && path.endsWith('/shares')) {
        return http.Response('{"items":[]}', 200);
      }
      if (request.method == 'POST' && path.endsWith('/shares')) {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode(<String, Object?>{
            'id': 'link-1',
            'conversationId': 'conv-1',
            'title': 'Beta sync',
            'path': '/s/tok123',
            'url': 'https://recall.example.org/s/tok123',
            'code': '123456',
            'expiresAt': '2026-04-09T10:00:00.000Z',
            'active': true,
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });
    final api = MomentShareApi(
      NeoRecallApiClient(
        baseUrl: 'http://192.168.1.20:4500',
        token: 't',
        client: client,
      ),
    );

    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        home: Scaffold(
          body: ShareMomentDialog(
            api: api,
            target: const ShareTarget.moment('conv-1'),
            title: 'Beta sync',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('share-choose-lines')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('share-line-seg-1')));
    await tester.tap(find.byKey(const ValueKey<String>('share-needs-code')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('share-create')));
    await tester.pumpAndSettle();

    expect(sent, isNotNull);
    expect(sent!['segmentIds'], <String>['seg-1']);
    expect(sent!['includeSummary'], isTrue);
    expect(sent!['requireCode'], isTrue);
    expect(sent!['expiresInHours'], 24 * 7);
    expect(find.byKey(const ValueKey<String>('share-ready')), findsOneWidget);
    expect(find.text('https://recall.example.org/s/tok123'), findsOneWidget);
    expect(find.textContaining('123456'), findsOneWidget);
  });

  testWidgets('ticking transcript lines shares every line', (tester) async {
    Map<String, dynamic>? sent;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'GET' && path.endsWith('/segments')) {
        return http.Response(
          jsonEncode(<String, Object?>{
            'segments': <Object?>[
              <String, Object?>{'public_id': 'seg-1', 'text': 'One.'},
              <String, Object?>{'public_id': 'seg-2', 'text': 'Two.'},
            ],
          }),
          200,
        );
      }
      if (request.method == 'GET' && path.endsWith('/shares')) {
        return http.Response('{"items":[]}', 200);
      }
      if (request.method == 'POST' && path.endsWith('/shares')) {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode(<String, Object?>{
            'id': 'link-1',
            'conversationId': 'conv-1',
            'title': 'Beta sync',
            'path': '/s/tok123',
            'url': 'https://recall.example.org/s/tok123',
            'expiresAt': '2026-04-09T10:00:00.000Z',
            'active': true,
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });
    final api = MomentShareApi(
      NeoRecallApiClient(
        baseUrl: 'http://192.168.1.20:4500',
        token: 't',
        client: client,
      ),
    );

    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        home: Scaffold(
          body: ShareMomentDialog(
            api: api,
            target: const ShareTarget.moment('conv-1'),
            title: 'Beta sync',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Transcript lines'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 lines picked'), findsOneWidget);

    // Unticking clears them again.
    await tester.tap(find.text('Transcript lines'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 lines picked'), findsOneWidget);

    await tester.tap(find.text('Transcript lines'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('share-create')));
    await tester.pumpAndSettle();
    expect(sent!['segmentIds'], <String>['seg-1', 'seg-2']);
  });

  testWidgets('nothing picked keeps the create button off', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/segments')) {
        return http.Response('{"segments":[]}', 200);
      }
      return http.Response('{"items":[]}', 200);
    });
    final api = MomentShareApi(
      NeoRecallApiClient(baseUrl: '', token: 't', client: client),
    );
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        home: Scaffold(
          body: ShareMomentDialog(
            api: api,
            target: const ShareTarget.moment('conv-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('share-part-summary')));
    await tester.pumpAndSettle();
    final button = tester.widget<ButtonStyleButton>(
      find.byKey(const ValueKey<String>('share-create')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('a memory share uses the memory endpoints', (tester) async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add('${request.method} ${request.url.path}');
      if (request.url.path.endsWith('/shares/lines')) {
        return http.Response(
          '{"items":[{"id":"seg-9","text":"From the second moment.","speaker":"Alex"}]}',
          200,
        );
      }
      if (request.method == 'POST') {
        return http.Response(
          '{"id":"l","memoryId":"mem-1","title":"Showcase","path":"/s/t","active":true}',
          201,
        );
      }
      return http.Response('{"items":[]}', 200);
    });
    final api = MomentShareApi(
      NeoRecallApiClient(
        baseUrl: 'https://r.example.org',
        token: 't',
        client: client,
      ),
    );
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        home: Scaffold(
          body: ShareMomentDialog(
            api: api,
            target: const ShareTarget.memory('mem-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('share-choose-lines')));
    await tester.pumpAndSettle();
    expect(find.text('From the second moment.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('share-create')));
    await tester.pumpAndSettle();
    expect(paths, contains('GET /api/v1/memories/mem-1/shares/lines'));
    expect(paths, contains('POST /api/v1/memories/mem-1/shares'));
    expect(find.text('https://r.example.org/s/t'), findsOneWidget);
  });

  test('flags addresses people elsewhere cannot reach', () {
    expect(looksLocalOnly('http://192.168.188.251:4500/s/x'), isTrue);
    expect(looksLocalOnly('http://localhost:4500/s/x'), isTrue);
    expect(looksLocalOnly('http://neo-mini.local/s/x'), isTrue);
    expect(looksLocalOnly('https://recall.example.org/s/x'), isFalse);
    expect(looksLocalOnly('http://8.8.8.8/s/x'), isFalse);
  });
}
