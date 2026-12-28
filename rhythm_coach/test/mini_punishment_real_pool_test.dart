import 'dart:async';
import 'dart:ui' show Locale;

import 'package:beat_bitch/career/models/unlock_key.dart';
import 'package:beat_bitch/controllers/session_controller.dart';
import 'package:beat_bitch/models/anatomy_profile.dart';
import 'package:beat_bitch/models/punishment.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/ambience_engine.dart';
import 'package:beat_bitch/services/beep_engine.dart';
import 'package:beat_bitch/services/capability_axis.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/punishment_loader.dart';
import 'package:beat_bitch/services/random_comments_loader.dart';
import 'package:beat_bitch/services/tts_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Le tick mini-punition tire une fois par minute de séance jouée : le test
/// attend donc 60 s réelles, `Stopwatch` n'étant pas simulé par `flutter_test`.
/// Toutes les séances tournent en parallèle, dans une seule passe partagée par
/// les tests, pour ne payer qu'une minute.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ttsChannel = MethodChannel('flutter_tts');
  Future<void> pushFromEngine(String method, [Object? args]) {
    return TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
  }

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
    messenger.setMockMethodCallHandler(ttsChannel, (call) async {
      switch (call.method) {
        case 'speak':
          unawaited(pushFromEngine('speak.onStart', true));
          Timer(const Duration(milliseconds: 40),
              () => pushFromEngine('speak.onComplete', true));
          return 1;
        case 'getVoices':
          return <dynamic>[];
        default:
          return 1;
      }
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
    messenger.setMockMethodCallHandler(ttsChannel, null);
    for (final c in audioChannels) {
      messenger.setMockMethodCallHandler(c, null);
    }
    for (final name in wakelockChannels) {
      messenger.setMockMessageHandler(name, null);
    }
  });

  Future<_Run>? sharedRun;
  Future<_Run> playOneMinute() => sharedRun ??= _playOneMinute();

  test(
      'le tick tire une mini-punition dans le pool réellement chargé, '
      'dans chaque langue', () async {
    final run = await playOneMinute();

    expect(run.triggered['témoin'], 1,
        reason: 'le montage doit savoir voir une mini-punition, sinon le '
            'rouge des langues ne prouve rien');
    final silent = [
      for (final lang in const ['fr', 'en', 'de', 'es'])
        if (run.triggered[lang] == 0) lang,
    ];
    expect(silent, isEmpty,
        reason: 'aucune mini-punition tirée en ${_waitSeconds}s avec un '
            'taux de 1.0');
  }, timeout: const Timeout(Duration(seconds: 180)));

  test(
      'une débutante (niveau 1, basics) ne tire que la mini-punition jouable '
      'avec basics', () async {
    final run = await playOneMinute();

    expect(run.ids['débutante'], ['mini_bout'],
        reason: 'le tick doit tirer, et seulement dans les déblocages '
            'de basics');
  }, timeout: const Timeout(Duration(seconds: 180)));

  test(
      'le tick honore ensemble le profil, les plafonds posés par un FAIL et '
      'la main désactivée', () async {
    final run = await playOneMinute();

    expect(run.ceilingsAfterFail['câblage complet'],
        containsPair(CapabilityAxis.rhythmBpmCeilShallow, 60.0),
        reason: 'le FAIL doit avoir posé le plafond avant le tick');
    expect(run.ids['câblage complet'], ['mini_lick_lent'],
        reason: 'plafond de FAIL : plus de mini_bout ; main désactivée : '
            'plus de mini_biffle ; seule reste mini_lick_lent');
  }, timeout: const Timeout(Duration(seconds: 180)));

  test('le profil de capacités écarte la mini-punition qu\'il dépasse',
      () async {
    final run = await playOneMinute();

    expect(run.triggered['profil'], 0);
  }, timeout: const Timeout(Duration(seconds: 180)));

  test('un plafond posé par un FAIL de la séance écarte la mini-punition',
      () async {
    final run = await playOneMinute();

    expect(run.ceilingsAfterFail['plafond de FAIL'],
        containsPair(CapabilityAxis.rhythmBpmCeilShallow, 60.0),
        reason: 'le FAIL doit avoir posé le plafond avant le tick');
    expect(run.triggered['plafond de FAIL'], 0);
  }, timeout: const Timeout(Duration(seconds: 180)));

  test('un profil sans boules écarte la mini-punition qui les lèche', () async {
    final run = await playOneMinute();

    expect(run.triggered['avec boules'], 1);
    expect(run.triggered['sans boules'], 0);
  }, timeout: const Timeout(Duration(seconds: 180)));

  test('la main désactivée écarte la mini-punition de biffle', () async {
    final run = await playOneMinute();

    expect(run.triggered['main désactivée'], 0);
  }, timeout: const Timeout(Duration(seconds: 180)));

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

const _ballsBundle = PunishmentBundle(
  failPhrases: ['raté'],
  punishments: [],
  miniPunishments: [
    Punishment(
      id: 'boules',
      name: 'boules',
      durationSeconds: 10,
      steps: [
        SessionStep(
          time: 0,
          text: 'punition',
          mode: SessionMode.lick,
          from: Position.full,
          to: Position.balls,
          bpm: 55,
        ),
      ],
    ),
  ],
);

const _waitSeconds = 110;

const _failPunishment = Punishment(
  id: 'une_seconde',
  name: 'une seconde',
  durationSeconds: 1,
  steps: [
    SessionStep(time: 0, mode: SessionMode.breath, duration: 1),
  ],
);

