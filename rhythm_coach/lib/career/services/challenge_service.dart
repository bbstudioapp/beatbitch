library;

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/session.dart';
import '../../models/session_step.dart';
import '../../services/beep_engine.dart';
import '../../services/capability_axis.dart';
import '../../services/capability_service.dart';
import '../models/challenge.dart';
import '../models/specialization.dart';
import '../models/unlock_key.dart';
import 'generation/capability_clamps.dart';

/// Délibérément au-dessus du plafond de `CapabilityRegulator.surchargeFactor`.
const double kChallengeOverloadFactor = 1.30;

const int kChallengeExtensionFloorSeconds = 10;

const double kChallengeExtensionComfortFraction = 0.30;

const int kChallengeBpmRampStart = 50;

const int kChallengeTutorialDurationSeconds = 5;

const Set<CapabilityAxis> kCrossingsChallengeAxes = {
  CapabilityAxis.rhythmBpmCeilThroat,
  CapabilityAxis.rhythmBpmCeilFull,
  CapabilityAxis.gorgeCrossingsBpmThroat,
  CapabilityAxis.gorgeCrossingsBpmFull,
};

int crossingsTargetForAttempts(int attempts) {
  if (attempts <= 0) return 5;
  return 5 + (attempts * (attempts + 5)) ~/ 2;
}

class ChallengeService {
  static const String keyEnabled = 'challenges.enabled';
  static const String keyTutorialSeen = 'challenges.tutorial_seen';
  static const String _kAttemptsPrefix = 'challenges.attempts.';

