import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'app/theme.dart';
import 'features/visits/application/providers.dart';
import 'features/visits/presentation/dashboard.dart';
import 'features/visits/presentation/new_visit.dart';

void main() => runApp(const ProviderScope(child: FieldSync()));
final router = Provider((ref) {
  final r = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Dashboard()),
      GoRoute(path: '/new', builder: (_, _) => const NewVisit()),
    ],
  );
  ref.onDispose(r.dispose);
  return r;
});

class FieldSync extends ConsumerWidget {
  const FieldSync({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(servicesProvider);
    if (!state.hasValue) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(false),
        darkTheme: appTheme(true),
        home: Scaffold(
          body: Center(
            child: state.hasError
                ? FilledButton(
                    onPressed: () => ref.invalidate(servicesProvider),
                    child: const Text('Storage unavailable · Retry'),
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }
    ref.watch(lifecycle);
    return MaterialApp.router(
      title: 'FieldSync',
      debugShowCheckedModeBanner: false,
      theme: appTheme(false),
      darkTheme: appTheme(true),
      themeMode: ref.watch(themeMode),
      routerConfig: ref.watch(router),
    );
  }
}
