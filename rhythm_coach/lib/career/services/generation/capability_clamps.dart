// Library autonome — 2ᵉ enveloppe de difficulté carrière (profil de
// capacités + surcharge isolée + bornes utilisateur Custom).
//
// `CapabilityClamps` est un **value object immuable** construit une fois
// par `generate()` après que l'axe de surcharge a été choisi. Toute la
// logique de clamp (profondeur / BPM / durée) y vit en méthodes d'instance
// qui consomment les fields. Les helpers vraiment statiques (mapping
// position → axe BPM, min nullable, set des axes surchargables, choix de
// l'axe) sont des `static`.
//
// Conception : les méthodes de clamp s'appellent entre elles, et toutes
// ont besoin du même bundle (profil, ceilings, axe/facteur de surcharge,
// bornes Custom). Plutôt qu'une longue liste de paramètres répétés, on
// snapshot une référence vers le `SessionConfig` de la séance pour les 4
// fields capacités (profil + ceilings + axe + facteur), et on garde
// `bpmRange` / `holdRange` comme fields explicites — la path punition
// les nullifie alors que la session principale les hérite de `_config`.
//
// Sortie du `part of 'career_session_generator.dart'` historique (A.PR3
// du plan de refacto). Le dispatch polymorphique passe par `ModeRules`
// (library autonome) ; l'interface `CapabilityClampSurface` reste vue
// par les rules. Plus de cycle avec `ModeRules` : les rules dépendent
// de l'interface, pas de la classe concrète. `career_session_generator.dart`
// re-exporte `CapabilityClamps` pour préserver la rétrocompat des call
// sites (rules notamment, qui appellent `CapabilityClamps.minNullable`
// et `CapabilityClamps.rhythmBpmCeilAxisFor` en statique).

import 'dart:math';

import '../../../models/session.dart';
import '../../../models/session_step.dart';
import '../../../services/capability_axis.dart';
import '../../../services/capability_service.dart';
import 'capability_clamp_surface.dart';
import 'mode_rules.dart';
import 'session_config.dart';
import 'step_draft.dart';

/// 2ᵉ enveloppe de difficulté : profil de capacités persisté + plafonds
/// figés en cours de session + axe surchargé + bornes utilisateur Custom.
/// Immutable : le générateur en construit un par appel à `generate()`,
/// après que `pickOverloadAxis` a choisi l'axe à pousser cette séance.
///
/// Implémente [CapabilityClampSurface] : la surface vue par les
/// `ModeRules`. Les rules consomment l'interface (cf. A.PR1 du plan de
/// refacto) ; cette classe concrète garde en plus les helpers statiques
/// (mapping position → axe BPM, `minNullable`, `pickOverloadAxis`,
/// `overloadableAxes`) que les rules appellent directement par nom.
class CapabilityClamps implements CapabilityClampSurface {
  /// Snapshot de la config de séance. On y lit `capProfile`,
  /// `capCeilings`, `overloadAxis`, `overloadFactor` — figés au début de
  /// `generate()`.
  final SessionConfig config;

  /// Bornes BPM utilisateur (mode Custom). `null` hors Custom **ou** quand
  /// le caller veut explicitement désactiver le clamp (cf. path punition
  /// dans `generatePunishment`).
  final (int, int)? bpmRange;

  /// Bornes de durée pour les steps tenus (hold + beg avec position).
  /// Même semantics que [bpmRange] côté override.
  final (int, int)? holdRange;

  /// Registry des rules injecté par le générateur — consulté pour
  /// dispatcher `clampToCapability` au mode du draft.
  final Map<SessionMode, ModeRules> rules;

  const CapabilityClamps({
    required this.config,
    required this.bpmRange,
    required this.holdRange,
    required this.rules,
  });

  /// Axes éligibles à la surcharge : pilotants, hors `hand` / `lick` /
  /// `breath` (jamais des leviers de difficulté) et hors floors BPM /
  /// souffle (rien ne les consomme côté générateur — les surcharger ne
  /// ferait rien).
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

  /// Axes des modes que `includeHand: false` coupe (hand et biffle).
  static const Set<CapabilityAxis> handAxes = {
    CapabilityAxis.biffleStreak,
    CapabilityAxis.biffleBpmMax,
    CapabilityAxis.handStreak,
  };

