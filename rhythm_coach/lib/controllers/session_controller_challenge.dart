part of 'session_controller.dart';

// Les extensions Dart ne portent pas de champs : l'état du défi vit sur `SessionController`.

const int _challengeCountdownDurationSec = 3;

const int _postChallengeBreathSeconds = 10;

enum ChallengeHapticKind {
  light,

  heavy,
}

typedef _ChallengeHapticKind = ChallengeHapticKind;

/// BPM borné à la plage du [BeepEngine] : `bpmEnd` n'est jamais vérifié
/// contre ce que le moteur a joué, le créditer brut referme une boucle
/// divergente.
@visibleForTesting
double challengeReachedValue(Challenge ch, {required int extensionsCount}) {
  switch (ch.kind) {
    case ChallengeAxisKind.duration:
      return (ch.targetThreshold + extensionsCount * ch.extensionSeconds)
          .toDouble();
    case ChallengeAxisKind.bpm:
      return (ch.bpmEnd ?? ch.bpm ?? ch.targetThreshold)
          .clamp(BeepEngine.kMinBpm, BeepEngine.kMaxBpm)
          .toDouble();
    case ChallengeAxisKind.depthCran:
      return ch.targetThreshold.toDouble();
  }
}

/// BPM borné : `HumiliationScale` est quadratique en BPM, une cible non bornée y pose un plancher à quatre chiffres.
@visibleForTesting
double challengeHumiliationFloor(Challenge ch, {required int extensionsCount}) {
  final int durationReached;
  final int? bpmReached;
  switch (ch.kind) {
    case ChallengeAxisKind.duration:
      durationReached =
          ch.targetThreshold + extensionsCount * ch.extensionSeconds;
      bpmReached = ch.bpm;
      break;
    case ChallengeAxisKind.bpm:
      durationReached = ch.nominalDurationSeconds;
      bpmReached =
          (ch.bpmEnd ?? ch.bpm)?.clamp(BeepEngine.kMinBpm, BeepEngine.kMaxBpm);
      break;
    case ChallengeAxisKind.depthCran:
      durationReached = ch.nominalDurationSeconds;
      bpmReached = ch.bpm;
      break;
  }
  return HumiliationScale.requiredFor(
    mode: ch.mode,
    from: ch.from,
    to: ch.to,
    bpm: bpmReached,
    duration: durationReached,
  );
}

class _CompletedChallengeRecord {
  final Challenge challenge;
  final ChallengeOutcome outcome;
  final int extensionsCount;

  const _CompletedChallengeRecord({
    required this.challenge,
    required this.outcome,
    required this.extensionsCount,
  });
}

extension ChallengeOrchestrator on SessionController {
  ChallengePhase get challengePhase => _challengePhase;
  int get challengeExtensionsCount => _challengeExtensionsCount;
  ChallengeOutcome? get challengeOutcome => _challengeOutcome;
  String? get challengeCurrentText => _challengeCurrentText;
  Challenge? get activeChallenge => _activeChallenge;
  int? get challengeCountdownStartedAtSec => _challengeCountdownStartedAtSec;

  bool get isChallengeActive =>
      _challengePhase != ChallengePhase.none &&
      _challengePhase != ChallengePhase.ended;

  bool get _inPostChallengeBreath {
    final until = _postChallengeBreathRealEndSec;
    return until != null && _realSec.toInt() < until;
  }

  int? get postChallengeBreathUntilSec => _inPostChallengeBreath
      ? (_activeChallengeTriggerSec ?? elapsedSeconds)
      : null;

  /// Sur `_realSec` : la timeline de séance est gelée pendant le défi.
  int? get challengeCountdownDigit {
    if (_challengePhase != ChallengePhase.countdown) return null;
    final start = _challengeCountdownStartedAtSec;
    if (start == null) return null;
    final elapsedInCountdown = _realSec.toInt() - start;
    final digit = _challengeCountdownDurationSec - elapsedInCountdown;
    if (digit < 1 || digit > _challengeCountdownDurationSec) return null;
    return digit;
  }

