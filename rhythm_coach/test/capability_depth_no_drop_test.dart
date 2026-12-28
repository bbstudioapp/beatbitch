import 'dart:math';

import 'package:beat_bitch/career/services/challenge_service.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/capability_axis.dart';
import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/capability_tracker.dart';
import 'package:beat_bitch/services/saliva_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Step = (SessionMode, Position?, Position, int?, int);

Map<String, Object> _axis(String key, double best, double comfort, double sr) =>
    <String, Object>{
      'cap.$key.best': best,
      'cap.$key.comfort': comfort,
      'cap.$key.sr': sr,
      'cap.$key.seen': 40,
    };

Future<void> _seed(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'cap.legacy_migrated': true,
    'cap.use_me_held_migrated': true,
    ...values,
  });
}

/// Joue [steps] dans le vrai tracker ; tape out à la fin si [tapOut].
SessionCapabilityReport _play(List<_Step> steps, {bool tapOut = true}) {
  final tracker = CapabilityTracker()..onSessionStart();
  for (final (mode, from, to, bpm, secs) in steps) {
    tracker.onStepApplied(mode: mode, from: from, to: to, bpm: bpm);
    for (var t = 0; t < secs; t++) {
      tracker.onTickSecond(swallowMode: SwallowMode.allowed);
    }
  }
  if (tapOut) tracker.onFail();
  return tracker.finalizeReport();
}

Future<CapabilityAxisState> _depthAfter(SessionCapabilityReport report,
    {int session = 41}) async {
  await CapabilityService().commit(report, sessionIndex: session);
  final p = await CapabilityService().snapshotProfile();
  return p.stateOf(CapabilityAxis.rhythmDepthMax);
}

const _r = SessionMode.rhythm;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('craquer au cran d\'essai', () {
    setUp(() => _seed({
          ..._axis('rhythm.depth_max', 4, 1, 0.70),
          ..._axis('rhythm.bpm_ceil.shallow', 220, 200, 0.6),
        }));

    test('ne retire pas de cran, et empêche de monter cette fois', () async {
      final report = _play([(_r, Position.head, Position.mid, 80, 20)]);
      final depth = await _depthAfter(report);
      expect(depth.comfort, 1.0,
          reason: 'tap-out sur le cran sondé (mid) à comfort head : le '
              'comfort reste head, il ne descend pas à tip ni ne monte à mid');
      expect(depth.successRate, lessThan(0.70),
          reason: 'l\'échec reste un signal négatif sur la confiance');
    });

    test('la même séance sans tap-out monte d\'un cran (témoin)', () async {
      final report =
          _play([(_r, Position.head, Position.mid, 80, 20)], tapOut: false);
      final depth = await _depthAfter(report);
      expect(depth.comfort, 2.0);
    });

    test('une joueuse qui craque à chaque sonde reste au cran tenu', () async {
      final seen = <double>[];
      for (var i = 0; i < 8; i++) {
        final report = _play([
          (_r, Position.tip, Position.head, 80, 30),
          (_r, Position.head, Position.mid, 80, 10),
        ]);
        seen.add((await _depthAfter(report, session: 41 + i)).comfort!);
      }
      expect(seen, everyElement(1.0),
          reason: 'ni chute sous head, ni montée à mid : $seen');
    });
  });

  group('craquage dû à la vitesse, profondeur au comfort', () {
    setUp(() => _seed({
          ..._axis('rhythm.depth_max', 4, 3, 0.70),
          ..._axis('rhythm.bpm_ceil.throat', 200, 150, 0.6),
          ..._axis('rhythm.bpm_ceil.full', 200, 120, 0.6),
        }));

    test('throat au comfort, BPM au-dessus : la profondeur n\'est pas accusée',
        () async {
      final before = await CapabilityService().snapshotProfile();
      final report = _play([(_r, Position.head, Position.throat, 180, 20)]);
      final accused =
          CapabilityRegulator.failAccused(report.failCeilings.single, before);
      expect(accused, contains(CapabilityAxis.rhythmBpmCeilThroat));
      expect(accused, isNot(contains(CapabilityAxis.rhythmDepthMax)),
          reason: 'throat joué = comfort throat : seule la vitesse a craqué');

      final depth = await _depthAfter(report);
      expect(depth.comfort, 3.0);
      expect(depth.successRate, 0.70,
          reason: 'profondeur innocente : sa confiance ne bouge pas');
      final after = await CapabilityService().snapshotProfile();
      expect(after.comfortOf(CapabilityAxis.rhythmBpmCeilThroat),
          closeTo(150 * CapabilityRegulator.kRatchetDownFactor, 1e-9),
          reason: 'la vitesse, elle, reste punie');
    });

    test('full au-delà du comfort, BPM au-dessus : la profondeur reste accusée',
        () async {
      final before = await CapabilityService().snapshotProfile();
      final report = _play([(_r, Position.mid, Position.full, 180, 20)]);
      final accused =
          CapabilityRegulator.failAccused(report.failCeilings.single, before);
      expect(accused, contains(CapabilityAxis.rhythmDepthMax),
          reason: 'full joué au-dessus du comfort throat : le cran sondé '
              'fait partie de l\'échec');
    });
  });

  group('défi de profondeur raté', () {
    setUp(() => _seed(_axis('rhythm.depth_max', 4, 1, 0.50)));

    test('ne baisse pas la profondeur', () async {
      final profile = await CapabilityService().snapshotProfile();
      final ch = await ChallengeService().buildForSession(
        profile: profile,
        ceilings: const {},
        excludeAxes: const {},
        rng: Random(1),
        isTutorial: false,
        maxChallengeDurationSeconds: 60,
      );
      expect(ch?.axis, CapabilityAxis.rhythmDepthMax, reason: 'témoin');
      expect(ch!.to!.index, greaterThan(1), reason: 'témoin');

      final report = _play([(ch.mode, ch.from, ch.to!, ch.bpm, 5)]);
      final depth = await _depthAfter(report);
      expect(depth.comfort, 1.0,
          reason: 'défi ${ch.from?.name}→${ch.to?.name} raté à comfort head');
    });
  });
}
