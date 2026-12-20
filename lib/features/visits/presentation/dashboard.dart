import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../app/theme.dart';
import '../application/providers.dart';
import '../data/demo_remote.dart';
import '../domain/visit.dart';
import 'common.dart';

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({super.key});
  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard> {
  bool searching = false;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> create() async {
    final ok = await context.push<bool>('/new');
    if (mounted && ok == true) {
      ref.read(filter.notifier).state = null;
      ref.read(search.notifier).state = '';
      setState(() => searching = false);
      if (scroll.hasClients) {
        scroll.jumpTo(0);
      }
      message(context, 'Visit saved on this device');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final s = ref.read(services);
      if (s.recovered != null) {
        create();
      } else if (s.pickerError) {
        message(context, 'Photo recovery failed. Choose the photo again.');
      }
    });
  }

  Future<void> settings() async {
    final mode = await sheet<ThemeMode>(context, 'Appearance', [
      for (final m in ThemeMode.values)
        ListTile(
          leading: Icon(
            [
              Icons.brightness_auto_outlined,
              Icons.light_mode_outlined,
              Icons.dark_mode_outlined,
            ][m.index],
          ),
          title: Text(['System default', 'Light', 'Dark'][m.index]),
          trailing: ref.read(themeMode) == m ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, m),
        ),
    ]);
    if (mode != null && mounted) {
      try {
        await ref.read(appearance)(mode);
      } catch (_) {
        if (mounted) {
          message(context, 'Could not save appearance');
        }
      }
    }
  }

  Future<void> debugPanel() async {
    final api = ref.read(services).remote;
    int count;
    try {
      count = await api.count();
    } catch (_) {
      if (mounted) {
        message(context, 'Demo storage unavailable');
      }
      return;
    }
    if (!mounted) {
      return;
    }
    final result = await sheet<Mode>(context, 'Demo backend', [
      Text(
        'Debug only  ·  $count unique remote visits\nDevice connectivity is unchanged.',
        style: context.type.bodySmall,
      ),
      for (final m in Mode.values)
        ListTile(
          title: Text(m == Mode.normal ? 'Restore normal operation' : m.label),
          trailing: api.mode == m ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, m),
        ),
    ]);
    if (result != null && mounted) {
      api.mode = result;
      setState(() {});
      ref.read(coordinator).run();
    }
  }

  Future<void> sync() async {
    // Manual refresh also repairs missed platform connectivity events.
    await ref.read(lifecycle)();
    if (!mounted) {
      return;
    }
    final online = ref.read(connected);
    if (!online) {
      message(context, 'Offline · your visits are stored safely');
    }
    await ref.read(coordinator).run();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(visits);
    final list = ref.watch(visible);
    final online = ref.watch(connected), p = context.colors;
    final selected = ref.watch(filter);
    final mode = ref.watch(services).remote.mode;
    final summary = ref.watch(counts);
    return Scaffold(
      bottomNavigationBar: BottomAction(
        FilledButton.icon(
          onPressed: create,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Log New Visit'),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: RefreshIndicator(
              onRefresh: sync,
              child: CustomScrollView(
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.page,
                      Space.sm,
                      Space.page,
                      0,
                    ),
                    sliver: SliverList.list(
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.asset(
                                'assets/branding/mark.png',
                                width: 34,
                                height: 34,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'FieldSync',
                                style: context.type.titleLarge,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Appearance',
                              onPressed: settings,
                              icon: const Icon(Icons.contrast),
                            ),
                            if (kDebugMode)
                              IconButton(
                                tooltip: 'Demo controls',
                                onPressed: debugPanel,
                                icon: Icon(
                                  Icons.tune_rounded,
                                  color: mode == Mode.normal
                                      ? p.muted
                                      : p.danger,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: Space.lg),
                        Text(
                          DateFormat(
                            'EEEE, d MMMM yyyy',
                          ).format(ref.watch(day)),
                          style: context.type.bodySmall,
                        ),
                        const SizedBox(height: Space.xs),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Today’s visits',
                              style: context.type.headlineMedium,
                            ),
                            Tag(
                              online ? 'Online' : 'Offline',
                              online ? p.success : p.amber,
                              online ? Icons.wifi : Icons.wifi_off,
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.lg),
                        if (!online) const Offline(),
                        if (ref.watch(warning))
                          TextButton(
                            onPressed: sync,
                            child: const Text(
                              'Sync storage unavailable · Retry',
                            ),
                          ),
                        if (data.hasValue) Overview(summary, sync),
                        if (kDebugMode && mode != Mode.normal)
                          TextButton(
                            onPressed: debugPanel,
                            child: Text('Demo · ${mode.label}'),
                          ),
                        const SizedBox(height: Space.md),
                        Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final f in [
                                      null,
                                      SyncStatus.pending,
                                      SyncStatus.synced,
                                      SyncStatus.failed,
                                    ])
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 7,
                                        ),
                                        child: ChoiceChip(
                                          visualDensity: VisualDensity.compact,
                                          showCheckmark: false,
                                          labelPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 3,
                                              ),
                                          shape: const StadiumBorder(),
                                          selectedColor: p.primary,
                                          backgroundColor: p.surface,
                                          side: BorderSide(
                                            color: selected == f
                                                ? p.primary
                                                : p.border,
                                          ),
                                          label: Text(
                                            f?.label ?? 'All',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: f == selected
                                                  ? Theme.of(
                                                      context,
                                                    ).colorScheme.onPrimary
                                                  : p.muted,
                                            ),
                                          ),
                                          selected: selected == f,
                                          onSelected: (_) =>
                                              ref.read(filter.notifier).state =
                                                  f,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: searching ? 'Close search' : 'Search',
                              onPressed: () {
                                setState(() => searching = !searching);
                                ref.read(search.notifier).state = '';
                              },
                              icon: Icon(
                                searching ? Icons.close : Icons.search,
                              ),
                            ),
                          ],
                        ),
                        if (searching)
                          TextField(
                            autofocus: true,
                            decoration: const InputDecoration(
                              hintText: 'Search shops',
                            ),
                            onChanged: (v) =>
                                ref.read(search.notifier).state = v,
                          ),
                        const SizedBox(height: 10),
                        if (data.hasError)
                          TextButton(
                            onPressed: () => ref.invalidate(visits),
                            child: const Text('Unable to read visits · Retry'),
                          )
                        else if (!data.hasValue)
                          const LinearProgressIndicator()
                        else if (list.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 32,
                                  backgroundColor: p.tint,
                                  child: Icon(
                                    Icons.storefront_outlined,
                                    size: 32,
                                    color: p.secondary,
                                  ),
                                ),
                                const SizedBox(height: Space.lg),
                                Text(
                                  ref.watch(search).isNotEmpty
                                      ? 'No matching shops'
                                      : selected == null
                                      ? 'No visits yet'
                                      : 'No ${selected.label.toLowerCase()} visits',
                                  style: context.type.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  selected == null && !searching
                                      ? 'Log your first shop visit, even offline.'
                                      : 'Try another filter or shop name.',
                                  style: context.type.bodySmall,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: Space.insets,
                    sliver: SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) =>
                          VisitCard(list[i], key: ValueKey(list[i].id)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Overview extends StatelessWidget {
  final Counts totals;
  final Future<void> Function() sync;
  const Overview(this.totals, this.sync, {super.key});
  @override
  Widget build(BuildContext c) {
    final value = totals.total == 0 ? 0.0 : totals.synced / totals.total;
    final accent = c.colors.accent;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 10, 14, 17),
      decoration: BoxDecoration(
        color: c.colors.panel,
        borderRadius: BorderRadius.circular(20),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 13),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Daily overview',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Sync details',
                  color: Colors.white,
                  onPressed: () => sheet(c, 'Synchronization', [
                    Text(
                      '${totals.synced} of ${totals.total} synced today. Pending includes uploads in progress. Failed visits need manual retry.',
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Saving is local. Sync processes eligible visits from all dates when FieldSync is open.',
                    ),
                    const FailedQueue(),
                    const SizedBox(height: Space.lg),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(c);
                        sync();
                      },
                      child: const Text('Sync now'),
                    ),
                  ]),
                  icon: const Icon(Icons.info_outline, size: 21),
                ),
                IconButton(
                  tooltip: 'Sync now',
                  color: Colors.white,
                  onPressed: sync,
                  icon: const Icon(Icons.sync_rounded),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${totals.total} ${totals.total == 1 ? 'visit' : 'visits'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 30,
                      letterSpacing: -.8,
                    ),
                  ),
                ),
                Text(
                  '${(100 * value).round()}%',
                  style: TextStyle(
                    color: accent,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: c.motion,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                color: accent,
                backgroundColor: Colors.white24,
                borderRadius: BorderRadius.circular(9),
                minHeight: 6,
                semanticsLabel: 'Sync completion',
              ),
            ),
            const SizedBox(height: Space.lg),
            Row(
              children: [
                for (final item in [
                  ('Synced', totals.synced),
                  ('Pending', totals.pending),
                  ('Failed', totals.failed),
                ])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.$2}',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          item.$1,
                          style: const TextStyle(color: Color(0xffdbece3)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class FailedQueue extends ConsumerWidget {
  const FailedQueue({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(failures);
    if (data.hasError) {
      return const Text('Could not read the retry queue');
    }
    return Column(
      children: [
        for (final v in data.value ?? <Visit>[])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(v.shopName),
            subtitle: Text(
              DateFormat.yMMMd().format(
                DateTime.fromMillisecondsSinceEpoch(v.createdAt),
              ),
            ),
            trailing: TextButton(
              onPressed: () async {
                try {
                  await ref.read(coordinator).retry(v.id);
                } catch (_) {
                  if (context.mounted) {
                    message(context, 'Could not queue visit');
                  }
                }
              },
              child: const Text('Retry'),
            ),
          ),
      ],
    );
  }
}

class VisitCard extends ConsumerWidget {
  final Visit v;
  const VisitCard(this.v, {super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final p = c.colors;
    final time = DateFormat.jm().format(
      DateTime.fromMillisecondsSinceEpoch(v.createdAt),
    );
    Future<void> retry() async {
      try {
        await ref.read(coordinator).retry(v.id);
      } catch (_) {
        if (c.mounted) {
          message(c, 'Could not queue visit. Try again.');
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: p.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => sheet(c, v.shopName, [
            Text('${v.outcome.label} · $time'),
            if (v.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(v.note),
              ),
            if (v.photoPath != null) Thumbnail(v.photoPath, size: 220),
            const SizedBox(height: 14),
            Text('Status at opening · ${v.syncStatus.label}'),
            if (v.lastError != null) Text(v.lastError!),
            if (v.nextRetryAt != null)
              Text(
                'Next eligible retry · ${DateFormat.jms().format(DateTime.fromMillisecondsSinceEpoch(v.nextRetryAt!))}',
              ),
            Text('Failed attempts · ${v.retryCount}'),
          ]),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Thumbnail(v.photoPath),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.shopName,
                            style: c.type.titleMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(v.outcome.label, style: c.type.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                if (v.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      v.note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(height: Space.md),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(time, style: c.type.bodySmall),
                    StatusLabel(v.syncStatus),
                    if (v.syncStatus == SyncStatus.failed)
                      TextButton.icon(
                        onPressed: retry,
                        icon: const Icon(Icons.replay, size: 18),
                        label: const Text('Retry'),
                      ),
                  ],
                ),
                if (v.nextRetryAt != null)
                  Text(
                    'Retry from ${DateFormat.jms().format(DateTime.fromMillisecondsSinceEpoch(v.nextRetryAt!))}',
                    style: c.type.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