  String? _fallbackChallengeText(Challenge ch, String tier) {
    final l10n = _appLocalizations;
    if (l10n == null) return null;
    switch (tier) {
      case 'attempt':
        if (ch.isTutorial && ch.axis == CapabilityAxis.holdThroatStreak) {
          return l10n.challengeAttemptTutorialHoldThroat;
        }
        return l10n.challengeAttemptDefault;
      case 'extension':
        return l10n.challengeExtensionDefault;
      case 'success':
        return l10n.challengeSuccessDefault;
      case 'stop':
        return l10n.challengeStopDefault;
      case 'fail':
        return l10n.challengeFailDefault;
      case 'skip':
        return l10n.challengeSkipDefault;
      default:
        return null;
    }
  }

  String? challengeObjectiveText() {
    final ch = _activeChallenge;
    final l10n = _appLocalizations;
    if (ch == null || l10n == null) return null;
    final t = ch.targetThreshold;
    final crossings = ch.targetCrossings;
    switch (ch.axis) {
      case CapabilityAxis.holdThroatStreak:
        return l10n.challengeBannerHoldThroat(t);
      case CapabilityAxis.holdFullStreak:
        return l10n.challengeBannerHoldFull(t);
      case CapabilityAxis.gorgeApneeStreak:
        return l10n.challengeBannerGorgeApnee;
      case CapabilityAxis.gorgeEngagementStreak:
        return l10n.challengeBannerGorgeEngagement;
      case CapabilityAxis.gorgeCrossingsBpmThroat:
        return crossings != null
            ? l10n.challengeBannerGorgeCrossingsThroat(crossings, t)
            : l10n.challengeBannerRhythmThroat(t);
      case CapabilityAxis.gorgeCrossingsBpmFull:
        return crossings != null
            ? l10n.challengeBannerGorgeCrossingsFull(crossings, t)
            : l10n.challengeBannerRhythmFull(t);
      case CapabilityAxis.rhythmBpmCeilShallow:
        return l10n.challengeBannerRhythmShallow(t);
      case CapabilityAxis.rhythmBpmCeilThroat:
        return l10n.challengeBannerRhythmThroat(t);
      case CapabilityAxis.rhythmBpmCeilFull:
        return l10n.challengeBannerRhythmFull(t);
      case CapabilityAxis.rhythmDepthMax:
        return l10n.challengeBannerDepthMax;
      case CapabilityAxis.rhythmMotionStreak:
        return l10n.challengeBannerMotionStreak(t);
      case CapabilityAxis.effortNoBreathStreak:
        return l10n.challengeBannerNoBreathStreak(t);
      case CapabilityAxis.noswallowStreak:
        return l10n.challengeBannerNoSwallowStreak(t);
      case CapabilityAxis.biffleStreak:
        return l10n.challengeBannerBiffleStreak(t);
      case CapabilityAxis.biffleBpmMax:
        return l10n.challengeBannerBiffle(t);
      // ignore: no_default_cases
      default:
        if (ch.mode == SessionMode.hold) {
          return l10n.challengeBannerHoldGeneric(t);
        }
        return l10n.challengeBannerGeneric;
    }
  }

