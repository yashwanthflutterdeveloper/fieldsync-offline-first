import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme.dart';
import '../application/providers.dart';
import '../domain/visit.dart';

void message(BuildContext c, String text) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
}

Future<T?> sheet<T>(BuildContext c, String title, List<Widget> children) =>
    showModalBottomSheet<T>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Space.page,
            0,
            Space.page,
            Space.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: context.type.titleLarge),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );

class BottomAction extends StatelessWidget {
  final Widget child;
  const BottomAction(this.child, {super.key});
  @override
  Widget build(BuildContext c) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 610),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    ),
  );
}

class Tag extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  const Tag(this.label, this.color, this.icon, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 9),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

class StatusLabel extends StatelessWidget {
  final SyncStatus status;
  const StatusLabel(this.status, {super.key});
  @override
  Widget build(BuildContext c) {
    final p = c.colors;
    final (color, icon) = switch (status) {
      SyncStatus.pending => (p.amber, Icons.schedule),
      SyncStatus.syncing => (p.blue, Icons.sync),
      SyncStatus.synced => (p.success, Icons.check_circle_outline),
      SyncStatus.failed => (p.danger, Icons.error_outline),
    };
    return AnimatedSwitcher(
      duration: c.motion,
      child: Tag(status.label, color, icon, key: ValueKey(status)),
    );
  }
}

class Thumbnail extends ConsumerWidget {
  final String? path;
  final double size;
  const Thumbnail(this.path, {super.key, this.size = 50});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    Widget fallback(IconData icon, String label) => ColoredBox(
      color: c.colors.tint,
      child: Center(
        child: Icon(
          icon,
          semanticLabel: label,
          color: c.colors.secondary,
          size: 26,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(
        width: size > 100 ? double.infinity : size,
        height: size,
        child: path == null
            ? fallback(Icons.storefront_outlined, 'Shop')
            : Image.file(
                ref.watch(photos).file(path!),
                cacheWidth: size > 100 ? 960 : 180,
                fit: BoxFit.cover,
                semanticLabel: 'Shop photo',
                errorBuilder: (_, _, _) =>
                    fallback(Icons.broken_image_outlined, 'Photo unavailable'),
              ),
      ),
    );
  }
}

class Offline extends StatelessWidget {
  const Offline({super.key});
  @override
  Widget build(BuildContext c) => Container(
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: c.colors.amber.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Icon(Icons.cloud_off_outlined, color: c.colors.amber),
        const SizedBox(width: 10),
        const Expanded(
          child: Text('You’re offline. Visits will sync when you reconnect.'),
        ),
      ],
    ),
  );
}
