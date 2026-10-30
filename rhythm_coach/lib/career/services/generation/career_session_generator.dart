import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../models/anatomy_profile.dart';
import '../../../models/final_category.dart';
import '../../../models/punishment.dart';
import '../../../models/session.dart';
import '../../../models/session_step.dart';
import '../../../services/capability_axis.dart';
import '../../../services/capability_service.dart';
import '../../models/career_generation_inputs.dart';
import '../../models/challenge.dart';
import '../../../models/posture.dart';
import '../../models/level_milestone.dart';
import '../../../models/hold_move.dart';
import '../../../services/beep_engine.dart';
import '../../models/phrase_bank.dart';
import '../../models/posture_unlock.dart';
import '../../models/session_length_choice.dart';
import '../../models/specialization.dart';
import '../../models/unlock_key.dart';
import '../career_difficulty_resolver.dart';
import '../career_level_gates.dart';

// Re-exports : les rules (libraries autonomes dans `rules/`) importent
// uniquement `career_session_generator.dart`. Pour leur épargner une
// dizaine d'imports models/services chacune, on re-exporte ici les
// types qu'elles consomment.
export '../../../models/anatomy_profile.dart' show AnatomyProfile;
export '../../../models/final_category.dart' show FinalCategory;
export '../../../models/session.dart' show SessionMode;
export '../../../models/session_step.dart' show Position, SessionStep;
export '../../../services/capability_axis.dart' show CapabilityAxis;
export '../../models/career_level.dart' show CareerLevel;
export '../../models/phrase_bank.dart' show PhraseBank;
export '../../models/session_length_choice.dart' show SessionLengthChoice;
export '../../models/specialization.dart'
    show SpecializationAllocation, SpecializationBranch;
export '../../models/unlock_key.dart' show UnlockKey;

// `defaultModeRulesRegistry` est extrait dans sa propre library
// `mode_rules_registry.dart` (C.PR7) : le fichier principal n'importe
// plus les 9 implémentations concrètes des rules. Il consomme
// uniquement la const map injectée au constructeur (cf. `_rules`) et
// la re-exporte plus bas pour les call sites externes.
import 'bpm_pacing.dart';
import 'capability_clamps.dart';
import 'difficulty_dispatch.dart';
import 'final_picker.dart';
import 'finish_phase.dart';
import 'gen_facade.dart';
import 'generation_context.dart';
import 'humiliation_gates.dart';
import 'milestone_scheduler.dart';
import 'mode_rules.dart';
import 'mode_rules_registry.dart';
import 'position_pickers.dart';
import 'punishment_builder.dart';
import 'rhythm_chain_tracker.dart';
import 'rhythmic_pattern_buffer.dart';
import 'session_config.dart';
import 'session_runtime_state.dart';
import 'stamina_model.dart';
import 'step_builders.dart';
import 'step_draft.dart';

// Re-exports des types extraits — les 9 fichiers de rules et les call
// sites externes importent `career_session_generator.dart` et y trouvent
// toujours ces types.
export 'bpm_pacing.dart' show BpmPacing;
export 'capability_clamp_surface.dart' show CapabilityClampSurface;
export 'capability_clamps.dart' show CapabilityClamps;
export 'difficulty_dispatch.dart' show DifficultyDispatch;
export 'final_picker.dart' show FinalPicker;
export 'finish_phase.dart' show FinishPhase;
export 'gen_facade.dart' show GenFacade;
export 'generation_context.dart' show GenerationContext;
export 'milestone_scheduler.dart' show MilestoneScheduler;
export 'humiliation_gates.dart' show HumiliationGates;
export 'mode_continuity_state.dart' show ModeContinuityState;
export 'mode_picker.dart' show ModePicker;
export 'position_pickers.dart' show PositionPickers;
export 'punishment_builder.dart' show PunishmentBuilder;
export 'mode_rules.dart'
    show
        BreathRecoveryCtx,
        DifficultyCtx,
        DraftCtx,
        FakeBreathCtx,
        FinalCtx,
        FinalVariant,
        GenFacadeSurface,
        IntroCtx,
        IntroStandardCtx,
        MiniWaveCtx,
        ModeRules,
        ModeSemanticRole,
        PostFinalCtx,
        PostFinalVariant,
        PostWaveBreathCtx,
        PreFinisherCtx,
        RecoveryAvailability,
        RecoveryCtx,
        SwallowCtx,
        clampHeldDuration,
        tryDescendFrom,
        tryDescendToWithGuard;
export 'mode_rules_registry.dart' show defaultModeRulesRegistry;
export 'rhythm_chain_tracker.dart' show RhythmChainTracker;
export 'rhythmic_pattern_buffer.dart' show RhythmicPatternBuffer;
export 'session_config.dart' show SessionConfig;
export 'session_runtime_state.dart' show SessionRuntimeState;
export 'stamina_model.dart' show StaminaModel;
export 'step_builders.dart' show StepBuilders;
export 'step_draft.dart' show StepDraft;
export 'step_type.dart' show StepType;

/// ─── Audit `SessionMode.*` literal résiduels (B.PR11, MAJ C.PR7) ──
/// Après les phases B + C closes du plan de refacto
/// (`~/beatbitch_refacto_career_gen.md`), **aucun `SessionMode.X`
/// literal de logique** ne subsiste dans le fichier principal (ni les
/// part files orchestrateurs). Toutes les références mode-aware
/// passent par :
/// - le **registry injecté** `_rules` (extrait en library autonome
///   `mode_rules_registry.dart` en C.PR7), pour les sites qui itèrent
///   ou indexent par mode ;
/// - les **rôles sémantiques** (cf. [ModeSemanticRole]) résolus via
///   `_resolveModeForRole`, pour les choix dramaturgiques ;
/// - les **contrats `ModeRules`** (`classify`, `isFlow`, `isRhythmic`,
///   `difficultyRange`, `baseWeight`, `unlockKeyFor`…), pour les
///   décisions mode-specific qui restent côté rule.
///
/// Historique des migrations :
/// - C.PR5 : `SessionMode.lick` fallback de `_buildRecoveryStep`
///   (famille D) → `_resolveModeForRole(recoveryDegradeFallback)`.
/// - C.PR6 : `Session(defaultMode: SessionMode.rhythm)` de
///   `_assembleResult` (famille E) → `_rules.keys.first`.
/// - C.PR7 : extraction du registry (famille F) vers
///   `mode_rules_registry.dart`.
///
/// Les literals dans les **part files** (`_punishment.dart` palette de
/// compos, `_mode_picker.dart` switch exhaustifs sur `StepType`,
/// `rhythmic_pattern_buffer.dart` filtre des modes rythmiques) sont
/// également légitimes : ce sont soit du contenu (palette punition),
/// soit des switches exhaustifs sur l'enum — pas des choix
/// dramaturgiques portables sur un rôle.

/// Résultat d'une génération : la session figée à passer au controller +
/// le profil d'endurance projeté (utile à l'overlay debug `StaminaBar`) +
/// l'axe de capacité surchargé sur cette séance (`null` hors carrière / profil
/// neuf) — consommé par le coach (Phase 4) pour ses phrases « on bat ton
/// record de … ».
class CareerGenerationResult {
  final Session session;
  final List<double> staminaProfile;
  final CapabilityAxis? overloadAxis;

  /// Défi inséré dans la séance (Phase 1 défis). `null` si toggle off,
  /// hors carrière, ou aucun axe candidat. Identique à `session.challenge`
  /// (exposé ici pour la lisibilité côté caller).
  final Challenge? challenge;

  const CareerGenerationResult({
    required this.session,
    required this.staminaProfile,
    this.overloadAxis,
    this.challenge,
  });
}

/// Durée fixe du breath de countdown qui précède un step défi. Borné dans
/// la fenêtre 12-15 s prévue par la spec (§ 4.3) ; on fixe à 13 s pour
/// laisser au coach le temps d'énoncer l'annonce sans presser le compte
/// à rebours.
const int kChallengeBreathDurationSeconds = 13;

/// Position relative dans le temps planifié à laquelle on cherche à
/// insérer le breath du défi (cf. spec § 4.3 — « vers 60 % »).
const double kChallengeInsertionFraction = 0.60;

/// Génère une session procédurale en fonction du niveau choisi et de la
/// durée demandée. Voir `(plan local)`
/// pour la spec complète de l'algorithme.
class CareerSessionGenerator {
  // ─── CONSTANTES ──────────────────────────────────────────────────────────

  static const int _finisherBudgetSeconds = 12;

  /// Calcule les `triggerTime` d'insertion des défis dans la fenêtre de
  /// génération. Distribution :
  /// - 0 défi → liste vide
  /// - 1 défi → `kChallengeInsertionFraction` (legacy, ~60 % de `genUntil`)
  /// - N ≥ 2 défis → répartis sur [0.20, 0.80] équidistants (ex. N=2 →
  ///   [0.35, 0.70] ; N=4 → [0.20, 0.40, 0.60, 0.80])
  ///
  /// Le générateur saute silencieusement un défi si l'enveloppe restante
  /// ne couvre pas breath + step à `triggerTime[i]` (cf. boucle
  /// d'insertion dans `generate`).
  static List<int> _computeChallengeTriggerTimes({
    required int count,
    required int genUntil,
  }) {
    if (count == 0) return const [];
    if (count == 1) {
      return [(genUntil * kChallengeInsertionFraction).round()];
    }
    const double start = 0.20;
    const double end = 0.80;
    return List<int>.generate(count, (i) {
      final frac = start + (end - start) * i / (count - 1);
      return (genUntil * frac).round();
    });
  }

  /// Bornes de durée d'un break scénarisé. Tirées uniformément
  /// par `_pickBreakDuration`. Le break est un *trou d'effort* qui s'ajoute à
  /// la durée choisie (cf. réservation dans `generate`).
  static const int _breakMinDurationSeconds = 60;
  static const int _breakMaxDurationSeconds = 120;

  /// Intervalle entre deux pauses : de 7 min à endurance nulle à 12 min dès
  /// [_enduranceFullPoints] points d'endurance, interpolé entre les deux.
  static const int _breakIntervalLowEnduranceSeconds = 7 * 60;
  static const int _breakIntervalHighEnduranceSeconds = 12 * 60;
  static const int _enduranceFullPoints = 5;

  static const int _postureFirstChangeMinSeconds = 4 * 60;
  static const int _postureFirstChangeMaxSeconds = 7 * 60;
  static const int _postureChangeMinIntervalSeconds = 6 * 60;
  static const int _postureChangeMaxIntervalSeconds = 10 * 60;

  /// Un changement de position dû à moins de cette marge d'une pause se fait
  /// pendant la pause.
  static const int _postureMergeWindowSeconds = 2 * 60;

  /// Marge (s) laissée entre une pause scénarisée et le créneau d'un défi.
  /// Absorbe l'écart entre l'horaire *planifié* d'un bloc et son émission
  /// réelle : la boucle main pose la pause à la première frontière de bloc qui
  /// suit son trigger, jamais pile dessus.
  static const int _breakChallengeGapSeconds = 60;

  /// `triggerTime` de la pause qui suit celle dont l'horaire visé + la durée
  /// valent [previousEnd] (0 avant la première) : [intervalSeconds] d'effort
  /// après. [pauseSeconds], le temps des pauses déjà posées, ramène cet horaire
  /// à une position d'effort. `null` quand elle dépasse [effortEnd], la fin de
  /// la boucle main hors fenêtres réservées.
  ///
  /// [challengeWindows] : créneaux `(début, fin)` déjà réservés par les défis.
  /// Sans eux, le trou d'effort d'une pause peut avaler le trigger d'un défi,
  /// que la boucle main réémet à `break.endTime`. Les horaires de défi ne
  /// bougent pas : c'est la pause qui cède le passage.
  static int? _breakTriggerTime({
    required int previousEnd,
    required int intervalSeconds,
    required int effortEnd,
    required int pauseSeconds,
    required int genUntil,
    List<(int, int)> challengeWindows = const [],
  }) {
    if (intervalSeconds <= 0) return null;
    final ideal = previousEnd + intervalSeconds;
    if (ideal - pauseSeconds >= effortEnd) return null;
    return _breakSlotClearOf(ideal, genUntil: genUntil, busy: challengeWindows);
  }

  /// Renvoie l'horaire de pause le plus proche de [ideal] dont la fenêtre
  /// (`[t, t + durée max]`, marge comprise) ne touche aucun créneau de [busy].
  /// Retourne [ideal] tel quel s'il est déjà libre, ou si aucun créneau
  /// acceptable n'existe — mieux vaut une collision que perdre la pause ou la
  /// jeter au début de la séance.
  static int _breakSlotClearOf(
    int ideal, {
    required int genUntil,
    required List<(int, int)> busy,
  }) {
    const span = _breakMaxDurationSeconds + _breakChallengeGapSeconds;
    bool collides(int t) => busy
        .any((w) => t < w.$2 + _breakChallengeGapSeconds && t + span > w.$1);
    if (!collides(ideal)) return ideal;
    const lowest = _breakIntervalLowEnduranceSeconds;
    final highest = genUntil - span;
    int? best;
    for (final w in busy) {
      for (final candidate in [w.$2 + _breakChallengeGapSeconds, w.$1 - span]) {
        if (candidate < lowest || candidate > highest) continue;
        if (collides(candidate)) continue;
        if (best == null || (candidate - ideal).abs() < (best - ideal).abs()) {
          best = candidate;
        }
      }
    }
    return best ?? ideal;
  }

  /// Enveloppe temporelle conservative réservée par le générateur après
  /// le trigger d'un défi, pour ne pas chevaucher les blocs en aval
  /// (milestone, mini-vague, finish). Vaut exactement la durée nominale du
  /// défi — pas de marge sur les prolongations : le gel de l'horloge pendant
  /// le défi les absorbe déjà côté runtime.
  ///
  /// À l'exécution, `_excisChallengeFromSession` retire la fenêtre
  /// effective `[trigger, trigger + breath + estimate]` de la timeline :
  /// l'écart entre cette estimation et la durée réelle (release rapide,
  /// extensions) est absorbé par le shift des steps suivants.
  static int _estimatedChallengeDuration(Challenge ch) =>
      ch.nominalDurationSeconds;

  /// Budget réservé en fin de session pour la phase d'accélération qui
  /// précède le hold final (bas niveaux uniquement). Permet d'enchaîner
  /// proprement effort → finisher sans dépasser la durée demandée.
  static const int _preFinisherBudgetSeconds = 30;

  // ─── RNG ─────────────────────────────────────────────────────────────────

  final Random _rng;

  /// Tirages des mouvements de tenue, à part de [_rng] : les ajouter ne
  /// décale pas le reste de la séance générée.
  final Random _movesRng;
  PhraseBank? _bank;
  bool _holdMovesAnnounced = false;

  // ─── PARAMÈTRES DE SESSION (figés par [generate]) ────────────────────────
  // 16 inputs immuables regroupés dans `SessionConfig`, re-posé en début
  // de chaque `generate()` / `generatePunishment()`. Toute lecture passe
  // directement par `_config.xxx` (cf.
  // `career_session_generator_session_config.dart` pour la liste complète
  // et la doc des champs). Les anciens getters projection ont été
  // supprimés — l'immutabilité de `_config` rend l'accès direct sûr.

  late SessionConfig _config;

