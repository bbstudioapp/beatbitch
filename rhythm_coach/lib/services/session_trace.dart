import '../models/hold_move.dart';
import '../models/session.dart';
import '../models/session_step.dart';
import 'saliva_engine.dart';

enum SessionTraceKind { career, custom, library, surprise }

class SessionTraceOrigin {
  final SessionTraceKind kind;

  final bool encore;

  const SessionTraceOrigin(this.kind, {this.encore = false});

  static const SessionTraceOrigin library =
      SessionTraceOrigin(SessionTraceKind.library);
}

enum SessionTraceSource {
  main,
  failBreath,
  punishment,
  restore,
  challenge,
  challengeBreath,
}

/// Déroulé d'une séance tel qu'il a été vécu : les consignes passées au
/// moteur de bips et les moments-clés, datés en millisecondes d'horloge
/// murale depuis le lancement (`at`) et en secondes de timeline (`t`).
class SessionTraceRecorder {
  static const int formatVersion = 1;

  final DateTime Function() _now;
  final DateTime startedAt;
  final Map<String, dynamic> _header;
  final List<Map<String, dynamic>> _steps = [];
  final List<Map<String, dynamic>> _moments = [];
  bool _closed = false;

  /// Posé par le magasin à la première écriture.
  String? fileName;

  SessionTraceRecorder({
    required DateTime Function() now,
    required SessionTraceOrigin origin,
    required Session session,
    String? coach,
    int level = 0,
    bool quickie = false,
  })  : _now = now,
        startedAt = now(),
        _header = <String, dynamic>{
          'kind': origin.kind.name,
          if (origin.encore) 'encore': true,
          'session': <String, dynamic>{
            'id': session.id,
            'name': session.name,
            'seconds': session.durationSeconds,
            'defaultMode': session.defaultMode.name,
          },
          if (coach != null) 'coach': coach,
          if (level > 0) 'level': level,
          if (quickie) 'quickie': true,
          if (session.music != null) 'music': session.music!.asset,
          if (session.challenges.isNotEmpty)
            'challenges': [
              for (var i = 0; i < session.challenges.length; i++)
                <String, dynamic>{
                  'axis': session.challenges[i].axis.storageKey,
                  'target': session.challenges[i].targetThreshold,
                  if (i < session.challengeTriggerTimes.length)
                    't': session.challengeTriggerTimes[i],
                },
            ],
        };

  bool get isClosed => _closed;

  bool get hasFail => _moments.any((m) => m['e'] == 'fail');

  bool get pauseOpen {
    final last = _moments.lastWhere(
        (m) => m['e'] == 'pause' || m['e'] == 'resume',
        orElse: () => const {});
    return last['e'] == 'pause';
  }

  bool get lastPunishmentWasSurprise {
    final last = _moments.lastWhere((m) => m['e'] == 'punishment',
        orElse: () => const {});
    return last['surprise'] == true;
  }

  int _at() => _now().difference(startedAt).inMilliseconds;

  void step({
    required SessionTraceSource source,
    required int t,
    required SessionMode mode,
    required Position from,
    Position? to,
    required int bpm,
    int? bpmEnd,
    int? duration,
    List<HoldMove> moves = const [],
    BeatAnchor anchor = BeatAnchor.none,
    int ratio = 1,
    SwallowMode swallowMode = SwallowMode.allowed,
    bool awaitReady = false,
    bool useMe = false,
  }) {
    if (_closed) return;
    _steps.add(<String, dynamic>{
      'at': _at(),
      't': t,
      'src': source.name,
      'mode': mode.name,
      'from': from.name,
      if (to != null) 'to': to.name,
      'bpm': bpm,
      if (bpmEnd != null) 'bpmEnd': bpmEnd,
      if (duration != null) 'dur': duration,
      if (moves.isNotEmpty) 'moves': [for (final m in moves) m.toJson()],
      if (anchor != BeatAnchor.none) 'anchor': anchor.name,
      if (ratio != 1) 'ratio': ratio,
      if (swallowMode != SwallowMode.allowed) 'swallowMode': swallowMode.name,
      if (awaitReady) 'awaitReady': true,
      if (useMe) 'useMe': true,
    });
  }

  void moment(String name,
      {required int t, Map<String, dynamic>? data, bool evenIfClosed = false}) {
    if (_closed && !evenIfClosed) return;
    _moments.add(<String, dynamic>{
      'at': _at(),
      't': t,
      'e': name,
      ...?data,
    });
  }

  /// Le premier `close` gagne : une sortie après la fin ne la réécrit pas.
  void close(String name, {required int t, Map<String, dynamic>? data}) {
    moment(name, t: t, data: data);
    _closed = true;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': formatVersion,
        'startedAt': startedAt.toUtc().toIso8601String(),
        ..._header,
        'steps': _steps,
        'moments': _moments,
      };
}