  static const double kOverloadPickTemperature = 0.10;

  /// Minimum de deux doubles nullable. `null` est considéré comme « pas
  /// de contrainte » → l'autre l'emporte.
  static double? minNullable(double? a, double? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a < b ? a : b;
  }

  /// Axe « plafond BPM rhythm » correspondant à la bande de profondeur de
  /// `to` (`≤ mid` / `throat` / `full`). Aligné sur `_rhythmBand` du
  /// `CapabilityTracker`.
  static CapabilityAxis rhythmBpmCeilAxisFor(Position to) {
    if (to.index <= Position.mid.index) {
      return CapabilityAxis.rhythmBpmCeilShallow;
    }
    if (to == Position.throat) return CapabilityAxis.rhythmBpmCeilThroat;
    return CapabilityAxis.rhythmBpmCeilFull;
  }

  /// Choisit l'axe à surcharger pour la séance (surcharge isolée, §5).
  /// Priorité aux axes pas vus depuis longtemps (à reprouver avant que le
  /// decay ne les érode), aux axes confiants (`successRate` haut, prêts à
  /// monter), évitement des axes fragiles. Exclut les axes déjà figés
  /// cette session (`ceilings` = verrou §6) et ceux sans donnée.
  ///
  /// Retourne `(null, 1.0)` quand il n'y a rien à pousser (profil neuf,
  /// tous les axes figés, mode hérité…).
  static ({CapabilityAxis? axis, double factor}) pickOverloadAxis({
    required CapabilityProfile? profile,
    required Map<CapabilityAxis, double> ceilings,
    required Random rng,
    bool includeHand = true,
  }) {
    if (profile == null) return (axis: null, factor: 1.0);
    // On ne connaît pas l'index de session courant ici : on prend le plus
    // grand `lastSeenSession` du profil comme pseudo-horloge (≈ session
    // précédente) et l'ancienneté = écart à ce repère.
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
      // Bruit de Gumbel : tirage ∝ exp(score / τ), un axe proche du meilleur
      // garde sa chance au lieu d'être exclu par un bruit borné.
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

  /// Boost multiplicateur appliqué aux `comfort` quand la séance est
  /// `intense` (Supplier ou Encore — la joueuse a explicitement réclamé
  /// plus dur). Cumulé avec la surcharge sur l'axe désigné `overloadAxis`.
  /// Borné en pratique par les `capCeilings` (verrou §6) : on peut
  /// dépasser un peu le `best` mais pas re-pousser un axe qui vient de
  /// craquer cette séance.
  static const double kIntenseComfortBoost = 1.30;

  /// Bonus de cran de profondeur appliqué à `rhythmDepthMax` quand
  /// `intense=true` (séance d'escalade). Cumulé avec le +1 cran accordé en
  /// amont par [capabilityCapFor] (surcharge ou sonde). Le clamp `to <=
  /// maxDepthIndex` (Position.full) et les milestones acquittées bornent
  /// en amont via `_maxDepthIndex`/`_milestoneRhythmCeilingIdx`, donc
  /// "+1 cran" ne fait jamais sauter une milestone non débloquée.
  static const int kIntenseDepthCranBonus = 1;

  /// Plafond effectif (= le plus contraignant) d'un axe de capacité pour
  /// la génération en cours : minimum de `comfort` (éventuellement
  /// **surchargé** si c'est [overloadAxis] de la séance, **sondé d'un cran
  /// vers le `best` prouvé** pour `rhythmDepthMax`, et **boosté**
  /// par `kIntenseComfortBoost` si la séance est `intense`) et du plafond
  /// figé sur un FAIL de cette session ([ceilings], §6 — qui plafonne
  /// *même* l'axe surchargé : pas de re-fail dans la même séance).
  /// `null` si aucune donnée — l'enveloppe ne contraint alors rien
  /// (joueuse neuve ou axe jamais sollicité ; le profil prend le relais
  /// après ~3-5 sessions).
  @override
  double? capabilityCapFor(CapabilityAxis axis) {
    final p = config.capProfile;
    if (p == null) return null;
    var comfort = p.comfortOf(axis);
    if (comfort != null && axis == CapabilityAxis.rhythmDepthMax) {
      // Profondeur = cran discret, deux régimes distincts pour le +1 cran :
      //
      // - **Escalade** (la profondeur EST l'axe surchargé et la confiance au
      //   cran courant est là) : le cran peut dépasser le `best`. C'est ce
      //   qui fait grandir le `best` — comportement d'origine, inchangé.
      // - **Sonde** (tout le reste) : le cran est borné par le `best` déjà
      //   prouvé. On ne pousse pas au-delà de ce qu'elle a tenu, donc pas
      //   besoin d'attendre que l'axe gagne la loterie de surcharge ni que
      //   `successRate` repasse le seuil — deux conditions qui verrouillaient
      //   la remontée : tant que le clamp rabat `to` au comfort, `reached` ne
      //   dépasse jamais le comfort, donc le régulateur ne voit jamais
      //   l'overshoot qui le ferait remonter.
      //
      // `max(comfort, …)` : garde-fou pour un profil où `best < comfort`
      // (état persisté incohérent) — la sonde ne doit jamais RABAISSER le cap.
      // « Milestone d'unlock acquittée » reste garanti en amont par
      // `_maxDepthIndex` / `milestoneRhythmCeilingIdx`.
      final best = p.bestOf(axis) ?? comfort;
      final escalating = axis == config.overloadAxis &&
          p.stateOf(axis).successRate >= CapabilityRegulator.kDepthCranGate;
      comfort = escalating ? comfort + 1 : max(comfort, min(comfort + 1, best));
    } else if (comfort != null && axis == config.overloadAxis) {
      comfort = comfort * config.overloadFactor;
    }
    // Boost intense (Supplier / Encore) : cumulatif avec la surcharge
    // de l'axe. Pour `rhythmDepthMax` (cran discret), bonus exprimé en
    // crans ; pour le reste, facteur multiplicatif.
    if (comfort != null && config.intense) {
      if (axis == CapabilityAxis.rhythmDepthMax) {
        comfort = comfort + kIntenseDepthCranBonus;
      } else {
        comfort = comfort * kIntenseComfortBoost;
      }
    }
    return minNullable(comfort, config.capCeilings[axis]);
  }

  /// Renvoie le facteur de surcharge applicable à [axis] (1.0 hors
  /// surcharge). Pour `rhythmDepthMax` la surcharge est un cran, pas un
  /// facteur — utiliser [capabilityCapFor] directement.
  @override
  double overloadFactorFor(CapabilityAxis axis) =>
      axis == config.overloadAxis ? config.overloadFactor : 1.0;

  /// Borne un draft à l'enveloppe « profil de capacités » : profondeur,
  /// BPM et durée ne dépassent pas ce que la joueuse a *prouvé* tenir.
  /// 2ᵉ enveloppe orthogonale à l'humiliation — un step n'est jouable
  /// que si **les deux** passent. No-op hors carrière ([profile] = null).
  ///
  /// Dispatch polymorphique : chaque mode porte ses propres caps dans
  /// `_*Rules.clampToCapability` (cf. `mode_rules.dart`). Modes hors
  /// gating (default identité) : `hand` (exclu de tout axe de difficulté
  /// — cf. règle « hand n'est jamais un levier »), `lick` (enregistré
  /// seulement, pas pilotant), `breath` / `freestyle` / `suckle` (aucun
  /// axe). Les steps scriptés (séquences milestone, beg insistant du
  /// Supplier) passent par d'autres chemins et ne sont pas clampés —
  /// comme ils ne sont pas gatés par l'humiliation non plus.
  ///
  /// La récursion sur `chainNext` et la composition avec
  /// [clampToCustomLimits] (bornes utilisateur Custom) restent
  /// orchestrées ici.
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

  /// Borne un draft aux limites utilisateur du mode Custom ([bpmRange] /
  /// [holdRange]). Appliqué après [clampToCapability] pour rester
  /// compatible avec le profil (qui ne sert qu'en carrière, désactivé en
  /// Custom). `chainNext` est récursé. No-op si aucune borne n'est
  /// fournie (carrière / scénario JSON).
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
      // S'applique aux modes qui *tiennent* une position : hold et beg
      // avec position (`from` ou `to` renseigné). Les autres modes ont
      // aussi un `duration`, mais c'est la durée totale du step rythmé,
      // pas un temps de maintien — on ne touche pas pour éviter de
      // tronquer les phases.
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
