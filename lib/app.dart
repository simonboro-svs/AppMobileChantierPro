import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_theme.dart';
import 'shared/navigation/app_router.dart';

// ConsumerStatefulWidget pour lire le router UNE SEULE FOIS dans initState.
// Utiliser ref.watch(routerProvider) dans build() risque de déclencher une
// reconstruction avec une nouvelle instance de GoRouter, ce qui provoque
// l'assertion _dependents.isEmpty (InheritedGoRouter démonté alors que des
// widgets lui sont encore rattachés).
class ChantierProApp extends ConsumerStatefulWidget {
  const ChantierProApp({super.key});

  @override
  ConsumerState<ChantierProApp> createState() => _ChantierProAppState();
}

class _ChantierProAppState extends ConsumerState<ChantierProApp> {
  late final _router = ref.read(routerProvider);

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'ChantierPro',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: _router,
      builder: (context, child) {
        // Limite la taille de police max pour éviter les overflows
        // sur les appareils avec grande taille de texte système.
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              MediaQuery.of(context).textScaler.scale(1).clamp(0.85, 1.15),
            ),
          ),
          child: child!,
        );
      },
    );
  }
}
