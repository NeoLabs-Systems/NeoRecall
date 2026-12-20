import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/main_controller.dart';
import 'package:neorecall/main_memories.dart';
import 'package:neorecall/main_theme.dart';
import 'package:neorecall/src/models/memory.dart';

/// Serves one canned detail payload instead of asking a server.
class _DetailController extends NeoRecallController {
  final List<String> toggled = <String>[];

  @override
  Future<Map<String, dynamic>> loadMemoryDetail(String id) async =>
      <String, dynamic>{
        'public_id': id,
        'entities': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'e1',
            'kind': 'person',
            'canonical_name_en': 'Sample Person',
            'display_name': null,
            'role': 'speaker',
          },
        ],
        'miniMemories': <Map<String, dynamic>>[
          <String, dynamic>{
            'public_id': 'mini-1',
            'kind': 'task',
            'text_en': 'Send the signed agreement',
            'status': 'open',
          },
        ],
        'contextItems': <Map<String, dynamic>>[],
        'sources': <Map<String, dynamic>>[
          <String, dynamic>{
            'conversation_id': 'conv-1',
            'started_at': '2026-08-25T10:00:00Z',
            'ended_at': '2026-08-25T10:00:05Z',
            'text': 'We should send the agreement today.',
          },
        ],
      };

  @override
  Future<void> updateMiniMemory(String id, String status) async {
    toggled.add('$id:$status');
  }
}

class _RetryController extends _DetailController {
  int attempts = 0;

  @override
  Future<Map<String, dynamic>> loadMemoryDetail(String id) async {
    if (++attempts == 1) throw StateError('offline');
    return super.loadMemoryDetail(id);
  }
}

RecallMemory _memory(String id, String title) => RecallMemory(
  id: id,
  type: 'meeting',
  title: title,
  summary: 'Summary of $title',
  emoji: '🤝',
  importance: 5,
  startedAt: DateTime.utc(2026, 8, 25, 10),
  endedAt: DateTime.utc(2026, 8, 25, 10, 30),
);

Future<_DetailController> _pumpMemories(
  WidgetTester tester,
  Size size, {
  _DetailController? fixture,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = (fixture ?? _DetailController())
    ..memories = <RecallMemory>[
      _memory('memory-1', 'First memory'),
      _memory('memory-2', 'Second memory'),
    ];
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: buildNeoRecallTheme(Brightness.dark),
      home: Scaffold(body: MemoriesScreen(controller: controller)),
    ),
  );
  await tester.tap(find.text('First memory'));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('a failed detail request can be retried in place', (tester) async {
    final controller = _RetryController();
    await _pumpMemories(
      tester,
      const Size(1280, 800),
      fixture: controller,
    );
    expect(controller.attempts, 1);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(controller.attempts, 2);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Sample Person'), findsOneWidget);
  });

  testWidgets('a wide window opens a memory as a side panel', (tester) async {
    final controller = await _pumpMemories(tester, const Size(1280, 800));

    final panel = find.byKey(const ValueKey<String>('memory-detail-panel'));
    expect(panel, findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('memory-detail-sheet')),
      findsNothing,
    );
    // Anchored to the right edge, full height.
    final rect = tester.getRect(panel);
    expect(rect.right, 1280);
    expect(rect.height, 800);
    expect(rect.width, 560);

    expect(find.text('Pin'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('MEETING'), findsOneWidget);
    expect(find.byTooltip('More actions'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.text('TASKS & PROMISES'), findsOneWidget);
    expect(find.text('1 open'), findsOneWidget);
    expect(find.text('Sample Person'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('memory-context-note')),
      findsOneWidget,
    );

    // Ticking a task answers immediately and tells the server.
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(controller.toggled, <String>['mini-1:completed']);
    expect(find.text('0 open'), findsOneWidget);

    // The arrows step through the list the panel was opened from.
    await tester.tap(find.byTooltip('Next memory'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: panel, matching: find.text('Second memory')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: panel,
        matching: find.text('Summary of Second memory'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone opens a memory as a sheet with an action grid', (
    tester,
  ) async {
    await _pumpMemories(tester, const Size(390, 844));

    expect(
      find.byKey(const ValueKey<String>('memory-detail-sheet')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('memory-detail-panel')),
      findsNothing,
    );
    final grid = find.byKey(const ValueKey<String>('memory-action-grid'));
    expect(grid, findsOneWidget);
    expect(
      find.descendant(of: grid, matching: find.text('Pin')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: grid, matching: find.text('Share')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: grid, matching: find.text('More')),
      findsOneWidget,
    );
    // Touch targets on a phone are at least 44 high.
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('memory-action-pin')))
          .height,
      greaterThanOrEqualTo(44),
    );

    // Sections are collapsible cards; the first one starts open.
    expect(find.text('Send the signed agreement'), findsOneWidget);
    expect(find.text('Sample Person'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey<String>('memory-section-people')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sample Person'), findsOneWidget);
    expect(find.text('Send the signed agreement'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