CapabilityProfile _comforts(Map<CapabilityAxis, double> byAxis) =>
    CapabilityProfile({
      for (final e in byAxis.entries)
        e.key: CapabilityAxisState(best: e.value, comfort: e.value),
    });

class _Run {
  final Map<String, int> triggered;
  final Map<String, List<String>> ids;
  final Map<String, Map<CapabilityAxis, double>> ceilingsAfterFail;

  const _Run(this.triggered, this.ids, this.ceilingsAfterFail);
}

/// Chaque contrôleur « muet » n'a un pool vide que grâce à un seul fil du tick
/// (profil, plafond de FAIL, main, anatomie) : défaire ce fil le fait tirer.
Future<_Run> _playOneMinute() async {
  final loader = PunishmentLoader();
  final real = <String, PunishmentBundle>{
    for (final lang in const ['fr', 'en', 'de', 'es'])
      lang: await loader.load(locale: Locale(lang)),
  };
  final failBundle = PunishmentBundle(
    failPhrases: const ['raté'],
    punishments: const [_failPunishment],
    miniPunishments: real['fr']!.miniPunishments,
  );
  const shallow = CapabilityAxis.rhythmBpmCeilShallow;
  const biffleMax = CapabilityAxis.biffleBpmMax;
  final mustFire = <String, SessionController>{
    'témoin': _controllerFor(const PunishmentBundle(
      failPhrases: ['raté'],
      punishments: [],
      miniPunishments: [_tenSecondPunishment],
    )),
    for (final e in real.entries) e.key: _controllerFor(e.value),
    'avec boules': _controllerFor(_ballsBundle),
    'débutante': _controllerFor(
      real['fr']!,
      careerLevel: 1,
      unlockedKeys: const {UnlockKey.basics},
    ),
    'câblage complet': _controllerFor(
      failBundle,
      careerLevel: 3,
      unlockedKeys: const {
        UnlockKey.basics,
        UnlockKey.lickFull,
        UnlockKey.biffleBasic,
      },
      profile: _comforts({shallow: 200, biffleMax: 200}),
      includeHand: false,
      failable: true,
    ),
  };
  final mustStaySilent = <String, SessionController>{
    'profil': _controllerFor(
      real['fr']!,
      careerLevel: 1,
      unlockedKeys: const {UnlockKey.basics},
      profile: _comforts({shallow: 50}),
    ),
    'plafond de FAIL': _controllerFor(
      failBundle,
      careerLevel: 1,
      unlockedKeys: const {UnlockKey.basics},
      profile: _comforts({shallow: 200}),
      failable: true,
    ),
    'main désactivée': _controllerFor(
      real['fr']!,
      careerLevel: 3,
      unlockedKeys: const {UnlockKey.basics, UnlockKey.biffleBasic},
      profile: _comforts({shallow: 50, biffleMax: 200}),
      includeHand: false,
    ),
    'sans boules': _controllerFor(
      _ballsBundle,
      anatomy: const AnatomyProfile(hasBalls: false),
    ),
  };
  final all = {...mustFire, ...mustStaySilent};
  final miniIds = {for (final p in real['fr']!.miniPunishments) p.id};
  final ids = {for (final k in all.keys) k: <String>[]};
  for (final e in all.entries) {
    e.value.addListener(() {
      final id = e.value.currentPunishment?.id;
      if (id != null && miniIds.contains(id) && !ids[e.key]!.contains(id)) {
        ids[e.key]!.add(id);
      }
    });
  }

  await Future.wait(all.values.map((c) => c.start()));
  await Future<void>.delayed(const Duration(seconds: 1));
  final failable = {
    for (final e in all.entries)
      if (e.key == 'câblage complet' || e.key == 'plafond de FAIL')
        e.key: e.value,
  };
  await Future.wait(failable.values.map((c) => c.triggerFail()));
  final ceilingsAfterFail = {
    for (final e in failable.entries) e.key: e.value.capabilitySessionCeilings,
  };

  final deadline = DateTime.now().add(const Duration(seconds: _waitSeconds));
  while (DateTime.now().isBefore(deadline) &&
      mustFire.values.any((c) => c.miniPunishmentsTriggered == 0)) {
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  await Future<void>.delayed(const Duration(seconds: 3));
  final run = _Run(
    {for (final e in all.entries) e.key: e.value.miniPunishmentsTriggered},
    ids,
    ceilingsAfterFail,
  );
  await Future.wait(all.values.map((c) => c.stop()));
  return run;
}

SessionController _controllerFor(
  PunishmentBundle bundle, {
  int careerLevel = 0,
  Set<UnlockKey> unlockedKeys = const {},
  CapabilityProfile? profile,
  bool includeHand = true,
  bool failable = false,
  AnatomyProfile anatomy = AnatomyProfile.defaults,
}) {
  return SessionController(
    miniPunishmentRate: 1.0,
    careerLevel: careerLevel,
    unlockedKeys: unlockedKeys,
    capabilityProfile: profile,
    includeHand: includeHand,
    anatomy: anatomy,
    trackCapabilities: failable,
    staminaProfile: failable ? List<double>.filled(700, 100) : null,
    session: Session(
      id: 'mini',
      name: 'mini',
      description: '',
      durationSeconds: 600,
      defaultMode: SessionMode.rhythm,
      steps: [
        failable
            ? const SessionStep(
                time: 0,
                text: 'un',
                mode: SessionMode.rhythm,
                from: Position.tip,
                to: Position.head,
                bpm: 60,
              )
            : const SessionStep(time: 0, text: 'un', mode: SessionMode.rhythm),
      ],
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