  /// Sur la fenêtre de déclenchement, pas sur la consommation des steps : un craquage peut l'interrompre.
  void _updateChallengePhase() {
    if (_session.challenges.isEmpty) return;
    final phase = _challengePhase;
    if (phase == ChallengePhase.ended && !_inPostChallengeBreath) {
      _activeChallenge = null;
      _activeChallengeIndex = -1;
      _challengeOutcome = null;
      _challengeExtensionsCount = 0;
      _challengeStepStartedAtSec = null;
      _challengeAtSeuilStartedAtSec = null;
      _challengeCountdownStartedAtSec = null;
      _challengeCountdownLastDigitSpoken = -1;
      _challengeCurrentText = null;
      _challengeSpokenText = null;
      _segmentBuilder = null;
      _currentChallengeSegment = null;
      // Pas de `forceSwallow` : comme un step qui lève l'interdiction sans dire « avale tout ».
      if (_challengeSavedSwallowMode != null) {
        _swallowMode = _challengeSavedSwallowMode!;
        _challengeSavedSwallowMode = null;
      }
      _challengePhase = ChallengePhase.none;
    }
    final t = elapsedSeconds;
    if (_challengePhase == ChallengePhase.none) {
      // Borne sur la plus courte des deux listes : une exception dans le ticker gèlerait la séance.
      final armable = min(
          _session.challenges.length, _session.challengeTriggerTimes.length);
      if (kDebugMode &&
          !_challengeListMismatchLogged &&
          _session.challenges.length != _session.challengeTriggerTimes.length) {
        _challengeListMismatchLogged = true;
        debugPrint('[SessionController] défis désalignés : '
            '${_session.challenges.length} défis pour '
            '${_session.challengeTriggerTimes.length} trigger times — '
            'les défis au-delà du rang $armable ne seront jamais armés');
      }
      for (var i = 0; i < armable; i++) {
        if (_completedChallengeIndices.contains(i)) continue;
        final triggerStart = _session.challengeTriggerTimes[i];
        final triggerEnd = triggerStart + kChallengeBreathDurationSeconds;
        if (t < triggerStart || t >= triggerEnd) continue;
        final ch = _session.challenges[i];
        _activeChallengeIndex = i;
        _activeChallenge = ch;
        _challengePhase = ChallengePhase.breath;
        _challengeCurrentText = _pickChallengePhrase(ch, 'attempt') ??
            _fallbackChallengeText(ch, 'attempt');
        _speakChallengePhraseIfAny();
        return;
      }
      return;
    }
    final ch = _activeChallenge;
    if (ch == null) return;
    // Sur `_realSec` : la timeline est gelée pendant le défi, `elapsedSeconds` n'y avance pas.
    final r = _realSec.toInt();
    if (_challengePhase == ChallengePhase.countdown) {
      final countdownStart = _challengeCountdownStartedAtSec;
      if (countdownStart != null) {
        final elapsedInCountdown = r - countdownStart;
        _maybeSpeakCountdownDigit(elapsedInCountdown);
        if (elapsedInCountdown >= _challengeCountdownDurationSec) {
          _challengePhase = ChallengePhase.live;
          _challengeCurrentText = null;
          _challengeSpokenText = null;
          _challengeCrossingsCount = 0;
          _startChallengeStreaming(ch);
        }
      }
      return;
    }
    if (_challengeStepStartedAtSec == null) return;
    final elapsedInStep = r - _challengeStepStartedAtSec!;
    final target = ch.targetThreshold;
    if (phase == ChallengePhase.atSeuil) {
      final currentSegment = _currentChallengeSegment;
      if (currentSegment != null) {
        final segDur = currentSegment.duration ?? 0;
        if (segDur > 0 && elapsedInStep >= segDur) {
          _advanceChallengeSegment(r);
        }
      }
      final newExt = _deriveChallengeExtensionsCount();
      if (newExt > _challengeExtensionsCount) {
        _challengeExtensionsCount = newExt;
        _emitChallengeHaptic(_ChallengeHapticKind.light);
        _notify();
      }
      return;
    }
    // Garde sur `live` : `_challengeStepStartedAtSec` survit à `ended` pendant le souffle post-défi.
    if (phase != ChallengePhase.live) return;
    final crossingsTarget = ch.targetCrossings;
    final crossingsReached =
        crossingsTarget != null && _challengeCrossingsCount >= crossingsTarget;
    if (crossingsReached) {
      _enterChallengeAtSeuil(ch, r);
      return;
    }
    // À chaque tick : `thresholdReached` peut basculer en plein segment.
    if (_segmentBuilder?.thresholdReached ?? false) {
      _enterChallengeAtSeuil(ch, r);
      return;
    }
    final currentSegment = _currentChallengeSegment;
    if (currentSegment != null) {
      final segDur = currentSegment.duration ?? 0;
      if (segDur > 0 && elapsedInStep >= segDur) {
        _advanceChallengeSegment(r);
        return;
      }
    }
    if (ch.kind == ChallengeAxisKind.duration && elapsedInStep >= target) {
      _enterChallengeAtSeuil(ch, r);
    }

    // Une phrase de défi posée pendant que le TTS parlait n'a pas été dite : la dire dès qu'il se libère.
    if (_challengeCurrentText != null &&
        _challengeCurrentText != _challengeSpokenText) {
      _speakChallengePhraseIfAny();
    }
  }

