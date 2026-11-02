import 'package:beat_bitch/career/models/coach_catalog.dart';
import 'package:beat_bitch/career/screens/career_screen.dart';
import 'package:beat_bitch/career/services/challenge_service.dart';
import 'package:beat_bitch/career/services/coach_loader.dart';
import 'package:beat_bitch/career/services/generation/capability_clamps.dart';
import 'package:beat_bitch/l10n/app_localizations.dart';
import 'package:beat_bitch/main.dart' show coachService;
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/screens/session_screen.dart';
import 'package:beat_bitch/services/ambience_engine.dart';
import 'package:beat_bitch/services/backgrounds_service.dart';
import 'package:beat_bitch/services/beep_engine.dart';
import 'package:beat_bitch/services/capability_axis.dart';
import 'package:beat_bitch/services/coach_phrases_loader.dart';
import 'package:beat_bitch/services/tts_service.dart';
import 'package:beat_bitch/services/user_profile_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SilentBeep extends BeepEngine {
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

class _SilentAmbience extends AmbienceEngine {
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

Future<void> _until(WidgetTester tester, bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('condition non atteinte');
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const audioChannels = [
    MethodChannel('xyz.luan/audioplayers.global'),
    MethodChannel('xyz.luan/audioplayers'),
  ];
  final audioEventChannels = [
    const EventChannel('xyz.luan/audioplayers.global/events'),
    const EventChannel('xyz.luan/audioplayers/events/ambience_loop'),
  ];
  const wakelockChannels = [
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.toggle',
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi'
        '.isEnabled',
  ];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final unlocked = [
    for (final c in CoachCatalog.defaults)
      if (c.isPrincipal && c.tier <= 3) c.id
  ];

  Map<String, Object> biffleSeul() => <String, Object>{
        for (final a in const [
          CapabilityAxis.biffleStreak,
          CapabilityAxis.biffleBpmMax,
        ]) ...{
          'cap.${a.storageKey}.best': 70.0,
          'cap.${a.storageKey}.comfort': 60.0,
          'cap.${a.storageKey}.sr': 0.9,
          'cap.${a.storageKey}.seen': 5,
        },
      };

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'coach.unlocked_ids': unlocked,
      'coach.selected_id': unlocked.first,
      'career.completed_sessions': 20,
      'stats.sessions_completed': 20,
      'stats.obedience_level': 90.0,
      'career.include_hand': false,
      ChallengeService.keyEnabled: true,
      ChallengeService.keyTutorialSeen: true,
      'cap.legacy_migrated': true,
      'cap.use_me_held_migrated': true,
      ...biffleSeul(),
    });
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
    for (final channel in audioEventChannels) {
      messenger.setMockStreamHandler(
          channel, MockStreamHandler.inline(onListen: (_, __) {}));
    }
  });

  tearDown(() {
    BackgroundsService.instance.debugResetForTest();
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'), null);
    for (final c in audioChannels) {
      messenger.setMockMethodCallHandler(c, null);
    }
    for (final name in wakelockChannels) {
      messenger.setMockMessageHandler(name, null);
    }
    for (final channel in audioEventChannels) {
      messenger.setMockStreamHandler(channel, null);
    }
  });

  Future<List<String>> lancer(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    final avant = prefs.getStringList(ChallengeService.keyLastSessionAxes);
    await tester.runAsync(() async {
      await CoachPhrasesService.instance.ensureLoaded();
      await coachService.load();
      coachService.attachPhrases(await CoachLoader().load());
    });
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CareerScreen(
        tts: TtsService(),
        beep: _SilentBeep(),
        ambience: _SilentAmbience(),
        userProfile: UserProfileService(),
      ),
    ));
    await _until(tester, () => find.text('DÉMARRER').evaluate().isNotEmpty);
    await tester.tap(find.text('DÉMARRER'));
    await _until(
        tester,
        () => find
            .byType(SessionScreen, skipOffstage: false)
            .evaluate()
            .isNotEmpty);
    late List<String> axes;
    await _until(tester, () {
      axes = prefs.getStringList(ChallengeService.keyLastSessionAxes) ??
          const <String>[];
      return axes.isNotEmpty && !listEquals(axes, avant);
    });
    expect(prefs.getBool('career.include_hand'), isFalse,
        reason: 'témoin : aucune milestone n\'a forcé les mains');
    return axes;
  }

  final sansBiffle = isNot(anyOf(
      contains(CapabilityAxis.biffleStreak.storageKey),
      contains(CapabilityAxis.biffleBpmMax.storageKey)));

  testWidgets(
      'mains coupées : aucun défi biffle, ni au 1er tirage ni au 2e essai, '
      'même seul axe prouvé', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(ChallengeService.keyLastSessionAxes, [
      for (final a in CapabilityClamps.overloadableAxes)
        if (!CapabilityClamps.handAxes.contains(a)) a.storageKey,
    ]);
    final axes = await lancer(tester);
    expect(axes, sansBiffle, reason: 'défis tirés : $axes');
  });
}
