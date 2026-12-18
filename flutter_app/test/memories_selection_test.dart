import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/main_controller.dart';
import 'package:neorecall/main_memories.dart';
import 'package:neorecall/main_theme.dart';
import 'package:neorecall/src/memories/memory_filters.dart';
import 'package:neorecall/src/models/memory.dart';

class _LibraryFixture extends NeoRecallController {
  final bulkCalls = <(List<String>, String)>[];

  @override
  Future<void> bulkMemories(List<String> ids, String action) async {
    bulkCalls.add((ids, action));
  }
}

Future<_LibraryFixture> _showLibrary(
  WidgetTester tester, {
  MemoriesTab tab = MemoriesTab.moments,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = _LibraryFixture()
    ..memories = [
      RecallMemory(
        id: 'morning',
        type: 'conversation',
        title: 'Morning plan',
        summary: 'Plan for today',
        emoji: '💬',
        importance: 5,
        startedAt: DateTime.utc(2026, 8, 24),
      ),
      RecallMemory(
        id: 'archive',
        type: 'conversation',
        title: 'Archived plan',
        summary: 'Plan from another day',
        emoji: '💬',
        importance: 5,
        startedAt: DateTime.utc(2026, 8, 20),
        archived: true,
      ),
    ];
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: buildNeoRecallTheme(Brightness.dark),
      home: Scaffold(
        body: MemoriesScreen(controller: controller, embedded: true, tab: tab),
      ),
    ),
  );
  return controller;
}

void main() {
  testWidgets('changing the filter cannot retarget hidden selections', (
    tester,
  ) async {
    final controller = await _showLibrary(tester);
    await tester.longPress(find.text('Morning plan'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('Morning plan'), findsNothing);
    expect(find.text('1 selected'), findsNothing);
    expect(find.byTooltip('Restore'), findsNothing);
    expect(controller.bulkCalls, isEmpty);

    await tester.longPress(find.text('Archived plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Restore'));
    await tester.pumpAndSettle();
    expect(controller.bulkCalls, hasLength(1));
    expect(controller.bulkCalls.single.$1, ['archive']);
    expect(controller.bulkCalls.single.$2, 'unarchive');
  });

  testWidgets('selection clears only when the effective query changes', (
    tester,
  ) async {
    await _showLibrary(tester);
    final field = find.byType(TextField);
    await tester.enterText(field, 'morning');
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Morning plan'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.enterText(field, ' MORNING ');
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.enterText(field, 'no match');
    await tester.pumpAndSettle();
    expect(find.text('Morning plan'), findsNothing);
    expect(find.text('1 selected'), findsNothing);
  });

  testWidgets('highlights do not offer moment selection', (tester) async {
    await _showLibrary(tester, tab: MemoriesTab.highlights);
    expect(find.text('Select'), findsNothing);
  });
}
