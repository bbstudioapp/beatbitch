import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:beat_bitch/career/models/career_generation_inputs.dart';
import 'package:beat_bitch/career/models/challenge.dart';
import 'package:beat_bitch/career/models/coach_catalog.dart';
import 'package:beat_bitch/career/models/level_milestone.dart';
import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/career/services/career_difficulty_resolver.dart';
import 'package:beat_bitch/career/services/challenge_service.dart';
import 'package:beat_bitch/career/services/challenges/challenge_segment_builder.dart';
import 'package:beat_bitch/controllers/session_controller.dart'
    show challengeReachedValue;
import 'package:beat_bitch/career/services/generation/career_session_generator.dart';
import 'package:beat_bitch/career/services/milestone_loader.dart';
import 'package:beat_bitch/career/services/phrase_bank_loader.dart';
import 'package:beat_bitch/career/services/specialization_service.dart';
import 'package:beat_bitch/main.dart' show milestoneService;
import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/capability_tracker.dart';
import 'package:beat_bitch/services/diagnostic_import_service.dart';
import 'package:beat_bitch/services/proven_depth_reconciliation.dart';
import 'package:beat_bitch/services/saliva_engine.dart';

const envProfil = 'BB_PROFIL_JOUEUSE';

Map<String, dynamic> _payload() {
  final path = Platform.environment[envProfil]!;
  final j = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  j.remove('_note_orchestrateur');
  return j;
}

/// Un tap-out à cette seconde de la séance, puis reprise du même step après
/// la punition (`_restorePreviousLoop`).
typedef Echec = ({String where, Set<CapabilityAxis> accused});

typedef Seance = ({
  int index,
  int level,
  SessionLengthChoice length,
  bool quickie,
  int deepestRhythm,
  Map<Position, int> rhythmSecondsByDepth,
  String finale,
  List<String> milestones,
  List<String> challenges,
  List<Echec> echecs,
  Map<CapabilityAxis, double> reached,
  Map<CapabilityAxis, CapabilityAxisState> before,
  Map<CapabilityAxis, CapabilityAxisState> after,
  Map<String, int> maxStepByKind,
  String? overload,
});

String _pos(Position? p) => p?.name ?? '-';

String? lastOverload;

String _stepLabel(SessionStep? s, SessionMode def) {
  if (s == null) return '∅';
  final m = s.mode ?? def;
  return '${m.name}:${_pos(s.from)}→${_pos(s.to)}@${s.bpm ?? '-'}';
}

class Rejeu {
  Rejeu(this.session, this.profile,
      {this.failAt = const {},
      this.defiFails = const {},
      this.unlocks = const {}});

  final Session session;
  final CapabilityProfile profile;

  /// Index (dans `session.challenges`) des défis ratés.
  final Set<int> defiFails;
  final Set<UnlockKey> unlocks;

  /// Secondes d'effort (index dans la liste des secondes où une config non
  /// `breath` tourne) auxquelles la joueuse tape out.
  final Set<int> failAt;

  final tracker = CapabilityTracker();
  final echecs = <Echec>[];
  final depthSecs = <Position, int>{};
  var deepest = 0;

  /// Durée maximale d'un step par famille, pour voir ce que le générateur
  /// propose (un clamp à `comfort` empêche tout overshoot).
  final maxStepByKind = <String, int>{};

