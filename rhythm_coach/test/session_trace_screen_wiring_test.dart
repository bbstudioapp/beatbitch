import 'dart:convert';
import 'dart:io';

import 'package:beat_bitch/l10n/app_localizations.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/screens/session_screen.dart';
import 'package:beat_bitch/services/ambience_engine.dart';
import 'package:beat_bitch/services/beep_engine.dart';
import 'package:beat_bitch/services/coach_phrases_loader.dart';
import 'package:beat_bitch/services/punishment_loader.dart';
import 'package:beat_bitch/services/random_comments_loader.dart';
import 'package:beat_bitch/services/session_trace.dart';
import 'package:beat_bitch/services/session_trace_store.dart';
import 'package:beat_bitch/services/tts_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const session = Session(
  id: 'ecran',
  name: 'ecran',
  description: '',
  durationSeconds: 30,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(time: 0, mode: SessionMode.rhythm, bpm: 40, duration: 30),
  ],
);
const punishments = PunishmentBundle(failPhrases: [], punishments: []);
const comments = RandomCommentsBundle(
  comments: [],
  minIntervalSeconds: 999,
  maxIntervalSeconds: 999,
  scriptedCooldownSeconds: 4,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  const audioChannels = [
    MethodChannel('xyz.luan/audioplayers.global'),
    MethodChannel('xyz.luan/audioplayers'),
  ];
  const audioEventChannels = [
    EventChannel('xyz.luan/audioplayers.global/events'),
    EventChannel('xyz.luan/audioplayers/events/ambience_loop'),
  ];
  const wakelockChannels = [
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.toggle',
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.isEnabled',
  ];

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('trace_screen_');
    SessionTraceStore.instance.debugEnable(() async => tmp);
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      if (call.method == 'getVoices') return <dynamic>[];
      return 1;
    });
    for (final c in audioChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(c, (call) async => null);
    }
    for (final name in wakelockChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
        name,
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]),
      );
    }
    for (final channel in audioEventChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
              channel,
              MockStreamHandler.inline(
                onListen: (_, __) {},
              ));
    }
    await CoachPhrasesService.instance.ensureLoaded(locale: const Locale('en'));
  });

  tearDown(() {
    SessionTraceStore.instance.debugDisable();
    tmp.deleteSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    for (final c in audioChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(c, null);
    }
    for (final name in wakelockChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(name, null);
    }
    for (final channel in audioEventChannels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(channel, null);
    }
  });

  Future<Map<String, dynamic>> playThenLeave(
      WidgetTester tester, SessionTraceOrigin? origin) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: origin == null
          ? SessionScreen(
              session: session,
              tts: TtsService(),
              beep: _SilentBeepEngine(),
              ambience: _SilentAmbienceEngine(),
              punishmentBundle: punishments,
              randomComments: comments,
              autoStart: true,
            )
          : SessionScreen(
              session: session,
              tts: TtsService(),
              beep: _SilentBeepEngine(),
              ambience: _SilentAmbienceEngine(),
              punishmentBundle: punishments,
              randomComments: comments,
              autoStart: true,
              traceOrigin: origin,
            ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpWidget(const SizedBox());
    final dir = Directory('${tmp.path}/session_traces');
    bool written() =>
        dir.existsSync() && dir.listSync().any((e) => e.path.endsWith('.json'));
    for (var i = 0; i < 60 && !written(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    // La borne de l'écriture est un Timer de la zone simulée : la dépasser.
    await tester.pump(const Duration(seconds: 6));
    final files = dir.listSync().where((e) => e.path.endsWith('.json'));
    expect(files, hasLength(1));
    return jsonDecode(File(files.single.path).readAsStringSync())
        as Map<String, dynamic>;
  }

  testWidgets(
      'l\'écran de séance enregistre avec l\'origine que lui passe son '
      'lancement', (tester) async {
    final trace = await playThenLeave(tester,
        const SessionTraceOrigin(SessionTraceKind.career, encore: true));
    expect(trace['kind'], 'career');
    expect(trace['encore'], isTrue);
    expect(trace['steps'], isNotEmpty);
    expect((trace['moments'] as List).last,
        allOf(containsPair('e', 'quit'), containsPair('why', 'dispose')));
  });

  testWidgets('sans origine précisée : séance de la bibliothèque',
      (tester) async {
    final trace = await playThenLeave(tester, null);
    expect(trace['kind'], 'library');
    expect(trace.containsKey('encore'), isFalse);
  });

  Future<void> mountWithIntro(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: SessionScreen(
        session: session,
        tts: TtsService(),
        beep: _SilentBeepEngine(),
        ambience: _SilentAmbienceEngine(),
        punishmentBundle: punishments,
        randomComments: comments,
        introText: 'intro',
        traceOrigin: const SessionTraceOrigin(SessionTraceKind.career),
      ),
    ));
    await tester.pump();
    expect(find.text("I'M READY"), findsOneWidget);
  }

  Future<List<Map<String, dynamic>>> leaveAndRead(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    final dir = Directory('${tmp.path}/session_traces');
    List<File> files() => dir.existsSync()
        ? dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
        : const [];
    bool closed() =>
        files().isNotEmpty &&
        files().every((f) => f.readAsStringSync().contains('"e":"quit"'));
    for (var i = 0; i < 60 && !closed(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pump(const Duration(seconds: 6));
    return [
      for (final f in files())
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>
    ];
  }

  List<String> namesOf(Map<String, dynamic> trace) => [
        for (final m in (trace['moments'] as List).cast<Map>()) m['e'] as String
      ];

  testWidgets(
      'écran monté puis quitté pendant l\'intro, sans lancement : '
      'aucune trace', (tester) async {
    await mountWithIntro(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await leaveAndRead(tester), isEmpty);
  });

  testWidgets(
      'écran quitté pendant le décompte de préparation : la séance est '
      'écrite, sans consigne', (tester) async {
    await mountWithIntro(tester);
    await tester.tap(find.text("I'M READY"));
    await tester.pump(const Duration(seconds: 2));
    final traces = await leaveAndRead(tester);
    expect(traces, hasLength(1));
    expect(traces.single['kind'], 'career');
    expect(traces.single['steps'], isEmpty);
    expect(namesOf(traces.single), ['countdown', 'quit']);
    expect((traces.single['moments'] as List).last['why'], 'dispose');
  });

  testWidgets(
      'sortie d\'appli pendant le décompte : sortie et retour notés, le '
      'décompte qui repart, puis le démarrage', (tester) async {
    await mountWithIntro(tester);
    await tester.tap(find.text("I'M READY"));
    await tester.pump(const Duration(seconds: 2));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(seconds: 10));
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    final traces = await leaveAndRead(tester);
    expect(traces, hasLength(1));
    expect(namesOf(traces.single), [
      'countdown',
      'background',
      'foreground',
      'countdown',
      'start',
      'quit'
    ]);
    expect(traces.single['steps'], isNotEmpty);
  });
}

class _SilentBeepEngine extends BeepEngine {
  @override
  Future<void> init() async {}
  @override
  Future<void> applyStep(SessionStep step, SessionMode sessionMode) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _SilentAmbienceEngine extends AmbienceEngine {
  @override
  Future<void> play(String? assetPath) async {}
  @override
  Future<void> playForMode(SessionMode mode, {Position? depth}) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}
