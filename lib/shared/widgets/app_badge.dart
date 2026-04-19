import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';

class AppBadge extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final Widget? icon;
  final double fontSize;

  const AppBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.icon,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            IconTheme(
              data: IconThemeData(color: textColor, size: fontSize + 1),
              child: icon!,
            ),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  /// Badge de statut de rapport
  factory AppBadge.status(String status) {
    final (bg, text) = AppColors.statusColors(status);
    final label = switch (status) {
      'submitted' => 'Soumis',
      'approved'  => 'Approuvé',
      'archived'  => 'Archivé',
      _           => 'Brouillon',
    };
    return AppBadge(label: label, backgroundColor: bg, textColor: text);
  }

  /// Badge de rôle utilisateur
  factory AppBadge.role(String role) {
    final (bg, text) = AppColors.roleColors(role);
    final label = switch (role) {
      'super_admin'  => 'Super Admin',
      'org_owner'    => 'Propriétaire',
      'team_manager' => 'Manager',
      'standalone'   => 'Indépendant',
      _              => 'Membre',
    };
    return AppBadge(label: label, backgroundColor: bg, textColor: text);
  }

  /// Badge de plan
  factory AppBadge.plan(String plan) {
    final (bg, text) = AppColors.planColors(plan);
    final label = switch (plan) {
      'standard'   => 'Standard',
      'premium'    => 'Premium',
      'enterprise' => 'Enterprise',
      _            => 'Free',
    };
    return AppBadge(label: label, backgroundColor: bg, textColor: text);
  }
}
