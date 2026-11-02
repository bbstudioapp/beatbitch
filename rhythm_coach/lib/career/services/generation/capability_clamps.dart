import 'dart:math';

import '../../../models/session.dart';
import '../../../models/session_step.dart';
import '../../../services/capability_axis.dart';
import '../../../services/capability_service.dart';
import 'capability_clamp_surface.dart';
import 'mode_rules.dart';
import 'session_config.dart';
import 'step_draft.dart';

class CapabilityClamps implements CapabilityClampSurface {
  final SessionConfig config;

  final (int, int)? bpmRange;

  final (int, int)? holdRange;

  final Map<SessionMode, ModeRules> rules;

  const CapabilityClamps({
    required this.config,
    required this.bpmRange,
    required this.holdRange,
    required this.rules,
  });

  static const Set<CapabilityAxis> overloadableAxes = {
    CapabilityAxis.gorgeApneeStreak,
    CapabilityAxis.gorgeEngagementStreak,
    CapabilityAxis.gorgeCrossingsBpmThroat,
    CapabilityAxis.gorgeCrossingsBpmFull,
    CapabilityAxis.rhythmBpmCeilShallow,
    CapabilityAxis.rhythmBpmCeilThroat,
    CapabilityAxis.rhythmBpmCeilFull,
    CapabilityAxis.rhythmDepthMax,
    CapabilityAxis.rhythmMotionStreak,
    CapabilityAxis.holdThroatStreak,
    CapabilityAxis.holdFullStreak,
    CapabilityAxis.noswallowStreak,
    CapabilityAxis.biffleStreak,
    CapabilityAxis.biffleBpmMax,
  };

  static const Set<CapabilityAxis> handAxes = {
    CapabilityAxis.biffleStreak,
    CapabilityAxis.biffleBpmMax,
    CapabilityAxis.handStreak,
  };

  static const double kOverloadPickTemperature = 0.10;

  static double? minNullable(double? a, double? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a < b ? a : b;
  }

  /// Doit rester aligné sur `_rhythmBand` du `CapabilityTracker`.
  static CapabilityAxis rhythmBpmCeilAxisFor(Position to) {
    if (to.index <= Position.mid.index) {
      return CapabilityAxis.rhythmBpmCeilShallow;
    }
    if (to == Position.throat) return CapabilityAxis.rhythmBpmCeilThroat;
    return CapabilityAxis.rhythmBpmCeilFull;
  }

  static ({CapabilityAxis? axis, double factor}) pickOverloadAxis({
    required CapabilityProfile? profile,
    required Map<CapabilityAxis, double> ceilings,
    required Random rng,
    bool includeHand = true,
  }) {
    if (profile == null) return (axis: null, factor: 1.0);
    // L'index de session courant n'est pas connu ici : le plus grand vu en tient lieu.
    var pseudoNow = 0;
    for (final a in CapabilityAxis.values) {
      final s = profile.stateOf(a).lastSeenSession;
      if (s > pseudoNow) pseudoNow = s;
    }
    CapabilityAxis? best;
    var bestScore = double.negativeInfinity;
    for (final axis in overloadableAxes) {
      final st = profile.stateOf(axis);
      if (st.comfort == null) continue; // rien de prouvé → rien à pousser
      if (ceilings.containsKey(axis)) continue; // déjà calé cette séance
      if (!includeHand && handAxes.contains(axis)) continue;
      final staleness =
          st.lastSeenSession < 0 ? 0 : (pseudoNow - st.lastSeenSession);
      final stalenessNorm = (staleness / 6.0).clamp(0.0, 1.0);
      final sr = st.successRate;
      // Gumbel : tirage ∝ exp(score / τ), un bruit borné exclurait un axe proche.
      final gumbel = -log(-log(1 - rng.nextDouble()));
      final score = 0.45 * stalenessNorm +
          0.45 * sr -
          0.10 * (1 - sr) +
          kOverloadPickTemperature * gumbel;
      if (score > bestScore) {
        bestScore = score;
        best = axis;
      }
    }
    if (best == null) return (axis: null, factor: 1.0);
    final factor =
        CapabilityRegulator.surchargeFactor(profile.stateOf(best).successRate);
    return (axis: best, factor: factor);
  }

