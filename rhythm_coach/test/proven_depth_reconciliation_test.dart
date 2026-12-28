import 'package:beat_bitch/services/capability_service.dart';
import 'package:beat_bitch/services/diagnostic_export_service.dart';
import 'package:beat_bitch/services/diagnostic_import_service.dart';
import 'package:beat_bitch/services/profile_reconciliation.dart';
import 'package:beat_bitch/services/proven_depth_reconciliation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fond prouvé, plus de 10 minutes tenues au fond, profondeur retombée à head
/// et tenue au fond rabotée bien sous son record.
Map<String, Object> _aguerrie() => <String, Object>{
      'cap.rhythm.depth_max.best': 4.0,
      'cap.rhythm.depth_max.comfort': 1.0,
      'cap.rhythm.depth_max.sr': 0.5,
      'cap.rhythm.depth_max.seen': 30,
      'cap.hold.full.streak.best': 90.0,
      'cap.hold.full.streak.comfort': 20.0,
      'cap.hold.full.streak.sr': 0.8,
      'cap.hold.full.streak.seen': 30,
      'cap.hold.throat.streak.best': 60.0,
      'cap.hold.throat.streak.comfort': 50.0,
      'cap.hold.throat.streak.sr': 0.9,
      'cap.rhythm.bpm_ceil.full.best': 200.0,
      'cap.rhythm.bpm_ceil.full.comfort': 130.0,
      'cap.rhythm.bpm_ceil.full.sr': 0.4,
      'stats.hold_full_seconds': 900,
      'stats.max_hold_full_atomic': 100,
      'stats.sessions_completed': 30,
      ProfileReconciliation.flagKey: true,
      ProfileReconciliation.reportKey: '{"axes":{}}',
    };

/// Débutante : jamais au fond, aucune tenue au fond.
Map<String, Object> _debutante() => <String, Object>{
      'cap.rhythm.depth_max.best': 2.0,
      'cap.rhythm.depth_max.comfort': 1.0,
      'cap.rhythm.depth_max.sr': 0.4,
      'cap.hold.throat.streak.best': 12.0,
      'cap.hold.throat.streak.comfort': 10.0,
      'stats.hold_full_seconds': 0,
      'stats.sessions_completed': 6,
    };

Future<SharedPreferences> _prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Map<String, Object?> _dump(SharedPreferences prefs) => <String, Object?>{
      for (final k in prefs.getKeys()) k: prefs.get(k),
    };