  void _failChallengeLive() {
    final countdownStart = _challengeCountdownStartedAtSec;
    if (_activeChallenge?.axis == CapabilityAxis.noswallowStreak &&
        countdownStart != null) {
      _capabilityTracker?.creditNoswallowSeconds(
        _realSec.toInt() - countdownStart - _challengeCountdownDurationSec,
      );
    }
    _capabilityTracker?.onFail();
    _completeChallenge(ChallengeOutcome.fail);
    _emitChallengeHaptic(_ChallengeHapticKind.heavy);
  }

  void _bankChallengeFromAtSeuil() {
    _challengeExtensionsCount = _deriveChallengeExtensionsCount();
    final outcome = _challengeExtensionsCount > 0
        ? ChallengeOutcome.extendedSuccess
        : ChallengeOutcome.netSuccess;
    _completeChallenge(outcome);
  }

  void _emitChallengeHaptic(_ChallengeHapticKind kind) {
    final cb = onChallengeHaptic;
    if (cb == null) return;
    cb(kind);
  }

  void triggerChallengePass() {
    if (_challengePhase != ChallengePhase.breath) return;
    _completeChallenge(ChallengeOutcome.skipped);
  }

  void onChallengeTapGo() {
    if (_challengePhase != ChallengePhase.breath) return;
    if (_activeChallengeIndex < 0) return;
    _enterChallengeCountdown();
    _notify();
  }

  void onChallengeTapStop() {
    final phase = _challengePhase;
    if (phase == ChallengePhase.atSeuil) {
      _bankChallengeFromAtSeuil();
      return;
    }
    if (phase == ChallengePhase.live) {
      _failChallengeLive();
      return;
    }
  }

  int _deriveChallengeExtensionsCount() {
    final ch = _activeChallenge;
    if (ch == null) return 0;
    final at = _challengeAtSeuilStartedAtSec;
    if (at == null) return 0;
    final tenu = _realSec.toInt() - at;
    if (tenu <= 0) return 0;
    final step = ch.extensionSeconds;
    if (step <= 0) return 0;
    return tenu ~/ step;
  }

  /// Coupe le TTS : tant qu'il parle, le décompte sauterait ses chiffres.
  void _enterChallengeCountdown() {
    if (_challengePhase != ChallengePhase.breath) return;
    unawaited(_tts.stop());
    _challengePhase = ChallengePhase.countdown;
    _challengeCountdownStartedAtSec = _realSec.toInt();
    _challengeCountdownLastDigitSpoken = -1;
    _challengeCurrentText = null;
    _challengeSpokenText = null;
  }

  void _maybeSpeakCountdownDigit(int elapsedInCountdown) {
    final digit = _challengeCountdownDurationSec - elapsedInCountdown;
    if (digit < 1 || digit > _challengeCountdownDurationSec) return;
    if (_challengeCountdownLastDigitSpoken == digit) return;
    _challengeCountdownLastDigitSpoken = digit;
    if (_tts.isSpeaking) return;
    _speakScripted(digit.toString(), trackForDisplay: false);
  }

  void _completeChallenge(ChallengeOutcome outcome) {
    if (_challengePhase == ChallengePhase.ended) return;
    _traceMoment('challengeEnd', {
      if (_activeChallenge != null) 'axis': _activeChallenge!.axis.storageKey,
      'outcome': outcome.name,
    });
    _challengeOutcome = outcome;
    _challengePhase = ChallengePhase.ended;
    final ch = _activeChallenge;
    if (_activeChallengeIndex >= 0) {
      _completedChallengeIndices.add(_activeChallengeIndex);
    }
    if (ch != null) {
      _completedChallenges.add(_CompletedChallengeRecord(
        challenge: ch,
        outcome: outcome,
        extensionsCount: _challengeExtensionsCount,
      ));
    }
    if (ch != null) {
      final tier = switch (outcome) {
        ChallengeOutcome.fail => 'fail',
        ChallengeOutcome.netSuccess => 'stop',
        ChallengeOutcome.extendedSuccess => 'success',
        ChallengeOutcome.skipped => 'skip',
      };
      final closingText =
          _pickChallengePhrase(ch, tier) ?? _fallbackChallengeText(ch, tier);
      _challengeCurrentText = closingText;
      // Aussi sur `_lastSpokenResolvedText` : la phrase peut ne pas être dite (TTS occupé), l'affichage retomberait sur celle d'avant le défi.
      if (closingText != null && closingText.isNotEmpty) {
        _lastSpokenResolvedText = _tts.resolveText(closingText);
      }
      _speakChallengePhraseIfAny();
      // Crédit explicite : la timeline est gelée pendant le défi, `_accrueHoldSecond` n'y compte rien.
      if (outcome == ChallengeOutcome.netSuccess ||
          outcome == ChallengeOutcome.extendedSuccess) {
        final reached = challengeReachedValue(
          ch,
          extensionsCount: _challengeExtensionsCount,
        );
        _capabilityTracker?.recordChallengeReached(ch.axis, reached);
      }
    }
    _startPostChallengeBreath();
    _notify();
    // Ici et pas au `_finish` : la suite de la séance doit déjà voir les déblocages du défi.
    unawaited(_finalizeChallengeAcquittals());
    if (ch != null) {
      onChallengeOutcome?.call(ch, outcome);
    }
  }

