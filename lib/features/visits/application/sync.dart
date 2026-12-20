import 'dart:async';
import 'dart:developer' as dev;
import 'dart:math';
import '../domain/visit.dart';

class RetryPolicy {
  const RetryPolicy();
  int? delay(int failures, DeliveryError error) {
    if (error.permanent || failures >= 5) {
      return null;
    }
    return max(2000 << failures, error.retryAfter?.inMilliseconds ?? 0);
  }
}

class SyncCoordinator {
  final VisitRepository repo;
  final Remote remote;
  final Clock now;
  final RetryPolicy policy;
  final void Function(bool)? storageIssue;
  SyncCoordinator(
    this.repo,
    this.remote, {
    this.now = nowMs,
    this.policy = const RetryPolicy(),
    this.storageIssue,
  });
  Timer? _timer;
  bool _available = false,
      _foreground = true,
      _again = false,
      _disposed = false,
      _recover = true;
  Future<void>? _running;
  bool get active => _available && _foreground && !_disposed;
  void connection(bool value) {
    _available = value;
    run();
  }

  void foreground(bool value) {
    _foreground = value;
    run();
  }

  Future<void> retry(String id) async {
    await repo.retry(id);
    await run();
  }

  Future<void> run() {
    _timer?.cancel();
    if (_disposed) {
      return Future.value();
    }
    _again = true;
    return _running ??= _drain().whenComplete(() {
      _running = null;
      if (_again && !_disposed) {
        run();
      }
    });
  }

  Future<void> _drain() async {
    try {
      do {
        _again = false;
        if (_recover) {
          await repo.recover();
          _recover = false;
        }
        while (active) {
          final visit = await repo.claim();
          if (visit == null) {
            break;
          }
          // Connectivity may change while SQLite is claiming the row.
          if (!active) {
            await repo.recover();
            break;
          }
          await _deliver(visit);
        }
        storageIssue?.call(false);
        if (active) {
          final due = await repo.nextDue();
          if (due != null && active && !_again) {
            _timer = Timer(Duration(milliseconds: max(0, due - now())), run);
          }
        }
      } while (_again && !_disposed);
    } catch (e) {
      _recover = true;
      dev.log('storage_error type=${e.runtimeType}', name: 'sync');
      if (!_disposed) {
        storageIssue?.call(true);
        _timer = Timer(const Duration(seconds: 10), run);
      }
    }
  }

  Future<void> _deliver(Visit visit) async {
    DeliveryError? failure;
    try {
      await remote.put(visit).timeout(const Duration(seconds: 12));
    } on DeliveryError catch (e) {
      failure = e;
    } on TimeoutException {
      failure = const DeliveryError('Request timed out');
    } catch (_) {
      failure = const DeliveryError('Cannot reach service');
    }
    final delay = failure == null
        ? null
        : policy.delay(visit.retryCount, failure);
    await repo.finish(
      visit,
      error: failure?.message,
      retryAt: delay == null ? null : now() + delay,
    );
    dev.log(
      'delivery result=${failure == null
          ? 'ok'
          : delay == null
          ? 'failed'
          : 'retry'} attempt=${visit.retryCount + 1}',
      name: 'sync',
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    await _running;
  }
}
