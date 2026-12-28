import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:beat_bitch/career/models/challenge.dart';
import 'package:beat_bitch/career/models/level_milestone.dart';
import 'package:beat_bitch/career/models/unlock_key.dart';
import 'package:beat_bitch/controllers/session_controller.dart';
import 'package:beat_bitch/main.dart' show milestoneService;
import 'package:beat_bitch/models/posture.dart';
import 'package:beat_bitch/models/punishment.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_music.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/ambience_engine.dart';
import 'package:beat_bitch/services/beep_engine.dart';
import 'package:beat_bitch/services/capability_axis.dart';
import 'package:beat_bitch/services/humiliation_engine.dart';
import 'package:beat_bitch/services/music_clock.dart';
import 'package:beat_bitch/services/music_engine.dart';
import 'package:beat_bitch/services/obedience_engine.dart';
import 'package:beat_bitch/services/punishment_loader.dart';
import 'package:beat_bitch/services/random_comments_loader.dart';
import 'package:beat_bitch/services/saliva_engine.dart';
import 'package:beat_bitch/services/session_trace.dart';
import 'package:beat_bitch/services/session_trace_store.dart';
import 'package:beat_bitch/services/tts_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 11, 3, 20);
  void at(int ms) => now = DateTime.utc(2026, 11, 3, 20).add(
        Duration(milliseconds: ms),
      );
}

const _punishments = PunishmentBundle(
  failPhrases: ['tu craques'],
  punishments: [
    Punishment(
      id: 'p',
      name: 'p',
      durationSeconds: 1,
      steps: [
        SessionStep(
          time: 0,
          mode: SessionMode.rhythm,
          from: Position.tip,
          to: Position.head,
          bpm: 120,
        ),
      ],
    ),
  ],
);

const _shortSession = Session(
  id: 'trace-courte',
  name: 'trace-courte',
  description: '',
  durationSeconds: 3,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 80),
  ],
);

const _readySession = Session(
  id: 'trace-pret',
  name: 'trace-pret',
  description: '',
  durationSeconds: 60,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 80,
        awaitReady: true),
  ],
);

const _noSwallowSession = Session(
  id: 'trace-sans-deglutir',
  name: 'trace-sans-deglutir',
  description: '',
  durationSeconds: 9,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 80,
        swallowMode: SwallowMode.forbidden,
        awaitReady: true),
  ],
);

const _milestoneSession = Session(
  id: 'trace-jalon',
  name: 'trace-jalon',
  description: '',
  durationSeconds: 3,
  defaultMode: SessionMode.rhythm,
  milestoneId: 'trace-jalon',
  milestoneStartTime: 0,
  milestoneDurationSeconds: 3,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 80),
  ],
);

const _jumpSession = Session(
  id: 'trace-saut',
  name: 'trace-saut',
  description: '',
  durationSeconds: 33,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 80),
    SessionStep(
        time: 30,
        mode: SessionMode.rhythm,
        from: Position.mid,
        to: Position.throat,
        bpm: 100),
  ],
);

const _singleSession = Session(
  id: 'trace-reprise',
  name: 'trace-reprise',
  description: '',
  durationSeconds: 9,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 80),
  ],
);

