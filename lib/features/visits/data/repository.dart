import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../../core/database.dart';
import '../domain/visit.dart';

Visit mapRow(VisitRow r) => Visit(
  id: r.id,
  shopName: r.shopName,
  note: r.note,
  photoPath: r.photoPath,
  outcome: VisitOutcome.parse(r.outcome),
  createdAt: r.createdAt,
  updatedAt: r.updatedAt,
  syncStatus: SyncStatus.values.byName(r.syncStatus),
  retryCount: r.retryCount,
  lastAttemptAt: r.lastAttemptAt,
  nextRetryAt: r.nextRetryAt,
  syncedAt: r.syncedAt,
  lastError: r.lastError,
);

class DriftVisits implements VisitRepository {
  final LocalDb db;
  final Clock now;
  DriftVisits(this.db, {this.now = nowMs});
  $VisitsTable get t => db.visits;
  @override
  Stream<List<Visit>> watchFailures() =>
      (db.select(t)
            ..where((r) => r.syncStatus.equals('failed'))
            ..orderBy([(r) => OrderingTerm.desc(r.createdAt)]))
          .watch()
          .map((rows) => rows.map(mapRow).toList());
  @override
  Stream<List<Visit>> watchDay(DateTime local) {
    final start = DateTime(
      local.year,
      local.month,
      local.day,
    ).millisecondsSinceEpoch;
    final end = DateTime(
      local.year,
      local.month,
      local.day + 1,
    ).millisecondsSinceEpoch;
    return (db.select(t)
          ..where(
            (r) =>
                r.createdAt.isBiggerOrEqualValue(start) &
                r.createdAt.isSmallerThanValue(end),
          )
          ..orderBy([
            (r) => OrderingTerm.desc(r.createdAt),
            (r) => OrderingTerm.desc(r.rowId),
          ]))
        .watch()
        .map((rows) => rows.map(mapRow).toList(growable: false));
  }

  @override
  Future<String> save(Draft draft) async {
    final id = const Uuid().v4(), time = now();
    await db
        .into(t)
        .insert(
          VisitsCompanion.insert(
            id: id,
            shopName: draft.shopName,
            outcome: draft.outcome.code,
            note: draft.note,
            photoPath: Value(draft.photoPath),
            createdAt: time,
            updatedAt: time,
          ),
        );
    return id;
  }

  @override
  Future<void> recover() async {
    await (db.update(t)..where((r) => r.syncStatus.equals('syncing'))).write(
      VisitsCompanion(
        syncStatus: const Value('pending'),
        updatedAt: Value(now()),
        nextRetryAt: const Value(null),
      ),
    );
  }

  @override
  Future<Visit?> claim() => db.transaction(() async {
    final time = now();
    final row =
        await (db.select(t)
              ..where(
                (r) =>
                    r.syncStatus.equals('pending') &
                    (r.nextRetryAt.isNull() |
                        r.nextRetryAt.isSmallerOrEqualValue(time)),
              )
              ..orderBy([
                (r) => OrderingTerm.asc(r.createdAt),
                (r) => OrderingTerm.asc(r.rowId),
              ])
              ..limit(1))
            .getSingleOrNull();
    if (row == null) {
      return null;
    }
    final visit = mapRow(row);
    await (db.update(t)..where((r) => r.id.equals(row.id))).write(
      VisitsCompanion(
        syncStatus: const Value('syncing'),
        updatedAt: Value(time),
        lastAttemptAt: Value(time),
        nextRetryAt: const Value(null),
      ),
    );
    return visit;
  });
  @override
  Future<void> finish(Visit visit, {String? error, int? retryAt}) async {
    final time = now();
    await (db.update(
          t,
        )..where((r) => r.id.equals(visit.id) & r.syncStatus.equals('syncing')))
        .write(
          VisitsCompanion(
            syncStatus: Value(
              error == null
                  ? 'synced'
                  : retryAt == null
                  ? 'failed'
                  : 'pending',
            ),
            updatedAt: Value(time),
            lastError: Value(error),
            nextRetryAt: Value(retryAt),
            retryCount: Value(
              error == null ? visit.retryCount : visit.retryCount + 1,
            ),
            syncedAt: Value(error == null ? time : null),
          ),
        );
  }

  @override
  Future<void> retry(String id) async {
    await (db.update(
      t,
    )..where((r) => r.id.equals(id) & r.syncStatus.equals('failed'))).write(
      VisitsCompanion(
        syncStatus: const Value('pending'),
        updatedAt: Value(now()),
        retryCount: const Value(0),
        nextRetryAt: const Value(null),
        lastError: const Value(null),
      ),
    );
  }

  @override
  Future<int?> nextDue() async {
    final next = t.nextRetryAt.min();
    final result =
        await (db.selectOnly(t)
              ..addColumns([next])
              ..where(t.syncStatus.equals('pending')))
            .getSingle();
    return result.read(next);
  }
}
