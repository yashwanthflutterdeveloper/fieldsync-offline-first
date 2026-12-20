import 'dart:convert';
import 'package:drift/drift.dart';
import '../../../core/database.dart';
import '../../../core/photos.dart';
import '../domain/visit.dart';

enum Mode {
  normal('Normal operation'),
  once('Fail next request'),
  down('Server unavailable'),
  slow('Slow network'),
  permanent('Permanent error'),
  lost('Lose next acknowledgment');

  const Mode(this.label);
  final String label;
}

class DemoRemote implements Remote {
  final RemoteDb db;
  final Photos photos;
  final Duration latency;
  Mode mode = Mode.normal;
  DemoRemote(
    this.db,
    this.photos, {
    this.latency = const Duration(milliseconds: 750),
  });
  Future<int> count() => db.receipts.count().getSingle();
  @override
  Future<void> put(Visit visit) async {
    final selected = mode;
    if (selected == Mode.once || selected == Mode.lost) {
      mode = Mode.normal;
    }
    await Future<void>.delayed(
      selected == Mode.slow ? const Duration(seconds: 6) : latency,
    );
    if (selected == Mode.once || selected == Mode.down) {
      throw const DeliveryError('Service temporarily unavailable');
    }
    if (selected == Mode.permanent) {
      throw const DeliveryError('Server rejected this visit', permanent: true);
    }
    // A repeated PUT for an immutable visit acknowledges the stored record.
    if (await (db.selectOnly(db.receipts)
              ..addColumns([db.receipts.id])
              ..where(db.receipts.id.equals(visit.id)))
            .getSingleOrNull() !=
        null) {
      return;
    }
    Uint8List? data;
    if (visit.photoPath != null) {
      try {
        data = await photos.checked(photos.file(visit.photoPath!));
      } catch (_) {
        throw const DeliveryError(
          'Photo missing or unreadable',
          permanent: true,
        );
      }
    }
    await db
        .into(db.receipts)
        .insert(
          ReceiptsCompanion.insert(
            id: visit.id,
            payload: jsonEncode({
              'shop': visit.shopName,
              'outcome': visit.outcome.code,
              'note': visit.note,
              'created': visit.createdAt,
            }),
            photo: Value(data),
            receivedAt: nowMs(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (selected == Mode.lost) {
      throw const DeliveryError('Confirmation lost');
    }
  }
}
