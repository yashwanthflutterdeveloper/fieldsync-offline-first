import 'dart:io';
import 'dart:async';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fieldsync/core/database.dart';
import 'package:fieldsync/core/photos.dart';
import 'package:fieldsync/features/visits/domain/visit.dart';
import 'package:fieldsync/features/visits/data/repository.dart';
import 'package:fieldsync/features/visits/data/demo_remote.dart';
import 'package:fieldsync/features/visits/application/sync.dart';

class FakeRemote implements Remote {
  int calls = 0;
  final hold = Completer<void>();
  @override
  Future<void> put(Visit v) {
    calls++;
    return hold.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late LocalDb db;
  late DriftVisits repo;
  late RemoteDb server;
  late DemoRemote remote;
  late SyncCoordinator sync;
  final day = DateTime(2026, 4, 1, 12);
  late int time;
  void open() {
    db = LocalDb(NativeDatabase(File('${dir.path}/local.db')));
    repo = DriftVisits(db, now: () => time);
    sync = SyncCoordinator(repo, remote, now: () => time);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    server = RemoteDb(NativeDatabase.memory());
    remote = DemoRemote(server, Photos(dir), latency: Duration.zero);
    time = day.millisecondsSinceEpoch;
    open();
  });
  tearDown(() async {
    await sync.dispose();
    await db.close();
    await server.close();
    await dir.delete(recursive: true);
  });
  Future<String> save([String name = ' Shop ']) =>
      repo.save(Draft(name, VisitOutcome.successful, notes: ' test '));
  Future<Visit> read() async => (await repo.watchDay(day).first).single;
  Future<void> online() async {
    sync.connection(true);
    await sync.run();
  }

  test('prior-day failed visits remain retryable', () async {
    final id = await save();
    remote.mode = Mode.permanent;
    await online();
    expect(await repo.watchDay(DateTime(2026, 4, 2)).first, isEmpty);
    expect((await repo.watchFailures().first).single.id, id);
    remote.mode = Mode.normal;
    await sync.retry(id);
    expect(await repo.watchFailures().first, isEmpty);
  });
  test('paused worker defers pending work until resumed', () async {
    sync.foreground(false);
    await save();
    await online();
    expect((await read()).retryCount, 0);
    expect(await remote.count(), 0);
    sync.foreground(true);
    await sync.run();
    expect(await remote.count(), 1);
  });
  test('corrupt and unsafe attachment inputs are rejected', () async {
    final file = await File('${dir.path}/bad').writeAsString('broken');
    await expectLater(remote.photos.stage(file), throwsA(anything));
    expect(() => remote.photos.file('../external.img'), throwsFormatException);
  });
  test('validation and stable outcome codes', () {
    expect(() => Draft('  ', VisitOutcome.shopClosed), throwsFormatException);
    expect(
      () => Draft('a', VisitOutcome.shopClosed, notes: 'b' * 501),
      throwsFormatException,
    );
    for (final o in VisitOutcome.values) {
      expect(VisitOutcome.parse(o.code), o);
    }
  });
  test('local day boundaries and ordering', () async {
    time = DateTime(2026, 4, 1).millisecondsSinceEpoch - 1;
    await save('yesterday');
    time++;
    await save('first');
    time++;
    await save('last');
    time = DateTime(2026, 4, 2).millisecondsSinceEpoch;
    await save('tomorrow');
    expect((await repo.watchDay(day).first).map((v) => v.shopName), [
      'last',
      'first',
    ]);
    await online();
    expect(await remote.count(), 4);
  });
  test('offline reopen keeps UUID and fields', () async {
    final id = await save();
    await sync.run();
    await sync.dispose();
    await db.close();
    open();
    final v = await read();
    expect(v.id, id);
    expect(v.note, 'test');
    expect(v.shopName, 'Shop');
    expect(v.retryCount, 0);
    expect(v.syncStatus, SyncStatus.pending);
  });
  test('successful sync', () async {
    await save();
    await online();
    expect((await read()).syncedAt, time);
    expect(await remote.count(), 1);
  });
  test('temporary failure does not block next record', () async {
    await save('first');
    await save('second');
    remote.mode = Mode.once;
    await online();
    expect(await remote.count(), 1);
    expect((await repo.watchDay(day).first).first.shopName, 'second');
    time += 1999;
    await sync.run();
    expect(await remote.count(), 1);
    time++;
    await sync.run();
    expect(await remote.count(), 2);
  });
  test('permanent error and manual retry', () async {
    final id = await save();
    remote.mode = Mode.permanent;
    await online();
    expect((await read()).syncStatus, SyncStatus.failed);
    remote.mode = Mode.normal;
    await sync.retry(id);
    expect((await read()).syncStatus, SyncStatus.synced);
  });
  test('six attempts and bounded delays', () async {
    await save();
    remote.mode = Mode.down;
    await online();
    for (final sec in [2, 4, 8, 16, 32]) {
      expect((await read()).nextRetryAt, time + sec * 1000);
      time += sec * 1000;
      await sync.run();
    }
    final v = await read();
    expect(v.syncStatus, SyncStatus.failed);
    expect(v.retryCount, 6);
    expect(v.note, 'test');
    expect(v.nextRetryAt, isNull);
  });
  test('lost acknowledgment and persistent retry time', () async {
    await save();
    remote.mode = Mode.lost;
    await online();
    expect(await remote.count(), 1);
    expect((await read()).syncStatus, SyncStatus.pending);
    await sync.dispose();
    await db.close();
    open();
    await online();
    expect((await read()).nextRetryAt, time + 2000);
    time += 2000;
    await sync.run();
    expect(await remote.count(), 1);
    expect((await read()).syncStatus, SyncStatus.synced);
  });
  test('interrupted upload is replayed after reopen', () async {
    await save();
    await remote.put((await repo.claim())!);
    await sync.dispose();
    await db.close();
    open();
    await online();
    expect(await remote.count(), 1);
    expect((await read()).syncStatus, SyncStatus.synced);
  });
  test('overlapping triggers share one run', () async {
    await save();
    final fake = FakeRemote();
    sync = SyncCoordinator(repo, fake);
    sync.connection(true);
    final calls = List.generate(10, (_) => sync.run());
    fake.hold.complete();
    await Future.wait(calls);
    expect(fake.calls, 1);
  });
  test('bad photo retains reference and prevents acknowledgment', () async {
    await repo.save(
      Draft('shop', VisitOutcome.shopClosed, photoPath: 'missing.img'),
    );
    await online();
    expect((await read()).photoPath, 'missing.img');
    expect((await read()).syncStatus, SyncStatus.failed);
    expect(await remote.count(), 0);
  });
  test('real image bytes stored before ack and safe cleanup', () async {
    final photo = await remote.photos.stage(File('assets/branding/mark.png'));
    final unused = await remote.photos.stage(File('assets/branding/mark.png'));
    await repo.save(Draft('shop', VisitOutcome.shopClosed, photoPath: photo));
    await remote.photos.clean({photo});
    expect(remote.photos.file(unused).existsSync(), false);
    await online();
    expect(
      (await server.select(server.receipts).getSingle()).photo,
      await remote.photos.file(photo).readAsBytes(),
    );
    expect((await read()).syncStatus, SyncStatus.synced);
  });
  test('retry-after extends delay', () {
    expect(
      const RetryPolicy().delay(
        0,
        const DeliveryError('wait', retryAfter: Duration(seconds: 9)),
      ),
      9000,
    );
  });
}