  // ─── ÉTAT DE TRACKING (mutable pendant la génération) ────────────────────
  // 13 fields scratchpad regroupés dans `SessionRuntimeState`, re-posé en
  // début de chaque `generate()` / `generatePunishment()` via
  // `SessionRuntimeState.fresh(rng:)`. Toute lecture/écriture passe
  // directement par `_state.xxx` (cf.
  // `career_session_generator_session_runtime_state.dart` pour la liste
  // complète et la doc des champs). Les anciens getters/setters projection
  // ont été supprimés — l'aliasing du field `_state` est sûr (la référence
  // est stable même si son contenu mute pendant la séance).

  late SessionRuntimeState _state;

  // Sous-systèmes runtime autonomes. `_rhythmChain` est recréé à chaque
  // `generate()` après que `_state` + `_capClamps` sont posés (il consomme
  // `motion_streak` comfort + overload factor projetés). Le pattern buffer
  // reste un objet stable avec son propre `clear()` au début de séance.
  late RhythmChainTracker _rhythmChain;
  final RhythmicPatternBuffer _patternBuffer = RhythmicPatternBuffer();

  /// Surface exposée aux `ModeRules` (cf. `GenFacade`). Recréée à chaque
  /// `generate()` / `generatePunishment()` après que `_positionPickers` et
  /// les autres sous-systèmes sont posés : la facade capture les références
  /// stables (`_config`, `_state`, `_positionPickers`…) en field, pas via
  /// un handle vers le générateur.
  late GenFacade _facade;

  /// 2ᵉ enveloppe (immuable pour la séance) — recréée à chaque appel à
  /// [generate] après que l'axe de surcharge a été choisi.
  late CapabilityClamps _capClamps;

  /// Picker du final + post-final — recréé à chaque appel à [generate]
  /// après que [_capClamps] est posé. Consomme `_capClamps` pour le clamp
  /// terminal des holds throat/full.
  late FinalPicker _finalPicker;

  /// Pickers de position (hold / beg / from-to / simplex / etc.) —
  /// recréés à chaque appel à [generate] / [generatePunishment].
  late PositionPickers _positionPickers;

  /// Dispatch difficulté → step (cœur du main loop). Recréé à chaque
  /// appel à [generate] / [generatePunishment] après que `_facade` et
  /// `_positionPickers` sont posés. Cf. `difficulty_dispatch.dart`.
  late DifficultyDispatch _dispatch;

  /// Helpers de construction de drafts spécialisés (breath recovery,
  /// fake breath, swallow order, post-wave breath). Recréé à chaque
  /// `_initScratchpad`. Cf. `step_builders.dart`.
  late StepBuilders _stepBuilders;

  /// Helpers d'orchestration de la phase finish (pré-finisher,
  /// boosts, final, post-final, assemble). Recréé à chaque
  /// `_initScratchpad`. Cf. `finish_phase.dart`.
  late FinishPhase _finishPhase;

  /// Registry des règles par mode injecté au constructeur. Par défaut le
  /// `_rules` standard ; un test ou un module externe
  /// peut passer un registry alternatif (mocker une rule, ajouter un mode
  /// expérimental sans toucher au reste).
  ///
  /// Propagé à chaque sous-système qui consomme polymorphiquement les
  /// rules (`CapabilityClamps`, `FinalPicker`, `StaminaModel.delta`,
  /// `ModePicker.continuityMultiplier`, `HumiliationGates.*`,
  /// `_DifficultyDispatch._mapDifficultyToStep`).
  final Map<SessionMode, ModeRules> _rules;

  CareerSessionGenerator({
    int? seed,
    Map<SessionMode, ModeRules>? rules,
  })  : _rng = seed != null ? Random(seed) : Random(),
        _movesRng = seed != null ? Random(seed ^ 0x7e9e) : Random(),
        _rules = rules ?? defaultModeRulesRegistry;

  // ─── Rôles sémantiques (cf. phase B du plan de refacto) ──────────────────

  /// Résout un [ModeSemanticRole] vers le `SessionMode` du registre qui le
  /// déclare. Permet à l'orchestration d'invoquer « le mode qui joue le
  /// rôle X » au lieu d'un literal hardcodé.
  ///
  /// Convention : chaque rôle doit être déclaré par **au plus un** mode du
  /// registre. Si plusieurs modes le déclarent, on retient le premier dans
  /// l'ordre d'itération du registry (déterministe car `defaultModeRulesRegistry`
  /// est une const map ordonnée — rhythm → lick → hold → biffle → beg →
  /// hand → breath → freestyle → suckle). Si aucun ne le déclare, throws
  /// `StateError` — un rôle non-résolvable signale un mapping cassé entre
  /// l'orchestration et le registry.
  ///
  /// Premiers call sites migrés (cf. plan de refacto) :
  /// - B.PR2 — `_pickBurstMode` (burstHumiliating / burstNeutral /
  ///   burstFallback).
  /// - B.PR3 — `_emitFinalStep` (holdPosition via staticHeld).
  /// - B.PR4 — sas breath (breath).
  /// L'invariant « un rôle → exactement un mode » est validé par
  /// `test/mode_semantic_role_test.dart`.
  SessionMode _resolveModeForRole(ModeSemanticRole role) {
    for (final entry in _rules.entries) {
      if (entry.value.roles.contains(role)) return entry.key;
    }
    throw StateError(
      'ModeSemanticRole.$role : aucun mode du registry ne le déclare',
    );
  }

  // ─── Profil de capacités — 2ᵉ enveloppe de difficulté ────────────────────

  /// Sélectionne l'axe de surcharge pour la séance via
  /// `CapabilityClamps.pickOverloadAxis`. Retourne `(axis, factor)`
  /// (jamais null) — au caller (`generate` / `generatePunishment`) de
  /// l'injecter dans `SessionConfig`. Émet un debugPrint si un axe est
  /// effectivement surchargé.
  ({CapabilityAxis? axis, double factor}) _pickOverload({
    required CapabilityProfile? profile,
    required Map<CapabilityAxis, double> ceilings,
  }) {
    final pick = CapabilityClamps.pickOverloadAxis(
      profile: profile,
      ceilings: ceilings,
      rng: _rng,
    );
    if (kDebugMode && pick.axis != null) {
      final sr = profile?.stateOf(pick.axis!).successRate ?? 0.0;
      debugPrint('[career-gen] overload axis=${pick.axis!.storageKey} '
          'factor=${pick.factor.toStringAsFixed(3)} '
          'sr=${sr.toStringAsFixed(2)}');
    }
    return (axis: pick.axis, factor: pick.factor);
  }

  /// Adaptateur d'instance pour `CapabilityClamps.clampToCapability` —
  /// applique la 2ᵉ enveloppe (profondeur / BPM / durée) ET les bornes
  /// utilisateur Custom en cascade.
  StepDraft _clampToCapability(StepDraft d) => _capClamps.clampToCapability(d);

  /// (Re)pose le scratchpad d'instance partagé par `generate()` et
  /// `generatePunishment()` : `_state`, `_capClamps`, `_rhythmChain`,
  /// `_finalPicker`, `_positionPickers`, `_facade`, `_dispatch`. Doit
  /// être appelé **après** que `_config` est posé — chaque sous-système
  /// le consomme.
  ///
  /// [clearPatternBuffer] : `true` pour `generate()` (séance neuve,
  /// pattern buffer à vider) ; `false` pour `generatePunishment()` (pas
  /// de tirage rythmé dans la palette, le buffer n'est pas consulté).
  void _initScratchpad({
    required Set<UnlockKey> unlockedKeys,
    required bool clearPatternBuffer,
  }) {
    _state = SessionRuntimeState.fresh(rng: _rng);
    _state.unlockedKeys = unlockedKeys;
    if (clearPatternBuffer) _patternBuffer.clear();
    // 2ᵉ enveloppe immuable construite après le choix de l'axe de
    // surcharge — recréée à chaque séance pour intégrer
    // profile / ceilings / overload / bornes-Custom courants. Consommée
    // via les adaptateurs `_clampToCapability` / `_capabilityCapFor` /
    // `_overloadFactorFor`. En punition, `_config.bpmRange` et
    // `_config.holdDurationRange` sont null (pas de bornes Custom), le
    // clamps tombe gracieusement.
    _capClamps = CapabilityClamps(
      config: _config,
      bpmRange: _config.bpmRange,
      holdRange: _config.holdDurationRange,
      rules: _rules,
    );
    // Compteur à 0 naturellement après `_capClamps` dont on lit le
    // facteur de surcharge `motion_streak`. Plus de `reset()` explicite
    // — la composition rend l'invariant mécanique.
    _rhythmChain = RhythmChainTracker(
      motionStreakComfort:
          _config.capProfile?.comfortOf(CapabilityAxis.rhythmMotionStreak),
      motionStreakOverloadFactor:
          _capClamps.overloadFactorFor(CapabilityAxis.rhythmMotionStreak),
    );
    _finalPicker = FinalPicker(
      config: _config,
      unlockedKeys: _state.unlockedKeys,
      rng: _rng,
      capClamps: _capClamps,
      rules: _rules,
    );
    _positionPickers = PositionPickers(
      config: _config,
      unlockedKeys: _state.unlockedKeys,
      rng: _rng,
      rules: _rules,
    );
    _facade = GenFacade(
      config: _config,
      state: _state,
      rng: _rng,
      rhythmChain: _rhythmChain,
      positionPickers: _positionPickers,
    );
    _dispatch = DifficultyDispatch(
      config: _config,
      state: _state,
      rng: _rng,
      rules: _rules,
      rhythmChain: _rhythmChain,
      facade: _facade,
      positionPickers: _positionPickers,
    );
    _stepBuilders = StepBuilders(
      config: _config,
      state: _state,
      rng: _rng,
      rules: _rules,
      facade: _facade,
      positionPickers: _positionPickers,
      enforceHumiliationRequired: _enforceHumiliationRequired,
      clampToCapability: _clampToCapability,
      isUnlocked: _isUnlocked,
    );
    _finishPhase = FinishPhase(
      config: _config,
      state: _state,
      rng: _rng,
      rules: _rules,
      finalPicker: _finalPicker,
      positionPickers: _positionPickers,
      emitStep: _emitStep,
      pickPhraseForDraft: _pickPhraseForDraft,
      clampToCapability: _clampToCapability,
      enforceHumiliationRequired: _enforceHumiliationRequired,
      trackPushedStep: _trackPushedStep,
      advanceSalivaSim: _advanceSalivaSim,
    );
  }

