import 'dart:io';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:fieldsync/features/visits/application/sync.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fieldsync/main.dart';
import 'package:fieldsync/core/database.dart';
import 'package:fieldsync/core/photos.dart';
import 'package:fieldsync/features/visits/application/providers.dart';
import 'package:fieldsync/features/visits/data/demo_remote.dart';
import 'package:fieldsync/features/visits/domain/visit.dart';
import 'package:fieldsync/features/visits/presentation/common.dart';

class FakeVisits extends Fake implements VisitRepository {
  bool failing = false;
  int saves = 0, retries = 0;
  @override
  Future<void> recover() async {}
  @override
  Future<void> retry(String id) async {
    retries++;
  }

  @override
  Future<String> save(Draft draft) async {
    if (failing) {
      throw StateError('storage');
    }
    saves++;
    return 'id';
  }
}

const sample = Visit(
  id: '1',
  shopName: 'Cedar Store',
  note: 'Call Friday',
  outcome: VisitOutcome.followUpRequired,
  createdAt: 100000,
  updatedAt: 100000,
  syncStatus: SyncStatus.failed,
  retryCount: 1,
);
void main() {
  var refreshes = 0;
  late FakeVisits repo;
  late Services app;
  setUp(() {
    repo = FakeVisits();
    final photos = Photos(Directory.systemTemp);
    app = Services(
      LocalDb(NativeDatabase.memory()),
      DemoRemote(RemoteDb(NativeDatabase.memory()), photos),
      photos,
      ThemeMode.light,
      repo,
    );
  });
  tearDown(() async {
    await app.close();
  });
  Future<void> launch(WidgetTester t, {bool populated = false}) async {
    t.view.physicalSize = const Size(390, 880);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          servicesProvider.overrideWith((_) async => app),
          lifecycle.overrideWith(
            (_) => () async {
              refreshes++;
            },
          ),
          visits.overrideWith(
            (_) => Stream.value(populated ? [sample] : <Visit>[]),
          ),
        ],
        child: const FieldSync(),
      ),
    );
    await t.pumpAndSettle();
  }

  test('picker denial and cancellation preserve draft', () async {
    final sync = SyncCoordinator(repo, app.remote);
    final model = VisitFormModel(
      app,
      sync,
      picker: (s) async {
        if (s == ImageSource.camera) {
          throw PlatformException(code: 'camera_access_denied');
        }
        return null;
      },
    )..photo = 'test.img';
    await model.pick(ImageSource.camera);
    expect(model.error, contains('permissions'));
    expect(model.photo, 'test.img');
    await model.pick(ImageSource.gallery);
    expect(model.error, isNull);
    expect(model.photo, 'test.img');
    model.photo = null;
    model.dispose();
    await sync.dispose();
  });
  testWidgets('storage error leaves the form intact', (t) async {
    repo.failing = true;
    await launch(t);
    await t.tap(find.text('Log New Visit'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('shop')), 'Retained');
    await t.tap(find.text('Successful'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save Visit'));
    await t.pumpAndSettle();
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.text('Retained'), findsOneWidget);
  });
  testWidgets('manual sync requests a fresh network check', (t) async {
    await launch(t);
    final before = refreshes;
    await t.tap(find.byTooltip('Sync now'));
    await t.pumpAndSettle();
    expect(refreshes, before + 1);
    expect(find.textContaining('Offline ·'), findsOneWidget);
  });
  testWidgets('empty offline dashboard and light theme', (t) async {
    await launch(t);
    expect(find.text('No visits yet'), findsOneWidget);
    expect(find.byType(Offline), findsOneWidget);
    expect(
      Theme.of(t.element(find.text('FieldSync'))).brightness,
      Brightness.light,
    );
  });
  testWidgets('counts, failed visit, retry and filter', (t) async {
    await launch(t, populated: true);
    expect(find.text('1 visit'), findsOneWidget);
    expect(find.text('Cedar Store'), findsOneWidget);
    expect(find.byType(StatusLabel), findsOneWidget);
    await t.ensureVisible(find.text('Retry'));
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(repo.retries, 1);
    await t.tap(find.widgetWithText(ChoiceChip, 'Synced'));
    await t.pumpAndSettle();
    expect(find.text('No synced visits'), findsOneWidget);
  });
  testWidgets('validate and save through the new visit route', (t) async {
    await launch(t);
    await t.tap(find.text('Log New Visit'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save Visit'));
    await t.pumpAndSettle();
    expect(find.text('Choose an outcome'), findsOneWidget);
    expect(find.text('Enter a shop name'), findsOneWidget);
    await t.enterText(find.byKey(const Key('shop')), 'Market');
    await t.tap(find.text('Successful'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save Visit'));
    await t.tap(find.text('Save Visit'));
    await t.pumpAndSettle();
    expect(repo.saves, 1);
    expect(find.text('FieldSync'), findsOneWidget);
  });
  testWidgets('appearance switches and persists', (t) async {
    await launch(t);
    await t.tap(find.byTooltip('Appearance'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dark'));
    await t.pumpAndSettle();
    expect(
      Theme.of(t.element(find.text('FieldSync'))).brightness,
      Brightness.dark,
    );
    expect(
      (await app.db.select(app.db.preferences).getSingle()).setting,
      'dark',
    );
  });
  testWidgets('recovered photo and discard guard', (t) async {
    app.recovered = 'example.img';
    await launch(t);
    await t.drag(find.byKey(const Key('editor')), const Offset(0, -550));
    await t.pumpAndSettle();
    expect(find.text('Replace or remove photo'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('Keep editing'), findsOneWidget);
  });
  testWidgets('narrow dashboard with large labels', (t) async {
    await launch(t, populated: true);
    t.view.physicalSize = const Size(320, 680);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
