part of 'session_controller.dart';

// L'horloge de séance tourne pendant un break, contrairement au flow fail :
// pilotage par tick, sans flow async. L'état vit sur `SessionController`.

extension BreakSequencer on SessionController {
  void _updateBreakPhase() {
    _waitForResumePhrase();
    final breaks = _session.breaks;
    if (breaks.isEmpty) return;
    final now = elapsedSeconds;

    if (_breakActive) {
      if (now >= _activeBreak!.endTime) {
        _exitBreak();
      } else {
        _maybeFireBreakOrder();
      }
      return;
    }

    if (_nextBreakIndex >= breaks.length) return;
    final next = breaks[_nextBreakIndex];
    if (now >= next.endTime) {
      // Fenêtre dépassée par un saut de timeline : geler après coup n'a pas de sens.
      _nextBreakIndex++;
      return;
    }
    if (now >= next.time) {
      _enterBreak(next);
    }
  }

  /// Une seule phrase : celle de la pose couperait celle d'entrée.
  void _enterBreak(ScriptedBreak b) {
    _breakActive = true;
    _activeBreak = b;
    _nextBreakIndex++;
    _breakOrderLastAtSec = elapsedSeconds;
    _breakOrderInterval = _pickBreakOrderInterval();
    _disarmHoldVerifier();
    unawaited(_beep.pause());
    final newPose = b.newPose;
    _traceMoment('break', {if (newPose != null) 'pose': newPose.name});
    if (newPose != null) _currentPose = newPose;
    final bank = _phraseBank;
    final phrase = newPose != null
        ? (bank?.pickPostureChange(newPose, _random) ??
            bank?.pickBreakEntry(_random))
        : bank?.pickBreakEntry(_random);
    if (phrase != null) _speakScripted(phrase);
    if (newPose != null && newPose != Posture.free) _enterAwaitReady();
    _notify();
  }

  void _maybeFireBreakOrder() {
    final bank = _phraseBank;
    if (bank == null) return;
    final now = elapsedSeconds;
    if (now - _breakOrderLastAtSec < _breakOrderInterval) return;
    if (_tts.isSpeaking) return;
    final order = bank.pickBreakOrder(_random);
    if (order == null) return;
    _breakOrderLastAtSec = now;
    _breakOrderInterval = _pickBreakOrderInterval();
    _speakScripted(order);
  }

  /// Le saut fait tomber le gel de posture : une mise en place non validée
  /// est réclamée à nouveau.
  void skipBreak() {
    final b = _activeBreak;
    if (!_breakActive || b == null) return;
    final stillPlacing = awaitingPostureReady;
    final end = Duration(seconds: b.endTime);
    if (elapsed < end) _timelineOffset += end - elapsed;
    _exitBreak();
    if (stillPlacing) _enterAwaitReady();
  }

  /// Un changement dont le step a déjà été consommé par un saut de timeline
  /// est abandonné : sinon la séance resterait muette.
  void _updatePostureChange() {
    final changes = _session.postureChanges;
    if (_nextPostureChangeIndex >= changes.length) return;
    if (isTimelineFrozen || _failActive) return;
    final change = changes[_nextPostureChangeIndex];
    if (elapsedSeconds < change.time) return;
    _nextPostureChangeIndex++;
    final steps = _session.steps;
    if (_nextStepIndex >= steps.length ||
        steps[_nextStepIndex].time > change.time) {
      return;
    }
    _currentPose = change.pose;
    _traceMoment('posture', {'pose': change.pose.name});
    _disarmHoldVerifier();
    unawaited(_beep.pause());
    final phrase = _phraseBank?.pickPostureChange(change.pose, _random);
    if (phrase != null) _speakScripted(phrase);
    _enterAwaitReady();
  }

  int _pickBreakOrderInterval() =>
      SessionController._breakOrderMinIntervalSeconds +
      _random.nextInt(SessionController._breakOrderMaxIntervalSeconds -
          SessionController._breakOrderMinIntervalSeconds +
          1);

  /// Le beep n'est pas restauré ici : `_checkSteps` applique le step posé à
  /// `break.endTime` une fois la phrase de reprise dite.
  void _exitBreak() {
    _traceMoment('breakEnd');
    _breakActive = false;
    _activeBreak = null;
    final resume = _phraseBank?.pickBreakResume(_random);
    if (resume != null) {
      final speech = _speakScripted(resume);
      _resumeSpeech = speech;
      _resumeTicks = 0;
      speech.whenComplete(() {
        if (identical(_resumeSpeech, speech)) _resumeSpeech = null;
      });
    }
    _notify();
  }

  void _waitForResumePhrase() {
    final ticks = _resumeTicks;
    if (ticks == null) return;
    // flutter_tts (Android) ne répond jamais au `speak` d'un énoncé
    // interrompu : passé son début, seul `isSpeaking` fait foi.
    if (_tts.isSpeaking) _resumeSpeech = null;
    _resumeTicks = _awaitingResumePhrase ? ticks + 1 : null;
  }

  /// Après `_updateBreakPhase` (fenêtres disjointes), avant `_checkSteps`.
  void _updateMilestonePose() {
    final id = currentMilestoneIdInWindow;
    if (id == null) return;
    final pose = postureTaughtByMilestone(id);
    if (pose != null && pose != _currentPose) {
      _currentPose = pose;
    }
  }
}