  CareerGenerationResult generate({
    required int level,
    required PhraseBank bank,
    int? durationSeconds,
    SessionLengthChoice? lengthChoice,

    /// Sessions complétées par la joueuse — pilote (Phase 19.6) les
    /// paramètres `maxDifficultyCap` / `regenEndMultiplier` /
    /// `boostsCount`. Quand renseigné ET que `lengthChoice` est aussi
    /// fourni, le resolver bascule sur `resolveForCareer` ; sinon
    /// l'ancien mapping `level → cfg` reste utilisé (Custom + debug).
    int? sessionsCompleted,
    bool includeHand = true,
    int encoreChainIndex = 0,
    String? openingPhrase,
    bool quickie = false,
    SpecializationAllocation? specialization,
    bool intense = false,

    /// Mode « Utilise-moi » (remplace Supplier en carrière) : escalade
    /// non-stop. Corps `{rhythm, hold}` en throat/full, aucun repos, final
    /// `hold full`. Cumulé avec `intense`. Cf. `SessionConfig.useMe`.
    bool useMe = false,
    double obedience = 100.0,
    double humiliationCareer = 0.0,
    double humiliationSession = 0.0,
    Set<UnlockKey> unlockedKeys = const {},
    Map<SessionMode, double> coachModeWeights = const {},
    String? sessionName,
    String? sessionNameQuickie,

    /// Profil anatomique de la joueuse. Default = tout disponible
    /// (rétrocompat carrière / tests). Quand `hasBalls = false`, aucun
    /// step sur `Position.balls` n'est généré (filtre `_isUnlocked`
    /// précoce, indépendant du gating milestone).
    AnatomyProfile anatomy = AnatomyProfile.defaults,

    /// Plan d'insertion des milestones pédagogiques. `MilestonePlan.none`
    /// = séance standard sans milestone (cas Custom / scénarios /
    /// surprise / Supplier / encore).
    MilestonePlan milestones = MilestonePlan.none,

    /// `durationSeconds` s'arrête au début de la phase de fin, qui s'y ajoute.
    bool durationExcludesFinish = false,

    /// 2ᵉ enveloppe de difficulté (profil de capacités + plafonds figés
    /// par fail). `CapabilityInputs.none` = aucun gating capacité.
    /// `overloadAxis` est ignoré ici (`generate()` pioche son axe via
    /// `_pickOverload`) — seul `generatePunishment` le consomme.
    CapabilityInputs capability = CapabilityInputs.none,

    /// Surcharges propres au mode Custom (intensité plancher, plafond
    /// profondeur, bornes BPM / hold, `noStats`). `CustomOverrides.none`
    /// = comportement carrière standard, aucune surcharge.
    CustomOverrides custom = CustomOverrides.none,

    /// Défi intra-séance à insérer (Phase 1). `ChallengeInputs.none` =
    /// pas d'insertion (toggle off, hors carrière, ou aucun axe candidat).
    /// Quand un défi est passé, un step breath de countdown + un step défi
    /// sont insérés vers 60 % du temps planifié (cf. spec § 4.3).
    ChallengeInputs challenge = ChallengeInputs.none,

    /// Active les postures imposées, changements de position et breaks
    /// scénarisés (préférence utilisateur `pref.scripted_breaks`). `false` =
    /// posture `free`, aucun changement ni break.
    bool scriptedBreaks = false,

    /// Pauses et changements de position d'une séance en cours que cette suite
    /// régénérée rejoue, en temps relatif à son début. Non vide, il remplace
    /// le planificateur de [scriptedBreaks] : mêmes durées, mêmes poses.
    PostureScript carry = PostureScript.none,
  }) {
    _bank = bank;
    _holdMovesAnnounced = false;
    // Invariants `milestones` : on ne peut pas les déplacer dans le
    // constructeur de `MilestonePlan` car `.placement` n'est pas
    // const-eval-friendly (ce qui casserait `static const MilestonePlan.none`,
    // lui-même utilisé comme valeur par défaut de ce param).
    assert(
      milestones.finalMilestone == null ||
          milestones.finalMilestone!.placement ==
              MilestonePlacement.finalApotheose,
      'finalMilestone doit avoir placement=finalApotheose',
    );
    assert(
      milestones.bodies.every((m) => m.placement == MilestonePlacement.body),
      'milestones.bodies doivent avoir placement=body',
    );
    assert(
      milestones.bodies.length <= 2,
      'milestones.bodies : au plus 2 milestones body par séance pour l\'instant',
    );
    // Phase 19.6 : si on a sessionsCompleted + lengthChoice (= cas
    // carrière), on dérive la config depuis ces signaux. Sinon (Custom,
    // debug, surprise router) on reste sur l'ancien mapping `level`.
    final cfg = (sessionsCompleted != null && lengthChoice != null)
        ? CareerDifficultyResolver.resolveForCareer(
            sessionsCompleted: sessionsCompleted,
            lengthChoice: lengthChoice,
          )
        : CareerDifficultyResolver.resolve(level);
    final overload = _pickOverload(
      profile: capability.profile,
      ceilings: capability.sessionCeilings,
    );
    _config = SessionConfig(
      level: level,
      includeHand: includeHand,
      // Phase 19.7 : profondeur max dérivée du profil
      // (`rhythm.depth_max.comfort` arrondi, plancher `head`). Custom
      // garde son override explicite. Profil absent (test, surprise) →
      // fallback full ouvert via `defaultMaxDepthIndex`.
      // « Utilise-moi » force full ouvert : le plancher throat (cf.
      // `PositionPickers`) exige un ceiling ≥ throat, et le fantasme est
      // « que du profond ». Le clamp capability de profondeur reste géré
      // en aval (bypass BPM/profondeur = escalade, PR2).
      maxDepthIndex: useMe
          ? Position.full.index
          : (custom.maxDepthIndex ??
              CareerLevelGates.maxDepthIndexForProfile(capability.profile)),
      spec: specialization ?? SpecializationAllocation.empty(),
      anatomy: anatomy,
      coachModeWeights: coachModeWeights,
      bpmRange: custom.normalizedBpmRange,
      holdDurationRange: custom.normalizedHoldDurationRange,
      customAnchor: custom.anchor,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedience,
      capProfile: capability.profile,
      capCeilings: capability.sessionCeilings,
      overloadAxis: overload.axis,
      overloadFactor: overload.factor,
      lengthChoice: lengthChoice,
      intense: intense,
      encoreChainIndex: encoreChainIndex,
      scriptedBreaks: scriptedBreaks,
      useMe: useMe,
    );
    _initScratchpad(unlockedKeys: unlockedKeys, clearPatternBuffer: true);
    _initialPose = _pickInitialPose(unlockedKeys);
    // Mode "Session bâclée" : 6 min par défaut, intense tout du long. Floor
    // d'intensité appliqué au tirage de difficulté + on saute l'intro douce
    // et la pré-finition. Une durée explicite reste prioritaire (cas de la
    // session surprise qui demande 60-240s avec dramaturgie quickie).
    //
    // Mode "intense" : régénération post-Supplier. On garde la durée
    // demandée mais on supprime le soft intro et on applique un plancher
    // de difficulté solide pour que la suite ressente vraiment le level up.
    // Résolution de la durée effective, par priorité décroissante :
    // 1. `durationSeconds` explicite (debug, scénario surprise, Custom)
    // 2. `lengthChoice` (Phase 19.3 : nouveau sélecteur UX, encore optionnel)
    // 3. `quickie` (alias `bachee` historique, fallback à 6 min)
    // 4. Dérivé du niveau (`cfg.durationSeconds`, retiré en Phase 19.6)
    final effectiveDuration = durationSeconds ??
        lengthChoice?.durationSeconds ??
        (quickie ? 6 * 60 : cfg.durationSeconds);
    // Mode intense (Supplier ou Encore) : plancher solide qui scale par
    // cran d'encore (+0.05/cran, plafond 0.75). Le cran 0 d'un intense
    // démarre à 0.65 (Supplier ou 1er Encore) ; cran 1 = 0.70 ; cran 2+ =
    // 0.75. Custom et quickie gardent leurs valeurs propres.
    final intenseBaseFloor =
        (0.65 + 0.05 * max(0, encoreChainIndex)).clamp(0.65, 0.75);
    final intensityFloor = custom.intensityFloor ??
        (quickie ? 0.65 : (intense ? intenseBaseFloor : 0.0));
    // Nombre de boosts en phase finish : table par niveau + bonus encore
    // (chaîne encore = +2 boosts par cran, sans plafond explicite côté
    // générateur). Le caller borne le nombre d'encores enchaînés via le
    // gating `_canEncore`.
    final boostsCount = cfg.boostsCount + max(0, encoreChainIndex) * 2;
    // Pré-calculés ici (et non plus juste avant la pré-finition) pour
    // pouvoir construire [GenerationContext] en une seule fois après les locaux
    // dérivés. Aucune dépendance sur l'opening step / la boucle main —
    // tout vient de `level`, `quickie`, `intense`, `milestones.finalMilestone`.
    final isLowLevel = CareerLevelGates.isLowLevelIntro(
      level: level,
      quickie: quickie,
      intense: intense,
    );
    final finalMilestone = milestones.finalMilestone;
    final useFinalMilestone = finalMilestone != null;
    final finalBudget = useFinalMilestone
        ? finalMilestone.durationSeconds
        : _finisherBudgetSeconds;
    // Base de la fenêtre de génération : `ctx.genUntil` y ajoute ensuite les
    // fenêtres de défi réservées, qui ne sont pas du contenu de séance.
    final genUntilBase = durationExcludesFinish
        ? effectiveDuration
        : effectiveDuration -
            finalBudget -
            (isLowLevel && !useFinalMilestone ? _preFinisherBudgetSeconds : 0);

    // `_state.salivaSim` et `_state.salivaSimSecond` sont posés par
    // `SessionRuntimeState.fresh()` plus haut.
    final steps = <SessionStep>[];
    // Le profil est indexé sur la timeline générée, qui inclut les fenêtres
    // réservées, défis et pauses (cf. `GenerationContext.reservedWindowSeconds`) :
    // dimensionner sur `effectiveDuration` seul le laisserait tronqué sur
    // toute la fin d'une séance à défis ou à pauses, et le contrôleur y
    // lirait une endurance figée.
    final maxChallengeReserve = challenge.challenges.fold<int>(
      0,
      (sum, ch) =>
          sum +
          kChallengeBreathDurationSeconds +
          _estimatedChallengeDuration(ch),
    );
    final carrying = !carry.isEmpty;
    final maxPauseReserve = carrying
        ? carry.pauseSeconds
        : _config.scriptedBreaks
            ? (genUntilBase ~/ _breakIntervalLowEnduranceSeconds + 1) *
                _breakMaxDurationSeconds
            : 0;
    final profile = List<double>.filled(
        effectiveDuration + maxChallengeReserve + maxPauseReserve + 60,
        StaminaModel.cap);

    // Ctx partagé par tous les helpers de phase : DTO des paramètres
    // figés + curseur courant (`time`, `stamina`, `progress` getter)
    // muté par chaque step émis. Les `_emit*` / `_pushMilestoneSequence`
    // / scheduler.tryInsertAt mute en place — plus de threading
    // `(time, stamina)` en cascade. Cf. D.PR7-2.
    final ctx = GenerationContext(
      steps: steps,
      profile: profile,
      encoreChainIndex: encoreChainIndex,
      effectiveDuration: effectiveDuration,
      boostsCount: boostsCount,
      genUntil: genUntilBase,
      intensityFloor: intensityFloor,
      quickie: quickie,
      noStats: custom.noStats,
      cfg: cfg,
      bank: bank,
      sessionName: sessionName,
      sessionNameQuickie: sessionNameQuickie,
      milestoneTextResolver: milestones.textResolver,
      insertedBodies: milestones.bodies,
    );

    // Insertion différée des milestones d'apprentissage. Pour permettre
    // une chauffe avant de tomber sur la séquence pédagogique, chaque
    // milestone vise une position de séance (par défaut `insertAtMinSeconds`
    // = 60s, `insertAtMaxSeconds` = 0.4 × durée pour la 1ʳᵉ ; 0.75 × durée
    // pour la 2ᵉ). L'insertion se fait dans la boucle main dès que `time`
    // atteint la target, ou en urgence dès que `time >= maxInsert`.
    //
    // Cas spécial `insertAtMinSeconds <= 0` : la 1ʳᵉ milestone EST l'intro,
    // on remplace le first step classique. Compatible avec une seule body
    // uniquement (deux milestones à t=0, ça n'a pas de sens).
    //
    // Pour les sessions longues (cf. career_screen.dart), on insère 2 body
    // milestones : la 1ʳᵉ vers 30 % de la durée, la 2ᵉ vers 65 %, avec un
    // buffer de 60 s minimum entre la fin de la 1ʳᵉ et le début de la 2ᵉ
    // — sans quoi on ferme la 2ᵉ (fallback à 1 body, comportement actuel).
    final milestoneScheduler = MilestoneScheduler.fromBodies(
      state: _state,
      pushMilestoneSequence: _pushMilestoneSequence,
      bodies: milestones.bodies,
      effectiveDuration: effectiveDuration,
    );

    // Step #0 obligatoirement non text-only à time=0 (sinon _lastConfigStep
    // reste null côté controller, casse la restauration post-fail). Une
    // phrase soft d'amorce y est attachée pour ne pas démarrer la séance
    // dans le silence. En mode bâclée, intro raccourcie pour aller au but.
    //
    // Si la milestone remplace l'intro, on l'insère ici à t=0 et c'est
    // son premier step qui tient le rôle de step #0 non text-only.
    if (milestoneScheduler.replacesIntro) {
      milestoneScheduler.insertIntroReplacement(ctx);
    } else {
      // useMe : pas de clamp capacité sur l'amorce (le `to=full` de
      // l'intro profonde doit tenir, bypass assumé de l'enveloppe).
      final firstRaw =
          _stepBuilders.firstStep(quickie: quickie, intense: intense);
      final first = _config.useMe ? firstRaw : _clampToCapability(firstRaw);
      // Phase 4 — coach audible : si un axe est surchargé cette séance et qu'on
      // est sur un démarrage de séance normale (pas Supplier/encore = pas
      // d'`openingPhrase` imposée, pas bâclée), une chance ∝ niveau de poser une
      // phrase « attempt » (« aujourd'hui on bat ton record de gorge ») à la
      // place de l'ouverture générique. Coach sans `progressPhrases` pour cet
      // axe → `null` → on retombe sur l'ouverture habituelle (silence par défaut).
      String? attemptPhrase;
      if (_config.overloadAxis != null &&
          openingPhrase == null &&
          !quickie &&
          _rng.nextDouble() <
              CapabilityRegulator.progressPhraseChanceForLevel(level)) {
        final raw = bank.pickProgressPhrase(
            _config.overloadAxis!.storageKey, 'attempt', _rng);
        if (raw != null && raw.isNotEmpty) attemptPhrase = raw;
      }
      final firstText = attemptPhrase ??
          openingPhrase ??
          _pickPhraseForDraft(bank, first, 'soft');
      steps.add(_draftToStep(first, time: 0, text: firstText));
      _state.recordLastAction(first, firstText);
      _state.lastBpm = first.bpm ?? _state.lastBpm;
      _trackPushedStep(first.mode, first.to,
          from: first.from, bpm: first.bpm, duration: first.duration);
      final staminaBefore = ctx.stamina;
      ctx.stamina =
          StaminaModel.apply(ctx.stamina, first, 0.0, cfg, rules: _rules);
      StaminaModel.fillProfile(profile, 0, first.duration ?? 1, ctx.stamina,
          valueStart: staminaBefore);
      _advanceSalivaSim(first);
      ctx.time += first.duration ?? 1;
    }

    // Pour les bas niveaux on réserve un créneau supplémentaire avant le
    // finisher pour insérer une légère accélération de fin (cf. plus bas).
    // Modes bâclée / intense : pas de pré-finition, on enchaîne directement
    // — la régen post-Supplier doit déjà être à fond, pas besoin de la
    // pré-accélérer.
    //
    // `isLowLevel`, `useFinalMilestone`, `finalBudget`, `genUntil` désormais
    // pré-calculés en tête de [generate] (cf. construction de `ctx` plus haut).

    // Défis intra-séance (Phase 1 + 19.5.b multi-défi) — insertion d'un
    // step breath countdown + step défi par défi, à des trigger times
    // distribués sur la fenêtre de génération (cf. spec § 4.3). 1 défi =
    // ~60 % du temps planifié (legacy) ; 2+ défis = répartis. Tous les défis
    // tirés sont insérés : leur enveloppe étend la fenêtre de génération au
    // lieu de la consommer.
    final challengeQueue = List<Challenge>.from(challenge.challenges);
    final plannedTriggerTimes = _computeChallengeTriggerTimes(
      count: challengeQueue.length,
      genUntil: ctx.genUntil,
    );
    final challengeTriggerTimes = <int>[];
    // Défis réellement insérés. Les deux listes doivent rester indexables
    // par la même position — le contrôleur lit `challengeTriggerTimes[i]`
    // pour `challenges[i]` — donc on livre ce qu'on a inséré, pas un
    // découpage du curseur de file.
    final insertedChallenges = <Challenge>[];
    var nextChallengeIndex = 0;

    // `currentPose` suit la posture que la joueuse tient réellement, milestone
    // posture comprise : un changement n'impose jamais la pose en cours.
    final breakInterval = _config.scriptedBreaks ? _breakIntervalSeconds() : 0;
    final breakBusyWindows = <(int, int)>[
      for (var i = 0; i < plannedTriggerTimes.length; i++)
        (
          plannedTriggerTimes[i],
          plannedTriggerTimes[i] +
              kChallengeBreathDurationSeconds +
              _estimatedChallengeDuration(challengeQueue[i]),
        ),
    ];
    var pauseSecondsPlaced = 0;
    var previousBreakEnd = 0;
    int? breakTriggerTime(int index) {
      if (carrying) {
        return index < carry.breaks.length ? carry.breaks[index].time : null;
      }
      return _breakTriggerTime(
        previousEnd: previousBreakEnd,
        intervalSeconds: breakInterval,
        effortEnd: genUntilBase,
        pauseSeconds: pauseSecondsPlaced,
        genUntil: ctx.genUntil,
        challengeWindows: breakBusyWindows,
      );
    }

    final sessionBreaks = <ScriptedBreak>[];
    final postureChanges = <PostureChange>[];
    var nextBreakIndex = 0;
    var nextBreakAt = breakTriggerTime(0);
    var currentPose =
        postureTaughtByMilestone(milestoneScheduler.lastInserted?.id) ??
            _initialPose;
    var nextCarriedChange = 0;
    int? nextPostureChangeAt = _config.scriptedBreaks && !carrying
        ? _postureFirstChangeMinSeconds +
            _rng.nextInt(_postureFirstChangeMaxSeconds -
                _postureFirstChangeMinSeconds +
                1)
        : null;

    while (ctx.time < ctx.genUntil) {
      // Phase 1 — Insertion milestone : on traite les pending dans
      // l'ordre, dès que `time` atteint la target (`>= targetTime`),
      // OU dès qu'on dépasse la borne max (insertion en urgence pour
      // ne pas la louper). Le cas time < target continue à empiler des
      // steps de chauffe normalement.
      if (milestoneScheduler.tryInsertAt(ctx)) {
        final taught =
            postureTaughtByMilestone(milestoneScheduler.lastInserted?.id);
        if (taught != null && _config.scriptedBreaks) {
          currentPose = taught;
          nextPostureChangeAt = ctx.time + _pickPostureChangeInterval();
        }
        if (ctx.time >= ctx.genUntil) break;
        continue;
      }
      // Phase 1.5 — Pause scénarisée : trou d'effort de `durationSeconds`,
      // aucun step émis, le runtime gèle le moteur sur la fenêtre.
      if (nextBreakAt != null && ctx.time >= nextBreakAt) {
        final carried = carrying ? carry.breaks[nextBreakIndex] : null;
        final dur = carried?.durationSeconds ?? _pickBreakDuration();
        final nextTrigger =
            carried == null && nextChallengeIndex < challengeQueue.length
                ? plannedTriggerTimes[nextChallengeIndex]
                : null;
        if (nextTrigger != null &&
            nextTrigger > ctx.time &&
            nextTrigger < ctx.time + dur + kChallengeBreathDurationSeconds) {
          nextBreakAt = breakBusyWindows[nextChallengeIndex].$2 +
              _breakChallengeGapSeconds;
          continue;
        }
        if (ctx.genUntil - ctx.time >= dur) {
          ctx.reservedWindowSeconds += dur;
          final end = ctx.time + dur;
          final changeDue = carried == null &&
              nextPostureChangeAt != null &&
              nextPostureChangeAt <= end + _postureMergeWindowSeconds;
          final newPose = carried != null
              ? carried.newPose
              : (changeDue ? _pickNextPose(unlockedKeys, currentPose) : null);
          if (carried != null && newPose != null) currentPose = newPose;
          sessionBreaks.add(ScriptedBreak(
            time: ctx.time,
            durationSeconds: dur,
            newPose: newPose,
            orders: carried?.orders ?? const [],
          ));
          if (changeDue) {
            if (newPose != null) currentPose = newPose;
            nextPostureChangeAt =
                newPose == null ? null : end + _pickPostureChangeInterval();
          }
          ctx.time = end;
          pauseSecondsPlaced += dur;
          previousBreakEnd = nextBreakAt + dur;
          breakBusyWindows
              .add((end - dur, end - dur + _breakMaxDurationSeconds));
          nextBreakAt = breakTriggerTime(++nextBreakIndex);
          continue;
        }
        // Pas la place avant la phase finish → on saute ce break (sinon le
        // test resterait vrai à chaque itération et bloquerait la boucle).
        previousBreakEnd = nextBreakAt;
        nextBreakAt = breakTriggerTime(++nextBreakIndex);
      }
      // Phase 1.6 — Changement de position seul, sans avancer le temps : le
      // bloc émis ensuite démarre à `ctx.time` et relance le bip après la
      // validation. Cède le pas à une pause proche et à un défi dû.
      final postureDue = carrying
          ? (nextCarriedChange < carry.changes.length
              ? carry.changes[nextCarriedChange].time
              : null)
          : nextPostureChangeAt;
      if (postureDue != null &&
          ctx.time >= postureDue &&
          !(nextBreakAt != null &&
              nextBreakAt - ctx.time <= _postureMergeWindowSeconds) &&
          !(nextChallengeIndex < challengeQueue.length &&
              ctx.time >= plannedTriggerTimes[nextChallengeIndex])) {
        final pose = carrying
            ? carry.changes[nextCarriedChange++].pose
            : _pickNextPose(unlockedKeys, currentPose);
        if (pose != null) {
          postureChanges.add(PostureChange(time: ctx.time, pose: pose));
          currentPose = pose;
          if (!carrying) {
            nextPostureChangeAt = ctx.time + _pickPostureChangeInterval();
          }
        } else {
          nextPostureChangeAt = null;
        }
      }
      // Phase 2 — Mini-vague (+ breath long post-vague) : 2-3 steps à
      // BPM montant qui cassent la diagonale d'intensité, suivis d'un
      // breath long de récup. Inséré toutes les ~4-5 min sur sessions
      // longues ≥ 12 min à partir du niveau 5.
      // « Utilise-moi » supprime tout repos scénarisé (mini-vague + breath
      // post-vague, ordre d'avaler) : la séance est non-stop.
      if (!_config.useMe && _tryEmitMiniWaveCycle(ctx)) continue;
      // Phase 3 — Ordre de déglutition forcé : beg libre court quand la
      // simulation salive sature.
      if (!_config.useMe && _tryEmitSwallowOrder(ctx)) continue;
      // Phase 3.5 — Défi(s) intra-séance (Phase B — streaming).
      // Pour chaque défi à insérer, on attend `ctx.time >= planned[i]`,
      // puis on émet **uniquement** le step trigger (breath de countdown).
      // Le step défi lui-même n'est plus pré-positionné : le
      // `ChallengeSegmentBuilder` (instancié par le SessionController à
      // l'entrée en phase `live`) émet ses segments à la volée en runtime.
      //
      // Côté générateur on **réserve** néanmoins une enveloppe temporelle
      // après le trigger pour ne pas chevaucher la phase finish ou les
      // blocs en aval — `_estimatedChallengeDuration(ch)` (conservative).
      // À l'exécution, `_excisChallengeFromSession` retire la fenêtre
      // effective (`breathDur + estimate`) et shift les steps suivants.
      //
      // Cette enveloppe est reportée sur `ctx.reservedWindowSeconds` :
      // elle décale d'autant la fin de la boucle main, donc elle n'est pas
      // prise sur le contenu de la séance. Sans ce report, la joueuse payait
      // deux fois — l'enveloppe rognait le contenu généré, puis l'excision
      // la retirait de la durée jouée.
      //
      // Aucun défi n'est écarté faute de place : puisque l'enveloppe est
      // reportée sur `genUntil`, insérer un défi ne coûte plus de contenu,
      // et un test de place mesurerait un budget que l'insertion étend
      // elle-même. Contrepartie assumée : la séance dure la durée choisie
      // **plus** le temps des défis — c'est ce que l'écran de sélection
      // annonce (`careerDurationPlusChallenges`).
      if (nextChallengeIndex < challengeQueue.length &&
          ctx.time >= plannedTriggerTimes[nextChallengeIndex]) {
        final nextChallenge = challengeQueue[nextChallengeIndex];
        const breathDur = kChallengeBreathDurationSeconds;
        final reservedStepDur = _estimatedChallengeDuration(nextChallenge);
        // Step trigger : breath sans texte. La phrase `attempt` est
        // dite et affichée par le `SessionController._updateChallengePhase`
        // (banner + TTS) à l'entrée en phase `breath`.
        challengeTriggerTimes.add(ctx.time);
        insertedChallenges.add(nextChallenge);
        steps.add(SessionStep(
          time: ctx.time,
          mode: SessionMode.breath,
          duration: breathDur,
        ));
        ctx.time += breathDur;
        // Pas de step défi matérialisé ici — on réserve juste l'enveloppe
        // pour la planification aval.
        ctx.time += reservedStepDur;
        ctx.reservedWindowSeconds += breathDur + reservedStepDur;
        nextChallengeIndex++;
        continue;
      }
      // Phase 4 — Main step : tirage de difficulté → mode → cascade de
      // diversification (BPM / amplitude / capacités) → sas breath
      // conditionnel → diversification en sous-segments → fake breath
      // optionnel → chain action attachée. Toujours émet.
      _emitMainStepCycle(ctx);
    }
    // Si la boucle main s'est terminée sans avoir inséré toutes les
    // milestones (durée trop courte pour atteindre la fenêtre, ou
    // `genUntil` faible après le first step), on force l'insertion ici
    // pour qu'elles soient jouées avant le finisher. Cas rare mais on ne
    // veut pas perdre une milestone silencieusement.
    milestoneScheduler.insertAllRemaining(ctx);

    // À partir d'ici on entre dans la fenêtre **finish** (pré-finisher +
    // boosts + final + son d'orgasme). Les commentaires aléatoires sont
    // coupés sur cette fenêtre par le contrôleur, pour ne pas qu'une
    // phrase random vienne se chevaucher avec la dramaturgie scriptée
    // (boost « continue je viens », chime, annonce milestone, etc.).
    final silentFinishStartTime = ctx.time;

    // Cas milestone-final : la séquence imposée remplace l'ensemble
    // pré-finisher + boosts + step finisher. Pas d'amorce générée — la
    // milestone porte sa propre dramaturgie d'apothéose. On termine la
    // session juste après la séquence (+ congrats text-only) pour laisser
    // `_finish` enchaîner sur la phrase finale + finale_chime.
    if (useFinalMilestone) {
      final finalMilestoneStartTime = ctx.time;
      _pushMilestoneSequence(ctx, milestone: finalMilestone);

      // Catégorise le final pour piocher le bon `finale_chime` côté
      // BeepEngine. Basé sur le dernier step de config de la séquence
      // (= l'action sur laquelle la coach jouit). Si `lastWhere` retombe
      // sur un step text-only via `orElse` (cas dégénéré d'une milestone
      // purement vocale), `mode == null` → chime neutre `medium` —
      // équivalent à l'ancien fallback `SessionMode.rhythm` dont la
      // `finalCategory` était `medium` par défaut.
      final lastConfigStep = finalMilestone.sequence.lastWhere(
          (s) => !s.isTextOnly,
          orElse: () => finalMilestone.sequence.last);
      final FinalCategory finalCategory;
      if (lastConfigStep.mode != null) {
        final lastDraft = _stepToDraft(lastConfigStep);
        finalCategory = _rules[lastDraft.mode]!.finalCategory(lastDraft);
      } else {
        finalCategory = FinalCategory.medium;
      }

      // Marque l'instant où le dernier step de config de la milestone
      // démarre (= moment où le chime doit retentir). `time` (avant ce
      // bloc) a déjà été incrémenté de finalMilestone.durationSeconds, on
      // recule donc à `finalMilestoneStartTime + lastConfigStep.time` pour
      // pointer le bon instant absolu.
      final finalStepStartTime = finalMilestoneStartTime + lastConfigStep.time;

      steps.add(SessionStep(
        time: ctx.time,
        text: bank.pickCongrats(_rng),
      ));

      return _assembleResult(
        ctx,
        milestoneStartTime: milestoneScheduler.bodyStartTime,
        milestoneDurationSeconds: milestoneScheduler.bodyDurationSeconds,
        secondMilestoneStartTime: milestoneScheduler.secondBodyStartTime,
        secondMilestoneDurationSeconds:
            milestoneScheduler.secondBodyDurationSeconds,
        finalCategory: finalCategory,
        silentFinishStartTime: silentFinishStartTime,
        finalStepStartTime: finalStepStartTime,
        finalMilestoneId: finalMilestone.id,
        finalMilestoneStartTime: finalMilestoneStartTime,
        finalMilestoneDurationSeconds: finalMilestone.durationSeconds,
        challenges: insertedChallenges,
        challengeTriggerTimes: challengeTriggerTimes,
        breaks: sessionBreaks,
        postureChanges: postureChanges,
      );
    }

    // Position cible du pré-finisher : profondeur « normale » du niveau,
    // capée par `_config.maxDepthIndex`. Sert de transition vers le final.
    final preFinisherTarget = _positionPickers.pickFinisherPosition();

    // Pré-finisher : pour les bas niveaux, courte accélération (rythme
    // un peu plus rapide que le plafond habituel du niveau) qui débouche
    // sur le final, dans une position d'amorce.
    // Custom : si le mode qui porte le rôle `preFinisherCore` est exclu,
    // on skip le pré-finisher (les boosts substitueront le sprint via
    // leur propre fallback de mode). Symétrie avec le guard de
    // `_shouldEmitMiniWave`.
    final preFinisherMode =
        _resolveModeForRole(ModeSemanticRole.preFinisherCore);
    if (isLowLevel && !_config.isModeForbidden(preFinisherMode)) {
      _finishPhase.emitPreFinisher(ctx, preFinisherTarget: preFinisherTarget);
    }

    // Choix du template de finish : `hand_burst` (non humiliant, pure
    // intensité) ou `rhythm_burst` (humiliant). Voir B1 du plan.
    // - humiliation faible (<5) ET niveau ≤ 3 : 70% hand, 30% rhythm
    //   (rhythm sera de toute façon doux à ce niveau, autant pousser via hand)
    // - sinon : 75% rhythm, 25% hand (variété)
    // Custom : si hand est exclu, on force rhythm ; si rhythm est exclu, on
    // force hand ; si les deux sont exclus, on retombe sur un lick au tempo
    // burst (le BPM s'applique, l'humiliation se gate normalement) — moins
    // archétypal mais respecte le ban. L'éditeur Custom garantit qu'au
    // moins un mode bouche reste actif, donc lick est presque toujours dispo.
    //
    // Dose Custom rare/normal/frequent : quand les poids
    // hand/rhythm sont **strictement asymétriques** (cas Custom où la
    // joueuse a explicitement biaisé une dose), on bascule sur le ratio
    // brut des poids comme proba. Le pivot dramaturgique 25/75 vs 70/30
    // ne s'applique qu'en cas d'égalité (cas carrière ou Custom doses
    // toutes neutres). Avant fix #68, les doses ne servaient qu'à exclure
    // (poids 0) : hand=rare + rhythm=frequent en Extrême → 25 % de boosts
    // hand constants. Désormais : 0.4/(0.4+2.2) ≈ 15 %.
    final burstPick = _finishPhase.pickBurstMode();
    final useHandBurst = burstPick.useHandBurst;
    final burstMode = burstPick.burstMode;

    final lastBoostIndex = _finishPhase.emitBoosts(
      ctx,
      useHandBurst: useHandBurst,
      burstMode: burstMode,
    );

    // Final : action longue tenue qui clôture la séance. Distinct de la
    // phase « finish » (boosts) ; le final est l'apothéose contemplative.
    // Choisi parmi les candidats valides selon le score d'humiliation, le
    // plafond de profondeur du niveau, et la durée des holds profonds qui
    // scale avec le niveau et la chaîne d'encore.
    // Cap effectif au moment du final (=quasi fin de session, sessionCap
    // probablement saturé). Le générateur ne bénéficie pas des bumps
    // évènementiels (punition complétée etc.) — uniquement de la rampe
    // automatique — donc c'est volontairement conservateur.
    final finalResult = _finishPhase.emitFinalStep(
      ctx,
      lastBoostIndex: lastBoostIndex,
      burstMode: burstMode,
    );
    final finalCategory = finalResult.finalCategory;
    final finalMode = finalResult.finalMode;
    final finalStepStartTime = finalResult.finalStepStartTime;

    // « Utilise-moi » : pas d'aftercare doux post-orgasme — la séance
    // climaxe sur le hold full et s'arrête là.
    if (!_config.useMe) {
      _finishPhase.emitPostFinal(ctx,
          finalMode: finalMode, holdCeilingIdx: _milestoneHoldCeilingIdx());
    }

    return _assembleResult(
      ctx,
      milestoneStartTime: milestoneScheduler.bodyStartTime,
      milestoneDurationSeconds: milestoneScheduler.bodyDurationSeconds,
      secondMilestoneStartTime: milestoneScheduler.secondBodyStartTime,
      secondMilestoneDurationSeconds:
          milestoneScheduler.secondBodyDurationSeconds,
      finalCategory: finalCategory,
      silentFinishStartTime: silentFinishStartTime,
      finalStepStartTime: finalStepStartTime,
      challenges: insertedChallenges,
      challengeTriggerTimes: challengeTriggerTimes,
      breaks: sessionBreaks,
      postureChanges: postureChanges,
    );
  }

