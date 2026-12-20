import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/database.dart';
import '../../../core/photos.dart';
import '../data/demo_remote.dart';
import '../data/repository.dart';
import '../domain/visit.dart';
import 'sync.dart';

class Services {
  final LocalDb db;
  final DemoRemote remote;
  final Photos photos;
  final ThemeMode initial;
  final VisitRepository repo;
  String? recovered;
  bool pickerError = false;
  Services(this.db, this.remote, this.photos, this.initial, this.repo);
  static Future<Services> open() async {
    final dir = (await getApplicationSupportDirectory()).path;
    final db = LocalDb.file(File(p.join(dir, 'fieldsync.sqlite')));
    final other = RemoteDb.file(
      File(p.join(dir, 'fieldsync_demo_remote.sqlite')),
    );
    final photos = Photos(Directory(p.join(dir, 'photos')));
    try {
      final theme =
          (await db.select(db.preferences).getSingleOrNull())?.setting;
      final services = Services(
        db,
        DemoRemote(other, photos),
        photos,
        ThemeMode.values.where((m) => m.name == theme).firstOrNull ??
            ThemeMode.system,
        DriftVisits(db),
      );
      final keys = await (db.selectOnly(
        db.visits,
      )..addColumns([db.visits.photoPath])).get();
      try {
        await photos.clean(
          keys
              .map((r) => r.read(db.visits.photoPath))
              .whereType<String>()
              .toSet(),
        );
      } on FileSystemException {
        /* Cleanup can wait. */
      }
      if (Platform.isAndroid) {
        try {
          final lost = await ImagePicker().retrieveLostData();
          final file = lost.files?.firstOrNull;
          if (file != null) {
            services.recovered = await photos.stagePicker(File(file.path));
          }
          services.pickerError = lost.exception != null;
        } catch (_) {
          services.pickerError = true;
        }
      }
      return services;
    } catch (_) {
      await db.close();
      await other.close();
      rethrow;
    }
  }

  Future<void> close() async {
    await db.close();
    await remote.db.close();
  }
}

final servicesProvider = FutureProvider<Services>((ref) async {
  final value = await Services.open();
  if (!ref.mounted) {
    await value.close();
  } else {
    ref.onDispose(value.close);
  }
  return value;
});
final services = Provider((ref) => ref.watch(servicesProvider).requireValue);
final repository = Provider<VisitRepository>((ref) => ref.watch(services).repo);
final photos = Provider((ref) => ref.watch(services).photos);
final clock = Provider<Clock>((ref) => nowMs);
final policy = Provider((ref) => const RetryPolicy());
final warning = StateProvider<bool>((ref) => false);
final day = StateProvider((ref) => DateTime.now());
final connected = StateProvider<bool>((ref) => false);
final filter = StateProvider<SyncStatus?>((ref) => null);
final search = StateProvider((ref) => '');
final themeMode = StateProvider((ref) => ref.watch(services).initial);
final visits = StreamProvider(
  (ref) => ref.watch(repository).watchDay(ref.watch(day)),
);
typedef Counts = ({int total, int synced, int pending, int failed});
final failures = StreamProvider.autoDispose(
  (ref) => ref.watch(repository).watchFailures(),
);
final counts = Provider<Counts>((ref) {
  final rows = ref.watch(visits).value ?? [];
  final synced = rows.where((v) => v.syncStatus == SyncStatus.synced).length;
  final failed = rows.where((v) => v.syncStatus == SyncStatus.failed).length;
  return (
    total: rows.length,
    synced: synced,
    failed: failed,
    pending: rows.length - synced - failed,
  );
});
final visible = Provider((ref) {
  final f = ref.watch(filter), q = ref.watch(search).trim().toLowerCase();
  return (ref.watch(visits).value ?? [])
      .where(
        (v) =>
            (f == null ||
                f == v.syncStatus ||
                (f == SyncStatus.pending &&
                    v.syncStatus == SyncStatus.syncing)) &&
            v.shopName.toLowerCase().contains(q),
      )
      .toList();
});
final coordinator = Provider((ref) {
  final worker = SyncCoordinator(
    ref.watch(repository),
    ref.watch(services).remote,
    now: ref.watch(clock),
    policy: ref.watch(policy),
    storageIssue: (value) {
      if (ref.mounted && ref.read(warning) != value) {
        ref.read(warning.notifier).state = value;
      }
    },
  );
  ref.onDispose(worker.dispose);
  return worker;
});
final lifecycle = Provider((ref) {
  final worker = ref.watch(coordinator);
  Timer? midnight;
  final net = Connectivity();
  int epoch = 0;
  bool paused = false;
  void update(List<ConnectivityResult> results) {
    if (!ref.mounted) {
      return;
    }
    epoch++;
    final online = results.any((v) => v != ConnectivityResult.none);
    ref.read(connected.notifier).state = online;
    worker.connection(online);
  }

  Future<void> check() async {
    if (!ref.mounted || paused) {
      return;
    }
    final today = DateTime.now();
    ref.read(day.notifier).state = today;
    midnight?.cancel();
    midnight = Timer(
      DateTime(today.year, today.month, today.day + 1).difference(today),
      check,
    );
    final token = ++epoch;
    try {
      final result = await net.checkConnectivity();
      if (token == epoch) {
        update(result);
      }
    } catch (_) {
      if (token == epoch) {
        update([ConnectivityResult.none]);
      }
    }
    if (ref.mounted && !paused) {
      worker.foreground(true);
    }
  }

  final sub = net.onConnectivityChanged.listen(update, onError: (_) => check());
  final listener = AppLifecycleListener(
    onResume: () {
      paused = false;
      check();
    },
    onPause: () {
      paused = true;
      epoch++;
      worker.foreground(false);
      midnight?.cancel();
    },
  );
  Future.microtask(check);
  ref.onDispose(() {
    midnight?.cancel();
    sub.cancel();
    listener.dispose();
  });
  return check;
});
final appearance = Provider((ref) {
  final db = ref.watch(services).db;
  return (ThemeMode value) async {
    await db
        .into(db.preferences)
        .insertOnConflictUpdate(Preference(name: 'theme', setting: value.name));
    if (ref.mounted) {
      ref.read(themeMode.notifier).state = value;
    }
  };
});
final form = ChangeNotifierProvider.autoDispose(
  (ref) => VisitFormModel(ref.watch(services), ref.watch(coordinator)),
);

