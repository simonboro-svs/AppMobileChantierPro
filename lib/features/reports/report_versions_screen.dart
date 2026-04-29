import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/report.dart';
import '../../shared/navigation/app_router.dart';

class ReportVersionsScreen extends ConsumerStatefulWidget {
  final int reportId;
  final String reportTitle;
  const ReportVersionsScreen({
    super.key,
    required this.reportId,
    required this.reportTitle,
  });

  @override
  ConsumerState<ReportVersionsScreen> createState() => _ReportVersionsScreenState();
}

class _ReportVersionsScreenState extends ConsumerState<ReportVersionsScreen> {
  List<ReportVersion> _versions = [];
  bool _loading = true;
  bool _restoring = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await ref.read(apiServiceProvider).getVersions(widget.reportId);
      if (mounted) setState(() { _versions = list; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _saveVersion() async {
    final messenger = ScaffoldMessenger.of(context);
    final noteCtrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Sauvegarder une version'),
        content: TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(hintText: 'Note optionnelle…'),
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, noteCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Sauvegarder'),
          ),
        ],
      ),
    );
    if (note == null) return;
    try {
      await ref.read(apiServiceProvider).saveVersion(widget.reportId, note: note);
      await _load();
      if (mounted) _showSnack(messenger, 'Version sauvegardée !', success: true);
    } catch (e) {
      if (mounted) _showSnack(messenger, e.toString());
    }
  }

  Future<void> _restore(ReportVersion version) async {
    final router = ref.read(routerProvider); // capturer avant tout await
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Restaurer cette version ?'),
        content: Text(
          'Le contenu actuel sera sauvegardé automatiquement avant la restauration de la version du '
          '${DateFormat('dd/MM/yyyy à HH:mm', 'fr').format(version.createdAt)}.',
          style: const TextStyle(color: AppColors.muted, fontSize: 14),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Restaurer'),
          ),
        ],
      ),
    ) ?? false;
    if (!ok) return;

    setState(() => _restoring = true);
    try {
      await ref.read(apiServiceProvider).restoreVersion(widget.reportId, version.id);
      if (mounted) {
        _showSnack(messenger, 'Version restaurée avec succès !', success: true);
        router.pop(true); // retourne true → rechargement dans le parent
      }
    } catch (e) {
      if (mounted) { setState(() => _restoring = false); _showSnack(messenger, e.toString()); }
    }
  }

  void _snack(String msg, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: Colors.white, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ]),
      backgroundColor: success ? AppColors.success : AppColors.error,
    ));
  }

  void _showSnack(ScaffoldMessengerState messenger, String msg, {bool success = false}) {
    messenger.showSnackBar(SnackBar(
      content: Row(children: [
        Icon(success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: Colors.white, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ]),
      backgroundColor: success ? AppColors.success : AppColors.error,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 18),
          onPressed: () => ref.read(routerProvider).pop(),
        ),
        title: const Text('Historique des versions', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            icon: const Icon(Icons.save_outlined, size: 20),
            tooltip: 'Sauvegarder maintenant',
            onPressed: _saveVersion,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _restoring
          ? const Center(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Restauration en cours…', style: TextStyle(color: AppColors.muted)),
              ],
            ))
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.error),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Réessayer'),
                        ),
                      ],
                    ))
                  : _versions.isEmpty
                      ? Center(child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_rounded, size: 56, color: AppColors.border),
                            const SizedBox(height: 16),
                            const Text('Aucune version sauvegardée',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            const SizedBox(height: 8),
                            const Text('Les versions sont créées automatiquement\nlors de chaque modification.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.muted, fontSize: 13)),
                            const SizedBox(height: 24),
                            ElevatedButton.icon(
                              onPressed: _saveVersion,
                              icon: const Icon(Icons.save_outlined, size: 16),
                              label: const Text('Sauvegarder maintenant'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ],
                        ))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                          itemCount: _versions.length,
                          itemBuilder: (_, i) => _VersionTile(
                            version: _versions[i],
                            index: _versions.length - i,
                            isLatest: i == 0,
                            onRestore: () => _restore(_versions[i]),
                          ),
                        ),
    );
  }
}

class _VersionTile extends StatelessWidget {
  final ReportVersion version;
  final int index;
  final bool isLatest;
  final VoidCallback onRestore;
  const _VersionTile({
    required this.version,
    required this.index,
    required this.isLatest,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final isAuto = version.note == 'Sauvegarde automatique' ||
        version.note == 'Sauvegarde automatique avant restauration';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isLatest ? AppColors.primary.withValues(alpha: 0.4) : AppColors.border,
          width: isLatest ? 1.5 : 1,
        ),
        boxShadow: AppShadows.sm,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Icône ───────────────────────────────────────────────────
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: isLatest
                    ? AppColors.primaryLight
                    : isAuto
                        ? AppColors.surfaceVariant
                        : const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isAuto ? Icons.auto_awesome_rounded : Icons.save_rounded,
                size: 18,
                color: isLatest
                    ? AppColors.primary
                    : isAuto
                        ? AppColors.muted
                        : AppColors.warning,
              ),
            ),
            const SizedBox(width: 12),

            // ── Infos ────────────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(
                      'v$index',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: isLatest ? AppColors.primary : AppColors.foreground,
                      ),
                    ),
                    if (isLatest) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: const Text('Dernière',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                                color: AppColors.primary)),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      DateFormat('dd/MM HH:mm', 'fr').format(version.createdAt),
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ]),
                  const SizedBox(height: 3),
                  Text(
                    version.note.isNotEmpty ? version.note : 'Version manuelle',
                    style: TextStyle(
                      fontSize: 12,
                      color: isAuto ? AppColors.muted : AppColors.foregroundSub,
                      fontStyle: isAuto ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Par ${version.createdByName}',
                    style: const TextStyle(fontSize: 11, color: AppColors.mutedLight),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // ── Bouton restaurer ─────────────────────────────────────────
            if (!isLatest)
              GestureDetector(
                onTap: onRestore,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.restore_rounded, size: 13, color: AppColors.warning),
                      SizedBox(width: 4),
                      Text('Restaurer',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                              color: AppColors.warning)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
