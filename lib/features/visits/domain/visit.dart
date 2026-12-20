enum VisitOutcome {
  successful('successful', 'Successful'),
  followUpRequired('follow_up', 'Follow-up required'),
  shopClosed('closed', 'Shop closed'),
  notInterested('declined', 'Not interested');

  const VisitOutcome(this.code, this.label);
  final String code, label;
  static VisitOutcome parse(String code) =>
      values.firstWhere((v) => v.code == code);
}

enum SyncStatus {
  pending('Pending'),
  syncing('Syncing'),
  synced('Synced'),
  failed('Failed');

  const SyncStatus(this.label);
  final String label;
}

class Draft {
  final String shopName, note;
  final VisitOutcome outcome;
  final String? photoPath;
  Draft(String name, this.outcome, {String notes = '', this.photoPath})
    : shopName = name.trim(),
      note = notes.trim() {
    if (shopName.isEmpty ||
        shopName.runes.length > 100 ||
        note.runes.length > 500) {
      throw const FormatException('Check shop name and notes');
    }
  }
}

class Visit {
  final String id, shopName, note;
  final VisitOutcome outcome;
  final String? photoPath, lastError;
  final SyncStatus syncStatus;
  final int createdAt, updatedAt, retryCount;
  final int? lastAttemptAt, nextRetryAt, syncedAt;
  const Visit({
    required this.id,
    required this.shopName,
    required this.note,
    required this.outcome,
    required this.createdAt,
    required this.updatedAt,
    required this.syncStatus,
    required this.retryCount,
    this.photoPath,
    this.lastError,
    this.lastAttemptAt,
    this.nextRetryAt,
    this.syncedAt,
  });
}

typedef Clock = int Function();
int nowMs() => DateTime.now().millisecondsSinceEpoch;

abstract interface class VisitRepository {
  Stream<List<Visit>> watchFailures();
  Stream<List<Visit>> watchDay(DateTime local);
  Future<String> save(Draft draft);
  Future<Visit?> claim();
  Future<void> recover();
  Future<void> finish(Visit visit, {String? error, int? retryAt});
  Future<void> retry(String id);
  Future<int?> nextDue();
}

abstract interface class Remote {
  Future<void> put(Visit visit);
}

class DeliveryError implements Exception {
  final String message;
  final bool permanent;
  final Duration? retryAfter;
  const DeliveryError(this.message, {this.permanent = false, this.retryAfter});
}