  Future<void> _finalizeChallengeAcquittals() async {
    final beforeUnlocks = Set<UnlockKey>.from(_unlockedKeys);
    await _acquitMilestonesViaChallenge();
    await _consumeShowcaseIfMatched();
    final updated = milestoneService.acquiredUnlockKeys();
    final expanded = updated.length != beforeUnlocks.length ||
        !updated.containsAll(beforeUnlocks);
    if (!expanded) return;
    _unlockedKeys = Set<UnlockKey>.from(updated);
    _notify();
    // La suite a été composée avec les déblocages d'avant le défi : sans régénération, elle n'use pas des nouveaux.
    final cb = onPostChallengeRegen;
    if (cb == null) return;
    if (_state != SessionState.running) return;
    await cb(this);
  }

  void _startPostChallengeBreath() {
    _excisChallengeFromSession();
    _postChallengeBreathRealEndSec =
        _realSec.toInt() + _postChallengeBreathSeconds;
    // `_lastConfigStep` n'est pas changé : le step suivant de la timeline reconfigure le moteur.
    if (!_released) {
      const breath = SessionStep(
        time: 0,
        mode: SessionMode.breath,
        duration: _postChallengeBreathSeconds,
      );
      _beep.applyStep(breath, session.defaultMode);
      _traceStep(breath, SessionTraceSource.challengeBreath);
      _pickBackground(BackgroundContext(
        mode: SessionMode.breath.name,
        coach: _coachTag,
        tier: SessionController.backgroundTierFor(elapsedSeconds, _session),
      ));
      _syncAmbienceToCurrentMode();
    }
  }

  void _startChallengeStreaming(Challenge challenge) {
    _traceMoment('challengeStart', {'axis': challenge.axis.storageKey});
    final builder = builderForAxis(challenge.axis)
      ..start(
        challenge: challenge,
        profile: _capabilityProfile,
        unlocks: _unlockedKeys,
        rng: _random,
      );
    _segmentBuilder = builder;
    _currentChallengeSegment = null;
    if (challenge.axis == CapabilityAxis.noswallowStreak) {
      _challengeSavedSwallowMode = _swallowMode;
      _swallowMode = SwallowMode.forbidden;
    }
    _advanceChallengeSegment(_realSec.toInt());
  }

  void _advanceChallengeSegment(int nowRealSec) {
    final builder = _segmentBuilder;
    if (builder == null) return;
    final next = builder.next();
    if (next == null) {
      // Sinon le tick redemanderait un segment à chaque tour.
      _currentChallengeSegment = null;
      if (builder.thresholdReached) {
        final ch = _activeChallenge;
        if (ch != null) _enterChallengeAtSeuil(ch, nowRealSec);
      }
      return;
    }
    _currentChallengeSegment = next;
    _challengeStepStartedAtSec = nowRealSec;
    if (_released) return;
    _beep.applyStep(next, _session.defaultMode);
    _traceStep(next, SessionTraceSource.challenge);
    _pickBackground(_buildChallengeBackgroundContext(next));
    _configApplied = true;
    _lastConfigStep = next;
    if (!_session.noStats) {
      _stats.markModeUsed(next.mode ?? _session.defaultMode);
    }
    _trackConfigStep(next);
    _armHoldVerifierIfHoldStep(next);
    _syncAmbienceToCurrentMode();
  }

