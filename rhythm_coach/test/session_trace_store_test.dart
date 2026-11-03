import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:beat_bitch/models/session.dart';
import 'package:beat_bitch/models/session_step.dart';
import 'package:beat_bitch/services/diagnostic_export_service.dart';
import 'package:beat_bitch/services/diagnostic_import_service.dart';
import 'package:beat_bitch/services/session_trace.dart';
import 'package:beat_bitch/services/session_trace_store.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _session = Session(
  id: 's',
  name: 's',
  description: '',
  durationSeconds: 60,
  defaultMode: SessionMode.rhythm,
  steps: [],
);

void main() {
  late Directory tmp;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('trace_store_');
    now = DateTime.utc(2026, 11, 3, 20);
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  SessionTraceStore store() =>
      SessionTraceStore(baseDir: () async => tmp, now: () => now);

  SessionTraceRecorder played(SessionTraceStore s, int bpm) {
    final r = s.begin(origin: SessionTraceOrigin.library, session: _session)!;
    r.step(
      source: SessionTraceSource.main,
      t: 0,
      mode: SessionMode.rhythm,
      from: Position.head,
      bpm: bpm,
    );
    return r;
  }

  test(
      'fenêtre glissante : les 100 dernières séances, les plus anciennes '
      'effacées', () async {
    final s = store();
    for (var i = 0; i < 105; i++) {
      now = now.add(const Duration(minutes: 1));
      s.save(played(s, 60 + i));
    }
    await s.flush();
    final all = await s.readAll();
    expect(all, hasLength(SessionTraceStore.maxSessions));
    expect(all.first['steps'][0]['bpm'], 65);
    expect(all.last['steps'][0]['bpm'], 164);
  });

  test(
      'une trace réécrite garde son fichier ; une trace sans consigne '
      'est écrite aussi', () async {
    final s = store();
    final r = played(s, 80);
    s.save(r);
    r.moment('pause', t: 1);
    s.save(r);
    now = now.add(const Duration(minutes: 1));
    final empty =
        s.begin(origin: SessionTraceOrigin.library, session: _session)!;
    empty.close('quit', t: 0);
    s.save(empty);
    await s.flush();
    final all = await s.readAll();
    expect(all, hasLength(2));
    expect((all.first['moments'] as List).single['e'], 'pause');
    expect(all.last['steps'], isEmpty);
    expect((all.last['moments'] as List).single['e'], 'quit');
  });

  test(
      'une réécriture remplace le fichier sans l\'ouvrir en écriture : qui '
      'le lisait garde une version entière', () async {
    final s = store();
    final r = played(s, 80);
    s.save(r);
    await s.flush();
    final dir = Directory('${tmp.path}/session_traces');
    final file = dir.listSync().whereType<File>().single;
    final before = file.readAsStringSync();
    final reader = file.openSync();
    addTearDown(reader.closeSync);
    r.moment('pause', t: 1);
    s.save(r);
    await s.flush();
    expect(utf8.decode(reader.readSync(1 << 20)), before);
    expect(jsonDecode(file.readAsStringSync())['moments'], hasLength(1));
    expect(dir.listSync().map((e) => e.path), [file.path]);
  }, skip: Platform.isWindows);

  test(
      'une écriture qui ne rend jamais la main est abandonnée au bout de 5 s '
      'et la suivante part', () {
    fakeAsync((async) {
      var calls = 0;
      final s = SessionTraceStore(
          baseDir: () {
            calls++;
            return Completer<Directory>().future;
          },
          now: () => now);
      s.save(played(s, 80));
      s.save(played(s, 90));
      async.elapse(const Duration(milliseconds: 4900));
      expect(calls, 1);
      async.elapse(const Duration(milliseconds: 200));
      expect(calls, 2);
    });
  });

  test('flush rend la main en 5 s au plus, même derrière un disque muet', () {
    fakeAsync((async) {
      final s = SessionTraceStore(
          baseDir: () => Completer<Directory>().future, now: () => now);
      s.save(played(s, 80));
      s.save(played(s, 90));
      var flushed = false;
      s.flush().then((_) => flushed = true);
      async.elapse(const Duration(milliseconds: 4900));
      expect(flushed, isFalse);
      async.elapse(const Duration(milliseconds: 200));
      expect(flushed, isTrue);
    });
  });

  test(
      'un .json.tmp laissé par une écriture interrompue est effacé à la '
      'première ouverture du dossier', () async {
    final dir = Directory('${tmp.path}/session_traces')..createSync();
    File('${dir.path}/000000000000001-000.json.tmp').writeAsStringSync('{cou');
    File('${dir.path}/000000000000002-000.json').writeAsStringSync('{}');
    expect(await store().readAll(), hasLength(1));
    expect(dir.listSync().map((e) => e.path),
        ['${dir.path}/000000000000002-000.json']);
  });

  test('élagage aussi quand la première écriture d\'une trace a échoué',
      () async {
    final dir = Directory('${tmp.path}/session_traces')..createSync();
    for (var i = 0; i < SessionTraceStore.maxSessions; i++) {
      File('${dir.path}/${(1000 + i).toString().padLeft(15, '0')}-000.json')
          .writeAsStringSync('{}');
    }
    final s = store();
    final r = played(s, 80);
    Process.runSync('chmod', ['555', dir.path]);
    addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
    s.save(r);
    await s.flush();
    expect(dir.listSync().whereType<File>().map((f) => f.path),
        everyElement(isNot(contains('-000.json.tmp'))));
    Process.runSync('chmod', ['755', dir.path]);
    r.moment('pause', t: 1);
    s.save(r);
    await s.flush();
    expect(dir.listSync().where((e) => e.path.endsWith('.json')),
        hasLength(SessionTraceStore.maxSessions));
  }, skip: Platform.isWindows);

  test('un fichier illisible est sauté, les autres relus', () async {
    final s = store();
    s.save(played(s, 80));
    await s.flush();
    File('${tmp.path}/session_traces/000000000000001-000.json')
        .writeAsStringSync('{coupé');
    expect(await s.readAll(), hasLength(1));
  });

  test('magasin inerte tant qu\'il n\'est pas activé : aucun enregistreur',
      () async {
    expect(SessionTraceStore.instance.isEnabled, isFalse);
    expect(
        SessionTraceStore.instance
            .begin(origin: SessionTraceOrigin.library, session: _session),
        isNull);
    expect(await SessionTraceStore.instance.readAll(), isEmpty);
  });

  group('export du profil', () {
    DiagnosticExportService exporter(SharedPreferences prefs) =>
        DiagnosticExportService(
          prefs: prefs,
          packageInfo: PackageInfo(
              appName: 'a',
              packageName: 'p',
              version: '0.7.1',
              buildNumber: '1'),
          platform: 'android',
          locale: 'fr',
          exportedAt: now,
        );

    test('sans la case : aucune trace dans l\'export', () async {
      final prefs = await SharedPreferences.getInstance();
      final payload =
          exporter(prefs).buildPayload(const DiagnosticExportOptions());
      expect(payload.containsKey('sessionTraces'), isFalse);
      expect(exporter(prefs).buildJson(const DiagnosticExportOptions()),
          isNot(contains('"steps"')));
    });

    test('avec la case : les déroulés, versionnés, couverts par l\'intégrité',
        () async {
      final s = store();
      s.save(played(s, 80));
      final traces = await s.readAll();
      final prefs = await SharedPreferences.getInstance();
      final payload = exporter(prefs)
          .buildPayload(DiagnosticExportOptions(sessionTraces: traces));
      expect(payload['sessionTraces'], {
        'v': SessionTraceRecorder.formatVersion,
        'sessions': traces,
      });
      expect(DiagnosticExportService.verifyIntegrity(payload), isTrue);
    });
  });

  group('poids de l\'export', () {
    DiagnosticExportService exporter(SharedPreferences prefs) =>
        DiagnosticExportService(
          prefs: prefs,
          packageInfo: PackageInfo(
              appName: 'a',
              packageName: 'p',
              version: '0.7.1',
              buildNumber: '1'),
          platform: 'android',
          locale: 'fr',
          exportedAt: now,
        );

    test(
        'avec 100 traces : le détail tient sur une ligne, l\'empreinte reste '
        'juste et l\'import le relit', () async {
      final s = store();
      for (var i = 0; i < SessionTraceStore.maxSessions; i++) {
        now = now.add(const Duration(minutes: 1));
        s.save(played(s, 60 + i)..moment('pause', t: 1));
      }
      final traces = await s.readAll();
      expect(traces, hasLength(SessionTraceStore.maxSessions));
      final prefs = await SharedPreferences.getInstance();
      final raw = exporter(prefs)
          .buildJson(DiagnosticExportOptions(sessionTraces: traces));
      const key = '  "sessionTraces": ';
      final line = raw.split('\n').singleWhere((l) => l.startsWith(key));
      expect(jsonDecode(line.substring(key.length, line.length - 1)), {
        'v': SessionTraceRecorder.formatVersion,
        'sessions': traces,
      });
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(DiagnosticExportService.verifyIntegrity(decoded), isTrue);
      final target = Directory('${tmp.path}/cible')..createSync();
      final dest = SessionTraceStore(baseDir: () async => target);
      await DiagnosticImportService(prefs, traces: dest).apply(decoded);
      expect(await dest.readAll(), traces);
    });

    test(
        'sans le détail des séances : l\'export est inchangé, octet pour octet',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final svc = exporter(prefs);
      const options = DiagnosticExportOptions(includeNicknames: true);
      expect(
          svc.buildJson(options),
          const JsonEncoder.withIndent('  ')
              .convert(svc.buildPayload(options)));
    });
  });

  group('import de debug', () {
    test('relit les traces de l\'export qui en porte', () async {
      final source = store();
      source.save(played(source, 80));
      now = now.add(const Duration(hours: 1));
      source.save(played(source, 90));
      final exported = await source.readAll();

      final target = Directory('${tmp.path}/cible')..createSync();
      final dest = SessionTraceStore(baseDir: () async => target);
      dest.save(played(dest, 140));
      await dest.flush();
      final prefs = await SharedPreferences.getInstance();
      await DiagnosticImportService(prefs, traces: dest).apply({
        'sessionTraces': {'v': 1, 'sessions': exported},
      });
      expect(await dest.readAll(), exported);
    });

    test('un export sans traces laisse celles du téléphone', () async {
      final s = store();
      s.save(played(s, 80));
      await s.flush();
      final before = await s.readAll();
      final prefs = await SharedPreferences.getInstance();
      await DiagnosticImportService(prefs, traces: s).apply({});
      expect(await s.readAll(), before);
    });
  });
}
