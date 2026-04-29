import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers/auth_provider.dart';
import 'app_router.dart';

class _NavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String path;
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.path,
  });
}

class MainScaffold extends ConsumerWidget {
  final Widget child;
  final String location;
  const MainScaffold({super.key, required this.child, required this.location});

  static const _baseItems = [
    _NavItem(
      label: 'Accueil',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      path: '/dashboard',
    ),
    _NavItem(
      label: 'Rapports',
      icon: Icons.description_outlined,
      activeIcon: Icons.description_rounded,
      path: '/reports',
    ),
    _NavItem(
      label: 'Modèles',
      icon: Icons.grid_view_outlined,
      activeIcon: Icons.grid_view_rounded,
      path: '/templates',
    ),
  ];

  static const _membersItem = _NavItem(
    label: 'Membres',
    icon: Icons.people_outline_rounded,
    activeIcon: Icons.people_rounded,
    path: '/members',
  );

  static const _settingsItem = _NavItem(
    label: 'Profil',
    icon: Icons.person_outline_rounded,
    activeIcon: Icons.person_rounded,
    path: '/settings',
  );

  List<_NavItem> _itemsForRole(String? role) {
    final items = List<_NavItem>.from(_baseItems);
    if (role == 'super_admin' || role == 'org_owner' || role == 'team_manager') {
      items.add(_membersItem);
    }
    items.add(_settingsItem);
    return items;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user  = ref.watch(currentUserProvider);
    final items = _itemsForRole(user?.role);
    // location vient du paramètre passé par ShellRoute.builder — pas de
    // GoRouterState.of(context) qui créerait une dépendance sur le
    // _GoRouterStateRegistration par-route de GoRouter 14.x.

    int currentIndex = items.indexWhere((item) => location.startsWith(item.path));
    if (currentIndex < 0) currentIndex = 0;

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.navBar,
          border: const Border(top: BorderSide(color: AppColors.border, width: 0.5)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: items.asMap().entries.map((e) {
                final index    = e.key;
                final item     = e.value;
                final selected = index == currentIndex;

                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (!selected) {
                        HapticFeedback.lightImpact();
                        ref.read(routerProvider).go(item.path);
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeInOut,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Icon with indicator
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            decoration: BoxDecoration(
                              color: selected ? AppColors.primaryLight : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              selected ? item.activeIcon : item.icon,
                              size: 22,
                              color: selected ? AppColors.primary : AppColors.navInactive,
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected ? AppColors.primary : AppColors.navInactive,
                            ),
                            child: Text(item.label),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}