  /// Émet **un step complet** dans `ctx.steps` + met à jour le profil
  /// stamina + la sim salive + l'état runtime (`_state.lastX`,
  /// `_rhythmChain`, `_patternBuffer`) + avance le curseur `time`.
  /// Retourne `(time, stamina)` mis à jour.
  ///
  /// Bundle 6-7 opérations qui se répétaient à l'identique sur ~10 sites
  /// (mini-vague, breath conditionnel, partDraft, fake breath, chain,
  /// preFinisher, boost, finalStep, postFinal…). L'ordre interne diffère
  /// légèrement de certains call sites historiques — c'est volontaire et
  /// sûr : ces opérations sont **orthogonales** (chacune mute un store
  /// distinct, aucune ne lit ce qu'une autre écrit dans la même itération).
  ///
  /// Non utilisé pour 3 sites qui ont des sémantiques particulières :
  ///   * **Intro step** (`_firstStep`) — utilise `cfg` direct (sans ctx),
  ///     fallback `?? 1` sur la durée (défensif).
  ///   * **Swallow order** (`_tryEmitSwallowOrder`) — appelle
  ///     `_state.salivaSim.forceSwallow()` au lieu de `_advanceSalivaSim`
  ///     (l'ordre matérialise une obéissance → reset, pas une accumulation).
  ///   * **Séquence milestone** (`_pushMilestoneSequence`) — émet des
  ///     `SessionStep` raw (pas via `_draftToStep`), gère `overrideText`
  ///     i18n, conditionne le tracking au `mStep.isTextOnly`.
  ///
  /// Paramètres :
  ///   * [asTransit] : `false` → `_state.recordLastAction(draft, text)` ;
  ///     `true` → `_state.recordLastTransit(draft.mode, text)`. Cf. doc
  ///     `SessionRuntimeState` pour la sémantique (action = mode/text/
  ///     from/to ; transit = mode/text seulement, préserve `lastFrom/lastTo`).
  ///   * [updateLastBpm] : si `true`, `_state.lastBpm = draft.bpm ?? _state.lastBpm`
  ///     après l'émission. À mettre pour les sites où la diversification
  ///     BPM du **prochain action step** doit comparer contre celui-ci
  ///     (mini-vague, boost). Inutile pour les transit/parts qui préservent
  ///     le `lastBpm` de l'outer step.
  ///   * [intense] : cf. doc `_draftToStep`. Répercuté tel quel.
  void _emitStep(
    GenerationContext ctx, {
    required StepDraft draft,
    required String text,
    required double progress,
    required bool asTransit,
    bool updateLastBpm = false,
    bool intense = false,
  }) {
    ctx.steps
        .add(_draftToStep(draft, time: ctx.time, text: text, intense: intense));
    final staminaBefore = ctx.stamina;
    final newStamina = StaminaModel.apply(
      ctx.stamina,
      draft,
      progress,
      ctx.cfg,
      rules: _rules,
    );
    _advanceSalivaSim(draft);
    StaminaModel.fillProfile(
      ctx.profile,
      ctx.time,
      draft.duration!,
      newStamina,
      valueStart: staminaBefore,
    );
    if (asTransit) {
      _state.recordLastTransit(draft.mode, text);
    } else {
      _state.recordLastAction(draft, text);
    }
    if (updateLastBpm) {
      _state.lastBpm = draft.bpm ?? _state.lastBpm;
    }
    _trackPushedStep(
      draft.mode,
      draft.to,
      from: draft.from,
      bpm: draft.bpm,
      duration: draft.duration,
    );
    ctx.time += draft.duration!;
    ctx.stamina = newStamina;
  }