  static const String keyLastSessionAxes = 'challenges.last_session_axes';

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyEnabled) ?? true;
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyEnabled, value);
  }

  Future<bool> tutorialSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyTutorialSeen) ?? false;
  }

  Future<void> markTutorialSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyTutorialSeen, true);
  }

  Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyEnabled);
    await prefs.remove(keyTutorialSeen);
    await prefs.remove(keyLastSessionAxes);
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(_kAttemptsPrefix)) {
        await prefs.remove(key);
      }
    }
  }

  Future<Set<CapabilityAxis>> lastSessionAxes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(keyLastSessionAxes) ?? const <String>[];
    final out = <CapabilityAxis>{};
    for (final key in raw) {
      for (final a in CapabilityAxis.values) {
        if (a.storageKey == key) {
          out.add(a);
          break;
        }
      }
    }
    return out;
  }

  Future<void> recordSessionChallenges(Iterable<CapabilityAxis> axes) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = axes.map((a) => a.storageKey).toList(growable: false);
    await prefs.setStringList(keyLastSessionAxes, keys);
  }

  Future<int> attemptsCount(CapabilityAxis axis) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('$_kAttemptsPrefix${axis.storageKey}') ?? 0;
  }

  Future<void> incrementAttempts(CapabilityAxis axis) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_kAttemptsPrefix${axis.storageKey}';
    await prefs.setInt(key, (prefs.getInt(key) ?? 0) + 1);
  }

  Future<Challenge?> buildForSession({
    required CapabilityProfile? profile,
    required Map<CapabilityAxis, double> ceilings,
    required Set<CapabilityAxis> excludeAxes,
    required Random rng,
    required bool isTutorial,
    required int maxChallengeDurationSeconds,
    SpecializationBranch? showcaseBranch,
    Set<UnlockKey> unlocks = const {},
    bool includeHand = true,
  }) async {
    if (isTutorial) {
      return _buildTutorialChallenge();
    }
    // `unlocks` vide = mode hérité, pas « rien de débloqué ».
    final depthGated = depthGatedAxes(profile);
    final depthAtFull =
        (profile?.comfortOf(CapabilityAxis.rhythmDepthMax)?.round() ?? -1) >=
            Position.full.index;
    final unlockGated =
        unlocks.isEmpty ? const <CapabilityAxis>{} : unlockGatedAxes(unlocks);
    final depthCranLocked = unlocks.isNotEmpty &&
        !_depthChallengeCranUnlocked(
            profile, unlocks, maxChallengeDurationSeconds);
    final effectiveExclude = <CapabilityAxis>{
      ...excludeAxes,
      ...depthGated,
      ...unlockGated,
      if (!includeHand) ...CapabilityClamps.handAxes,
      if (depthAtFull || depthCranLocked) CapabilityAxis.rhythmDepthMax,
    };
    if (showcaseBranch != null) {
      final axis = _pickAxisOfBranch(
        branch: showcaseBranch,
        profile: profile,
        excludeAxes: effectiveExclude,
      );
      if (axis != null) {
        final comfort = profile!.comfortOf(axis)!;
        final crossings = await _resolveCrossingsTargetFor(axis);
        return _buildChallenge(
            axis: axis,
            comfort: comfort,
            maxDurationSeconds: maxChallengeDurationSeconds,
            targetCrossings: crossings,
            profile: profile);
      }
    }
    final axis = _pickAxis(
      profile: profile,
      ceilings: ceilings,
      excludeAxes: effectiveExclude,
      rng: rng,
    );
    if (axis != null) {
      final comfort = profile?.comfortOf(axis);
      if (comfort != null) {
        final crossings = await _resolveCrossingsTargetFor(axis);
        return _buildChallenge(
            axis: axis,
            comfort: comfort,
            maxDurationSeconds: maxChallengeDurationSeconds,
            targetCrossings: crossings,
            profile: profile);
      }
    }
    final exploratoryAxis = _pickExploratoryAxis(
      profile: profile,
      excludeAxes: effectiveExclude,
      rng: rng,
    );
    if (exploratoryAxis == null) return null;
    final crossings = await _resolveCrossingsTargetFor(exploratoryAxis);
    return _buildExploratoryChallenge(
        axis: exploratoryAxis, targetCrossings: crossings, profile: profile);
  }

  Future<int?> _resolveCrossingsTargetFor(CapabilityAxis axis) async {
    if (!kCrossingsChallengeAxes.contains(axis)) return null;
    final attempts = await attemptsCount(axis);
    return crossingsTargetForAttempts(attempts);
  }

  CapabilityAxis? _pickAxisOfBranch({
    required SpecializationBranch branch,
    required CapabilityProfile? profile,
    required Set<CapabilityAxis> excludeAxes,
  }) {
    if (profile == null) return null;
    final candidates = <CapabilityAxis>[
      for (final a in CapabilityClamps.overloadableAxes)
        if (branchOf(a) == branch &&
            !excludeAxes.contains(a) &&
            profile.comfortOf(a) != null)
          a,
    ];
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => profile
        .stateOf(a)
        .lastSeenSession
        .compareTo(profile.stateOf(b).lastSeenSession));
    return candidates.first;
  }

  CapabilityAxis? _pickExploratoryAxis({
    required CapabilityProfile? profile,
    required Set<CapabilityAxis> excludeAxes,
    required Random rng,
  }) {
    final candidates = <CapabilityAxis>[
      for (final a in CapabilityClamps.overloadableAxes)
        if (!excludeAxes.contains(a) &&
            (profile == null || profile.bestOf(a) == null))
          a,
    ];
    if (candidates.isEmpty) return null;
    return candidates[rng.nextInt(candidates.length)];
  }

  CapabilityAxis? _pickAxis({
    required CapabilityProfile? profile,
    required Map<CapabilityAxis, double> ceilings,
    required Set<CapabilityAxis> excludeAxes,
    required Random rng,
  }) {
    // `pickOverloadAxis` saute tout axe présent dans `ceilings` : détourné en exclusion.
    final virtualCeilings = <CapabilityAxis, double>{
      ...ceilings,
      for (final a in excludeAxes) a: 0.0,
    };
    final pick = CapabilityClamps.pickOverloadAxis(
      profile: profile,
      ceilings: virtualCeilings,
      rng: rng,
    );
    return pick.axis;
  }

  Challenge _buildTutorialChallenge() {
    return const Challenge(
      axis: CapabilityAxis.holdThroatStreak,
      kind: ChallengeAxisKind.duration,
      targetThreshold: kChallengeTutorialDurationSeconds,
      mode: SessionMode.hold,
      from: Position.throat,
      to: Position.throat,
      branch: SpecializationBranch.endurance,
      comfortAtCalibration: 5.0,
      isTutorial: true,
    );
  }

  Challenge _buildExploratoryChallenge({
    required CapabilityAxis axis,
    int? targetCrossings,
    CapabilityProfile? profile,
  }) {
    final kind = _kindOf(axis);
    final threshold = Challenge.initialEstimateSecondsForAxis(axis);
    final mode = _modeOf(axis);
    final (from, to) = _resolveAmplitude(axis: axis, profile: profile);
    final isBpm = kind == ChallengeAxisKind.bpm;
    final bpm = isBpm ? kChallengeBpmRampStart : null;
    final bpmEnd = isBpm ? threshold : null;
    return Challenge(
      axis: axis,
      kind: kind,
      targetThreshold: threshold,
      mode: mode,
      from: from,
      to: to,
      bpm: bpm,
      bpmEnd: bpmEnd,
      branch: branchOf(axis),
      targetCrossings: targetCrossings,
      isExploratory: true,
    );
  }

  Challenge _buildChallenge({
    required CapabilityAxis axis,
    required double comfort,
    required int maxDurationSeconds,
    int? targetCrossings,
    CapabilityProfile? profile,
  }) {
    final kind = _kindOf(axis);
    final threshold = thresholdFor(kind, comfort, axis,
        maxDurationSeconds: maxDurationSeconds);
    final mode = _modeOf(axis);
    final (from, to) = kind == ChallengeAxisKind.depthCran
        ? _depthCranAmplitude(threshold)
        : _resolveAmplitude(axis: axis, profile: profile);
    final isBpm = kind == ChallengeAxisKind.bpm;
    final bpm = isBpm ? comfort.round() : null;
    final bpmEnd = isBpm ? threshold : null;
    return Challenge(
      axis: axis,
      kind: kind,
      targetThreshold: threshold,
      mode: mode,
      from: from,
      to: to,
      bpm: bpm,
      bpmEnd: bpmEnd,
      branch: branchOf(axis),
      comfortAtCalibration: comfort,
      targetCrossings: targetCrossings,
    );
  }

  static (Position?, Position?) _resolveAmplitude({
    required CapabilityAxis axis,
    required CapabilityProfile? profile,
  }) {
    final from = _fromOf(axis);
    final to = _toOf(axis);
    if (!_amplitudeDegradedAxes.contains(axis)) return (from, to);
    if (to == null || profile == null) return (from, to);
    final depthComfort = profile.comfortOf(CapabilityAxis.rhythmDepthMax);
    if (depthComfort == null) return (from, to);
    final maxIdx = depthComfort.round().clamp(0, Position.values.length - 1);
    if (to.index <= maxIdx) return (from, to);
    final clampedTo = Position.values[maxIdx];
    if (from == null) return (from, clampedTo);
    // Un step rythme exige `from < to` strict.
    if (from.index >= clampedTo.index) {
      final newFromIdx =
          (clampedTo.index - 1).clamp(0, Position.values.length - 1);
      return (Position.values[newFromIdx], clampedTo);
    }
    return (from, clampedTo);
  }

  static const Map<Position, UnlockKey> _rhythmCranUnlocks = {
    Position.throat: UnlockKey.throatPulse,
    Position.full: UnlockKey.fullPulse,
  };

  static bool _depthChallengeCranUnlocked(
    CapabilityProfile? profile,
    Set<UnlockKey> unlocks,
    int maxDurationSeconds,
  ) {
    const axis = CapabilityAxis.rhythmDepthMax;
    final comfort = profile?.comfortOf(axis);
    final played = comfort == null
        ? _toOf(axis)!
        : _depthCranAmplitude(thresholdFor(
                ChallengeAxisKind.depthCran, comfort, axis,
                maxDurationSeconds: maxDurationSeconds))
            .$2;
    final key = _rhythmCranUnlocks[played];
    return key == null || unlocks.contains(key);
  }

  static (Position, Position) _depthCranAmplitude(int threshold) {
    final to = Position.values[threshold];
    return (Position.values[min(Position.head.index, to.index - 1)], to);
  }

  static const Set<CapabilityAxis> _amplitudeDegradedAxes = {
    CapabilityAxis.rhythmMotionStreak,
    CapabilityAxis.effortNoBreathStreak,
    CapabilityAxis.noswallowStreak,
  };

  static Position? _axisDepthGate(CapabilityAxis axis) {
    switch (axis) {
      case CapabilityAxis.holdThroatStreak:
      case CapabilityAxis.gorgeApneeStreak:
      case CapabilityAxis.gorgeEngagementStreak:
      case CapabilityAxis.gorgeCrossingsBpmThroat:
      case CapabilityAxis.rhythmBpmCeilThroat:
        return Position.throat;
      case CapabilityAxis.holdFullStreak:
      case CapabilityAxis.gorgeCrossingsBpmFull:
      case CapabilityAxis.rhythmBpmCeilFull:
        return Position.full;
      // ignore: no_default_cases
      default:
        return null;
    }
  }

  static bool _axisDepthRequirementMet(
      CapabilityAxis axis, CapabilityProfile? profile) {
    final required = _axisDepthGate(axis);
    if (required == null) return true;
    if (profile == null) return false;
    final depthComfort = profile.comfortOf(CapabilityAxis.rhythmDepthMax);
    if (depthComfort == null) return false;
    return depthComfort.round() >= required.index;
  }

  static Set<UnlockKey> _axisUnlockRequirements(CapabilityAxis axis) {
    switch (axis) {
      case CapabilityAxis.gorgeApneeStreak:
        return const {UnlockKey.fullPulse, UnlockKey.fullHold};
      case CapabilityAxis.gorgeEngagementStreak:
        return const {UnlockKey.throatPulse};
      default:
        return const {};
    }
  }

  static Set<CapabilityAxis> unlockGatedAxes(Set<UnlockKey> acquired) {
    return {
      for (final a in CapabilityAxis.values)
        if (_axisUnlockRequirements(a).isNotEmpty &&
            !acquired.containsAll(_axisUnlockRequirements(a)))
          a,
    };
  }

  static Set<CapabilityAxis> depthGatedAxes(CapabilityProfile? profile) {
    return {
      for (final a in CapabilityAxis.values)
        if (_axisDepthGate(a) != null && !_axisDepthRequirementMet(a, profile))
          a,
    };
  }

  static ChallengeAxisKind _kindOf(CapabilityAxis axis) {
    switch (axis.unit) {
      case CapabilityUnit.seconds:
        return ChallengeAxisKind.duration;
      case CapabilityUnit.bpm:
        return ChallengeAxisKind.bpm;
      case CapabilityUnit.depthCran:
        return ChallengeAxisKind.depthCran;
      case CapabilityUnit.count:
        return ChallengeAxisKind.duration;
    }
  }

  @visibleForTesting
  static int thresholdFor(
    ChallengeAxisKind kind,
    double comfort,
    CapabilityAxis axis, {
    required int maxDurationSeconds,
  }) {
    final isMinimize = axis.recordKind == CapabilityRecordKind.minimize;
    switch (kind) {
      case ChallengeAxisKind.duration:
        final raw = isMinimize
            ? comfort / kChallengeOverloadFactor
            : comfort * kChallengeOverloadFactor;
        final rounded = raw.round();
        return rounded > maxDurationSeconds ? maxDurationSeconds : rounded;
      case ChallengeAxisKind.bpm:
        final raw = isMinimize
            ? comfort / kChallengeOverloadFactor
            : comfort * kChallengeOverloadFactor;
        final rounded = raw.round();
        // Au-delà de `BeepEngine.kMaxBpm`, le moteur joue plat : le BPM annoncé mentirait.
        return isMinimize
            ? (rounded < 18 ? 18 : rounded)
            : (rounded > BeepEngine.kMaxBpm ? BeepEngine.kMaxBpm : rounded);
      case ChallengeAxisKind.depthCran:
        final delta = isMinimize ? -1 : 1;
        return (comfort.round() + delta).clamp(0, Position.full.index);
    }
  }

  static SessionMode _modeOf(CapabilityAxis axis) {
    switch (axis) {
      case CapabilityAxis.holdThroatStreak:
      case CapabilityAxis.holdFullStreak:
      case CapabilityAxis.gorgeApneeStreak:
      case CapabilityAxis.gorgeEngagementStreak:
        return SessionMode.hold;
      case CapabilityAxis.biffleStreak:
      case CapabilityAxis.biffleBpmMax:
        return SessionMode.biffle;
      case CapabilityAxis.rhythmBpmCeilShallow:
      case CapabilityAxis.rhythmBpmCeilThroat:
      case CapabilityAxis.rhythmBpmCeilFull:
      case CapabilityAxis.rhythmDepthMax:
      case CapabilityAxis.rhythmMotionStreak:
      case CapabilityAxis.noswallowStreak:
      case CapabilityAxis.effortNoBreathStreak:
        return SessionMode.rhythm;
      default:
        return SessionMode.rhythm;
    }
  }

  /// Rythme : `from < to` strict ; hold : `from == to`.
  static Position? _fromOf(CapabilityAxis axis) {
    switch (axis) {
      case CapabilityAxis.holdThroatStreak:
      case CapabilityAxis.gorgeApneeStreak:
      case CapabilityAxis.gorgeEngagementStreak:
        return Position.throat;
      case CapabilityAxis.holdFullStreak:
        return Position.full;
      case CapabilityAxis.rhythmBpmCeilShallow:
        return Position.head;
      case CapabilityAxis.rhythmBpmCeilThroat:
      case CapabilityAxis.gorgeCrossingsBpmThroat:
        return Position.head;
      case CapabilityAxis.rhythmBpmCeilFull:
      case CapabilityAxis.gorgeCrossingsBpmFull:
        return Position.mid;
      case CapabilityAxis.rhythmMotionStreak:
      case CapabilityAxis.rhythmDepthMax:
      case CapabilityAxis.effortNoBreathStreak:
      case CapabilityAxis.noswallowStreak:
        return Position.head;
      default:
        return null;
    }
  }

  static Position? _toOf(CapabilityAxis axis) {
    switch (axis) {
      case CapabilityAxis.rhythmBpmCeilShallow:
        return Position.mid;
      // Non-null obligatoire : les franchissements ne se comptent que sur `e.to == ch.to`.
      case CapabilityAxis.rhythmBpmCeilThroat:
      case CapabilityAxis.gorgeCrossingsBpmThroat:
      case CapabilityAxis.rhythmMotionStreak:
        return Position.throat;
      case CapabilityAxis.rhythmBpmCeilFull:
      case CapabilityAxis.gorgeCrossingsBpmFull:
        return Position.full;
      case CapabilityAxis.rhythmDepthMax:
      case CapabilityAxis.effortNoBreathStreak:
      case CapabilityAxis.noswallowStreak:
        return Position.throat;
      case CapabilityAxis.holdThroatStreak:
      case CapabilityAxis.gorgeApneeStreak:
      case CapabilityAxis.gorgeEngagementStreak:
        return Position.throat;
      case CapabilityAxis.holdFullStreak:
        return Position.full;
      default:
        return null;
    }
  }

  static SpecializationBranch? branchOf(CapabilityAxis axis) {
    switch (axis) {
      case CapabilityAxis.rhythmDepthMax:
      case CapabilityAxis.gorgeApneeStreak:
      case CapabilityAxis.gorgeEngagementStreak:
        return SpecializationBranch.profondeur;
      case CapabilityAxis.holdThroatStreak:
      case CapabilityAxis.holdFullStreak:
      case CapabilityAxis.rhythmMotionStreak:
      case CapabilityAxis.effortNoBreathStreak:
        return SpecializationBranch.endurance;
      case CapabilityAxis.rhythmBpmCeilShallow:
      case CapabilityAxis.rhythmBpmCeilThroat:
      case CapabilityAxis.rhythmBpmCeilFull:
      case CapabilityAxis.biffleStreak:
      case CapabilityAxis.biffleBpmMax:
        return SpecializationBranch.rythmeBiffle;
      case CapabilityAxis.noswallowStreak:
      case CapabilityAxis.gorgeCrossingsBpmThroat:
      case CapabilityAxis.gorgeCrossingsBpmFull:
        return SpecializationBranch.sloppy;
      default:
        return null;
    }
  }

  static Set<CapabilityAxis> axesSharingVisualSignature(CapabilityAxis axis) {
    final mode = _modeOf(axis);
    final from = _fromOf(axis);
    final to = _toOf(axis);
    final kind = _kindOf(axis);
    return {
      for (final a in CapabilityAxis.values)
        if (a != axis &&
            _modeOf(a) == mode &&
            _fromOf(a) == from &&
            _toOf(a) == to &&
            _kindOf(a) == kind)
          a,
    };
  }

  static SessionStep stepFor(Challenge ch, {required int time}) {
    return SessionStep(
      time: time,
      from: ch.from,
      to: ch.to,
      bpm: ch.bpm,
      bpmEnd: ch.bpmEnd,
      duration: ch.nominalDurationSeconds,
      mode: ch.mode,
    );
  }
}
