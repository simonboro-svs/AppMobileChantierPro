import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';

enum AppButtonVariant { primary, outline, ghost, destructive }
enum AppButtonSize    { sm, md, lg }

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final Widget? icon;
  final bool isLoading;
  final bool fullWidth;

  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant   = AppButtonVariant.primary,
    this.size      = AppButtonSize.md,
    this.icon,
    this.isLoading = false,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || isLoading;

    // ── Sizing ────────────────────────────────────────────────────────
    final double hPad, vPad, fontSize, iconSize;
    switch (size) {
      case AppButtonSize.sm:
        hPad = 12; vPad = 8;  fontSize = 12; iconSize = 14;
      case AppButtonSize.lg:
        hPad = 20; vPad = 14; fontSize = 15; iconSize = 18;
      case AppButtonSize.md:
        hPad = 16; vPad = 12; fontSize = 14; iconSize = 16;
    }

    // ── Colors ────────────────────────────────────────────────────────
    Color bg, fg;
    Border? border;
    switch (variant) {
      case AppButtonVariant.outline:
        bg     = Colors.transparent;
        fg     = disabled ? AppColors.mutedLight : AppColors.foreground;
        border = Border.all(color: disabled ? AppColors.border : AppColors.border);
      case AppButtonVariant.ghost:
        bg     = Colors.transparent;
        fg     = disabled ? AppColors.mutedLight : AppColors.foreground;
        border = null;
      case AppButtonVariant.destructive:
        bg     = AppColors.errorLight;
        fg     = disabled ? AppColors.mutedLight : AppColors.error;
        border = Border.all(color: AppColors.error.withValues(alpha: 0.35));
      case AppButtonVariant.primary:
        bg     = disabled ? AppColors.border : AppColors.primary;
        fg     = Colors.white;
        border = null;
    }

    final radius = BorderRadius.circular(AppRadius.md);

    final content = Row(
      mainAxisSize:      fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: iconSize, height: iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor:  AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
          const SizedBox(width: 8),
        ] else if (icon != null) ...[
          IconTheme(data: IconThemeData(color: fg, size: iconSize), child: icon!),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color:      fg,
              fontSize:   fontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );

    return Opacity(
      opacity: disabled ? 0.55 : 1.0,
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          color: bg,
          child: InkWell(
            onTap:          disabled ? null : onPressed,
            splashColor:    fg.withValues(alpha: 0.1),
            highlightColor: fg.withValues(alpha: 0.05),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: radius,
                border:       border,
              ),
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
              width:   fullWidth ? double.infinity : null,
              child:   content,
            ),
          ),
        ),
      ),
    );
  }
}