  void _enterChallengeAtSeuil(Challenge ch, int nowRealSec) {
    if (_challengePhase == ChallengePhase.atSeuil) return;
    _challengePhase = ChallengePhase.atSeuil;
    _challengeAtSeuilStartedAtSec = nowRealSec;
    if (!ch.isExploratory) {
      _challengeCurrentText = _pickChallengePhrase(ch, 'extension') ??
          _fallbackChallengeText(ch, 'extension');
      _speakChallengePhraseIfAny();
    }
    _emitChallengeHaptic(_ChallengeHapticKind.light);
  }

  /// Même décalage que l'enveloppe réservée par le générateur (`kChallengeBreathDurationSeconds` + `nominalDurationSeconds`).
  void _excisChallengeFromSession() {
    if (_activeChallengeIndex < 0) return;
    if (_activeChallengeIndex >= _session.challengeTriggerTimes.length) {
      return;
    }
    final triggerStart = _session.challengeTriggerTimes[_activeChallengeIndex];
    final ch = _activeChallenge;
    if (ch == null) return;
    final reservedStepDur = ch.nominalDurationSeconds;
    final shift = kChallengeBreathDurationSeconds + reservedStepDur;
    if (shift <= 0) return;
    final breathStart = triggerStart;
    final endOfChallenge = triggerStart + shift;

    int? shiftLate(int? t) {
      if (t == null) return null;
      if (t < endOfChallenge) return t;
      return t - shift;
    }

    final newSteps = <SessionStep>[];
    for (final s in _session.steps) {
      if (s.time >= breathStart && s.time < endOfChallenge) {
        continue;
      }
      if (s.time < breathStart) {
        newSteps.add(s);
        continue;
      }
      newSteps.add(s.rebased(s.time - shift));
    }

    _session = Session(
      id: _session.id,
      name: _session.name,
      description: _session.description,
      durationSeconds: _session.durationSeconds - shift,
      defaultMode: _session.defaultMode,
      steps: newSteps,
      intro: _session.intro,
      lang: _session.lang,
      milestoneId: _session.milestoneId,
      milestoneStartTime: shiftLate(_session.milestoneStartTime),
      milestoneDurationSeconds: _session.milestoneDurationSeconds,
      secondMilestoneId: _session.secondMilestoneId,
      secondMilestoneStartTime: shiftLate(_session.secondMilestoneStartTime),
      secondMilestoneDurationSeconds: _session.secondMilestoneDurationSeconds,
      finalMilestoneId: _session.finalMilestoneId,
      finalMilestoneStartTime: shiftLate(_session.finalMilestoneStartTime),
      finalMilestoneDurationSeconds: _session.finalMilestoneDurationSeconds,
      finalCategory: _session.finalCategory,
      silentFinishStartTime: shiftLate(_session.silentFinishStartTime),
      finalStepTime: shiftLate(_session.finalStepTime),
      noStats: _session.noStats,
      initialPose: _session.initialPose,
      // Sans ce report, `breaks` retombe à `const []` ; longueur et ordre gardés : `_nextBreakIndex` y pointe.
      breaks: [
        for (final b in _session.breaks)
          ScriptedBreak(
            time: shiftLate(b.time)!,
            durationSeconds: b.durationSeconds,
            newPose: b.newPose,
            orders: b.orders,
          ),
      ],
      postureChanges: [
        for (final c in _session.postureChanges)
          PostureChange(time: shiftLate(c.time)!, pose: c.pose),
      ],
      // Listes parallèles indexées par position : garder tous les défis, décaler seulement les déclencheurs suivants.
      challenges: _session.challenges,
      challengeTriggerTimes: [
        for (final t in _session.challengeTriggerTimes) shiftLate(t)!,
      ],
    );

    _nextStepIndex = 0;
    for (var i = 0; i < newSteps.length; i++) {
      if (newSteps[i].time > elapsedSeconds) break;
      _nextStepIndex = i + 1;
    }
  }