  SessionCapabilityReport run() {
    tracker.onSessionStart();
    final byTime = <int, List<SessionStep>>{};
    var lastTime = 0;
    for (final step in session.steps) {
      byTime.putIfAbsent(step.time, () => []).add(step);
      if (step.time > lastTime) lastTime = step.time;
    }
    final total =
        session.durationSeconds > lastTime ? session.durationSeconds : lastTime;
    var swallow = SwallowMode.allowed;
    SessionStep? cur;
    var effort = 0;
    final defiAt = <int, int>{
      for (var i = 0; i < session.challengeTriggerTimes.length; i++)
        session.challengeTriggerTimes[i] + kChallengeBreathDurationSeconds: i,
    };
    for (var t = 0; t <= total; t++) {
      for (final step in byTime[t] ?? const <SessionStep>[]) {
        final sw = step.swallowMode;
        if (sw != null) swallow = sw;
        if (step.isTextOnly) continue;
        _apply(step);
        cur = step;
      }
      final d = defiAt[t];
      if (d != null && d < session.challenges.length) {
        _defi(session.challenges[d], failed: defiFails.contains(d), t: t);
        if (cur != null) _apply(cur);
      }
      final mode = cur == null ? null : (cur.mode ?? session.defaultMode);
      if (mode == SessionMode.rhythm && cur!.to != null) {
        depthSecs[cur.to!] = (depthSecs[cur.to!] ?? 0) + 1;
      }
      tracker.onTickSecond(
          swallowMode: swallow, useMeActive: cur?.useMe ?? false);
      if (mode != null && mode != SessionMode.breath) {
        if (failAt.contains(effort)) {
          final profileNow = profile;
          tracker.onFail();
          final fc = tracker.finalizeReport().failCeilings;
          final frozen = fc.length > echecs.length ? fc.last : null;
          echecs.add((
            where: '${_stepLabel(cur, session.defaultMode)}@t$t',
            accused: frozen == null
                ? const {}
                : CapabilityRegulator.failAccused(frozen, profileNow),
          ));
          swallow = SwallowMode.allowed;
          _apply(cur!);
        }
        effort++;
      }
    }
    return tracker.finalizeReport();
  }

  /// Horloge gelée pendant un défi (`_accrueHoldSecond` ne tourne pas) :
  /// segments appliqués sans tick, puis `onFail` (`_failChallengeLive`) ou
  /// crédit de la valeur prouvée (`recordChallengeReached`).
  void _defi(Challenge ch, {required bool failed, required int t}) {
    final b = builderForAxis(ch.axis)
      ..start(
          challenge: ch, profile: profile, unlocks: unlocks, rng: Random(t));
    SessionStep? last;
    for (var n = 0; n < 60 && !b.thresholdReached; n++) {
      final seg = b.next();
      if (seg == null) break;
      _apply(seg);
      last = seg;
    }
    if (failed) {
      tracker.onFail();
      final fc = tracker.finalizeReport().failCeilings;
      echecs.add((
        where: 'DEFI ${ch.axis.storageKey} '
            '${_stepLabel(last, session.defaultMode)}@t$t',
        accused: CapabilityRegulator.failAccused(fc.last, profile),
      ));
    } else {
      tracker.recordChallengeReached(
          ch.axis, challengeReachedValue(ch, extensionsCount: 0));
    }
  }

  void _apply(SessionStep step) {
    final mode = step.mode ?? session.defaultMode;
    tracker.onStepApplied(
      mode: mode,
      from: step.from,
      to: step.to,
      bpm: step.bpm,
      duration: step.duration,
      useMe: step.useMe,
    );
    if (mode == SessionMode.rhythm && step.to != null) {
      deepest = max(deepest, step.to!.index);
    }
    final d = step.duration ?? 0;
    final kind = '${mode.name}:${_pos(step.to)}';
    if (d > (maxStepByKind[kind] ?? 0)) maxStepByKind[kind] = d;
  }

  int get effortSeconds {
    var n = 0;
    SessionStep? cur;
    final byTime = <int, List<SessionStep>>{};
    var lastTime = 0;
    for (final step in session.steps) {
      byTime.putIfAbsent(step.time, () => []).add(step);
      if (step.time > lastTime) lastTime = step.time;
    }
    final total =
        session.durationSeconds > lastTime ? session.durationSeconds : lastTime;
    for (var t = 0; t <= total; t++) {
      for (final step in byTime[t] ?? const <SessionStep>[]) {
        if (!step.isTextOnly) cur = step;
      }
      final mode = cur == null ? null : (cur.mode ?? session.defaultMode);
      if (mode != null && mode != SessionMode.breath) n++;
    }
    return n;
  }
}

