import 'dart:io';
import 'package:fieldsync/core/database.dart';
import 'package:fieldsync/core/photos.dart';
import 'package:fieldsync/features/visits/application/providers.dart';
import 'package:fieldsync/features/visits/application/sync.dart';
import 'package:fieldsync/features/visits/data/repository.dart';
import 'package:fieldsync/features/visits/data/demo_remote.dart';
import 'package:fieldsync/features/visits/domain/visit.dart';
import 'package:fieldsync/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('offline entry survives reopening and syncs once', (t) async {
    final dir = await Directory.systemTemp.createTemp('visit_test');
    final path = File('${dir.path}/local.sqlite');
    final db = LocalDb.file(path);
    final photos = Photos(dir);
    final remote = DemoRemote(
      RemoteDb.file(File('${dir.path}/remote.sqlite')),
      photos,
    );
    final repo = DriftVisits(db);
    final app = Services(db, remote, photos, ThemeMode.light, repo);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          servicesProvider.overrideWith((ref) async => app),
          lifecycle.overrideWith((ref) => () async {}),
        ],
        child: const FieldSync(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Log New Visit'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('shop')), 'Test shop');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    await t.tap(find.text('Successful'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save Visit'));
    await t.pumpAndSettle();
    expect(find.text('Test shop'), findsOneWidget);
    final before = (await repo.watchDay(DateTime.now()).first).single;
    expect(before.syncStatus, SyncStatus.pending);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    await db.close();
    final reopened = LocalDb.file(path);
    final queue = DriftVisits(reopened);
    final worker = SyncCoordinator(queue, remote)..connection(true);
    await worker.run();
    final after = (await queue.watchDay(DateTime.now()).first).single;
    expect(after.id, before.id);
    expect(after.syncStatus, SyncStatus.synced);
    expect(await remote.count(), 1);
    await worker.dispose();
    await reopened.close();
    await remote.db.close();
    await dir.delete(recursive: true);
  });
}