  /// Phase 2 du main loop : tentative d'émission d'une **mini-vague** +
  /// **breath long post-vague**. Renvoie `null` si les conditions ne
  /// sont pas réunies (cf. [_shouldEmitMiniWave]). Sinon émet les 2-3
  /// steps de la vague puis (si la place le permet) le breath dédié, et
  /// replanifie `_state.nextMiniWaveAt` à `time + 4-5 min`. Le caller
  /// `continue`-ra la boucle main.
  ///
  /// Mute `ctx` (steps / profile / time / stamina) et l'état `_state`.
  /// Retourne `true` quand une vague a été émise, `false` sinon (la
  /// boucle main continue son tirage normal).
  bool _tryEmitMiniWaveCycle(GenerationContext ctx) {
    if (!_shouldEmitMiniWave(
        ctx.time, ctx.effectiveDuration, ctx.stamina, ctx.genUntil)) {
      return false;
    }
    final progressForWave = ctx.progress;
    final humilCapForWave = _config.humilCapAt(ctx.time);
    final waveDrafts = _stepBuilders.buildMiniWave(humilCapForWave);
    for (final wd in waveDrafts) {
      final waveText = _pickPhraseForDraft(ctx.bank, wd, 'hard');
      _emitStep(
        ctx,
        draft: wd,
        text: waveText,
        progress: progressForWave,
        asTransit: false,
        updateLastBpm: true,
        intense: true,
      );
    }
    // Pause longue post-vague : breath dédié dimensionné pour viser
    // ~95 stamina, sortie volontaire du cap [4,12] du sas breath
    // standard — la vague est un mini-finish, on s'autorise une vraie
    // respiration scénarisée derrière pour repartir de plein. Borne
    // [12, 20] s : 12 = baseline minimale même si stamina déjà haute,
    // 20 = plafond pour ne pas casser le rythme dramaturgique de la
    // session. À niveau 9 milieu de séance (regen ≈ 1.6, ≈ 4.5/s),
    // 15-20 s rendent ~70-90 stamina.
    final postWaveProgress = ctx.progress;
    final postWaveBreath = _stepBuilders.buildPostWaveBreath(
        ctx.stamina, postWaveProgress, ctx.cfg, ctx.genUntil - ctx.time);
    if (postWaveBreath != null) {
      final breathText = _pickPhrase(
        ctx.bank,
        _resolveModeForRole(ModeSemanticRole.breath),
        'soft',
      );
      _emitStep(
        ctx,
        draft: postWaveBreath,
        text: breathText,
        progress: postWaveProgress,
        asTransit: true,
      );
    }
    // Replanification : 4-5 minutes après la fin de la vague émise.
    // La séance enchaîne ensuite sur du tirage classique — la stamina
    // restaurée par la pause longue permet d'enchaîner sereinement
    // jusqu'à la prochaine vague.
    _state.nextMiniWaveAt = ctx.time + 240 + _rng.nextInt(61);
    return true;
  }

  /// Phase 3 du main loop : tentative d'émission d'un **ordre de
  /// déglutition forcé** (beg libre court « avale tout ») quand la
  /// simulation salive sature. Renvoie `null` si les conditions ne sont
  /// pas réunies (cf. [_maybeBuildSwallowOrder]).
  ///
  /// La sim salive retombe à 0 (`forceSwallow`) pour mimer l'obéissance
  /// runtime — le `SessionController` fera de même au beat suivant via
  /// `SalivaEngine.forceSwallow()`. Pose aussi le cooldown 90 s via
  /// `_state.lastSwallowOrderAt`.
  bool _tryEmitSwallowOrder(GenerationContext ctx) {
    final swallowDraft =
        _stepBuilders.maybeBuildSwallowOrder(ctx.time, ctx.genUntil);
    if (swallowDraft == null) return false;
    // Le mode du draft est celui que la rule a choisi (= mode porteur du
    // rôle swallowOrder). On le réutilise pour le pickPhrase fallback,
    // le tracking de continuité et le pushed-step accounting — pas de
    // recours au literal `SessionMode.beg`.
    final swallowMode = swallowDraft.mode;
    final swallowText = ctx.bank.pickSwallowOrder(_rng) ??
        _pickPhrase(ctx.bank, swallowMode, 'hard');
    ctx.steps
        .add(_draftToStep(swallowDraft, time: ctx.time, text: swallowText));
    final staminaBefore = ctx.stamina;
    ctx.stamina = StaminaModel.apply(
        ctx.stamina, swallowDraft, ctx.progress, ctx.cfg,
        rules: _rules);
    // Conséquence simulée de l'ordre : la sim retombe à 0, comme si
    // la joueuse obéissait. En runtime le SessionController fera de
    // même via `SalivaEngine.forceSwallow()`.
    _state.salivaSim.forceSwallow();
    StaminaModel.fillProfile(
        ctx.profile, ctx.time, swallowDraft.duration!, ctx.stamina,
        valueStart: staminaBefore);
    _state.recordLastTransit(swallowMode, swallowText);
    _trackPushedStep(swallowMode, null, duration: swallowDraft.duration);
    ctx.time += swallowDraft.duration!;
    _state.lastSwallowOrderAt = ctx.time;
    return true;
  }

  /// Phase 4 du main loop : génération + émission d'un **main step**.
  /// Toujours émet (jamais `null`) — c'est le cœur de la boucle, appelé
  /// quand les phases d'insertion conditionnelles (milestone, mini-vague,
  /// swallow) ont toutes passé leur tour.
  ///
  /// Flow interne :
  ///   1. Fenêtre de difficulté `[boundedMin, windowMax]` modulée par
  ///      progress + plancher quickie ; tirage `diff`.
  ///   2. Choix recovery vs `_mapDifficultyToStep(diff)` selon stamina
  ///      et seuils obédiance-modulés.
  ///   3. Transformations en cascade : `ModeRules.stripAfterSoft` →
  ///      `_enforceHumiliationRequired` → `_applyBpmDiversity` →
  ///      `_diversifyAmplitude` → `BpmPacing.maybeApplyBpmRamp` →
  ///      `_clampToCapability` (2ᵉ enveloppe, dernier mot).
  ///   4. Sas breath conditionnel si la stamina projetée < 0.
  ///   5. Diversification en sous-segments (`BpmPacing.diversifyLongSegment`)
  ///      + émission texte sur le 1ᵉʳ seulement.
  ///   6. Fake breath optionnel (niveau ≥ 12, post-step intense).
  ///   7. Chain action attachée (`draft.chainNext`) sans nouveau texte.
  ///   8. debugPrint en kDebugMode.
  void _emitMainStepCycle(GenerationContext ctx) {
    final progress = ctx.progress;
    final windowMin = StaminaModel.lerp(0.05, 0.50, progress);
    var windowMax =
        min(StaminaModel.lerp(0.30, 1.00, progress), ctx.cfg.maxDifficultyCap);
    // Floor d'intensité (mode bâclée) : tronque le bas de la fenêtre.
    final flooredMin = max(windowMin, ctx.intensityFloor);
    final boundedMin = min(flooredMin, windowMax - 0.05).clamp(0.0, 1.0);
    windowMax = max(windowMax, boundedMin + 0.05);

    final diff = boundedMin + _rng.nextDouble() * (windowMax - boundedMin);

    final StepDraft initialDraft;
    // Seuils de recovery modulés par l'obéissance : plus elle est haute,
    // plus on respecte l'endurance (recovery déclenché plus tôt). Sur la
    // dernière minute, on les coupe entièrement — la fin de séance ignore
    // l'endurance par contrat.
    // « Utilise-moi » désactive toute récup (comme la dernière minute) :
    // « respirer est inutile », la seule pause possible est un fail.
    final inLastMinute = (ctx.effectiveDuration - ctx.effortTime) <= 60;
    final noRecovery = inLastMinute || _config.useMe;
    // Bonus obédiance sur le seuil de recovery : capé +25 pour pas
    // qu'une obédiance lifetime extrême (200+) pousse le seuil à 80
    // (= recovery quasi-permanente). À obed=100, +25 ; à obed=0, +0.
    final obedienceBonus = (_config.obedience / 100.0).clamp(0.0, 1.0) * 25.0;
    final recoveryThreshold =
        noRecovery ? -1 : (ctx.quickie ? 15 : 30) + obedienceBonus;
    final recoveryRandomThreshold =
        noRecovery ? -1 : (ctx.quickie ? 25 : 50) + obedienceBonus;
    if (ctx.stamina < recoveryThreshold ||
        (ctx.stamina < recoveryRandomThreshold && _rng.nextBool())) {
      initialDraft = _stepBuilders.buildRecoveryStep();
    } else {
      initialDraft = _dispatch.mapDifficultyToStep(diff);
    }
    // Si beg arrive juste après une phase douce (lick / breath), on
    // retire le `from` pour enchaîner sur une supplique purement vocale
    // plutôt que de redemander de tenir une position. Côté stamina,
    // beg avec from=null suit la même branche regen que from=head.
    // Délégation polymorphique : la branche « no-op » pour les autres
    // modes est portée par le default `ModeRules.stripAfterSoft`
    // (cf. C.PR7).
    var draft =
        _rules[initialDraft.mode]!.stripAfterSoft(initialDraft, ctx.steps);

    // Filtre humiliation requise : on garde uniquement ce que le cap
    // effectif (career + session projeté à `time`) permet. La rampe
    // session (+1/min en clean, ×3 max avec obed, capée à sessionCap)
    // est intégrée par `_config.humilCapAt`.
    final humilCap = _config.humilCapAt(ctx.time);
    // « Utilise-moi » bypasse l'enveloppe humil ET capacité : throat/full et
    // l'escalade BPM doivent tenir quel que soit le profil (« respirer est
    // inutile », dépassement assumé opt-in). L'escalade est posée plus bas
    // sur les `emitDrafts`.
    if (!_config.useMe) draft = _enforceHumiliationRequired(draft, humilCap);

    // Variété BPM : évite d'enchaîner des steps au même tempo.
    draft = _applyBpmDiversity(draft);
    // Variété amplitude : évite d'enchaîner deux fois exactement la
    // même paire from/to dans le même mode.
    draft = _diversifyAmplitude(draft);
    if (!_config.useMe) {
      // Rampe BPM intra-step : pour les steps longs (≥ 30 s) sur amplitude
      // moyenne (≤ mid), pose `bpmEnd` distinct pour raconter une
      // montée / descente sur la durée. Skip throat/full pour ne pas
      // violer le cap pulses (cf. `_capRhythmDurationByPulses`).
      draft = BpmPacing.maybeApplyBpmRamp(draft, progress, _rng, _config.level);
      // 2ᵉ enveloppe (profil de capacités) : dernier mot après les
      // diversifications BPM/amplitude qui ont pu remonter au-dessus du
      // `comfort` prouvé. `_diversifyLongSegment` derrière ne fait que
      // varier « égal ou plus doux », donc pas besoin de re-clamper.
      draft = _clampToCapability(draft);
    }

    // Sas breath conditionnel : on insère un breath UNIQUEMENT si le
    // draft retenu provoquerait un déficit d'endurance (stamina projetée
    // < 0). Pas de breath gratuit quand on a encore 80% — on ne respire
    // que quand on en a vraiment besoin pour tenir la step suivante.
    // Le breath est à durée variable, calée pour combler le déficit.
    // Skip si le draft joue déjà le rôle `breath` (jamais le cas via la
    // boucle standard) ou si on est à <8s du genUntil (laisse la place
    // au pré-finisher / boost).
    final draftIsBreath =
        _rules[draft.mode]!.roles.contains(ModeSemanticRole.breath);
    if (!_config.useMe && !draftIsBreath && ctx.genUntil - ctx.time > 8) {
      final delta = StaminaModel.delta(draft, progress, ctx.cfg, rules: _rules);
      final projected = ctx.stamina + delta;
      if (projected < 0) {
        final breathDraft =
            _stepBuilders.buildBreathRecovery(-projected, progress, ctx.cfg);
        final breathText = _pickPhrase(
          ctx.bank,
          _resolveModeForRole(ModeSemanticRole.breath),
          'soft',
        );
        // breath = transit → ne touche pas `_state.lastType` (parenthèse
        // transparente, cf. doc `SessionRuntimeState.recordLastTransit`).
        _emitStep(
          ctx,
          draft: breathDraft,
          text: breathText,
          progress: progress,
          asTransit: true,
        );
      }
    }

    // Diversification interne : si la step dure plus de 40s et qu'elle
    // est rythmique (rhythm/lick/hand), on la split en 2-3 sous-segments
    // avec une variation BPM/profondeur entre chaque, pour qu'une longue
    // phase ne sonne pas comme un loop monotone. Les sous-segments
    // s'autorisent un léger dépassement BPM (≤ +10) — on re-borne donc
    // chacun au profil de capacités.
    final emitDrafts = BpmPacing.diversifyLongSegment(draft, _rng)
        .map(_useMeDepthFloored)
        .map((d) => _config.useMe
            ? _useMeEscalate(d, ctx.time, ctx.genUntil)
            : _clampToCapability(d))
        .toList();

    final tier = diff < 0.33
        ? 'soft'
        : diff < 0.66
            ? 'medium'
            : 'hard';

    for (var partIdx = 0; partIdx < emitDrafts.length; partIdx++) {
      final partDraft = emitDrafts[partIdx];
      // Texte sur le 1er sous-segment seulement : la phrase est cohérente
      // avec le tier global. Les sous-segments suivants déclencheront
      // automatiquement les phrases de transition (cf. C2) puisque BPM
      // ou profondeur change entre eux.
      final partText =
          partIdx == 0 ? _pickPhraseForDraft(ctx.bank, partDraft, tier) : '';
      _emitStep(
        ctx,
        draft: partDraft,
        text: partText,
        progress: progress,
        asTransit: false,
      );
    }

    // **Fake breath** (à partir du niveau 12) : après un step intense
    // (rythme to=throat/full ou hold throat/full), on a une chance
    // d'insérer un breath très court (2-3 s) qui mime une vraie pause
    // mais qui ne suffit pas à reconstituer la stamina. La step suivante
    // tirée par la boucle continuera sur sa lancée — la joueuse croit
    // souffler, en fait elle reprend direct. Effet de surprise validé
    // pour les niveaux avancés où la dramaturgie peut se permettre
    // d'être trompeuse. Pas en dernière minute (on respecte le finish
    // scriptée), pas si on est déjà en déficit (un vrai breath était
    // déjà inséré plus haut).
    // « Utilise-moi » : pas de fake breath non plus (aucune pause, même
    // simulée).
    final fakeBreath = _config.useMe
        ? null
        : _stepBuilders.maybeBuildFakeBreath(
            lastEmitted: emitDrafts.isNotEmpty ? emitDrafts.last : draft,
            currentStamina: ctx.stamina,
            time: ctx.time,
            genUntil: ctx.genUntil,
            bank: ctx.bank,
            pickPhrase: _pickPhrase,
          );
    if (fakeBreath != null) {
      _emitStep(
        ctx,
        draft: fakeBreath.draft,
        text: fakeBreath.text,
        progress: progress,
        asTransit: true,
      );
    }

    // Chain action attachée au draft principal (beg + suite continue) :
    // émise immédiatement après les sous-segments, sans nouveau texte
    // d'intro (la consigne est déjà dans la phrase du beg).
    final chain = draft.chainNext;
    if (chain != null && chain.duration != null) {
      _emitStep(
        ctx,
        draft: chain,
        text: '',
        progress: progress,
        asTransit: false,
      );
    }

    if (kDebugMode) {
      debugPrint(
        '[career-gen] t=${ctx.time} mode=${draft.mode.name} '
        'bpm=${draft.bpm} from=${draft.from?.name} to=${draft.to?.name} '
        'dur=${draft.duration} diff=${diff.toStringAsFixed(2)} '
        'stamina=${ctx.stamina.toStringAsFixed(1)} '
        'parts=${emitDrafts.length}',
      );
    }
  }