const _challengeSession = Session(
  id: 'trace-defi',
  name: 'trace-defi',
  description: '',
  durationSeconds: 120,
  defaultMode: SessionMode.rhythm,
  steps: [
    SessionStep(
        time: 0,
        mode: SessionMode.rhythm,
        from: Position.head,
        to: Position.mid,
        bpm: 40,
        duration: 3),
    SessionStep(time: 3, mode: SessionMode.breath, duration: 13),
    SessionStep(
        time: 21,
        mode: SessionMode.rhythm,
        from: Position.mid,
        to: Position.full,
        bpm: 50,
        duration: 99),
  ],
  challenges: [
    Challenge(
      axis: CapabilityAxis.noswallowStreak,
      kind: ChallengeAxisKind.duration,
      targetThreshold: 40,
      mode: SessionMode.beg,
      comfortAtCalibration: 30.0,
    ),
  ],
  challengeTriggerTimes: [3],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ttsChannel = MethodChannel('flutter_tts');
  const codec = StandardMethodCodec();
  final spoken = <String>[];
  const audioChannels = [
    MethodChannel('xyz.luan/audioplayers.global'),
    MethodChannel('xyz.luan/audioplayers'),
  ];
  const wakelockChannels = [
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.isEnabled',
  ];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> pushFromEngine(String method) => messenger.handlePlatformMessage(
      'flutter_tts', codec.encodeMethodCall(MethodCall(method, true)), (_) {});

  late Directory tmp;
  late _Clock clock;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    spoken.clear();
    tmp = Directory.systemTemp.createTempSync('trace_ctrl_');
    clock = _Clock();
    messenger.setMockMethodCallHandler(ttsChannel, (call) async {
      switch (call.method) {
        case 'speak':
          spoken.add('${call.arguments}');
          unawaited(pushFromEngine('speak.onStart'));
          Timer(const Duration(milliseconds: 40),
              () => pushFromEngine('speak.onComplete'));
          return 1;
        case 'stop':
          unawaited(pushFromEngine('speak.onCancel'));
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
      messenger.setMockMessageHandler(name,
          (_) async => const StandardMessageCodec().encodeMessage([null]));
    }
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(ttsChannel, null);
    for (final c in audioChannels) {
      messenger.setMockMethodCallHandler(c, null);
    }
    for (final name in wakelockChannels) {
      messenger.setMockMessageHandler(name, null);
    }
    tmp.deleteSync(recursive: true);
  });

  SessionTraceStore storeIn(Directory dir) =>
      SessionTraceStore(baseDir: () async => dir, now: () => clock.now);

  SessionController build(
    Session session, {
    SessionTraceStore? store,
    BeepEngine? beep,
    SessionTraceOrigin origin = SessionTraceOrigin.library,
    String? coach,
    int level = 0,
  }) =>
      SessionController(
        staminaProfile: List<double>.filled(120, 100),
        session: session,
        tts: TtsService(),
        beep: beep ?? BeepEngine(),
        ambience: _SilentAmbienceEngine(),
        punishmentBundle: _punishments,
        randomComments: const RandomCommentsBundle(
          comments: [],
          minIntervalSeconds: 999,
          maxIntervalSeconds: 999,
          scriptedCooldownSeconds: 4,
        ),
        coachTag: coach,
        careerLevel: level,
        traceStore: store,
        traceOrigin: origin,
      );

  Future<void> waitUntil(bool Function() done,
      {Duration timeout = const Duration(seconds: 20)}) async {
    final deadline = DateTime.now().add(timeout);
    while (!done() && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<Map<String, dynamic>> onlyTrace(SessionTraceStore store) async {
    final all = await store.readAll();
    expect(all, hasLength(1));
    return all.single;
  }

  List<Map<String, dynamic>> stepsOf(Map<String, dynamic> trace) =>
      (trace['steps'] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> momentsOf(Map<String, dynamic> trace) =>
      (trace['moments'] as List).cast<Map<String, dynamic>>();
  List<String> namesOf(Map<String, dynamic> trace) =>
      [for (final m in momentsOf(trace)) m['e'] as String];
  Map<String, dynamic> moment(Map<String, dynamic> trace, String name) =>
      momentsOf(trace).firstWhere((m) => m['e'] == name);

  void seedSwallowControl() {
    milestoneService.seedForTest(catalog: const [
      LevelMilestone(
        id: 'trace-salive',
        humilRequired: 0,
        displayLabel: 'trace-salive',
        sequence: [],
        durationSeconds: 1,
        unlocks: [UnlockKey.sloppySwallowControl],
      ),
    ], completed: {
      'trace-salive'
    });
    addTearDown(() => milestoneService.seedForTest(catalog: const []));
  }

  test(
      'séance carrière avec « JE PEUX PAS » : pause, reprise, craquage, '
      'punition et fin à leur instant, consignes jouées dans l\'ordre vécu',
      () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession,
        store: store,
        origin: const SessionTraceOrigin(SessionTraceKind.career),
        coach: 'lilith',
        level: 3);
    await ctrl.start();
    clock.at(2000);
    await ctrl.pause();
    clock.at(5000);
    await ctrl.resume();
    await store.flush();
    clock.at(9500);
    await ctrl.triggerFail();
    await store.flush();
    expect(namesOf(await onlyTrace(store)), contains('fail'),
        reason: 'le craquage est écrit sans attendre la fin');
    clock.at(20000);
    await waitUntil(() => ctrl.isFinished);
    expect(ctrl.isFinished, isTrue);
    await store.flush();

    final trace = await onlyTrace(store);
    expect(trace['v'], SessionTraceRecorder.formatVersion);
    expect(trace['kind'], 'career');
    expect(trace['coach'], 'lilith');
    expect(trace['level'], 3);
    expect(namesOf(trace),
        ['pause', 'resume', 'fail', 'punishment', 'punishmentEnd', 'finish']);
    expect(moment(trace, 'pause')['at'], 2000);
    expect(moment(trace, 'resume')['at'], 5000);
    expect(moment(trace, 'fail')['at'], 9500);
    expect(moment(trace, 'punishment')['id'], 'p');
    expect(moment(trace, 'finish')['at'], 20000);
    expect(moment(trace, 'finish')['fail'], isTrue);

    final steps = stepsOf(trace);
    expect([for (final s in steps) s['src']],
        ['main', 'failBreath', 'punishment', 'main']);
    expect(steps[0]['at'], 0);
    expect(steps[0]['mode'], 'rhythm');
    expect(steps[0]['from'], 'head');
    expect(steps[0]['to'], 'mid');
    expect(steps[0]['bpm'], 80);
    expect(steps[1]['mode'], 'breath');
    expect(steps[1]['at'], 9500);
    expect(steps[2]['bpm'], 120);
    expect(steps[3]['t'], 30, reason: 'saut à la section suivante');
    expect(steps[3]['bpm'], 100);
  }, timeout: const Timeout(Duration(seconds: 40)));

  test(
      'séance quittée : la sortie est datée et close la trace ; un écran '
      'fermé sans sortie la close aussi', () async {
    final store = storeIn(tmp);
    final quitted = build(_jumpSession, store: store);
    await quitted.start();
    clock.at(7250);
    await quitted.stop();
    quitted.dispose();

    clock.at(60000);
    final closedByScreen = build(_jumpSession, store: store);
    await closedByScreen.start();
    clock.at(63000);
    closedByScreen.dispose();
    await store.flush();

    final all = await store.readAll();
    expect(all, hasLength(2));
    expect(namesOf(all[0]), ['quit'],
        reason: 'le dispose après la sortie n\'ajoute rien');
    expect(moment(all[0], 'quit')['at'], 7250);
    expect(moment(all[0], 'quit').containsKey('why'), isFalse);
    expect(namesOf(all[1]), ['quit']);
    expect(moment(all[1], 'quit')['at'], 3000);
    expect(moment(all[1], 'quit')['why'], 'dispose');
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'reprise de la boucle après un craquage sans section suivante : '
      'notée « restore »', () async {
    final store = storeIn(tmp);
    final ctrl = build(_singleSession, store: store);
    await ctrl.start();
    await ctrl.triggerFail();
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect([for (final s in stepsOf(trace)) s['src']],
        ['main', 'failBreath', 'punishment', 'restore']);
    expect(stepsOf(trace).last['bpm'], 80);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('punition surprise : notée comme telle, jamais comme un craquage',
      () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    await ctrl.start();
    await ctrl.debugRunMiniPunishment(_punishments.punishments.single);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['punishment', 'punishmentEnd', 'quit']);
    expect(moment(trace, 'punishment')['surprise'], isTrue);
    expect(stepsOf(trace)[1]['src'], 'punishment');
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'arrière-plan : la pause est marquée et la trace écrite sans attendre '
      'la fin', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    await ctrl.start();
    clock.at(4000);
    ctrl.onAppBackgrounded();
    await waitUntil(() => ctrl.isPaused);
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['background', 'pause'],
        reason: 'écrite dès le passage en arrière-plan');
    expect(moment(trace, 'pause')['bg'], isTrue);
    await ctrl.stop();
    await store.flush();
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'arrière-plan pendant un craquage : la trace est écrite, puis la '
      'pause qui suit la punition', () async {
    final store = storeIn(tmp);
    final ctrl = build(_singleSession, store: store);
    await ctrl.start();
    final failing = ctrl.triggerFail();
    await waitUntil(() => ctrl.failPhase == FailPhase.punishment);
    await store.flush();
    ctrl.onAppBackgrounded();
    await store.flush();
    final during = await onlyTrace(store);
    expect(namesOf(during), contains('punishment'),
        reason: 'écrite au passage en arrière-plan, flow en cours');
    await failing;
    await waitUntil(() => ctrl.isPaused);
    await store.flush();
    final after = await onlyTrace(store);
    expect(namesOf(after).last, 'pause');
    expect(momentsOf(after).last['bg'], isTrue);
    await ctrl.stop();
    await store.flush();
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('séance lancée en arrière-plan : la pause d\'entrée est notée',
      () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    ctrl.onAppBackgrounded();
    await ctrl.start();
    expect(ctrl.isPaused, isTrue);
    ctrl.onAppForegrounded();
    await ctrl.resume();
    await waitUntil(() => ctrl.hasConfig);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['pause', 'foreground', 'resume', 'quit'],
        reason: 'parti en arrière-plan avant le lancement : seul le retour '
            'est noté');
    expect(moment(trace, 'pause')['bg'], isTrue);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'Utilise-moi : montée, consignes marquées, craquage qui y met fin '
      'et retour à la séance normale', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    ctrl.onUseMeEnded = (_) async => _singleSession;
    await ctrl.start();
    await ctrl.requestUpgrade(
      insistentBeg: const SessionStep(
          time: 0, mode: SessionMode.beg, from: Position.tip, duration: 1),
      upcomingSession: _singleSession,
      useMe: true,
    );
    await ctrl.triggerFail();
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(
        namesOf(trace),
        containsAllInOrder(
            ['upgrade', 'fail', 'useMeEnd', 'punishment', 'resumeNormal']));
    expect(moment(trace, 'upgrade')['useMe'], isTrue);
    expect(stepsOf(trace).where((s) => s['useMe'] == true), isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('régénération après défi : notée', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    await ctrl.start();
    await ctrl.requestPostChallengeRegen(upcomingSession: _singleSession);
    await ctrl.stop();
    await store.flush();
    expect(namesOf(await onlyTrace(store)), ['regen', 'quit']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('break scripté et changement de posture : notés', () async {
    final store = storeIn(tmp);
    final ctrl = build(
      const Session(
        id: 'trace-break',
        name: 'trace-break',
        description: '',
        durationSeconds: 60,
        defaultMode: SessionMode.rhythm,
        steps: [
          SessionStep(time: 0, mode: SessionMode.rhythm, bpm: 80),
          SessionStep(time: 2, mode: SessionMode.rhythm, bpm: 90),
          SessionStep(time: 3, mode: SessionMode.rhythm, bpm: 95),
        ],
        breaks: [ScriptedBreak(time: 1, durationSeconds: 1)],
        postureChanges: [PostureChange(time: 3, pose: Posture.kneeling)],
      ),
      store: store,
    );
    await ctrl.start();
    await waitUntil(() => ctrl.awaitingPostureReady);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(
        namesOf(trace), containsAllInOrder(['break', 'breakEnd', 'posture']));
    expect(moment(trace, 'posture')['pose'], 'kneeling');
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'défi lancé puis abandonné : lancement, issue, segments et souffle '
      'post-défi', () async {
    final store = storeIn(tmp);
    final ctrl = build(_challengeSession, store: store);
    await ctrl.start();
    await waitUntil(() => ctrl.challengePhase == ChallengePhase.breath);
    ctrl.onChallengeTapGo();
    await waitUntil(() => ctrl.challengePhase == ChallengePhase.live);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    ctrl.onChallengeTapStop();
    await waitUntil(() => ctrl.challengePhase == ChallengePhase.ended);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    const axis = 'noswallow.streak';
    expect(trace['challenges'], [
      {'axis': axis, 'target': 40, 't': 3}
    ]);
    expect(moment(trace, 'challengeStart')['axis'], axis);
    expect(moment(trace, 'challengeEnd'),
        allOf(containsPair('axis', axis), containsPair('outcome', 'fail')));
    final sources = [for (final s in stepsOf(trace)) s['src']];
    expect(sources, containsAllInOrder(['challenge', 'challengeBreath']));
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      'la profondeur notée est celle que le moteur a tirée, pas celle du '
      'script', () async {
    final store = storeIn(tmp);
    final ctrl = build(
      const Session(
        id: 'trace-tirage',
        name: 'trace-tirage',
        description: '',
        durationSeconds: 60,
        defaultMode: SessionMode.rhythm,
        steps: [
          SessionStep(
              time: 0,
              mode: SessionMode.rhythm,
              from: Position.throat,
              to: Position.throat,
              bpm: 80),
        ],
      ),
      store: store,
    );
    await ctrl.start();
    await ctrl.stop();
    await store.flush();
    final step = stepsOf(await onlyTrace(store)).single;
    expect(step['to'], 'throat');
    expect(['tip', 'head', 'mid'], contains(step['from']),
        reason: 'à from == to, le moteur tire un départ moins profond');
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('séance musicale : craquage, respiration et reprise du morceau notés',
      () async {
    final store = storeIn(tmp);
    final port = _Port();
    final ctrl = SessionController(
      session: const Session(
        id: 'trace-musique',
        name: 'trace-musique',
        description: '',
        durationSeconds: 100,
        defaultMode: SessionMode.rhythm,
        steps: [
          SessionStep(
              time: 0,
              mode: SessionMode.rhythm,
              from: Position.tip,
              to: Position.head,
              bpm: 61),
        ],
        music: SessionMusic(
          asset: 'audio/music/test_track.mp3',
          bpm: 121.96,
          firstBeatSeconds: 16.934,
        ),
      ),
      tts: TtsService(),
      beep: BeepEngine(),
      ambience: _SilentAmbienceEngine(),
      punishmentBundle: _punishments,
      randomComments: const RandomCommentsBundle(
        comments: [],
        minIntervalSeconds: 999,
        maxIntervalSeconds: 999,
        scriptedCooldownSeconds: 4,
      ),
      music:
          MusicEngine(port: port, clock: MusicClock(now: () => Duration.zero)),
      traceStore: store,
    );
    Future<void> at(double seconds) async {
      port.seek(Duration(milliseconds: (seconds * 1000).round()));
      await Future<void>.delayed(Duration.zero);
      ctrl.debugTick();
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    await ctrl.start();
    await at(1);
    await ctrl.triggerFail();
    await store.flush();
    expect(namesOf(await onlyTrace(store)), ['fail'],
        reason: 'le craquage est écrit sans attendre la fin');
    await at(30);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(trace['music'], 'audio/music/test_track.mp3');
    expect(namesOf(trace), ['fail', 'quit']);
    expect([for (final s in stepsOf(trace)) s['src']],
        ['main', 'failBreath', 'restore']);
    expect(stepsOf(trace).last['bpm'], 61);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('une écriture qui échoue ne casse ni la séance ni la suivante',
      () async {
    final blocker = File('${tmp.path}/bloque')..writeAsStringSync('x');
    final store = SessionTraceStore(
        baseDir: () async => Directory('${blocker.path}/sous'),
        now: () => clock.now);
    final first = build(_singleSession, store: store);
    await first.start();
    await first.triggerFail();
    await waitUntil(() => first.isFinished);
    expect(first.isFinished, isTrue);
    expect(first.hadFailThisSession, isTrue);
    await store.flush();
    expect(await store.readAll(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('stats.sessions_completed'), 1);

    blocker.deleteSync();
    clock.at(60000);
    final second = build(_jumpSession, store: store);
    await second.start();
    await second.stop();
    await store.flush();
    final traces = await store.readAll();
    expect(traces, hasLength(1));
    expect(namesOf(traces.single), ['quit']);
  }, timeout: const Timeout(Duration(seconds: 40)));

  test(
      'rien ne change dans le jeu : consignes jouées, phrases et profil '
      'identiques avec et sans enregistreur', () async {
    Future<(List<String>, List<String>, Map<String, Object?>)> play(
        SessionTraceStore? store) async {
      SharedPreferences.setMockInitialValues({});
      spoken.clear();
      final beep = _SpyBeep();
      final ctrl = build(_singleSession, store: store, beep: beep);
      await ctrl.start();
      await ctrl.pause();
      await ctrl.resume();
      await ctrl.triggerFail();
      await waitUntil(() => ctrl.isFinished);
      expect(ctrl.isFinished, isTrue);
      await store?.flush();
      final prefs = await SharedPreferences.getInstance();
      // Comptés sur l'horloge murale : varient d'une passe à l'autre.
      const wallClockCounters = {'stats.total_seconds', 'stats.throatfucks'};
      final profile = {
        for (final k in prefs.getKeys())
          if (!wallClockCounters.contains(k)) k: prefs.get(k),
      };
      ctrl.dispose();
      return (beep.played, List<String>.of(spoken), profile);
    }

    final without = await play(null);
    final store = storeIn(tmp);
    final withTrace = await play(store);
    expect(withTrace.$1, without.$1);
    expect(withTrace.$2, without.$2);
    expect(withTrace.$3, without.$3);
    expect(withTrace.$1, isNotEmpty);
    final traces = await store.readAll();
    expect(traces, hasLength(1),
        reason: 'témoin : l\'enregistreur a bien tourné');
    expect(stepsOf(traces.single), hasLength(withTrace.$1.length));
  }, timeout: const Timeout(Duration(seconds: 60)));

  test(
      'Utilise-moi tenu jusqu\'à la fin de la séance : sa fin est notée avant '
      'la clôture', () async {
    final store = storeIn(tmp);
    final ctrl = build(_shortSession, store: store);
    await ctrl.start();
    await ctrl.requestUpgrade(
      insistentBeg: const SessionStep(
          time: 0, mode: SessionMode.beg, from: Position.tip, duration: 1),
      upcomingSession: _shortSession,
      useMe: true,
    );
    await waitUntil(() => ctrl.isFinished,
        timeout: const Duration(seconds: 60));
    expect(ctrl.isFinished, isTrue);
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['upgrade', 'useMeEnd', 'finish']);
    final prefs = await SharedPreferences.getInstance();
    expect(moment(trace, 'useMeEnd')['held'], greaterThan(0));
    expect(
        moment(trace, 'useMeEnd')['held'], prefs.getInt('stats.max_use_me_sec'),
        reason: 'la durée notée est celle que le profil a reçue');
  }, timeout: const Timeout(Duration(seconds: 70)));

  test(
      'une consigne porte son ancrage, sa force, la règle de déglutition en '
      'vigueur et l\'attente de mise en place', () async {
    seedSwallowControl();
    final store = storeIn(tmp);
    final ctrl = build(
      const Session(
        id: 'trace-consigne',
        name: 'trace-consigne',
        description: '',
        durationSeconds: 60,
        defaultMode: SessionMode.rhythm,
        steps: [
          SessionStep(
              time: 0,
              mode: SessionMode.rhythm,
              from: Position.head,
              to: Position.throat,
              bpm: 80,
              anchor: BeatAnchor.to,
              ratio: 3,
              swallowMode: SwallowMode.forbidden),
          SessionStep(
              time: 1,
              mode: SessionMode.lick,
              from: Position.tip,
              to: Position.head,
              bpm: 60,
              swallowMode: SwallowMode.allowed,
              awaitReady: true),
        ],
      ),
      store: store,
    );
    await ctrl.start();
    await waitUntil(() => ctrl.awaitingPostureReady);
    expect(ctrl.awaitingPostureReady, isTrue);
    await ctrl.stop();
    await store.flush();
    final steps = stepsOf(await onlyTrace(store));
    expect(steps, hasLength(2));
    expect(
        steps[0],
        allOf(containsPair('anchor', 'to'), containsPair('ratio', 3),
            containsPair('swallowMode', 'forbidden')));
    expect(steps[0].keys, isNot(contains('awaitReady')));
    expect(steps[1]['awaitReady'], isTrue);
    expect(
        steps[1].keys,
        isNot(anyOf(
            contains('anchor'), contains('ratio'), contains('swallowMode'))));
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'déglutition interdite sans la compétence : la consigne note la règle '
      'restée en vigueur', () async {
    milestoneService.seedForTest(catalog: const []);
    final store = storeIn(tmp);
    final ctrl = build(
      const Session(
        id: 'trace-salive-ignoree',
        name: 'trace-salive-ignoree',
        description: '',
        durationSeconds: 60,
        defaultMode: SessionMode.rhythm,
        steps: [
          SessionStep(
              time: 0,
              mode: SessionMode.rhythm,
              from: Position.head,
              to: Position.mid,
              bpm: 80,
              swallowMode: SwallowMode.forbidden),
        ],
      ),
      store: store,
    );
    await ctrl.start();
    expect(ctrl.swallowMode, SwallowMode.allowed);
    await ctrl.stop();
    await store.flush();
    expect(stepsOf(await onlyTrace(store)).single.keys,
        isNot(contains('swallowMode')));
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'la règle de déglutition en vigueur suit aussi les consignes hors '
      'timeline : punition surprise sous interdiction', () async {
    seedSwallowControl();
    final store = storeIn(tmp);
    final ctrl = build(_noSwallowSession, store: store);
    await ctrl.start();
    expect(ctrl.swallowMode, SwallowMode.forbidden);
    await ctrl.debugRunMiniPunishment(_punishments.punishments.single);
    await ctrl.stop();
    await store.flush();
    final steps = stepsOf(await onlyTrace(store));
    expect([for (final s in steps) s['src']],
        containsAllInOrder(['main', 'punishment']));
    expect(steps.firstWhere((s) => s['src'] == 'punishment')['swallowMode'],
        'forbidden');
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'un craquage lève l\'interdiction de déglutir ; la reprise de la boucle '
      'ne rejoue pas l\'attente de mise en place', () async {
    seedSwallowControl();
    final store = storeIn(tmp);
    final ctrl = build(_noSwallowSession, store: store);
    await ctrl.start();
    await waitUntil(() => ctrl.awaitingPostureReady);
    ctrl.confirmPostureReady();
    await ctrl.triggerFail();
    await ctrl.stop();
    await store.flush();
    final steps = stepsOf(await onlyTrace(store));
    expect([for (final s in steps) s['src']],
        ['main', 'failBreath', 'punishment', 'restore']);
    expect(
        steps[0],
        allOf(containsPair('swallowMode', 'forbidden'),
            containsPair('awaitReady', true)));
    for (final s in steps.skip(1)) {
      expect(
          s.keys, isNot(anyOf(contains('swallowMode'), contains('awaitReady'))),
          reason: '${s['src']}');
    }
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('mise en place validée au bouton : « prête » notée', () async {
    final store = storeIn(tmp);
    final ctrl = build(_readySession, store: store);
    await ctrl.start();
    await waitUntil(() => ctrl.awaitingPostureReady);
    expect(ctrl.awaitingPostureReady, isTrue);
    clock.at(4200);
    ctrl.confirmPostureReady();
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['ready', 'quit']);
    expect(moment(trace, 'ready'),
        allOf(containsPair('at', 4200), containsPair('by', 'button')));
  }, timeout: const Timeout(Duration(seconds: 20)));

  testWidgets(
      'mise en place jamais validée : « prête » notée à l\'expiration du délai',
      (tester) async {
    final store = storeIn(tmp);
    const audioEvents = [
      EventChannel('xyz.luan/audioplayers.global/events'),
      EventChannel('xyz.luan/audioplayers/events/ambience_loop'),
    ];
    for (final c in audioEvents) {
      messenger.setMockStreamHandler(
          c, MockStreamHandler.inline(onListen: (_, __) {}));
      addTearDown(() => messenger.setMockStreamHandler(c, null));
    }
    final ctrl = build(_readySession, store: store, beep: _MuteBeep());
    unawaited(ctrl.start());
    for (var i = 0; i < 20 && !ctrl.awaitingPostureReady; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(ctrl.awaitingPostureReady, isTrue);
    await tester.pump(const Duration(minutes: 2, seconds: 1));
    expect(ctrl.awaitingPostureReady, isFalse);
    unawaited(ctrl.stop());
    final dir = Directory('${tmp.path}/session_traces');
    bool written() =>
        dir.existsSync() && dir.listSync().any((e) => e.path.endsWith('.json'));
    for (var i = 0; i < 60 && !written(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pump(const Duration(seconds: 6));
    final file = dir.listSync().singleWhere((e) => e.path.endsWith('.json'));
    final trace =
        jsonDecode(File(file.path).readAsStringSync()) as Map<String, dynamic>;
    expect(namesOf(trace), ['ready', 'quit']);
    expect(moment(trace, 'ready')['by'], 'timeout');
    ctrl.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  test(
      'craquage rattrapé par la relance du jalon : la fin le compte comme '
      'craquage', () async {
    final store = storeIn(tmp);
    final ctrl = build(_milestoneSession, store: store);
    var retried = 0;
    ctrl.onMilestoneRetry = (_) async {
      retried++;
      return true;
    };
    await ctrl.start();
    await ctrl.triggerFail();
    expect(retried, 1);
    await waitUntil(() => ctrl.isFinished);
    expect(ctrl.isFinished, isTrue);
    expect(ctrl.hadFailThisSession, isFalse,
        reason: 'le jeu ne compte pas ce craquage : la trace, si');
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['fail', 'finish']);
    expect(moment(trace, 'finish')['fail'], isTrue);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      '« JE PEUX PAS » pendant la punition d\'un craquage : noté et marqué '
      'pendant la punition', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    await ctrl.start();
    unawaited(ctrl.triggerFail());
    await waitUntil(() => ctrl.failPhase == FailPhase.punishment);
    expect(ctrl.failPhase, FailPhase.punishment);
    await ctrl.triggerFail();
    await waitUntil(() => ctrl.failPhase != FailPhase.punishment);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace),
        containsAllInOrder(['fail', 'punishment', 'fail', 'punishmentEnd']));
    final fails = [
      for (final m in momentsOf(trace))
        if (m['e'] == 'fail') m
    ];
    expect(fails, hasLength(2));
    expect(fails[0].keys,
        isNot(anyOf(contains('inPunishment'), contains('surprise'))));
    expect(fails[1]['inPunishment'], isTrue);
    expect(fails[1].keys, isNot(contains('surprise')));
    expect(moment(trace, 'punishmentEnd')['abandoned'], isTrue);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      '« JE PEUX PAS » pendant une punition surprise : noté, marqué '
      'surprise, et compté comme craquage à la fin', () async {
    final store = storeIn(tmp);
    final ctrl = build(_shortSession, store: store);
    await ctrl.start();
    unawaited(ctrl.debugRunMiniPunishment(_punishments.punishments.single));
    await waitUntil(() => ctrl.failPhase == FailPhase.punishment);
    expect(ctrl.failPhase, FailPhase.punishment);
    await ctrl.triggerFail();
    await waitUntil(() => ctrl.isFinished);
    expect(ctrl.isFinished, isTrue);
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace), ['punishment', 'fail', 'punishmentEnd', 'finish']);
    expect(
        moment(trace, 'fail'),
        allOf(containsPair('inPunishment', true),
            containsPair('surprise', true)));
    expect(moment(trace, 'finish')['fail'], isTrue,
        reason: 'un « JE PEUX PAS » pendant une punition est un craquage');
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      'punition surprise jouée en entier après une punition abandonnée : '
      'récompensée, et notée sans abandon', () async {
    final store = storeIn(tmp);
    final ctrl = build(_singleSession, store: store);
    await ctrl.start();
    final failing = ctrl.triggerFail();
    await waitUntil(() => ctrl.failPhase == FailPhase.punishment);
    expect(ctrl.failPhase, FailPhase.punishment);
    await ctrl.triggerFail();
    await failing;
    ctrl.obedience.seed(20);
    ctrl.humiliation.seed(career: 0, session: 20);
    await ctrl.debugRunMiniPunishment(_punishments.punishments.single);
    final obedience = ctrl.obedience.score;
    final humiliation = ctrl.humiliation.sessionScore;
    await ctrl.stop();
    await store.flush();
    final ends = [
      for (final m in momentsOf(await onlyTrace(store)))
        if (m['e'] == 'punishmentEnd') m['abandoned'] ?? false
    ];
    expect({
      'obéissance': obedience,
      'humiliation': humiliation,
      'abandons': ends,
    }, {
      'obéissance': 20 + ObedienceEngine.bumpPunishmentCompleted,
      'humiliation': 20 + HumiliationEngine.bumpPunishmentCompleted,
      'abandons': [true, false],
    });
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      'punition surprise vraiment abandonnée : pénalisée sans récompense, et '
      'notée abandonnée', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    await ctrl.start();
    ctrl.obedience.seed(20);
    ctrl.humiliation.seed(career: 0, session: 20);
    final surprise =
        ctrl.debugRunMiniPunishment(_punishments.punishments.single);
    await waitUntil(() => ctrl.failPhase == FailPhase.punishment);
    expect(ctrl.failPhase, FailPhase.punishment);
    await ctrl.triggerFail();
    await surprise;
    final obedience = ctrl.obedience.score;
    final humiliation = ctrl.humiliation.sessionScore;
    await ctrl.stop();
    await store.flush();
    expect(
        moment(await onlyTrace(store), 'punishmentEnd')['abandoned'], isTrue);
    expect(obedience, 20 - 2 * ObedienceEngine.malusPunishmentAbandoned);
    expect(humiliation, 20 - 2 * HumiliationEngine.malusPunishmentAbandoned);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      '« JE PEUX PAS » pressé pendant un défi : noté avec l\'axe, sans effet '
      'dans le jeu, et compté comme craquage à la fin', () async {
    final store = storeIn(tmp);
    final ctrl = build(_challengeSession, store: store);
    await ctrl.start();
    await waitUntil(() => ctrl.challengePhase == ChallengePhase.breath);
    ctrl.onChallengeTapGo();
    await waitUntil(() => ctrl.challengePhase == ChallengePhase.live);
    await ctrl.triggerFail();
    expect(ctrl.challengePhase, ChallengePhase.live);
    expect(ctrl.isFailFlowActive, isFalse);
    expect(ctrl.hadFailThisSession, isFalse);
    ctrl.onChallengeTapStop();
    await waitUntil(() => ctrl.challengePhase == ChallengePhase.ended);
    await ctrl.debugFinishSuccess();
    expect(ctrl.isFinished, isTrue);
    await store.flush();
    final trace = await onlyTrace(store);
    expect(namesOf(trace),
        containsAllInOrder(['challengeStart', 'fail', 'challengeEnd']));
    expect(namesOf(trace), isNot(contains('punishment')));
    expect(moment(trace, 'fail'), {
      'at': moment(trace, 'fail')['at'],
      't': moment(trace, 'fail')['t'],
      'e': 'fail',
      'inChallenge': true,
      'axis': 'noswallow.streak',
    });
    expect(moment(trace, 'finish')['fail'], isTrue);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
      'séance quittée avant la première consigne : écrite quand même, '
      'sans consigne', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    ctrl.onAppBackgrounded();
    await ctrl.start();
    expect(ctrl.isPaused, isTrue);
    clock.at(1500);
    await ctrl.stop();
    await store.flush();
    final trace = await onlyTrace(store);
    expect(stepsOf(trace), isEmpty);
    expect(namesOf(trace), ['pause', 'quit']);
    expect(moment(trace, 'quit')['at'], 1500);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test(
      'pause demandée de nouveau avant d\'avoir abouti : une seule pause '
      'notée', () async {
    final store = storeIn(tmp);
    final ctrl = build(_jumpSession, store: store);
    await ctrl.start();
    final first = ctrl.pause();
    final second = ctrl.pause();
    final third = ctrl.pause();
    await Future.wait([first, second, third]);
    expect(ctrl.isPaused, isTrue);
    await ctrl.resume();
    await ctrl.pause();
    await ctrl.stop();
    await store.flush();
    expect(
        namesOf(await onlyTrace(store)), ['pause', 'resume', 'pause', 'quit']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  group('sorties d\'appli : chaque passage en arrière-plan et chaque retour',
      () {
    // L'écran relaie `inactive`, `hidden` puis `paused` au départ, `hidden`
    // et `inactive` avant `resumed` au retour.
    void leaveApp(SessionController ctrl) {
      for (var i = 0; i < 3; i++) {
        ctrl.onAppBackgrounded();
      }
    }

    void backToApp(SessionController ctrl) {
      ctrl.onAppBackgrounded();
      ctrl.onAppBackgrounded();
      ctrl.onAppForegrounded();
    }

    Future<Map<String, dynamic>> roundTrip(
      SessionTraceStore store,
      SessionController ctrl, {
      required bool Function() inState,
    }) async {
      await waitUntil(inState);
      expect(inState(), isTrue, reason: 'état visé atteint');
      clock.at(10000);
      leaveApp(ctrl);
      clock.at(12500);
      backToApp(ctrl);
      expect(inState(), isTrue, reason: 'toujours dans l\'état visé');
      await store.flush();
      final trace = await onlyTrace(store);
      expect(namesOf(trace).where((e) => e == 'background'), hasLength(1));
      expect(namesOf(trace).where((e) => e == 'foreground'), hasLength(1));
      expect(moment(trace, 'background')['at'], 10000);
      expect(moment(trace, 'foreground')['at'], 12500);
      return trace;
    }

    test('séance en cours : la sortie, la pause qu\'elle provoque, le retour',
        () async {
      final store = storeIn(tmp);
      final ctrl = build(_jumpSession, store: store);
      await ctrl.start();
      final trace = await roundTrip(store, ctrl, inState: () => true);
      expect(namesOf(trace), ['background', 'pause', 'foreground']);
      expect(moment(trace, 'pause')['bg'], isTrue);
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('démarrage pas encore abouti : la pause d\'entrée suit la sortie',
        () async {
      final store = storeIn(tmp);
      final ctrl = build(_jumpSession, store: store);
      final starting = ctrl.start();
      clock.at(10000);
      leaveApp(ctrl);
      await starting;
      expect(ctrl.isPaused, isTrue);
      clock.at(12500);
      backToApp(ctrl);
      await ctrl.stop();
      await store.flush();
      final trace = await onlyTrace(store);
      expect(namesOf(trace), ['background', 'pause', 'foreground', 'quit']);
      expect(moment(trace, 'background')['at'], 10000);
      expect(moment(trace, 'pause')['bg'], isTrue);
      expect(moment(trace, 'foreground')['at'], 12500);
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('séance déjà en pause', () async {
      final store = storeIn(tmp);
      final ctrl = build(_jumpSession, store: store);
      await ctrl.start();
      await ctrl.pause();
      final trace = await roundTrip(store, ctrl, inState: () => ctrl.isPaused);
      expect(namesOf(trace), ['pause', 'background', 'foreground']);
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('break scripté', () async {
      final store = storeIn(tmp);
      final ctrl = build(
        const Session(
          id: 'trace-break-long',
          name: 'trace-break-long',
          description: '',
          durationSeconds: 60,
          defaultMode: SessionMode.rhythm,
          steps: [
            SessionStep(time: 0, mode: SessionMode.rhythm, bpm: 80),
            SessionStep(time: 40, mode: SessionMode.rhythm, bpm: 90),
          ],
          breaks: [ScriptedBreak(time: 1, durationSeconds: 30)],
        ),
        store: store,
      );
      await ctrl.start();
      final trace =
          await roundTrip(store, ctrl, inState: () => ctrl.breakActive);
      expect(namesOf(trace), ['break', 'background', 'pause', 'foreground']);
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('attente de mise en place', () async {
      final store = storeIn(tmp);
      final ctrl = build(_readySession, store: store);
      await ctrl.start();
      final trace = await roundTrip(store, ctrl,
          inState: () => ctrl.awaitingPostureReady);
      expect(namesOf(trace), ['background', 'pause', 'foreground']);
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('défi en cours', () async {
      final store = storeIn(tmp);
      final ctrl = build(_challengeSession, store: store);
      await ctrl.start();
      await waitUntil(() => ctrl.challengePhase == ChallengePhase.breath);
      ctrl.onChallengeTapGo();
      final trace = await roundTrip(store, ctrl,
          inState: () => ctrl.challengePhase == ChallengePhase.live);
      expect(namesOf(trace),
          ['challengeStart', 'background', 'pause', 'foreground']);
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('respiration d\'un craquage', () async {
      final store = storeIn(tmp);
      final ctrl = build(_singleSession, store: store);
      await ctrl.start();
      final failing = ctrl.triggerFail();
      final trace = await roundTrip(store, ctrl,
          inState: () => ctrl.failPhase == FailPhase.breath);
      expect(namesOf(trace), ['fail', 'background', 'foreground']);
      await failing;
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('punition d\'un craquage', () async {
      final store = storeIn(tmp);
      final ctrl = build(_singleSession, store: store);
      await ctrl.start();
      final failing = ctrl.triggerFail();
      final trace = await roundTrip(store, ctrl,
          inState: () => ctrl.failPhase == FailPhase.punishment);
      expect(
          namesOf(trace), ['fail', 'punishment', 'background', 'foreground']);
      await failing;
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('punition surprise', () async {
      final store = storeIn(tmp);
      final ctrl = build(_jumpSession, store: store);
      await ctrl.start();
      final punishing =
          ctrl.debugRunMiniPunishment(_punishments.punishments.single);
      final trace = await roundTrip(store, ctrl,
          inState: () => ctrl.failPhase == FailPhase.punishment);
      expect(namesOf(trace), ['punishment', 'background', 'foreground']);
      await punishing;
      await ctrl.stop();
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('le retour est écrit aussitôt, sans attendre un autre moment',
        () async {
      final store = storeIn(tmp);
      final ctrl = build(_shortSession, store: store);
      await ctrl.start();
      await waitUntil(() => ctrl.isFinished);
      leaveApp(ctrl);
      ctrl.onAppBackgrounded();
      ctrl.onAppBackgrounded();
      // La file encode la trace quand elle tourne : sans la vider ici,
      // l'écriture demandée avant le retour l'embarquerait.
      await store.flush();
      expect(namesOf(await onlyTrace(store)), ['finish', 'background']);
      ctrl.onAppForegrounded();
      await store.flush();
      expect(namesOf(await onlyTrace(store)),
          ['finish', 'background', 'foreground']);
      ctrl.dispose();
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('après la fin, écran encore ouvert : notées après « finish »',
        () async {
      final store = storeIn(tmp);
      final ctrl = build(_shortSession, store: store);
      await ctrl.start();
      final trace =
          await roundTrip(store, ctrl, inState: () => ctrl.isFinished);
      expect(namesOf(trace), ['finish', 'background', 'foreground']);
      ctrl.dispose();
      await store.flush();
      expect(namesOf(await onlyTrace(store)),
          ['finish', 'background', 'foreground'],
          reason: 'la fermeture de l\'écran n\'ajoute rien à une trace close');
    }, timeout: const Timeout(Duration(seconds: 20)));
  });
}

class _MuteBeep extends BeepEngine {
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

class _SpyBeep extends BeepEngine {
  final List<String> played = [];

  @override
  Future<void> applyStep(SessionStep step, SessionMode sessionMode) {
    final applying = super.applyStep(step, sessionMode);
    if (!step.isTextOnly) {
      played.add('${currentMode.name} ${currentFrom.name} '
          '${currentTo?.name} $currentBpm');
    }
    return applying;
  }
}

class _Port implements MusicPlayerPort {
  final _positions = StreamController<Duration>.broadcast();
  final _completed = StreamController<void>.broadcast();
  Duration _audio = Duration.zero;

  void seek(Duration to) {
    _audio = to;
    _positions.add(to);
  }

  @override
  Stream<Duration> get positions => _positions.stream;
  @override
  Stream<void> get completions => _completed.stream;
  @override
  Future<void> load(String asset, {required double volume}) async {}
  @override
  Future<void> play() async =>
      Timer(Duration.zero, () => _positions.add(_audio));
  @override
  Future<void> pause() async {}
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
