import 'dart:math';

import 'package:beat_bitch/career/models/coach_catalog.dart';
import 'package:beat_bitch/career/models/unlock_key.dart';
import 'package:beat_bitch/career/services/coach_loader.dart';
import 'package:beat_bitch/career/services/milestone_loader.dart';
import 'package:beat_bitch/l10n/app_localizations.dart';
import 'package:beat_bitch/main.dart' show coachService, milestoneService;
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/screens/session_screen.dart';
import 'package:beat_bitch/services/ambience_engine.dart';
import 'package:beat_bitch/services/beep_engine.dart';
import 'package:beat_bitch/services/coach_phrases_loader.dart';
import 'package:beat_bitch/services/surprise_router.dart';
import 'package:beat_bitch/services/tts_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const deblocagesBoules = <UnlockKey>{
  UnlockKey.basics,
  UnlockKey.rhythmMidBasic,
  UnlockKey.holdHead,
  UnlockKey.holdMid,
  UnlockKey.throatHold,
  UnlockKey.throatPulse,
  UnlockKey.suckleHead,
  UnlockKey.lickBalls,
  UnlockKey.holdBalls,
  UnlockKey.suckleBalls,
};

const _audioChannels = [
  MethodChannel('xyz.luan/audioplayers.global'),
  MethodChannel('xyz.luan/audioplayers'),
];
final _audioEventChannels = [
  const EventChannel('xyz.luan/audioplayers.global/events'),
  const EventChannel('xyz.luan/audioplayers/events/ambience_loop'),
  for (final pos in ['head', 'mid', 'tip', 'throat', 'balls', 'full'])
    for (var i = 0; i < 4; i++)
      EventChannel('xyz.luan/audioplayers/events/beep_${pos}_beep_$i'),
];
const _wakelockChannels = [
  'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
      '.toggle',
  'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
      '.isEnabled',
];

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

void installerCanaux() {
  _messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'),
      (call) async {
    if (call.method == 'getVoices') return <dynamic>[];
    return 1;
  });
  for (final c in _audioChannels) {
    _messenger.setMockMethodCallHandler(c, (call) async => null);
  }
  for (final name in _wakelockChannels) {
    _messenger.setMockMessageHandler(
      name,
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  }
  for (final channel in _audioEventChannels) {
    _messenger.setMockStreamHandler(
        channel, MockStreamHandler.inline(onListen: (_, __) {}));
  }
}

void retirerCanaux() {
  _messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  for (final c in _audioChannels) {
    _messenger.setMockMethodCallHandler(c, null);
  }
  for (final name in _wakelockChannels) {
    _messenger.setMockMessageHandler(name, null);
  }
  for (final channel in _audioEventChannels) {
    _messenger.setMockStreamHandler(channel, null);
  }
}

/// Profil persisté : 20 séances, humiliation 200, déblocages boules acquis.
/// [hasBalls] `null` laisse la clé d'anatomie absente.
void amorcerProfil({required bool? hasBalls}) {
  final unlocked = [
    for (final c in CoachCatalog.defaults)
      if (c.isPrincipal && c.tier <= 3) c.id
  ];
  SharedPreferences.setMockInitialValues({
    'coach.unlocked_ids': unlocked,
    'coach.selected_id': unlocked.first,
    'career.completed_sessions': 20,
    'stats.humiliation_level': 200.0,
    'stats.obedience_level': 100.0,
    if (hasBalls != null) 'profile.anatomy.has_balls': hasBalls,
  });
}

Future<SessionScreen> lancerSurprise(WidgetTester tester) async {
  await tester.runAsync(() async {
    await CoachPhrasesService.instance.ensureLoaded();
    await coachService.load();
    coachService.attachPhrases(await CoachLoader().load());
    final catalog = await MilestoneLoader().load();
    milestoneService.seedForTest(
      catalog: catalog,
      completed: {
        for (final m in catalog)
          if (m.unlocks.every(deblocagesBoules.contains)) m.id
      },
    );
  });
  expect(milestoneService.acquiredUnlockKeys(),
      containsAll([UnlockKey.lickBalls, UnlockKey.suckleBalls]));
  SurpriseRouter.debugRandom = Random(0);
  late BuildContext launcher;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(builder: (context) {
      launcher = context;
      return const SizedBox();
    }),
  ));
  SurpriseRouter.launchSession(
    context: launcher,
    tts: TtsService(),
    beep: BeepEngine(),
    ambience: AmbienceEngine(),
  );
  final screens = find.byType(SessionScreen, skipOffstage: false);
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (screens.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) fail('séance surprise non montée');
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  return tester.widget<SessionScreen>(screens);
}

Future<void> fermer(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

List<String> stepsSurLesBoules(Session session) => [
      for (final s in session.steps)
        if (!s.isTextOnly &&
            (s.from == Position.balls || s.to == Position.balls))
          '${s.time}s ${(s.mode ?? session.defaultMode).name} '
              '${s.from?.name}→${s.to?.name}',
    ];
