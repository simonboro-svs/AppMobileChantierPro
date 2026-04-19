import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/models/report.dart';
import 'app_badge.dart';

class ReportCardWidget extends StatelessWidget {
  final ReportListItem report;
  final VoidCallback? onTap;

  const ReportCardWidget({super.key, required this.report, this.onTap});

  @override
  Widget build(BuildContext context) {
    final (accentColor, _) = AppColors.statusColors(report.status);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.sm,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Accent bar
                Container(width: 4, color: accentColor),
                // Content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top row: status badge + date
                        Row(
                          children: [
                            AppBadge.status(report.status),
                            const Spacer(),
                            Text(
                              DateFormat('dd/MM/yy', 'fr').format(report.createdAt),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Title
                        Text(
                          report.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.foreground,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Bottom: author, images, comments
                        Row(
                          children: [
                            // Author
                            const Icon(Icons.person_outline, size: 13, color: AppColors.mutedLight),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                report.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                            if (report.teamName != null && report.teamName!.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 3, height: 3,
                                decoration: const BoxDecoration(
                                  color: AppColors.mutedLight,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.group_outlined, size: 13, color: AppColors.mutedLight),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  report.teamName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                ),
                              ),
                            ],
                            const Spacer(),
                            // Images + comments counters
                            if (report.imagesCount > 0) ...[
                              const Icon(Icons.image_outlined, size: 13, color: AppColors.mutedLight),
                              const SizedBox(width: 2),
                              Text(
                                '${report.imagesCount}',
                                style: const TextStyle(fontSize: 11, color: AppColors.muted),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (report.commentsCount > 0) ...[
                              const Icon(Icons.chat_bubble_outline, size: 13, color: AppColors.mutedLight),
                              const SizedBox(width: 2),
                              Text(
                                '${report.commentsCount}',
                                style: const TextStyle(fontSize: 11, color: AppColors.muted),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Chevron
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Center(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.mutedLight,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