  /// Vrai si on doit émettre une **mini-vague** au pas courant de la
  /// boucle main. Conditions cumulatives :
  /// - durée totale ≥ 12 min (sinon pas le temps de respirer entre la
  ///   vague et le finish ; les sessions courtes gardent leur diagonale
  ///   d'intensité simple).
  /// - niveau ≥ 5 (pédagogie : on ne surprend pas une débutante avec
  ///   un mini-finish dramatique au milieu de la séance).
  /// - `time >= _state.nextMiniWaveAt` (replanifié après chaque vague).
  /// - `genUntil - time >= 90 s` (laisse une marge avant la phase finish
  ///   pour ne pas chevaucher pré-finisher / boosts).
  /// - stamina ≥ 35 (assoupli vs 50 initial : sur les profils profondeur
  ///   + endurance basse, la stamina creuse vite et la vague était
  ///   skippée systématiquement aux 5-6 min. La pause longue post-vague
  ///   replenit derrière, donc on peut émettre depuis une stamina plus
  ///   modeste sans casser la dramaturgie).
  bool _shouldEmitMiniWave(
      int time, int effectiveDuration, double stamina, int genUntil) {
    if (effectiveDuration < 720) return false;
    if (!CareerLevelGates.isMiniWaveEligible(
      level: _config.level,
      lengthChoice: _config.lengthChoice,
    )) {
      return false;
    }
    if (time < _state.nextMiniWaveAt) return false;
    if (genUntil - time < 90) return false;
    if (stamina < 35) return false;
    // La mini-vague est jouée par le mode qui porte le rôle
    // `miniWaveCore` (cf. `_buildMiniWave`) : si ce mode est exclu en
    // Custom, on ne sait pas la jouer — on la skip proprement plutôt
    // que d'émettre un mode banni.
    final coreMode = _resolveModeForRole(ModeSemanticRole.miniWaveCore);
    if (_config.isModeForbidden(coreMode)) return false;
    return true;
  }

  /// Convertit un [SessionStep] de configuration (non text-only) en
  /// [StepDraft] interne pour pouvoir le passer aux helpers stamina /
  /// saliva. Convention uniforme : hold/beg portent leur position dans
  /// `to` ; aucun swap.
  ///
  /// **Requiert `step.mode != null`** — c'est au call site de filtrer
  /// les steps text-only en amont (un text-only a `mode = null` par
  /// définition, et n'a ni coût stamina ni avancement de simu salive à
  /// calculer puisque sa durée est nulle). Plus de fallback
  /// `SessionMode.rhythm` interne (cf. B.PR10) — le défaut implicite
  /// masquait des bugs et ajoutait un literal qui n'a aucun sens
  /// dramaturgique.
  StepDraft _stepToDraft(SessionStep step) {
    assert(step.mode != null,
        '_stepToDraft: step text-only — filtrer le caller en amont');
    return StepDraft(
      mode: step.mode!,
      bpm: step.bpm,
      from: step.from,
      to: step.to,
      duration: step.duration ?? 0,
    );
  }

  /// Émet une séquence milestone (body ou final) dans la timeline en cours.
  ///
  /// Logique partagée entre l'insertion d'une milestone body (closure
  /// `insertPending` dans [generate]) et le path final-milestone : itère
  /// `m.sequence`, ajoute chaque step à `ctx.steps` avec son `text`
  /// éventuellement surchargé via `ctx.milestoneTextResolver`, met à jour
  /// stamina + simu salive, fillProfile, et tracke la continuité par type.
  /// À la fin, met à jour `_state.lastMode` / `_state.lastText` à partir du dernier step.
  ///
  /// `ctx.time` ressort incrémenté de `milestone.durationSeconds` ;
  /// `ctx.stamina` reflète l'endurance projetée après la séquence. Les
  /// listes `ctx.steps` et `ctx.profile` sont mutées en place.
  void _pushMilestoneSequence(
    GenerationContext ctx, {
    required LevelMilestone milestone,
  }) {
    final t = ctx.time;
    var s = ctx.stamina;
    for (final mStep in milestone.sequence) {
      // Si une surcharge i18n existe pour ce step (clé = offset `time` du
      // step dans la sequence), on l'utilise à la place du `text` du JSON
      // principal.
      final overrideText =
          ctx.milestoneTextResolver?.call(milestone.id, mStep.time);
      ctx.steps.add(SessionStep(
        time: t + mStep.time,
        text: overrideText ?? mStep.text,
        mode: mStep.mode,
        bpm: mStep.bpm,
        from: mStep.from,
        to: mStep.to,
        duration: mStep.duration,
        swallowMode: mStep.swallowMode,
        awaitReady: mStep.awaitReady,
        anchor: mStep.anchor,
        ratio: mStep.ratio,
      ));
      // Simulation stamina/salive pour chaque step de config de la
      // séquence, pour que la projection reste cohérente. Les steps
      // text-only (`mode == null`) sont skippés : leur durée est nulle
      // → coût stamina nul et saliva inchangée (= no-op de l'ancien
      // fallback `SessionMode.rhythm` sur un draft à durée 0).
      final staminaBefore = s;
      if (mStep.mode != null) {
        final mDraft = _stepToDraft(mStep);
        s = StaminaModel.apply(s, mDraft, ctx.progress, ctx.cfg, rules: _rules);
        _advanceSalivaSim(mDraft);
      }
      StaminaModel.fillProfile(
          ctx.profile, t + mStep.time, mStep.duration ?? 0, s,
          valueStart: staminaBefore);
      // Tracking de continuité par type — chaque step de la séquence compte
      // (la séquence peut elle-même alterner bouche/transit).
      if (mStep.mode != null && !mStep.isTextOnly) {
        _trackPushedStep(mStep.mode!, mStep.to,
            from: mStep.from, bpm: mStep.bpm, duration: mStep.duration);
      }
    }
    // Met à jour le « dernier mode/texte » avec le dernier step de la
    // milestone — sert au filtrage anti-répétition de la suite générée.
    final lastStep = milestone.sequence.last;
    _state.lastMode = lastStep.mode ?? _state.lastMode;
    _state.lastText = lastStep.text;
    ctx.time = t + milestone.durationSeconds;
    ctx.stamina = s;
  }

  /// Posture imposée au démarrage de la séance courante. Tirée en début de
  /// `generate()` (où `unlockedKeys` est typé `Set<UnlockKey>`) et lue par
  /// `_assembleResult`. `free` tant que `_config.scriptedBreaks` est off.
  Posture _initialPose = Posture.free;

  /// Tire la posture imposée au démarrage. [Posture.free] tant
  /// que `_config.scriptedBreaks` est off ; sinon tirage uniforme
  /// parmi les postures débloquées (`free` incluse dans le pool). Bas niveau
  /// / rien de débloqué ⇒ `free` de toute façon. Déterministe sous seed via
  /// `_rng`.
  Posture _pickInitialPose(Set<UnlockKey> unlockedKeys) {
    if (!_config.scriptedBreaks) return Posture.free;
    final available = availablePostures(unlockedKeys);
    return available[_rng.nextInt(available.length)];
  }

  /// Durée d'un break, tirée uniformément dans
  /// [`_breakMinDurationSeconds`, `_breakMaxDurationSeconds`] (60–120 s).
  /// Déterministe sous seed via `_rng`.
  int _pickBreakDuration() =>
      _breakMinDurationSeconds +
      _rng.nextInt(_breakMaxDurationSeconds - _breakMinDurationSeconds + 1);

  /// Nouvelle posture parmi les débloquées, hors `free` et hors [current] ;
  /// `null` si aucune ne convient.
  Posture? _pickNextPose(Set<UnlockKey> unlockedKeys, Posture current) {
    final candidates = [
      for (final p in availablePostures(unlockedKeys))
        if (p != Posture.free && p != current) p,
    ];
    if (candidates.isEmpty) return null;
    return candidates[_rng.nextInt(candidates.length)];
  }

  int _pickPostureChangeInterval() =>
      _postureChangeMinIntervalSeconds +
      _rng.nextInt(_postureChangeMaxIntervalSeconds -
          _postureChangeMinIntervalSeconds +
          1);

  int _breakIntervalSeconds() => StaminaModel.lerp(
        _breakIntervalLowEnduranceSeconds.toDouble(),
        _breakIntervalHighEnduranceSeconds.toDouble(),
        _config.pts(SpecializationBranch.endurance) / _enduranceFullPoints,
      ).round();

  /// Construit le [CareerGenerationResult] final à partir des accumulateurs
  /// `ctx.steps` / `ctx.profile` et du curseur `time`. Tronque le profil à la
  /// durée effective (= `time + 2`), assemble la [Session] avec toutes ses
  /// métadonnées (milestones body + final si présentes).
  ///
  /// Partagé entre le path final-milestone (early return) et le path
  /// standard (boosts + final + post-final).
  CareerGenerationResult _assembleResult(
    GenerationContext ctx, {
    required int? milestoneStartTime,
    required int? milestoneDurationSeconds,
    required int? secondMilestoneStartTime,
    required int? secondMilestoneDurationSeconds,
    required FinalCategory finalCategory,
    required int silentFinishStartTime,
    required int finalStepStartTime,
    String? finalMilestoneId,
    int? finalMilestoneStartTime,
    int? finalMilestoneDurationSeconds,
    List<Challenge> challenges = const [],
    List<int> challengeTriggerTimes = const [],
    List<ScriptedBreak> breaks = const [],
    List<PostureChange> postureChanges = const [],
  }) {
    final finalDuration = ctx.time + 2;
    final trimmedProfile = List<double>.generate(
      finalDuration,
      (i) => i < ctx.profile.length ? ctx.profile[i] : ctx.stamina,
    );
    return CareerGenerationResult(
      session: Session(
        id: 'career:lvl${_config.level}:${ctx.effectiveDuration}s${ctx.quickie ? ":q" : ""}',
        name: ctx.quickie
            ? (ctx.sessionNameQuickie ??
                'Carrière niveau ${_config.level} — bâclée')
            : (ctx.sessionName ?? 'Carrière niveau ${_config.level}'),
        description: 'Session générée — ${ctx.effectiveDuration} s',
        durationSeconds: finalDuration,
        // `Session.defaultMode` est le fallback pour les sessions
        // JSON-driven (où un step peut omettre `mode` et hériter de la
        // session). Pour la carrière, chaque step a son mode explicite
        // → ce champ est **inert**. La valeur est conventionnellement
        // la première clé du registry (= rhythm historiquement) ;
        // n'importe quelle clé donnerait le même résultat. Cf. C.PR6.
        defaultMode: _rules.keys.first,
        steps: _withHoldMoveCues(ctx.steps),
        milestoneId:
            ctx.insertedBodies.isNotEmpty ? ctx.insertedBodies[0].id : null,
        milestoneStartTime: milestoneStartTime,
        milestoneDurationSeconds: milestoneDurationSeconds,
        secondMilestoneId:
            ctx.insertedBodies.length >= 2 ? ctx.insertedBodies[1].id : null,
        secondMilestoneStartTime: secondMilestoneStartTime,
        secondMilestoneDurationSeconds: secondMilestoneDurationSeconds,
        finalMilestoneId: finalMilestoneId,
        finalMilestoneStartTime: finalMilestoneStartTime,
        finalMilestoneDurationSeconds: finalMilestoneDurationSeconds,
        finalCategory: finalCategory,
        silentFinishStartTime: silentFinishStartTime,
        finalStepTime: finalStepStartTime,
        noStats: ctx.noStats,
        challenges: challenges,
        challengeTriggerTimes: challengeTriggerTimes,
        initialPose: _initialPose,
        breaks: breaks,
        postureChanges: postureChanges,
      ),
      staminaProfile: trimmedProfile,
      overloadAxis: _config.overloadAxis,
      challenge: challenges.isEmpty ? null : challenges.first,
    );
  }