const _passKeys = {
  ProvenDepthReconciliation.flagKey,
  ProvenDepthReconciliation.reportKey,
  ProvenDepthReconciliation.ranAtKey,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fond prouvé et 10 min au fond', () {
    test('profondeur remise à full, confiance au seuil de montée', () async {
      final prefs = await _prefsWith(_aguerrie());
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(prefs.getDouble('cap.rhythm.depth_max.comfort'), 4.0);
      expect(prefs.getDouble('cap.rhythm.depth_max.sr'),
          CapabilityRegulator.kDepthCranGate);
      expect(prefs.getDouble('cap.rhythm.depth_max.best'), 4.0);
    });

    test('tenue au fond : comfort à 70 % du record, record = max(best, stats)',
        () async {
      final prefs = await _prefsWith(_aguerrie());
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(
          prefs.getDouble('cap.hold.full.streak.comfort'), closeTo(70, 1e-9));
      expect(prefs.getDouble('cap.hold.full.streak.best'), 100.0);
      expect(prefs.getDouble('cap.hold.full.streak.sr'), 0.8);
    });

    test('ne touche à rien d\'autre', () async {
      final prefs = await _prefsWith(_aguerrie());
      final before = _dump(prefs);
      await ProvenDepthReconciliation.applyTo(prefs);
      final after = _dump(prefs);
      const touched = {
        'cap.rhythm.depth_max.comfort',
        'cap.rhythm.depth_max.sr',
        'cap.hold.full.streak.comfort',
        'cap.hold.full.streak.best',
        ..._passKeys,
      };
      expect(after.keys.toSet().difference(before.keys.toSet()),
          everyElement(isIn(_passKeys)));
      for (final k in before.keys) {
        if (touched.contains(k)) continue;
        expect(after[k], before[k], reason: k);
      }
      expect(prefs.getBool(ProfileReconciliation.flagKey), isTrue,
          reason: 'la passe bpm_runaway v1 n\'est pas rejouée');
      expect(prefs.getString(ProfileReconciliation.reportKey), '{"axes":{}}');
    });

    test('ne rabaisse jamais : confiance et tenue déjà au-dessus restent',
        () async {
      final prefs = await _prefsWith({
        ..._aguerrie(),
        'cap.rhythm.depth_max.sr': 0.9,
        'cap.hold.full.streak.comfort': 85.0,
      });
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(prefs.getDouble('cap.rhythm.depth_max.sr'), 0.9);
      expect(prefs.getDouble('cap.hold.full.streak.comfort'), 85.0);
    });

    test('une seule fois : drapeau, rapport, trace dans l\'export', () async {
      final prefs = await _prefsWith(_aguerrie());
      final report = await ProvenDepthReconciliation.applyTo(prefs);
      expect(report?.axes.keys,
          unorderedEquals(['rhythm.depth_max', 'hold.full.streak']));
      expect(report!.axes['rhythm.depth_max']!.comfortBefore, 1.0);
      expect(report.axes['rhythm.depth_max']!.comfortAfter, 4.0);
      expect(prefs.getBool(ProvenDepthReconciliation.flagKey), isTrue);

      await prefs.setDouble('cap.rhythm.depth_max.comfort', 3.0);
      expect(await ProvenDepthReconciliation.applyTo(prefs), isNull);
      expect(prefs.getDouble('cap.rhythm.depth_max.comfort'), 3.0);

      final export = DiagnosticExportService(
        prefs: prefs,
        packageInfo: PackageInfo(
          appName: 'BeatBitch',
          packageName: 'app.bbstudio.beatbitch',
          version: '0.7.1',
          buildNumber: '1',
        ),
        platform: 'android',
        locale: 'fr',
      ).buildPayload(const DiagnosticExportOptions());
      final trace = (export['reconciliation'] as Map)['provenDepthV1'] as Map;
      expect(trace['ran'], isTrue);
      expect(trace['ranAt'], isNotNull);
      expect(((trace['changes'] as Map)['axes'] as Map).keys,
          unorderedEquals(['rhythm.depth_max', 'hold.full.streak']));
    });

    test('un profil importé est rattrapé au démarrage suivant', () async {
      final prefs = await _prefsWith(_aguerrie());
      await ProvenDepthReconciliation.applyTo(prefs);
      await DiagnosticImportService(prefs).apply(<String, dynamic>{
        'capabilities': {
          'axes': {
            'rhythm.depth_max': {
              'best': 4.0,
              'comfort': 2.0,
              'successRate': 0.3,
              'lastSeenSession': 30,
            },
          },
        },
        'stats': {'holdFullSeconds': 700},
      });
      expect(prefs.get(ProvenDepthReconciliation.flagKey), isNull);
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(prefs.getDouble('cap.rhythm.depth_max.comfort'), 4.0);
    });
  });

  group('non-régression', () {
    test('débutante : rien ne bouge', () async {
      final prefs = await _prefsWith(_debutante());
      final before = _dump(prefs);
      final report = await ProvenDepthReconciliation.applyTo(prefs);
      expect(report?.isEmpty, isTrue);
      final after = _dump(prefs)..removeWhere((k, _) => _passKeys.contains(k));
      expect(after, before);
      expect(prefs.getString(ProvenDepthReconciliation.reportKey), isNull);
    });

    test('fond prouvé mais moins de 10 min au fond : rien ne bouge', () async {
      final prefs =
          await _prefsWith({..._aguerrie(), 'stats.hold_full_seconds': 599});
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(prefs.getDouble('cap.rhythm.depth_max.comfort'), 1.0);
      expect(prefs.getDouble('cap.hold.full.streak.comfort'), 20.0);
    });

    test('10 min au fond mais fond jamais prouvé en rythme : rien ne bouge',
        () async {
      final prefs =
          await _prefsWith({..._aguerrie(), 'cap.rhythm.depth_max.best': 3.0});
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(prefs.getDouble('cap.rhythm.depth_max.comfort'), 1.0);
      expect(prefs.getDouble('cap.hold.full.streak.comfort'), 20.0);
    });

    test('pile 600 s au fond suffit', () async {
      final prefs =
          await _prefsWith({..._aguerrie(), 'stats.hold_full_seconds': 600});
      await ProvenDepthReconciliation.applyTo(prefs);
      expect(prefs.getDouble('cap.rhythm.depth_max.comfort'), 4.0);
    });
  });
}