class Banc {
  Banc({
    required this.seedBase,
    this.length = SessionLengthChoice.moyenne,
    this.withChallenges = false,
    this.rattrapage = false,
    this.failChance = 0,
    this.quickieChance = 0,
    double? defiFailChance,
  }) : defiFailChance = defiFailChance ?? failChance;

  /// Probabilité qu'un défi joué soit raté.
  final double defiFailChance;

  final int seedBase;
  final SessionLengthChoice length;
  final bool withChallenges;
  final bool rattrapage;

  /// Probabilité qu'une séance contienne un tap-out, à une seconde d'effort
  /// tirée uniformément — un échec dont la cause est indépendante de la
  /// profondeur (fatigue, BPM, durée…).
  final double failChance;

  /// Probabilité qu'une séance soit une bâclée (`quickie`).
  final double quickieChance;

  late int careerSessions;
  late int statsSessions;
  late Random rng;
  Map<String, dynamic>? rattrapageRapport;
  final journal = <Seance>[];

  Future<void> monter() async {
    rng = Random(seedBase);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final payload = _payload();
    await DiagnosticImportService(prefs).apply(payload);
    if (rattrapage) {
      rattrapageRapport =
          (await ProvenDepthReconciliation.applyTo(prefs))?.toJson();
    }
    careerSessions = prefs.getInt('career.completed_sessions') ?? 0;
    statsSessions = prefs.getInt('stats.sessions_completed') ?? 0;
    final ms = payload['milestones'] as Map<String, dynamic>;
    milestoneService.seedForTest(
      catalog: await MilestoneLoader().load(),
      completed: (ms['completed'] as List).cast<String>().toSet(),
      candidacyAge: (ms['candidacySeen'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as num).toInt())),
    );
  }

  Future<Seance> jouer(int i) async {
    final prefs = await SharedPreferences.getInstance();
    final profile = await CapabilityService().snapshotProfile();
    final level = CareerDifficultyResolver.synthLevelFor(careerSessions);
    await milestoneService.consolidatePrerequisites();
    await milestoneService.reconcileFromCapability(profile, playerLevel: level);
    final unlocked = milestoneService.acquiredUnlockKeys();
    final spec = await SpecializationService().load();
    final coach = CoachCatalog.lilith;
    final humil = prefs.getDouble('stats.humiliation_level') ?? 0;
    final obed = prefs.getDouble('stats.obedience_level') ?? 0;
    final anatomy = AnatomyProfile(
        hasBalls: prefs.getBool('profile.anatomy.has_balls') ?? true);

    final quickie = rng.nextDouble() < quickieChance;
    final len = quickie ? SessionLengthChoice.bachee : length;
    final bodies = quickie
        ? const <LevelMilestone>[]
        : milestoneService.pendingForList(
            count: len.maxBodyMilestones,
            humiliationScore: humil,
            obedience: obed,
            playerLevel: level,
            allocation: spec,
            capabilityProfile: profile,
            anatomy: anatomy,
          );
    final finals = quickie
        ? const <LevelMilestone>[]
        : milestoneService.allPendingFor(
            humiliationScore: humil,
            obedience: obed,
            playerLevel: level,
            allocation: spec,
            capabilityProfile: profile,
            anatomy: anatomy,
            placement: MilestonePlacement.finalApotheose,
          );
    final finalMilestone = finals.isEmpty ? null : finals.first;

    final includeHand = (bodies.any((m) => m.requiresHands) ||
            (finalMilestone?.requiresHands ?? false))
        ? true
        : (prefs.getBool('career.include_hand') ?? true);
    final challenges = <Challenge>[];
    if (withChallenges && !quickie) {
      final cs = ChallengeService();
      final excluded = <CapabilityAxis>{};
      final target = len.targetChallengesFor(bodies.length);
      for (var k = 0; k < target; k++) {
        final next = await cs.buildForSession(
          profile: profile,
          ceilings: const {},
          excludeAxes: excluded,
          rng: rng,
          isTutorial: false,
          maxChallengeDurationSeconds: len.maxChallengeDurationSeconds,
          unlocks: unlocked,
          includeHand: includeHand,
        );
        if (next == null) break;
        challenges.add(next);
        excluded
          ..add(next.axis)
          ..addAll(ChallengeService.axesSharingVisualSignature(next.axis));
      }
    }

    final bank = await PhraseBankLoader().load();
    lastOverload = null;
    final result = CareerSessionGenerator(seed: seedBase * 1000 + i).generate(
      level: level,
      bank: coach.toPhraseBank(fallback: bank, specialization: spec),
      lengthChoice: len,
      sessionsCompleted: careerSessions,
      includeHand: includeHand,
      quickie: quickie,
      specialization: coach.effectiveAllocation(spec),
      humiliationCareer: humil,
      obedience: obed,
      unlockedKeys: unlocked,
      coachModeWeights: coach.modeWeights,
      anatomy: anatomy,
      milestones: MilestonePlan(
        bodies: bodies,
        finalMilestone: finalMilestone,
        textResolver: (_, __) => null,
      ),
      capability: CapabilityInputs(profile: profile),
      challenge: ChallengeInputs(challenges: challenges),
    );
    final session = result.session;

    final probe = Rejeu(session, profile);
    final failAt = <int>{};
    if (rng.nextDouble() < failChance) {
      failAt.add(rng.nextInt(max(1, probe.effortSeconds)));
    }
    final defiFails = <int>{
      for (var d = 0; d < session.challenges.length; d++)
        if (rng.nextDouble() < defiFailChance) d,
    };
    final rejeu = Rejeu(session, profile,
        failAt: failAt, defiFails: defiFails, unlocks: unlocked);
    final report = rejeu.run();

    statsSessions += 1;
    careerSessions += 1;
    await prefs.setInt('stats.sessions_completed', statsSessions);
    await prefs.setInt('career.completed_sessions', careerSessions);
    final hadFail = rejeu.echecs.isNotEmpty;
    for (final m in [...bodies, if (finalMilestone != null) finalMilestone]) {
      await milestoneService.markCompleted(m.id, hadFail: hadFail);
    }
    if (!report.isEmpty) {
      await CapabilityService()
          .commit(report, sessionIndex: statsSessions, quickie: quickie);
    }
    final after = await CapabilityService().snapshotProfile();

    SessionStep? finalStep;
    final ft = session.finalStepTime;
    if (ft != null) {
      for (final s in session.steps) {
        if (!s.isTextOnly && s.time == ft) finalStep = s;
      }
    }
    final s = (
      index: statsSessions,
      level: level,
      length: len,
      quickie: quickie,
      deepestRhythm: rejeu.deepest,
      rhythmSecondsByDepth: rejeu.depthSecs,
      finale: _stepLabel(finalStep, session.defaultMode),
      milestones: [
        ...bodies.map((m) => m.id),
        if (finalMilestone != null) 'F:${finalMilestone.id}',
      ],
      challenges: session.challenges.map((c) => c.axis.storageKey).toList(),
      echecs: rejeu.echecs,
      reached: report.reached,
      before: {for (final a in CapabilityAxis.values) a: profile.stateOf(a)},
      after: {for (final a in CapabilityAxis.values) a: after.stateOf(a)},
      maxStepByKind: rejeu.maxStepByKind,
      overload: lastOverload,
    );
    journal.add(s);
    return s;
  }
}