  /// Notifie les 3 sous-systèmes runtime après un step poussé :
  ///   * `_rhythmChain` : cumule / reset selon mode et durée.
  ///   * `_state.recordContinuity(type)` : `lastType` / `stepsInLastType`
  ///     / `stepsOutsideBouche`.
  ///   * `_patternBuffer.record(...)` : buffer roulant des 3 derniers
  ///     rythmés. Filtré ici par `ModeRules.isRhythmic` (cf. C.PR1) ;
  ///     le buffer est mode-agnostic en aval.
  void _trackPushedStep(SessionMode mode, Position? to,
      {Position? from, int? bpm, int? duration}) {
    _rhythmChain.onStepPushed(mode, duration);
    final rule = _rules[mode]!;
    _state.recordContinuity(rule.classify(to));
    _state.recordRecentMode(mode);
    if (rule.isRhythmic) {
      _patternBuffer.record(mode, from: from, to: to, bpm: bpm);
    }
  }

  // ─── Position pickers (adapteurs vers `PositionPickers`) ────────────────
  //
  // Les délégations consommées par les rules (`sampleFromTo`, `pickHold`,
  // `maybePickBegWithChain`, `capRhythmDurationByPulses`…) vivent désormais
  // sur `GenFacade` qui wrappe directement `PositionPickers` / `BpmPacing`.
  // Restent ici uniquement les adaptateurs encore consommés par le
  // générateur lui-même (orchestration) ou ses parts (`_DifficultyDispatch`).

  int _milestoneHoldCeilingIdx() => _positionPickers.milestoneHoldCeilingIdx();

  /// Délégué à [`SessionRuntimeState.advanceSalivaSim`].
  void _advanceSalivaSim(StepDraft draft) => _state.advanceSalivaSim(draft);

  // ─── Phase 5 — Punitions générées & bornées ────────────────────────────

  /// Génère une punition contextuelle pour la séance carrière (cf. §7 de la
  /// spec). À utiliser à la place du tirage dans `punishments.json` en mode
  /// carrière. Hors carrière (Custom, scénarios JSON), le contrôleur garde
  /// le tirage statique.
  ///
  /// Algo : palette hardcodée de compositions « max humiliation qui passe »
  /// (parité avec `_finalPicker.pickFinal`), bornée par les ceilings de session et le
  /// `comfort` du profil de capacités via `_clampToCapability`. Fallback en
  /// escalier (rythme `head→mid` rapide → hand ultime) pour rester jouable
  /// même à humilCap quasi-nul.
  ///
  /// L'axe surchargé de la séance ([CapabilityInputs.overloadAxis]) est
  /// honoré côté **clamp** (le `comfort` de cet axe est élargi du facteur
  /// de surcharge dans `_clampToCapability` via `_capabilityCapFor`) —
  /// mais **pas côté sélection** : on ne filtre pas par affinité d'axe,
  /// on prend strictement le plus humiliant qui passe (décision projet).
  Punishment generatePunishment({
    required int level,
    required PhraseBank bank,
    required Set<UnlockKey> unlockedKeys,
    required CapabilityInputs capability,
    SpecializationAllocation? specialization,
    double humiliationCareer = 0.0,
    double humiliationSession = 0.0,
    double obedience = 100.0,
    bool includeHand = true,
    Map<SessionMode, double> coachModeWeights = const {},
    AnatomyProfile anatomy = AnatomyProfile.defaults,
  }) {
    _preparePunishmentScratchpad(
      level: level,
      unlockedKeys: unlockedKeys,
      capability: capability,
      specialization: specialization,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedience,
      includeHand: includeHand,
      coachModeWeights: coachModeWeights,
      anatomy: anatomy,
    );

    // Palette + sélection + matérialisation déléguées à
    // `PunishmentBuilder` (cf. `punishment_builder.dart`). Les
    // dépendances d'instance (`isUnlocked`, `clampToCapability`,
    // `pickPhraseForDraft`) sont threadées par callbacks au
    // constructeur ; l'état du générateur a été (re)posé en haut de
    // cette méthode pour que ces callbacks lisent des invariants
    // cohérents.
    return PunishmentBuilder(
      humilCap: _config.humiliationCareer + _config.humiliationSession,
      includeHand: includeHand,
      bank: bank,
      isUnlocked: _isUnlocked,
      clampToCapability: _clampToCapability,
      pickPhraseForDraft: _pickPhraseForDraft,
    ).build();
  }

  /// Garde les punitions de [pool] dont chaque step franchit, sans être
  /// modifié, les portes de [generatePunishment] : mode permis, unlock,
  /// enveloppe de capacité.
  List<Punishment> playablePunishments(
    List<Punishment> pool, {
    required int level,
    required Set<UnlockKey> unlockedKeys,
    required CapabilityInputs capability,
    bool includeHand = true,
  }) {
    _preparePunishmentScratchpad(
      level: level,
      unlockedKeys: unlockedKeys,
      capability: capability,
      includeHand: includeHand,
    );
    return pool.where((p) => p.steps.every(_isStepPlayable)).toList();
  }

  bool _isStepPlayable(SessionStep step) {
    if (step.isTextOnly) return true;
    final mode = step.mode;
    if (mode == null) return false;
    final draft = StepDraft(
      mode: mode,
      bpm: step.bpm,
      bpmEnd: step.bpmEnd,
      from: step.from,
      to: step.to,
      duration: step.duration,
    );
    if (_config.isModeForbidden(mode) || !_isUnlocked(draft)) return false;
    final clamped = _clampToCapability(draft);
    return clamped.bpm == draft.bpm &&
        clamped.bpmEnd == draft.bpmEnd &&
        clamped.from == draft.from &&
        clamped.to == draft.to &&
        clamped.duration == draft.duration;
  }

  void _preparePunishmentScratchpad({
    required int level,
    required Set<UnlockKey> unlockedKeys,
    required CapabilityInputs capability,
    SpecializationAllocation? specialization,
    double humiliationCareer = 0.0,
    double humiliationSession = 0.0,
    double obedience = 100.0,
    bool includeHand = true,
    Map<SessionMode, double> coachModeWeights = const {},
    AnatomyProfile anatomy = AnatomyProfile.defaults,
  }) {
    // Réinitialise l'état comme le ferait `generate`, pour que les helpers
    // (`_clampToCapability`, `_isUnlocked`, `_pickPhrase`...) lisent les
    // mêmes invariants. On ne touche pas aux champs spécifiques au tirage
    // de session (`_state.lastMode`, `_rhythmChain`, etc.) — sans objet ici.
    //
    // Surcharge : on honore l'axe imposé par la séance (pas de re-tirage).
    // Le facteur est dérivé de la `successRate` du profil par
    // `CapabilityInputs.overloadFactor` (no-op = 1.0 si pas de profil).
    _config = SessionConfig(
      level: level,
      includeHand: includeHand,
      // `generatePunishment` : profondeur dérivée du profil (Phase 19.7)
      // — la punition doit honorer la zone de confort prouvée comme la
      // séance principale. Profil absent → full ouvert (rétrocompat).
      maxDepthIndex:
          CareerLevelGates.maxDepthIndexForProfile(capability.profile),
      spec: specialization ?? SpecializationAllocation.empty(),
      anatomy: anatomy,
      coachModeWeights: coachModeWeights,
      // Pas de bornes utilisateur Custom : les punitions ne sont pas
      // générées en Custom (cf. _generateCareerPunishmentOrNull côté
      // SessionController qui retourne null hors carrière).
      bpmRange: null,
      holdDurationRange: null,
      humiliationCareer: humiliationCareer,
      humiliationSession: humiliationSession,
      obedience: obedience,
      capProfile: capability.profile,
      capCeilings: capability.sessionCeilings,
      overloadAxis: capability.overloadAxis,
      overloadFactor: capability.overloadFactor,
    );
    // `generatePunishment` n'a pas de pattern buffer à clear (pas de
    // tirage rythmé dans la palette de punition), mais les autres
    // sous-systèmes doivent être (re)posés pour que `_clampToCapability`,
    // `_isUnlocked` et `_pickPhraseForDraft` lisent des invariants
    // cohérents. `_finalPicker` et `_positionPickers` sont initialisés par
    // sécurité (idempotence avec `generate()`).
    _initScratchpad(unlockedKeys: unlockedKeys, clearPatternBuffer: false);
  }

  /// Applique `BpmPacing.diversifyBpm` au draft si pertinent (modes avec
  /// BPM, hors hold/beg/breath/freestyle qui n'en ont pas), et met à jour
  /// `_state.lastBpm`. Retourne le draft (potentiellement modifié).
  ///
  /// Reste sur l'instance car écrit `_state.lastBpm` (mutation d'état).
  StepDraft _applyBpmDiversity(StepDraft d) {
    final bpm = d.bpm;
    if (bpm == null) return d;
    final newBpm = BpmPacing.diversifyBpm(bpm, _state.lastBpm, _rng);
    _state.lastBpm = newBpm;
    if (newBpm == bpm) return d;
    return StepDraft(
      mode: d.mode,
      bpm: newBpm,
      from: d.from,
      to: d.to,
      duration: d.duration,
    );
  }

  /// Force une légère variation de la cible `to` (ou de `from` si `to`
  /// est null) si le draft a exactement la même amplitude que le step
  /// précédent. Sert pour rhythm/lick/hand/biffle : empêche d'enchaîner
  /// deux head→mid identiques **et** détecte une monotonie sur fenêtre
  /// élargie (3 derniers émis + draft = même mode + même `to` + BPMs
  /// resserrés). Quand l'un des deux cas se déclenche, décale d'un cran
  /// vers le haut ou le bas selon le mode :
  /// - rhythm : `_milestoneRhythmCeilingIdx()` (gating milestone)
  /// - lick / hand : full ouvert (pas de tension de profondeur)
  /// - biffle : pas concerné (from/to null par convention)
  StepDraft _diversifyAmplitude(StepDraft d) {
    final ceiling = _rules[d.mode]!.amplitudeDiversifyCeiling(_facade);
    if (ceiling == null) return d;
    final lastFrom = _state.lastFrom;
    final lastTo = _state.lastTo;
    final exactSameAsLast = lastFrom != null &&
        lastTo != null &&
        d.from == lastFrom &&
        d.to == lastTo;
    // Le détecteur fenêtre 3 ne déclenche que si on a déjà 3 émissions
    // rythmées en buffer. Tant qu'il n'y en a pas (début de session), on
    // s'appuie uniquement sur le check classique sur le step précédent.
    final flatPattern = _patternBuffer.wouldBeFlat(d);
    if (!exactSameAsLast && !flatPattern) return d;
    // Même amplitude que le step précédent OU pattern plat sur 3 steps :
    // on décale `to` d'un cran.
    final toIdx = d.to?.index;
    if (toIdx == null) return d;
    final ceil = ceiling;
    final fromIdx = d.from?.index ?? 0;
    final canUp = toIdx + 1 <= ceil;
    final canDown = toIdx - 1 > fromIdx;
    final int newToIdx;
    if (canUp && canDown) {
      newToIdx = _rng.nextBool() ? toIdx + 1 : toIdx - 1;
    } else if (canUp) {
      newToIdx = toIdx + 1;
    } else if (canDown) {
      newToIdx = toIdx - 1;
    } else {
      // Impossible de varier `to` : tente sur `from`.
      if (fromIdx > 0 && fromIdx + 1 < toIdx) {
        return StepDraft(
          mode: d.mode,
          bpm: d.bpm,
          from: Position.values[fromIdx - 1],
          to: d.to,
          duration: d.duration,
        );
      }
      return d;
    }
    return StepDraft(
      mode: d.mode,
      bpm: d.bpm,
      from: d.from,
      to: Position.values[newToIdx],
      duration: d.duration,
    );
  }

  /// « Utilise-moi » : garantit que le `to` (profondeur atteinte) d'un
  /// step rythmé reste ≥ throat après les diversifications d'amplitude
  /// (`_diversifyAmplitude` / `BpmPacing.diversifyLongSegment` peuvent
  /// abaisser `to` d'un cran pour varier). Le `from` reste libre — il
  /// était déjà strictement sous l'ancien `to`, donc sous throat, pas de
  /// collision `from ≥ to`. No-op hors useMe / hors rhythm.
  StepDraft _useMeDepthFloored(StepDraft d) {
    if (!_config.useMe || d.mode != SessionMode.rhythm) return d;
    final toIdx = d.to?.index;
    if (toIdx == null || toIdx >= Position.throat.index) return d;
    return StepDraft(
      mode: d.mode,
      bpm: d.bpm,
      bpmEnd: d.bpmEnd,
      from: d.from,
      to: Position.throat,
      duration: d.duration,
      chainNext: d.chainNext,
    );
  }

  /// « Utilise-moi » : pose le BPM escaladé (rampe temporelle vers 300, cf.
  /// [BpmPacing.useMeEscalatedBpm]) sur un step rythmé, et re-borne la durée
  /// au cap pulses pour ce nouveau BPM (sinon un throat/full hérite d'une
  /// durée calculée pour un tempo plus lent = trop de passages de gorge).
  /// No-op sur les holds (sans tempo). Remplace `_clampToCapability` dans la
  /// chaîne d'émission useMe — l'enveloppe capacité est délibérément bypassée.
  StepDraft _useMeEscalate(StepDraft d, int time, int genUntil) {
    if (d.mode != SessionMode.rhythm) return d;
    final bpm = BpmPacing.useMeEscalatedBpm(time, genUntil);
    var dur = d.duration;
    if (dur != null && d.to != null) {
      dur =
          BpmPacing.capRhythmDurationByPulses(dur, bpm, d.to, config: _config);
    }
    return StepDraft(
      mode: d.mode,
      bpm: bpm,
      bpmEnd: bpm,
      from: d.from,
      to: d.to,
      duration: dur,
      chainNext: d.chainNext,
    );
  }

