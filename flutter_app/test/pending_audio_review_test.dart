import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/main_controller.dart';
import 'package:neorecall/main_pending_audio.dart';
import 'package:neorecall/main_theme.dart';
import 'package:neorecall/src/sync/pending_audio_preview.dart';

class _OfflineThenReady extends NeoRecallController {
  final refreshed = Completer<List<PendingAudioRecording>>();
  int requests = 0;

  @override
  Future<List<PendingAudioRecording>> loadPendingAudioRecordings() async {
    if (++requests == 1) throw StateError('Storage unavailable');
    return refreshed.future;
  }
}

void main() {
  testWidgets('a failed audio list stops spinning and can recover', (
    tester,
  ) async {
    final controller = _OfflineThenReady();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        theme: buildNeoRecallTheme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPendingAudioReviewSheet(context, controller),
              child: const Text('Open audio review'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open audio review'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('Storage unavailable'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(controller.requests, 2);
    expect(find.textContaining('Storage unavailable'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    controller.refreshed.complete(const <PendingAudioRecording>[]);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Storage unavailable'), findsNothing);
    expect(
      find.text('No retained audio is currently available to review.'),
      findsOneWidget,
    );
  });
}