String _fmt(double? v) => v == null ? '-' : v.toStringAsFixed(1);

String ligne(Seance s, List<CapabilityAxis> axes) {
  final b = StringBuffer()
    ..write('#${s.index} L${s.level} ${s.length.name}${s.quickie ? '*' : ''} '
        'deep=${Position.values[s.deepestRhythm].name} ');
  final secs = s.rhythmSecondsByDepth.entries
      .map((e) => '${e.key.name}:${e.value}')
      .join(',');
  b.write('rySec[$secs] fin=${s.finale} ');
  if (s.milestones.isNotEmpty) b.write('ms=${s.milestones} ');
  if (s.challenges.isNotEmpty) b.write('def=${s.challenges} ');
  b.write('ovl=${s.overload} ');
  b.write('maxStep{hold:full=${s.maxStepByKind['hold:full']},'
      'hold:throat=${s.maxStepByKind['hold:throat']}} ');
  for (final e in s.echecs) {
    b.write('FAIL(${e.where} → ${e.accused.map((a) => a.storageKey)}) ');
  }
  for (final a in axes) {
    final st = s.after[a]!;
    b.write('| ${a.storageKey} reach=${_fmt(s.reached[a])} '
        'c=${_fmt(st.comfort)} b=${_fmt(st.best)} '
        'sr=${st.successRate.toStringAsFixed(2)} ');
  }
  return b.toString();
}

