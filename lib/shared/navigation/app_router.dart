import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../features/reports/report_detail_screen.dart';
import '../../features/reports/create_report_screen.dart';
import '../../features/reports/edit_report_screen.dart';
import '../../features/reports/field_report_screen.dart';
import '../../features/reports/report_content_screen.dart';
import '../../features/reports/report_versions_screen.dart';
import '../../features/templates/templates_screen.dart';
import '../../features/templates/template_detail_screen.dart';
import '../../core/models/template.dart';
import '../../features/members/members_screen.dart';
import '../../features/settings/settings_screen.dart';
import 'main_scaffold.dart';

// ── Auth change notifier ───────────────────────────────────────────────────────
// Un ChangeNotifier léger dont le seul rôle est de signaler à GoRouter
// que l'état d'authentification a changé, sans jamais recréer le router.

class _AuthChangeNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Provider du notifier d'auth — créé une seule fois, écoute authProvider.
final _authChangeNotifierProvider = Provider<_AuthChangeNotifier>((ref) {
  final notifier = _AuthChangeNotifier();
  // ref.listen est valide ici : il est disposé avec le provider.
  ref.listen<AuthState>(authProvider, (_, __) => notifier.notify());
  return notifier;
});

// ── Router ────────────────────────────────────────────────────────────────────
// Le GoRouter est créé UNE SEULE FOIS. Il ne dépend d'aucune valeur qui change.
// Le _authChangeNotifierProvider déclenche la réévaluation du redirect
// sans jamais recréer l'instance GoRouter.

final routerProvider = Provider<GoRouter>((ref) {
  // ref.read (pas watch) : ce provider ne dépend de rien — il est créé une
  // seule fois et jamais invalidé. Utiliser ref.watch ici créerait une
  // dépendance qui pourrait forcer la recréation du GoRouter, ce qui
  // déclenche l'assertion _dependents.isEmpty (InheritedGoRouter démonté
  // alors que des widgets enfants en dépendent encore).
  final authListenable = ref.read(_authChangeNotifierProvider);

  return GoRouter(
    initialLocation: '/dashboard',
    refreshListenable: authListenable,
    redirect: (context, state) {
      final authState  = ref.read(authProvider);
      final isLoading  = authState.isLoading;
      final isLoggedIn = authState.isAuthenticated;
      final isAuthPath = state.matchedLocation.startsWith('/login') ||
                         state.matchedLocation.startsWith('/register');

      if (isLoading) return null;
      if (!isLoggedIn && !isAuthPath) return '/login';
      if (isLoggedIn && isAuthPath) return '/dashboard';
      return null;
    },
    routes: [
      // ── Auth ─────────────────────────────────────────────────────────
      GoRoute(
        path: '/login',
        pageBuilder: (_, state) => _fade(const LoginScreen(), state),
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (_, state) => _fade(const RegisterScreen(), state),
      ),

      // ── Main shell (bottom nav) ───────────────────────────────────────
      ShellRoute(
        // On passe location depuis state (paramètre du builder) directement,
        // sans GoRouterState.of(context) qui enregistrerait MainScaffold comme
        // dépendant du _GoRouterStateRegistration par-route de GoRouter 14.x.
        // Ce widget local est démonté à chaque navigation, ce qui provoque
        // l'assertion _dependents.isEmpty tant que le shell est encore dans l'arbre.
        builder: (context, state, child) => MainScaffold(
          location: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (_, state) => _fade(const DashboardScreen(), state),
          ),
          GoRoute(
            path: '/reports',
            pageBuilder: (_, state) => _fade(const ReportsScreen(), state),
            routes: [
              GoRoute(
                path: 'create',
                pageBuilder: (_, state) => _subPage(const CreateReportScreen(), state),
              ),
              GoRoute(
                path: 'field',
                pageBuilder: (_, state) => _subPage(const FieldReportScreen(), state),
              ),
              GoRoute(
                path: ':id',
                pageBuilder: (_, state) => _subPage(
                  ReportDetailScreen(
                    reportId: int.parse(state.pathParameters['id']!),
                  ),
                  state,
                ),
                routes: [
                  GoRoute(
                    path: 'content',
                    pageBuilder: (_, state) => _subPage(
                      ReportContentScreen(
                        reportId:    int.parse(state.pathParameters['id']!),
                        reportTitle: state.extra as String? ?? 'Rapport',
                      ),
                      state,
                    ),
                  ),
                  GoRoute(
                    path: 'edit',
                    pageBuilder: (_, state) => _subPage(
                      EditReportScreen(
                        reportId: int.parse(state.pathParameters['id']!),
                      ),
                      state,
                    ),
                  ),
                  GoRoute(
                    path: 'versions',
                    pageBuilder: (_, state) => _subPage(
                      ReportVersionsScreen(
                        reportId:    int.parse(state.pathParameters['id']!),
                        reportTitle: state.extra as String? ?? 'Rapport',
                      ),
                      state,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/templates',
            pageBuilder: (_, state) => _fade(const TemplatesScreen(), state),
            routes: [
              GoRoute(
                path: ':id',
                pageBuilder: (_, state) {
                  final template = state.extra as AppTemplate?;
                  if (template == null) {
                    return _subPage(
                      const Scaffold(body: Center(child: Text('Modèle introuvable.'))),
                      state,
                    );
                  }
                  return _subPage(TemplateDetailScreen(template: template), state);
                },
              ),
            ],
          ),
          GoRoute(
            path: '/members',
            pageBuilder: (_, state) => _fade(const MembersScreen(), state),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (_, state) => _fade(const SettingsScreen(), state),
          ),
        ],
      ),
    ],
    errorBuilder: (_, state) => Scaffold(
      body: Center(child: Text('Page introuvable : ${state.error}')),
    ),
  );
});

// ─────────────────────────────────────────────────────────────────────────
// PAGE TRANSITIONS
// ─────────────────────────────────────────────────────────────────────────
//
// RÈGLE CRITIQUE (GoRouter 14.x) :
//   - Avec CustomTransitionPage + animation : 2 pages COEXISTENT dans l'arbre
//     pendant l'animation. GoRouter démonte _GoRouterStateRegistration
//     (InheritedWidget) dès que la nouvelle page est poussée, AVANT qu'une
//     éventuelle async operation de l'ancienne page ait fini.
//     Si cette operation appelle setState() ou accède au context, l'assertion
//     _dependents.isEmpty échoue dans InheritedElement.unmount().
//   - Avec NoTransitionPage : pas d'animation → les 2 pages ne sont JAMAIS
//     en même temps dans l'arbre → pas de risque.
//
// SOLUTION APPLIQUÉE :
//   - TOUTES les pages (routines et sous-routes) utilisent NoTransitionPage
//   - Pas d'animation → cycle de vie des InheritedWidgets toujours respecté
//   - Performance : démontage immédiat = pas de rebuild inutile

Page<void> _fade(Widget child, GoRouterState state) {
  // Note : _fade n'existait que avec l'ancienne approche d'animation.
  // Remplacé par NoTransitionPage pour éviter le bug '_dependents.isEmpty'.
  return NoTransitionPage<void>(
    key: state.pageKey,
    child: child,
  );
}

Page<void> _subPage(Widget child, GoRouterState state) {
  return NoTransitionPage<void>(
    key: state.pageKey,
    child: child,
  );
}