Future<XFile?> pickShopPhoto(ImageSource source) => ImagePicker().pickImage(
  source: source,
  maxWidth: 1600,
  maxHeight: 1600,
  imageQuality: 80,
  requestFullMetadata: false,
);

class VisitFormModel extends ChangeNotifier {
  final Future<XFile?> Function(ImageSource) picker;
  final Services app;
  final SyncCoordinator worker;
  VisitOutcome? outcome;
  String? photo, error;
  bool busy = false, saved = false, closed = false;
  VisitFormModel(this.app, this.worker, {this.picker = pickShopPhoto}) {
    photo = app.recovered;
    app.recovered = null;
  }
  void choose(VisitOutcome? value) {
    outcome = value;
    notifyListeners();
  }

  Future<void> pick(ImageSource? source) async {
    if (busy) {
      return;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      String? next;
      if (source != null) {
        final x = await picker(source);
        if (x == null) {
          return;
        }
        next = await app.photos.stagePicker(File(x.path));
      }
      if (closed) {
        await app.photos.discard(next);
        return;
      }
      final old = photo;
      photo = next;
      await app.photos.discard(old);
    } on FileSystemException {
      error = 'Could not store the photo. Check available space.';
    } on PlatformException {
      error =
          'Camera or gallery unavailable. Check app permissions in Settings.';
    } catch (_) {
      error = 'Cannot read this image. Choose another photo.';
    } finally {
      busy = false;
      if (!closed) {
        notifyListeners();
      }
    }
  }

  Future<bool> save(String name, String notes) async {
    if (busy || saved || outcome == null) {
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      if (photo != null) {
        try {
          await app.photos.checked(app.photos.file(photo!));
        } catch (_) {
          error = 'Photo unavailable. Replace or remove it.';
          return false;
        }
      }
      await app.repo.save(
        Draft(name, outcome!, notes: notes, photoPath: photo),
      );
      saved = true;
      worker.run();
      return true;
    } catch (_) {
      error = 'Could not save. Check device storage and retry.';
      return false;
    } finally {
      busy = false;
      if (!closed) {
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    closed = true;
    if (!saved && !busy) {
      app.photos.discard(photo);
    }
    super.dispose();
  }
}