void out(String s) {
  // ignore: avoid_print
  print(s);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final present = Platform.environment[envProfil] != null;
  final skip = present ? false : '$envProfil absent';
  final mode = Platform.environment['BB_BANC'] ?? 'propre';

  setUp(() {
    debugPrint = (String? message, {int? wrapWidth}) {
      final m = message ?? '';
      final i = m.indexOf('overload axis=');
      if (m.startsWith('[career-gen]') && i >= 0) {
        lastOverload =
            m.substring(i + 'overload axis='.length).split(' ').first;
      }
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (call) async => null);
  });

  test('propre : 10 séances sans échec, tous les axes', () async {
    for (final seed in [1, 2, 3]) {
      final banc = Banc(seedBase: seed);
      await banc.monter();
      out('=== propre graine $seed');
      for (var i = 1; i <= 10; i++) {
        out(ligne(await banc.jouer(i), CapabilityAxis.values));
      }
    }
  }, skip: skip == false && mode == 'propre' ? false : 'BB_BANC=$mode');

  test('échecs : tap-out à une seconde d\'effort tirée au hasard', () async {
    final fail = double.parse(Platform.environment['BB_FAIL'] ?? '0.5');
    final quick = double.parse(Platform.environment['BB_QUICK'] ?? '0.3');
    final n = int.parse(Platform.environment['BB_N'] ?? '20');
    final rattrapage = Platform.environment['BB_RATTRAPAGE'] == '1';
    final defis = Platform.environment['BB_DEFIS'] == '1';
    for (final seed in [11, 12, 13, 14, 15]) {
      final banc = Banc(
        seedBase: seed,
        failChance: fail,
        quickieChance: quick,
        rattrapage: rattrapage,
        withChallenges: defis,
        defiFailChance:
            double.tryParse(Platform.environment['BB_DEFI_FAIL'] ?? ''),
      );
      await banc.monter();
      out('=== echecs fail=$fail quick=$quick rattrapage=$rattrapage '
          'defis=$defis graine $seed');
      if (rattrapage) out('rattrapage: ${banc.rattrapageRapport}');
      for (var i = 1; i <= n; i++) {
        out(ligne(await banc.jouer(i), CapabilityAxis.values));
      }
    }
  }, skip: skip == false && mode == 'echecs' ? false : 'BB_BANC=$mode');

  test('surcharge : tirage de l\'axe surchargé sur son profil', () async {
    final banc = Banc(
        seedBase: 0, rattrapage: Platform.environment['BB_RATTRAPAGE'] == '1');
    await banc.monter();
    final prefs = await SharedPreferences.getInstance();
    final profile = await CapabilityService().snapshotProfile();
    final hist = <String, int>{};
    for (var i = 0; i < 2000; i++) {
      final pick = CapabilityClamps.pickOverloadAxis(
        profile: profile,
        ceilings: const {},
        rng: Random(i),
        includeHand: prefs.getBool('career.include_hand') ?? true,
      );
      final k = pick.axis?.storageKey ?? 'aucun';
      hist[k] = (hist[k] ?? 0) + 1;
    }
    out('=== surcharge sur 2000 tirages : $hist');
    for (final a in CapabilityClamps.overloadableAxes) {
      final st = profile.stateOf(a);
      out('  ${a.storageKey} c=${_fmt(st.comfort)} b=${_fmt(st.best)} '
          'sr=${st.successRate.toStringAsFixed(3)} seen=${st.lastSeenSession}');
    }
  }, skip: skip == false && mode == 'surcharge' ? false : 'BB_BANC=$mode');

  test('imputation : un tap-out, que coûte-t-il à la profondeur ?', () async {
    Future<void> cas(
      String nom, {
      required double depthComfort,
      required List<(SessionMode, Position?, Position, int?, int)> steps,
    }) async {
      final banc = Banc(seedBase: 0);
      await banc.monter();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('cap.rhythm.depth_max.comfort', depthComfort);
      final before = await CapabilityService().snapshotProfile();
      final tracker = CapabilityTracker()..onSessionStart();
      for (final (mode, from, to, bpm, secs) in steps) {
        tracker.onStepApplied(mode: mode, from: from, to: to, bpm: bpm);
        for (var t = 0; t < secs; t++) {
          tracker.onTickSecond(swallowMode: SwallowMode.allowed);
        }
      }
      tracker.onFail();
      final report = tracker.finalizeReport();
      final accused =
          CapabilityRegulator.failAccused(report.failCeilings.single, before);
      await CapabilityService().commit(report, sessionIndex: 86);
      final after = await CapabilityService().snapshotProfile();
      final changes = <String>[];
      for (final a in CapabilityAxis.values) {
        final b = before.stateOf(a), c = after.stateOf(a);
        if (b.comfort != c.comfort && c.comfort != null) {
          changes.add('${a.storageKey} ${_fmt(b.comfort)}→${_fmt(c.comfort)}'
              ' sr ${b.successRate.toStringAsFixed(2)}→'
              '${c.successRate.toStringAsFixed(2)}');
        }
      }
      out('=== $nom\n  figé=${report.failCeilings.single.map((k, v) => MapEntry(k.storageKey, v))}'
          '\n  accusés=${accused.map((a) => a.storageKey)}\n  comfort: $changes');
    }

    const r = SessionMode.rhythm;
    await cas('A comfort head, tap-out en rythme mid (la sonde), 20 s',
        depthComfort: 1, steps: [(r, Position.head, Position.mid, 80, 20)]);
    await cas('A2 comfort head, tap-out en rythme head (au comfort), 20 s',
        depthComfort: 1, steps: [(r, Position.tip, Position.head, 80, 20)]);
    await cas('B comfort head, défi profondeur head→throat raté à 5 s',
        depthComfort: 1, steps: [(r, Position.head, Position.throat, 60, 5)]);
    await cas('C comfort throat, tap-out rythme throat à 190 BPM (> c 178.7)',
        depthComfort: 3, steps: [(r, Position.head, Position.throat, 190, 20)]);
    await cas('C2 comfort throat, tap-out rythme throat à 100 BPM (< c)',
        depthComfort: 3, steps: [(r, Position.head, Position.throat, 100, 20)]);
    await cas('D comfort full, tap-out rythme full à 160 BPM (> c 149.9)',
        depthComfort: 4, steps: [(r, Position.mid, Position.full, 160, 20)]);
    await cas('E comfort full, rythme full lent après 120 s de mouvement',
        depthComfort: 4,
        steps: [
          (r, Position.head, Position.throat, 70, 100),
          (r, Position.mid, Position.full, 60, 20),
        ]);
    await cas('F comfort head, rythme mid après 200 s sans respirer',
        depthComfort: 1,
        steps: [
          (SessionMode.hold, null, Position.head, null, 100),
          (r, Position.head, Position.mid, 70, 100),
        ]);
  }, skip: skip == false && mode == 'imputation' ? false : 'BB_BANC=$mode');
}
