import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transferencista/app.dart';
import 'package:transferencista/data/app_repository.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/widgets/signature_pad.dart';
import 'package:transferencista/services/location_service.dart';

import 'fakes/fake_location_service.dart';

const _point = GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 12);
const _alfa = Pharmacy(id: 'ph-001', name: 'Farmacia Alfa', chain: 'Independiente', zone: 'N', priority: 1, manager: 'Ana');

void main() {
  testWidgets('finalizar una visita que se abandonó y se retomó no produce errores', (tester) async {
    final tmp = Directory.systemTemp.createTempSync('repro');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => tmp.path);
    final today = DateTime.now();
    final repo = AppRepository(
      pharmacies: const [_alfa],
      plans: {DateTime(today.year, today.month, today.day): ['ph-001']},
    );
    final service = const FakeLocationService(LocationResult.success(_point));
    await tester.pumpWidget(TransferencistaApp(showSplash: false, repository: repo, locationService: service));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Farmacia Alfa').first);
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Iniciar visita'), find.byType(ListView).first, const Offset(0, -300));
    await tester.tap(find.text('Iniciar visita'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar llegada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No acepto'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Farmacia Alfa').first);
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.byType(SignaturePad), find.byType(ListView).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    final pad = find.byType(SignaturePad);
    final g = await tester.startGesture(tester.getCenter(pad) + const Offset(-40, 0));
    await g.moveBy(const Offset(80, 20));
    await g.moveBy(const Offset(80, -10));
    await g.up();
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(find.text('Finalizar visita'), find.byType(ListView).last, const Offset(0, -200));
    await tester.tap(find.text('Finalizar visita'));
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.visits, hasLength(1));
  });
}