  /// Convertit un [StepDraft] interne en [SessionStep] sérialisable.
  /// Pour les modes hold/beg, swap `from` (position cible interne au draft)
  /// vers `to` côté SessionStep — sémantique « on tient jusqu'à cette
  /// position ». Convention uniforme : hold/beg portent leur position dans
  /// `to`, les autres modes (rhythm/lick/hand/biffle) utilisent from→to
  /// pour l'alternance. Plus de swap, le draft interne et le SessionStep
  /// produit utilisent la même convention.
  ///
  /// Ancrage du geste rythmé (chantier aimant) : décidé ici, au point
  /// unique de matérialisation, plutôt que porté par `StepDraft` — un champ
  /// `StepDraft.anchor` demanderait de le recopier dans chacun des ~100
  /// sites qui reconstruisent un draft (degrade, clamps, pickers…) sous
  /// peine de le perdre en silence. Décider ici depuis `draft.bpm` (déjà
  /// stabilisé par tout ce qui a précédé) évite ce risque.
  ///
  /// [intense] : le métronome (boucle main + recovery) reste le standard,
  /// jamais ancré — l'ancre est une variation posée uniquement sur les
  /// passages qui montent (mini-vague, boosts de la phase finish), cf.
  /// rapport chantier-aimant-étape-3-bis. `false` par défaut : seuls les
  /// call sites de ces passages le passent à `true`.
  ///
  /// Étape 5 : quand la config Custom allume l'aimant
  /// (`SessionConfig.customAnchor`), son point et sa force priment sur la
  /// décision ci-dessus pour `rhythm` et `hold`, `intense` ou non, et pour
  /// eux seuls. Éteint (donc toujours en carrière), rien ne change.
  ///
  /// Étape 4 : le final `hold` (`emitFinalStep`) passe aussi `intense` —
  /// au-dessus du plancher [CareerLevelGates.holdFinalAnchorEligible], il
  /// reçoit l'ancre « très dur » sur `to`, avec le bpm dédié qui la cadence
  /// (le draft d'un hold ne porte normalement pas de bpm). Cf. rapport
  /// chantier-aimant-étape-4.
  SessionStep _draftToStep(StepDraft draft,
      {required int time, String text = '', bool intense = false}) {
    final isRhythm = draft.mode == SessionMode.rhythm;
    final isHold = draft.mode == SessionMode.hold;
    BeatAnchor anchor = BeatAnchor.none;
    int ratio = 1;
    int? bpm = draft.bpm;
    final customAnchor = _config.customAnchor;
    if (customAnchor != null && (isRhythm || isHold)) {
      final (point, customRatio) = customAnchor;
      if (isRhythm) {
        anchor = point;
        ratio = customRatio;
      } else if (point == BeatAnchor.to &&
          draft.to != null &&
          draft.to!.index > 0) {
        // Un hold ancré sur `from` n'a pas d'aller-retour à jouer
        // (`BeepEngine` n'ouvre son swing que sur `to`, et un hold ne porte
        // que cette position) ; à `tip` il n'existe pas de position plus
        // aiguë. Dans ces deux cas le hold reste tenu, non ancré.
        anchor = BeatAnchor.to;
        ratio = customRatio;
        bpm ??= CareerLevelGates.holdFinalAnchorBpm;
      }
    } else if (isRhythm && intense) {
      anchor = CareerLevelGates.rhythmAnchorFor(
          level: _config.level, bpm: draft.bpm);
      ratio = anchor != BeatAnchor.none
          ? CareerLevelGates.rhythmAnchorDefaultRatio
          : 1;
    } else if (isHold &&
        intense &&
        CareerLevelGates.holdFinalAnchorEligible(
            level: _config.level, to: draft.to)) {
      anchor = BeatAnchor.to;
      ratio = CareerLevelGates.holdFinalAnchorRatio;
      bpm = CareerLevelGates.holdFinalAnchorBpm;
    }
    var stepText = text;
    var moves = const <HoldMove>[];
    if (isHold && anchor == BeatAnchor.none) {
      moves = _holdMovesFor(draft);
      if (moves.any((m) => m.kind == HoldMoveKind.excursion) &&
          !_holdMovesAnnounced) {
        final phrase =
            _bank?.pickFor(SessionMode.hold, 'moves', _movesRng) ?? '';
        if (phrase.isNotEmpty) {
          stepText = text.isEmpty ? phrase : '$text $phrase';
          _holdMovesAnnounced = true;
        }
      }
    }
    return SessionStep(
      time: time,
      text: stepText,
      mode: draft.mode,
      bpm: bpm,
      bpmEnd: draft.bpmEnd,
      from: draft.from,
      to: draft.to,
      duration: draft.duration,
      anchor: anchor,
      ratio: ratio,
      moves: moves,
    );
  }

  /// Consigne vocale au début de chaque rafale de micro-mouvements et de
  /// chaque lick balls : un step de texte seul à l'instant où le mouvement
  /// démarre (début du step + gap de transition + `at`), sans toucher à la
  /// configuration en cours.
  List<SessionStep> _withHoldMoveCues(List<SessionStep> steps) {
    final out = <SessionStep>[];
    SessionMode? previous;
    for (final step in steps) {
      out.add(step);
      if (step.isTextOnly) continue;
      if (step.mode == SessionMode.hold) {
        final gap = BeepEngine.transitionGap(
            incoming: SessionMode.hold,
            previous: previous,
            incomingTo: step.to);
        for (final m in step.moves) {
          final category = switch (m.kind) {
            HoldMoveKind.micro => 'micro',
            HoldMoveKind.lickBalls => 'lick_balls',
            HoldMoveKind.excursion => null,
          };
          if (category == null) continue;
          final cue =
              _bank?.pickFor(SessionMode.hold, category, _movesRng) ?? '';
          if (cue.isEmpty) continue;
          out.add(SessionStep(
            time:
                step.time + ((gap.inMilliseconds + m.at * 1000) / 1000).floor(),
            text: cue,
          ));
        }
      }
      previous = step.mode;
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  /// Lick balls sur une tenue `full`, avec le même déblocage que lécher les
  /// couilles en mode lick.
  List<HoldMove> _lickBallsFor(Position hold, int dur) {
    if (hold != Position.full ||
        !_isUnlocked(const StepDraft(
            mode: SessionMode.lick,
            bpm: 60,
            from: Position.balls,
            to: Position.balls,
            duration: 10))) {
      return const [];
    }
    final maxLen = min(CareerLevelGates.holdLickBallsMax, dur - 3);
    if (maxLen < CareerLevelGates.holdLickBallsMin) return const [];
    final len = CareerLevelGates.holdLickBallsMin +
        _movesRng.nextInt(maxLen - CareerLevelGates.holdLickBallsMin + 1);
    final at = 1.5 + _movesRng.nextDouble() * (dur - len - 2.5);
    return [
      HoldMove(
        kind: HoldMoveKind.lickBalls,
        at: (at * 10).round() / 10,
        duration: len.toDouble(),
      ),
    ];
  }

  /// Allers-retours d'une tenue (cf. [CareerLevelGates.holdMovesFloorLevel]).
  /// Vers le bas, seulement jusqu'à `full` et si la capacité de profondeur
  /// au rythme l'accepte ; vers le haut, n'importe quelle position.
  List<HoldMove> _holdMovesFor(StepDraft d) {
    final hold = d.to ?? d.from;
    final dur = d.duration;
    if (hold == null ||
        dur == null ||
        dur < CareerLevelGates.holdMovesMinDuration ||
        _config.level < CareerLevelGates.holdMovesFloorLevel) {
      return const [];
    }
    final roll = _movesRng.nextDouble();
    if (roll < CareerLevelGates.holdLickBallsProbability) {
      final lick = _lickBallsFor(hold, dur);
      if (lick.isNotEmpty) return lick;
    }
    if (roll >= CareerLevelGates.holdMovesProbability) {
      if (roll >=
          CareerLevelGates.holdMovesProbability +
              CareerLevelGates.holdMicroProbability) {
        return const [];
      }
      final maxBurst = min(CareerLevelGates.holdMicroMaxBurst, dur - 3);
      if (maxBurst < CareerLevelGates.holdMicroMinBurst) return const [];
      final burst = CareerLevelGates.holdMicroMinBurst +
          _movesRng.nextInt(maxBurst - CareerLevelGates.holdMicroMinBurst + 1);
      final at = 1.5 + _movesRng.nextDouble() * (dur - burst - 2.5);
      return [
        HoldMove(
          kind: HoldMoveKind.micro,
          at: (at * 10).round() / 10,
          duration: burst.toDouble(),
        ),
      ];
    }
    final canGoDown = hold.index < Position.full.index &&
        _clampToCapability(StepDraft(
              mode: SessionMode.rhythm,
              bpm: 60,
              from: hold,
              to: Position.full,
              duration: dur,
            )).to ==
            Position.full;
    final above = Position.values.where((p) => p.index < hold.index).toList();
    final maxCount = 1 +
        (dur - CareerLevelGates.holdMovesMinDuration) ~/
            CareerLevelGates.holdMovesSecondsPerExtra;
    final count = 1 + _movesRng.nextInt(maxCount);
    // Chaque aller-retour dans sa tranche, à distance du début et de la fin.
    final slot = (dur - 2.5) / count;
    final out = <HoldMove>[];
    for (var i = 0; i < count; i++) {
      final down = canGoDown &&
          (above.isEmpty ||
              _movesRng.nextDouble() <
                  CareerLevelGates.holdMovesDownProbability);
      if (!down && above.isEmpty) break;
      final to = down ? Position.full : above[_movesRng.nextInt(above.length)];
      final room = slot - excursionLeg(hold, to).inMilliseconds * 2 / 1000;
      if (room <= 0) continue;
      final at = 1.5 + i * slot + _movesRng.nextDouble() * room;
      out.add(HoldMove(
        kind: HoldMoveKind.excursion,
        at: (at * 10).round() / 10,
        to: to,
      ));
    }
    return out;
  }

  /// Retourne l'`UnlockKey` requise pour jouer [draft], `null` si l'action
  /// est libre par défaut. Le mapping se base sur les milestones existantes
  /// (cf. `assets/career/milestones.json`).
  // _unlockKeyFor, _stepDownOne, _lubricationCapDelta, _deepestOf et
  // _isUnlocked + _finalUnlocked vivent désormais dans
  // `career_session_generator_humiliation.dart` (`HumiliationGates`).
  // Adaptateurs d'instance pour ceux qui restent appelés directement :

  /// Adaptateurs d'instance pour `HumiliationGates` : injectent
  /// `_config.anatomy`, `_state.unlockedKeys` et la projection salive `_state.salivaSim.value`
  /// pour garder les call sites brefs (un seul argument au lieu de quatre).
  bool _isUnlocked(StepDraft d) => HumiliationGates.isUnlocked(
        d,
        anatomy: _config.anatomy,
        unlockedKeys: _state.unlockedKeys,
        rules: _rules,
      );

  // `_finalUnlocked` n'est plus appelé depuis l'instance (consommé par
  // `FinalPicker` qui appelle directement `HumiliationGates.finalUnlocked`).
  // Plus d'adaptateur ici.

  /// Adaptateur d'instance pour `HumiliationGates.enforceRequired` : injecte
  /// `_config.anatomy`, `_state.unlockedKeys`, la salive courante, et le callback de
  /// clamp capacité (qui reste sur l'instance car il consulte `_config.capProfile`).
  StepDraft _enforceHumiliationRequired(StepDraft draft, double available) =>
      HumiliationGates.enforceRequired(
        draft,
        available,
        clampToCapability: _clampToCapability,
        anatomy: _config.anatomy,
        unlockedKeys: _state.unlockedKeys,
        saliva: _state.salivaSim.value,
        rules: _rules,
      );

  /// Tire une phrase pour [mode]/[tier] en évitant la même qu'au step
  /// précédent (`_state.lastText`). Quelques essais suffisent : si la banque ne
  /// contient qu'une seule entrée pour ce couple, on accepte la répétition.
  ///
  /// Si [context] est fourni, le filtrage par contraintes de la
  /// [PhraseEntry] est appliqué (profondeur min/max, BPM min/max). Pour
  /// les call sites qui manipulent un `StepDraft`, utiliser
  /// [_pickPhraseForDraft] qui calcule le contexte automatiquement.
  ///
  /// **Auto-bump par obédiance** : plus l'obédiance lifetime est haute,
  /// plus la coach pioche dans les tiers durs. Tu obéis bien → on durcit
  /// le ton. Le bump n'affecte pas les tiers `boost` et `finale` (qui ont
  /// leur dramaturgie propre, indépendante de l'obédiance).
  /// - obed ≥ 30 : `soft` → `medium` à 30 %
  /// - obed ≥ 80 : `soft` → `medium` à 70 % ; `medium` → `hard` à 30 %
  /// - obed ≥ 150 : `soft` → `medium` à 90 % ; `medium` → `hard` à 60 %
  ///
  /// Si le tier ciblé n'a pas de phrase pour ce mode, le `pickFor` retombe
  /// transparentement sur le tier d'origine — pas de risque de chaîne vide.
  String _pickPhrase(
    PhraseBank bank,
    SessionMode mode,
    String tier, {
    PhraseContext? context,
  }) {
    final effectiveTier = _bumpTierByObedience(tier);
    for (var i = 0; i < 4; i++) {
      final phrase = bank.pickFor(mode, effectiveTier, _rng, context: context);
      if (phrase.isEmpty || phrase != _state.lastText) return phrase;
    }
    return bank.pickFor(mode, effectiveTier, _rng, context: context);
  }

  /// Variante de [_pickPhrase] qui extrait le contexte (profondeur, BPM)
  /// depuis un draft de step. Permet aux phrases tier d'être filtrées par
  /// les contraintes (« nez collé » réservé à `to=full`, « respire par le
  /// nez » réservé à `to ≤ mid`, etc.).
  String _pickPhraseForDraft(
    PhraseBank bank,
    StepDraft draft,
    String tier,
  ) {
    return _pickPhrase(
      bank,
      draft.mode,
      tier,
      context: PhraseContext(
        mode: draft.mode,
        depth: draft.to ?? draft.from,
        bpm: draft.bpm,
      ),
    );
  }

  /// Bump conditionnel d'un tier de phrase selon `_config.obedience` et
  /// l'escalade `_config.intense` (Supplier/Encore). Cf. doc de
  /// `_pickPhrase`. Ne touche pas aux tiers `boost`/`finale`.
  ///
  /// **Bump intense** : quand la joueuse a réclamé plus dur via Supplier
  /// ou Encore, on retire toute douceur — `soft → medium` à 100 %,
  /// `medium → hard` à 60 %. Cumulé via "le plus dur gagne" avec le bump
  /// obédiance qui pourrait être plus prudent à obédiance basse.
  String _bumpTierByObedience(String tier) {
    if (tier == 'boost' || tier == 'finale') return tier;
    final obed = _config.obedience;
    final intense = _config.intense;
    final roll = _rng.nextDouble();
    if (tier == 'soft') {
      double pSoftToMedium;
      if (intense) {
        pSoftToMedium = 1.0;
      } else if (obed >= 150) {
        pSoftToMedium = 0.90;
      } else if (obed >= 80) {
        pSoftToMedium = 0.70;
      } else if (obed >= 30) {
        pSoftToMedium = 0.30;
      } else {
        return tier;
      }
      return roll < pSoftToMedium ? 'medium' : tier;
    }
    if (tier == 'medium') {
      double pMediumToHard;
      if (intense) {
        pMediumToHard = 0.60;
      } else if (obed >= 150) {
        pMediumToHard = 0.60;
      } else if (obed >= 80) {
        pMediumToHard = 0.30;
      } else {
        return tier;
      }
      return roll < pMediumToHard ? 'hard' : tier;
    }
    return tier;
  }
}

/// Bundle des paramètres « figés pour la session » consommés par les helpers
/// de phase de [CareerSessionGenerator.generate]. Construit une seule fois
/// au début de l'appel après que tous les paramètres dérivés sont calculés
/// (`effectiveDuration`, `intensityFloor`, `boostsCount`, `genUntil`…).
///
/// Évite de répéter les mêmes 6-8 args (`cfg`, `bank`, `effectiveDuration`,
/// `encoreChainIndex`, `steps`, `profile`…) dans la signature de chaque
/// helper. Les helpers piochent ce dont ils ont besoin via `ctx.x`.
///
/// **Pas inclus** : le curseur live `(time, stamina)`. Ces deux scalaires
/// sont threadés via record return values pour séparer ce qui est *fixé*
/// (ctx) de ce qui *évolue à chaque step* (cursor).
///
/// **Pas dupliqué depuis `_config`** : `level`, `includeHand`, `obedience`
/// vivent dans `SessionConfig` (immuable). Les helpers ont `this` donc
/// y accèdent via `_config.x` — pas la peine de les copier ici.
///
/// **Mutables internes** : [steps] et [profile] sont des `List` mutées en
/// place par les helpers. Le DTO les expose comme `final` (la référence
/// liste ne change pas), mais le contenu est l'accumulateur de la séance.
