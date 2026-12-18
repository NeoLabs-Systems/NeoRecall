import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neorecall/l10n/gen/app_l10n.dart';
import 'package:neorecall/main_controller.dart';
import 'package:neorecall/main_local_install.dart';
import 'package:neorecall/main_theme.dart';
import 'package:neorecall/src/install/local_backend_installer.dart';

class _FakeInstaller implements LocalBackendInstallDriver {
  final runs = <Completer<LocalBackendInstallResult>>[];
  final progress = StreamController<LocalBackendInstallEvent>.broadcast();
  int cancellations = 0;

  @override
  Stream<LocalBackendInstallEvent> get events => progress.stream;

  @override
  Future<LocalBackendInstallResult> install({
    required LocalBackendChannel channel,
  }) {
    final run = Completer<LocalBackendInstallResult>();
    runs.add(run);
    return run.future;
  }

  @override
  void cancel() => cancellations++;

  @override
  void dispose() => unawaited(progress.close());
}

const _cancelled = LocalBackendInstallerException(
  'SETUP_CANCELLED',
  'Setup was cancelled.',
);
const _installed = LocalBackendInstallResult(
  backendUrl: 'http://localhost:4500',
  commandPath: '/fake/neorecall',
  channel: LocalBackendChannel.stable,
  serverVersion: '0.1.0',
);

Future<void> _open(WidgetTester tester, _FakeInstaller installer) async {
  final controller = NeoRecallController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: buildNeoRecallTheme(Brightness.dark),
      home: LocalInstallView(
        controller: controller,
        installer: installer,
        onBack: () {},
        onInstalled: () {},
      ),
    ),
  );
}

Finder get _start => find.text('Install the stable channel');

Future<void> _startAndCancel(WidgetTester tester) async {
  await tester.ensureVisible(_start);
  await tester.tap(_start);
  await tester.pump();
  await tester.ensureVisible(find.text('Cancel'));
  await tester.tap(find.text('Cancel'));
  await tester.pump();
}

void main() {
  testWidgets('a cancelled installation settles before retry can start', (
    tester,
  ) async {
    final installer = _FakeInstaller();
    await _open(tester, installer);
    await _startAndCancel(tester);

    expect(installer.cancellations, 1);
    expect(find.text('Finishing cancellation…'), findsOneWidget);
    expect(_start, findsNothing);
    // TextButton.icon uses a specialized subclass of TextButton.
    final back = find.ancestor(
      of: find.text('Back'),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    expect(tester.widget<TextButton>(back).onPressed, isNull);
    expect(installer.runs, hasLength(1));

    installer.runs.first.completeError(_cancelled);
    await tester.pumpAndSettle();
    expect(find.textContaining('SETUP_CANCELLED'), findsNothing);
    expect(_start, findsOneWidget);

    await tester.ensureVisible(_start);
    await tester.tap(_start);
    expect(installer.runs, hasLength(2));
    installer.runs.last.complete(_installed);
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('late success is not presented as a completed cancellation', (
    tester,
  ) async {
    final installer = _FakeInstaller();
    await _open(tester, installer);
    await _startAndCancel(tester);

    installer.runs.single.complete(_installed);
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('a failed rollback during cancellation stays visible', (
    tester,
  ) async {
    final installer = _FakeInstaller();
    await _open(tester, installer);
    await _startAndCancel(tester);
    installer.progress.add(
      const LocalBackendInstallEvent(
        stage: LocalBackendInstallStage.install,
        state: 'message',
        message: 'Could not restore the previous service.',
        errorCode: 'SETUP_ROLLBACK_INCOMPLETE',
      ),
    );
    await tester.pump();

    installer.runs.single.completeError(_cancelled);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not restore the previous service.'),
      findsOneWidget,
    );
    expect(_start, findsNothing);
  });
}