  static const double kIntenseComfortBoost = 1.30;

  static const int kIntenseDepthCranBonus = 1;

  @override
  double? capabilityCapFor(CapabilityAxis axis) {
    final p = config.capProfile;
    if (p == null) return null;
    var comfort = p.comfortOf(axis);
    if (comfort != null && axis == CapabilityAxis.rhythmDepthMax) {
      // Sans le +1 de sonde, `reached` plafonne au comfort : aucun overshoot, aucune remontée.
      // `max` : un profil persisté peut avoir `best < comfort`.
      final best = p.bestOf(axis) ?? comfort;
      final escalating = axis == config.overloadAxis &&
          p.stateOf(axis).successRate >= CapabilityRegulator.kDepthCranGate;
      comfort = escalating ? comfort + 1 : max(comfort, min(comfort + 1, best));
    } else if (comfort != null && axis == config.overloadAxis) {
      comfort = comfort * config.overloadFactor;
    }
    if (comfort != null && config.intense) {
      if (axis == CapabilityAxis.rhythmDepthMax) {
        comfort = comfort + kIntenseDepthCranBonus;
      } else {
        comfort = comfort * kIntenseComfortBoost;
      }
    }
    return minNullable(comfort, config.capCeilings[axis]);
  }

  /// Sans objet pour `rhythmDepthMax`, dont la surcharge est un cran.
  @override
  double overloadFactorFor(CapabilityAxis axis) =>
      axis == config.overloadAxis ? config.overloadFactor : 1.0;

  @override
  StepDraft clampToCapability(StepDraft d) {
    if (config.capProfile == null) return clampToCustomLimits(d);
    final clampedChain =
        d.chainNext == null ? null : clampToCapability(d.chainNext!);
    final clamped = rules[d.mode]!.clampToCapability(d, this);
    final composed = identical(clampedChain, d.chainNext)
        ? clamped
        : StepDraft(
            mode: clamped.mode,
            bpm: clamped.bpm,
            bpmEnd: clamped.bpmEnd,
            from: clamped.from,
            to: clamped.to,
            duration: clamped.duration,
            chainNext: clampedChain,
          );
    return clampToCustomLimits(composed);
  }

  StepDraft clampToCustomLimits(StepDraft d) {
    if (bpmRange == null && holdRange == null) return d;
    final clampedChain =
        d.chainNext == null ? null : clampToCustomLimits(d.chainNext!);
    var bpm = d.bpm;
    var bpmEnd = d.bpmEnd;
    var dur = d.duration;
    if (bpmRange != null) {
      final (lo, hi) = bpmRange!;
      if (bpm != null) bpm = bpm.clamp(lo, hi);
      if (bpmEnd != null) bpmEnd = bpmEnd.clamp(lo, hi);
    }
    if (holdRange != null && dur != null) {
      // Hors tenue, `duration` est la durée totale du step, pas un maintien.
      final held = d.to ?? d.from;
      final isHeld = d.mode == SessionMode.hold ||
          (d.mode == SessionMode.beg && held != null);
      if (isHeld) {
        final (lo, hi) = holdRange!;
        dur = dur.clamp(lo, hi);
      }
    }
    if (bpm == d.bpm &&
        bpmEnd == d.bpmEnd &&
        dur == d.duration &&
        identical(clampedChain, d.chainNext)) {
      return d;
    }
    return StepDraft(
      mode: d.mode,
      bpm: bpm,
      bpmEnd: bpmEnd,
      from: d.from,
      to: d.to,
      duration: dur,
      chainNext: clampedChain,
    );
  }
}
