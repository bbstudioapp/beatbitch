import 'dart:ui' show Locale;

import 'package:beat_bitch/career/models/unlock_key.dart';
import 'package:beat_bitch/controllers/session_controller.dart';
import 'package:beat_bitch/models/punishment.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/ambience_engine.dart';
import 'package:beat_bitch/services/beep_engine.dart';
import 'package:beat_bitch/services/punishment_loader.dart';
import 'package:beat_bitch/services/random_comments_loader.dart';
import 'package:beat_bitch/services/tts_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Le tick mini-punition tire une fois par minute de séance jouée : le test
/// attend donc 60 s réelles, `Stopwatch` n'étant pas simulé par `flutter_test`.
/// Les cinq séances tournent en parallèle pour ne payer qu'une minute.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const audioChannels = [
    MethodChannel('xyz.luan/audioplayers.global'),
    MethodChannel('xyz.luan/audioplayers'),
  ];
  const wakelockChannels = [
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.toggle',
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.isEnabled',
  ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'),
        (call) async {
      if (call.method == 'getVoices') return <dynamic>[];
      return 1;
    });
    for (final c in audioChannels) {
      messenger.setMockMethodCallHandler(c, (call) async => null);
    }
    for (final name in wakelockChannels) {
      messenger.setMockMessageHandler(
        name,
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]),
      );
    }
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'), null);
    for (final c in audioChannels) {
      messenger.setMockMethodCallHandler(c, null);
    }
    for (final name in wakelockChannels) {
      messenger.setMockMessageHandler(name, null);
    }
  });

  test(
      'le tick tire une mini-punition dans le pool réellement chargé, '
      'dans chaque langue', () async {
    final loader = PunishmentLoader();
    final real = <String, PunishmentBundle>{
      for (final lang in const ['fr', 'en', 'de', 'es'])
        lang: await loader.load(locale: Locale(lang)),
    };
    final controllers = <String, SessionController>{
      'témoin': _controllerFor(const PunishmentBundle(
        failPhrases: ['raté'],
        punishments: [],
        miniPunishments: [_tenSecondPunishment],
      )),
      for (final e in real.entries) e.key: _controllerFor(e.value),
    };

    await Future.wait(controllers.values.map((c) => c.start()));
    final deadline = DateTime.now().add(const Duration(seconds: 75));
    while (DateTime.now().isBefore(deadline) &&
        controllers.values.any((c) => c.miniPunishmentsTriggered == 0)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final fired = {
      for (final e in controllers.entries)
        e.key: e.value.miniPunishmentsTriggered,
    };
    await Future.wait(controllers.values.map((c) => c.stop()));

    expect(fired['témoin'], 1,
        reason: 'le montage doit savoir voir une mini-punition, sinon le '
            'rouge des langues ne prouve rien');
    final silent = [
      for (final e in real.entries)
        if (fired[e.key] == 0)
          '${e.key} (pool mini ${e.value.miniPunishments.map((p) => p.durationSeconds).toList()})',
    ];
    expect(silent, isEmpty,
        reason: 'aucune mini-punition tirée en 75 s avec un taux de 1.0');
  }, timeout: const Timeout(Duration(seconds: 120)));

  test(
      'une débutante (niveau 1, basics) ne tire que la mini-punition jouable '
      'avec basics', () async {
    final bundle = await PunishmentLoader().load(locale: const Locale('fr'));
    final controller = _controllerFor(
      bundle,
      careerLevel: 1,
      unlockedKeys: const {UnlockKey.basics},
    );
    final fired = <String>[];
    controller.addListener(() {
      final id = controller.currentPunishment?.id;
      if (id != null && !fired.contains(id)) fired.add(id);
    });

    await controller.start();
    final deadline = DateTime.now().add(const Duration(seconds: 75));
    while (DateTime.now().isBefore(deadline) && fired.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    await controller.stop();

    expect(fired, ['mini_bout'],
        reason: 'le tick doit tirer, et seulement dans les déblocages '
            'de basics');
  }, timeout: const Timeout(Duration(seconds: 120)));

  test(
      'les quatre langues portent les mêmes mini-punitions, courtes et valides',
      () async {
    final loader = PunishmentLoader();
    final byLang = <String, PunishmentBundle>{
      for (final lang in const ['fr', 'en', 'de', 'es'])
        lang: await loader.load(locale: Locale(lang)),
    };
    final frShapes = byLang['fr']!.miniPunishments.map(_shape).toList();

    expect(frShapes.length, inInclusiveRange(4, 6));
    for (final e in byLang.entries) {
      final pool = e.value.miniPunishments;
      expect(pool.map(_shape).toList(), frShapes, reason: e.key);
      for (final p in pool) {
        expect(p.durationSeconds, lessThan(20), reason: '${e.key} ${p.id}');
        for (final step in p.steps) {
          expect(step.text, isNotEmpty, reason: '${e.key} ${p.id}');
          final (from, to) = (step.from, step.to);
          if (from != null && to != null) {
            expect(from.index, lessThan(to.index),
                reason: '${e.key} ${p.id} : from doit être plus haut que to');
          }
        }
      }
    }
  });

  test('les mini-punitions restent hors du tirage qui suit un fail', () async {
    for (final lang in const ['fr', 'en', 'de', 'es']) {
      final bundle = await PunishmentLoader().load(locale: Locale(lang));
      final failIds = bundle.punishments.map((p) => p.id).toSet();
      expect(
        bundle.miniPunishments.map((p) => p.id).toSet().intersection(failIds),
        isEmpty,
        reason: lang,
      );
    }
  });
}

String _shape(Punishment p) =>
    '${p.id} ${p.durationSeconds}s ${p.steps.map((s) => [
          s.time,
          s.mode,
          s.from,
          s.to,
          s.bpm,
          s.bpmEnd,
          s.duration,
        ]).toList()}';

const _tenSecondPunishment = Punishment(
  id: 'dix_secondes',
  name: 'dix secondes',
  durationSeconds: 10,
  steps: [
    SessionStep(
        time: 0, text: 'punition', mode: SessionMode.breath, duration: 5),
  ],
);

SessionController _controllerFor(
  PunishmentBundle bundle, {
  int careerLevel = 0,
  Set<UnlockKey> unlockedKeys = const {},
}) {
  return SessionController(
    miniPunishmentRate: 1.0,
    careerLevel: careerLevel,
    unlockedKeys: unlockedKeys,
    session: const Session(
      id: 'mini',
      name: 'mini',
      description: '',
      durationSeconds: 600,
      defaultMode: SessionMode.rhythm,
      steps: [SessionStep(time: 0, text: 'un', mode: SessionMode.rhythm)],
    ),
    tts: TtsService(),
    beep: _SilentBeepEngine(),
    ambience: _SilentAmbienceEngine(),
    punishmentBundle: bundle,
    randomComments: const RandomCommentsBundle(
      comments: [],
      minIntervalSeconds: 999,
      maxIntervalSeconds: 999,
      scriptedCooldownSeconds: 4,
    ),
  );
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