  String? _pickChallengePhrase(Challenge ch, String tier) {
    final bank = _phraseBank;
    if (bank == null) return null;
    return bank.pickChallengePhrase(ch.axisStorageKey, tier, _random);
  }

  void _speakChallengePhraseIfAny() {
    final text = _challengeCurrentText;
    if (text == null || text.isEmpty) return;
    if (text == _challengeSpokenText) return;
    if (_tts.isSpeaking) return;
    _challengeSpokenText = text;
    _speakScripted(text);
  }

  /// Axe durée : la valeur de référence du défi, même si « JE M'ARRÊTE » a coupé une prolongation.
  Future<void> _acquitMilestonesViaChallenge() async {
    final ch = _activeChallenge;
    final outcome = _challengeOutcome;
    if (ch == null || outcome == null) return;
    if (outcome != ChallengeOutcome.netSuccess &&
        outcome != ChallengeOutcome.extendedSuccess) {
      return;
    }
    final profile = _capabilityProfile;
    if (profile == null) return;
    final double reached;
    switch (ch.kind) {
      case ChallengeAxisKind.duration:
        reached = (ch.targetThreshold +
                _challengeExtensionsCount * ch.extensionSeconds)
            .toDouble();
        break;
      case ChallengeAxisKind.bpm:
      case ChallengeAxisKind.depthCran:
        reached = ch.targetThreshold.toDouble();
        break;
    }
    // Avec les déblocages provisoires de la séance : un jalon en cours n'est pas encore consolidé.
    final acquittable = milestoneService.milestonesAcquittableByChallenge(
      axis: ch.axis,
      reached: reached,
      profile: profile,
      acquiredUnlocks: milestoneService.effectiveUnlockKeysForChallenge(),
      playerLevel: _careerLevel,
    );
    for (final m in acquittable) {
      await milestoneService.markCompletedViaChallenge(m.id);
    }
    // L'acquittement a pu s'appuyer sur un déblocage provisoire : consolider ses parents.
    if (acquittable.isNotEmpty) {
      await milestoneService.consolidatePrerequisites();
    }
  }

  Future<void> _consumeShowcaseIfMatched() async {
    final svc = _specializationService;
    if (svc == null) return;
    final ch = _activeChallenge;
    if (ch == null || _challengeOutcome == null) return;
    final branch = ch.branch;
    if (branch == null) return;
    final head = await svc.peekShowcase();
    if (head != branch) return;
    await svc.consumeShowcase(branch);
  }

  void _applyChallengeOutcome() {
    // Le défi courant aussi : `_finish` peut passer entre `ended` et son enregistrement.
    if (_challengeOutcome != null &&
        _activeChallengeIndex >= 0 &&
        !_completedChallengeIndices.contains(_activeChallengeIndex)) {
      final ch = _activeChallenge;
      if (ch != null) {
        _completedChallenges.add(_CompletedChallengeRecord(
          challenge: ch,
          outcome: _challengeOutcome!,
          extensionsCount: _challengeExtensionsCount,
        ));
        _completedChallengeIndices.add(_activeChallengeIndex);
      }
    }
    for (final record in _completedChallenges) {
      final isExploratory = record.challenge.isExploratory;
      switch (record.outcome) {
        case ChallengeOutcome.netSuccess:
          if (!isExploratory) {
            _humiliation.onChallengeNetSuccess();
            _obedience.onChallengeNetSuccess();
            _raiseHumiliationFloorFromRecord(record);
          }
          break;
        case ChallengeOutcome.extendedSuccess:
          if (!isExploratory) {
            _humiliation.onChallengeNetSuccess();
            _obedience.onChallengeNetSuccess();
          }
          for (var i = 0; i < record.extensionsCount; i++) {
            _humiliation.onChallengeExtension();
            _obedience.onChallengeExtension();
          }
          _raiseHumiliationFloorFromRecord(record);
          break;
        case ChallengeOutcome.fail:
          break;
        case ChallengeOutcome.skipped:
          _obedience.onChallengeSkip();
          break;
      }
    }
  }

  void _raiseHumiliationFloorFromRecord(_CompletedChallengeRecord record) {
    _humiliation.raiseCareerFloor(challengeHumiliationFloor(
      record.challenge,
      extensionsCount: record.extensionsCount,
    ));
  }
}
