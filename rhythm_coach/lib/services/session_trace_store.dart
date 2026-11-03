import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/session.dart';
import 'session_trace.dart';

/// Un fichier JSON par séance, hors SharedPreferences : les prefs Android
/// réécrivent tout leur XML à chaque écriture.
class SessionTraceStore {
  static const int maxSessions = 100;
  static const String _subdir = 'session_traces';
  static const Duration _writeTimeout = Duration(seconds: 5);

  static final SessionTraceStore instance = SessionTraceStore._inert();

  Future<Directory> Function()? _baseDir;
  DateTime Function() _now;
  Future<void> _tail = Future<void>.value();
  final Set<SessionTraceRecorder> _queued = {};
  int _seq = 0;

  SessionTraceStore._inert() : _now = DateTime.now;

  SessionTraceStore({
    required Future<Directory> Function() baseDir,
    DateTime Function() now = DateTime.now,
  })  : _baseDir = baseDir,
        _now = now;

  /// Sans dossier de l'appli sur le web : la trace y reste désactivée.
  static bool get isSupported => !kIsWeb;

  bool get isEnabled => _baseDir != null;

  void enable() {
    if (!isSupported) return;
    _baseDir = getApplicationSupportDirectory;
  }

  /// La file repart à vide : un test `testWidgets` laisse la sienne
  /// suspendue dans sa zone simulée, qui ne tourne plus.
  @visibleForTesting
  void debugEnable(Future<Directory> Function() baseDir,
      {DateTime Function() now = DateTime.now}) {
    _baseDir = baseDir;
    _now = now;
    _tail = Future<void>.value();
    _queued.clear();
  }

  @visibleForTesting
  void debugDisable() {
    _baseDir = null;
    _now = DateTime.now;
    _tail = Future<void>.value();
    _queued.clear();
  }

  SessionTraceRecorder? begin({
    required SessionTraceOrigin origin,
    required Session session,
    String? coach,
    int level = 0,
    bool quickie = false,
  }) {
    if (!isEnabled) return null;
    return SessionTraceRecorder(
      now: _now,
      origin: origin,
      session: session,
      coach: coach,
      level: level,
      quickie: quickie,
    );
  }

  /// Ne bloque jamais l'appelant : l'écriture part dans la file du magasin,
  /// bornée, et ses erreurs sont avalées. Deux demandes pour la même trace
  /// pendant qu'une écriture attend n'en font qu'une.
  void save(SessionTraceRecorder trace) {
    if (!isEnabled || !trace.hasSteps) return;
    if (!_queued.add(trace)) return;
    _tail = _tail.then((_) => _write(trace));
  }

  /// Attend que les écritures déjà demandées soient faites (ou abandonnées).
  Future<void> flush() => _tail;

  Future<void> _write(SessionTraceRecorder trace) async {
    _queued.remove(trace);
    try {
      await _writeUnbounded(trace).timeout(_writeTimeout);
    } catch (e) {
      debugPrint('[SessionTraceStore] écriture abandonnée : $e');
    }
  }

  Future<void> _writeUnbounded(SessionTraceRecorder trace) async {
    final dir = await _dir();
    final isNew = trace.fileName == null;
    final name = trace.fileName ??= _fileName(trace.startedAt);
    final payload = jsonEncode(trace.toJson());
    final tmp = File('${dir.path}/$name.tmp');
    await tmp.writeAsString(payload, flush: true);
    await tmp.rename('${dir.path}/$name');
    if (isNew) await _prune(dir);
  }

  String _fileName(DateTime startedAt) {
    final ms = startedAt.toUtc().millisecondsSinceEpoch.toString();
    final seq = (_seq++ % 1000).toString().padLeft(3, '0');
    return '${ms.padLeft(15, '0')}-$seq.json';
  }

  Future<Directory> _dir() async {
    final base = await _baseDir!();
    final dir = Directory('${base.path}/$_subdir');
    await dir.create(recursive: true);
    return dir;
  }

  Future<List<File>> _files(Directory dir) async {
    final files = <File>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.endsWith('.json')) files.add(e);
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  Future<void> _prune(Directory dir) async {
    final files = await _files(dir);
    for (var i = 0; i < files.length - maxSessions; i++) {
      await files[i].delete();
    }
  }

  /// Les plus anciennes d'abord ; un fichier illisible est sauté.
  Future<List<Map<String, dynamic>>> readAll() async {
    if (!isEnabled) return const [];
    await flush();
    final out = <Map<String, dynamic>>[];
    try {
      for (final f in await _files(await _dir())) {
        try {
          final decoded = jsonDecode(await f.readAsString());
          if (decoded is Map<String, dynamic>) out.add(decoded);
        } catch (e) {
          debugPrint('[SessionTraceStore] trace illisible ${f.path} : $e');
        }
      }
    } catch (e) {
      debugPrint('[SessionTraceStore] lecture impossible : $e');
    }
    return out;
  }

  Future<void> replaceAll(List<Map<String, dynamic>> traces) async {
    if (!isEnabled) return;
    await flush();
    final dir = await _dir();
    for (final f in await _files(dir)) {
      await f.delete();
    }
    final kept = traces.length > maxSessions
        ? traces.sublist(traces.length - maxSessions)
        : traces;
    for (var i = 0; i < kept.length; i++) {
      final started = DateTime.tryParse('${kept[i]['startedAt']}') ?? _now();
      await File('${dir.path}/${_fileName(started)}')
          .writeAsString(jsonEncode(kept[i]), flush: true);
    }
  }
}
