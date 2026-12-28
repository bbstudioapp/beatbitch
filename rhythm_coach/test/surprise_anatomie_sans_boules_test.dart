import 'package:flutter_test/flutter_test.dart';

import 'surprise_anatomie_banc.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    amorcerProfil(hasBalls: false);
    installerCanaux();
  });
  tearDown(retirerCanaux);

  testWidgets(
      'séance surprise, profil sans boules : aucun geste sur les boules, '
      "et l'écran ne trace pas leur rangée", (tester) async {
    final screen = await lancerSurprise(tester);

    expect(stepsSurLesBoules(screen.session), isEmpty);
    expect(screen.anatomy?.hasBalls, isFalse);

    await fermer(tester);
  });
}
