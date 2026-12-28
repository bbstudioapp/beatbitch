import 'dart:convert';
import 'dart:io';

import 'package:beat_bitch/l10n/app_localizations.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/session_trace.dart';
import 'package:beat_bitch/services/session_trace_store.dart';
import 'package:beat_bitch/widgets/diagnostic_export_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const fileSelector = MethodChannel('plugins.flutter.io/file_selector');
  late Directory tmp;
  late File exported;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'a',
      packageName: 'p',
      version: '0.7.1',
      buildNumber: '1',
      buildSignature: '',
    );
    tmp = Directory.systemTemp.createTempSync('trace_sheet_');
    exported = File('${tmp.path}/export.json');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(fileSelector, (call) async {
      if (call.method == 'getSavePath') return exported.path;
      return null;
    });
    SessionTraceStore.instance.debugEnable(() async => tmp);
  });

  tearDown(() {
    SessionTraceStore.instance.debugDisable();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(fileSelector, null);
    tmp.deleteSync(recursive: true);
  });

  Future<void> seedOneTrace() async {
    final r = SessionTraceStore.instance.begin(
      origin: const SessionTraceOrigin(SessionTraceKind.career),
      session: const Session(
        id: 's',
        name: 's',
        description: '',
        durationSeconds: 60,
        defaultMode: SessionMode.rhythm,
        steps: [],
      ),
    )!;
    r.step(
      source: SessionTraceSource.main,
      t: 0,
      mode: SessionMode.rhythm,
      from: Position.head,
      bpm: 80,
    );
    r.close('quit', t: 3);
    SessionTraceStore.instance.save(r);
    await SessionTraceStore.instance.flush();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<Map<String, dynamic>> exportWith(WidgetTester tester,
      {required bool traces}) async {
    await tester.runAsync(seedOneTrace);
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: DiagnosticExportSection()),
    ));
    final t = await AppLocalizations.delegate.load(const Locale('fr'));
    await tester.tap(find.text(t.profileDiagnosticExportButton));
    await settle(tester);
    final box = find.text(t.profileDiagnosticIncludeSessionTraces);
    expect(box, findsOneWidget);
    if (traces) {
      await tester.tap(box);
      await settle(tester);
    }
    await tester.tap(find.text(t.profileDiagnosticSaveButton));
    Map<String, dynamic>? payload;
    for (var i = 0; i < 200 && payload == null; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      try {
        payload =
            jsonDecode(exported.readAsStringSync()) as Map<String, dynamic>;
      } on FileSystemException {
        payload = null;
      } on FormatException {
        payload = null;
      }
    }
    await settle(tester);
    return payload!;
  }

  testWidgets('export avec la case cochée : le détail des séances y est',
      (tester) async {
    final payload = await exportWith(tester, traces: true);
    final sessions = (payload['sessionTraces'] as Map)['sessions'] as List;
    expect(sessions, hasLength(1));
    expect(sessions.single['kind'], 'career');
    expect(
        (sessions.single['moments'] as List).single, containsPair('e', 'quit'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('export sans la case : aucune trace, alors qu\'il en existe',
      (tester) async {
    final payload = await exportWith(tester, traces: false);
    expect(payload.containsKey('sessionTraces'), isFalse);
    expect(payload.containsKey('career'), isTrue,
        reason: 'témoin : l\'export a bien été écrit');
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('la feuille d\'export tient sur un écran bas sans déborder',
      (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: DiagnosticExportSection()),
    ));
    final t = await AppLocalizations.delegate.load(const Locale('fr'));
    await tester.tap(find.text(t.profileDiagnosticExportButton));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(t.profileDiagnosticIncludeSessionTraces), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
