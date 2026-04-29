import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_file/open_file.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/report.dart';
import '../../shared/widgets/app_badge.dart';
import '../../shared/widgets/app_avatar.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/skeleton_loader.dart';
import '../../shared/navigation/app_router.dart';
import '../../shared/utils/lifecycle_safe_async.dart';

class ReportDetailScreen extends ConsumerStatefulWidget {
  final int reportId;
  const ReportDetailScreen({super.key, required this.reportId});

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  ReportDetail? _report;
  List<Comment>      _comments = [];
  List<ReportImage>  _images   = [];
  bool _loading    = true;
  bool _submitting = false;
  bool _aiLoading  = false;
  bool _uploadingImage = false;
  String? _error;
  String? _aiSummary;

  final _commentCtrl  = TextEditingController();
  final _scrollCtrl   = ScrollController();
  final _imagePicker  = ImagePicker();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);
      final results = await Future.wait([
        api.getReport(widget.reportId),
        api.getComments(widget.reportId),
        api.getReportImages(widget.reportId),
      ]);
      if (mounted) {
        setState(() {
          _report   = results[0] as ReportDetail;
          _comments = results[1] as List<Comment>;
          _images   = results[2] as List<ReportImage>;
          _loading  = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    // SÉCURITÉ: Récupérer messager AVANT les awaits qui peuvent démonter le widget
    final messenger = getMessengerBeforeAsync();
    final picked = await _imagePicker.pickImage(source: source, imageQuality: 85);
    
    // Si utilisateur a fermé le picker ou navigué ailleurs → abort
    if (picked == null || !mounted) return;
    
    setState(() => _uploadingImage = true);
    try {
      await ref.read(apiServiceProvider).uploadReportImage(widget.reportId, File(picked.path));
      if (!mounted) return;  // Vérification après chaque await important
      
      final imgs = await ref.read(apiServiceProvider).getReportImages(widget.reportId);
      if (!mounted) return;  // Doublement important pour Future.wait-like patterns
      
      setState(() { _images = imgs; _uploadingImage = false; });
      showSnackBarSafely(messenger, SnackBar(
        content: const Row(children: [
          Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Expanded(child: Text('Photo ajoutée !')),
        ]),
        backgroundColor: AppColors.success,
      ));
    } catch (e) {
      if (mounted) {
        setState(() => _uploadingImage = false);
        showSnackBarSafely(messenger, SnackBar(
          content: Row(children: [
            const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(e.toString())),
          ]),
          backgroundColor: AppColors.error,
        ));
      }
    }
  }

  Future<void> _deleteImage(ReportImage image) async {
    final messenger = getMessengerBeforeAsync();
    final ok = await _confirmDialog('Supprimer cette photo ?', 'Cette action est irréversible.',
        confirmLabel: 'Supprimer', destructive: true);
    if (!ok || !mounted) return;
    
    try {
      await ref.read(apiServiceProvider).deleteReportImage(widget.reportId, image.id);
      if (mounted) setState(() => _images.removeWhere((i) => i.id == image.id));
    } catch (e) {
      if (mounted) showSnackBarSafely(messenger, SnackBar(
        content: Row(children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(e.toString())),
        ]),
        backgroundColor: AppColors.error,
      ));
    }
  }

  void _openPhotoPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          Container(width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          ListTile(
            leading: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.camera_alt_rounded, color: AppColors.primary, size: 20),
            ),
            title: const Text('Prendre une photo', style: TextStyle(fontWeight: FontWeight.w600)),
            onTap: () { Navigator.pop(context); _pickImage(ImageSource.camera); },
          ),
          ListTile(
            leading: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: AppColors.successLight, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.photo_library_rounded, color: AppColors.success, size: 20),
            ),
            title: const Text('Choisir depuis la galerie', style: TextStyle(fontWeight: FontWeight.w600)),
            onTap: () { Navigator.pop(context); _pickImage(ImageSource.gallery); },
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
        ]),
      ),
    );
  }

  void _openVoiceSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VoiceSheet(
        reportId: widget.reportId,
        onTranscribed: (text) {
          // Vérifier mounted car ce callback peut être appelé après une navigation
          if (mounted) {
            _commentCtrl.text = text;
            _snack('Transcription ajoutée au commentaire !', success: true);
          }
        },
        onAddedAsComment: (comment) {
          if (mounted) {
            setState(() => _comments.insert(0, comment));
            _snack('Message vocal ajouté !', success: true);
          }
        },
      ),
    );
  }

  Future<void> _submit() async {
    final messenger = getMessengerBeforeAsync();
    setState(() => _submitting = true);
    try {
      await ref.read(apiServiceProvider).submitReport(widget.reportId);
      if (!mounted) return;  // Widget peut être démonté entre les deux awaits
      await _load();
      
      if (mounted) showSnackBarSafely(messenger, SnackBar(
        content: const Row(children: [
          Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Expanded(child: Text('Rapport soumis avec succès !')),
        ]),
        backgroundColor: AppColors.success,
      ));
    } catch (e) {
      if (mounted) showSnackBarSafely(messenger, SnackBar(
        content: Row(children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(e.toString())),
        ]),
        backgroundColor: AppColors.error,
      ));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _approve() async {
    final messenger = getMessengerBeforeAsync();
    setState(() => _submitting = true);
    try {
      await ref.read(apiServiceProvider).approveReport(widget.reportId);
      if (!mounted) return;
      await _load();
      
      if (mounted) showSnackBarSafely(messenger, SnackBar(
        content: const Row(children: [
          Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          SizedBox(width: 10),
          Expanded(child: Text('Rapport approuvé !')),
        ]),
        backgroundColor: AppColors.success,
      ));
    } catch (e) {
      if (mounted) showSnackBarSafely(messenger, SnackBar(
        content: Row(children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(e.toString())),
        ]),
        backgroundColor: AppColors.error,
      ));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _archive() async {
    final router = ref.read(routerProvider);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await _confirmDialog(
      'Archiver ce rapport ?',
      'Cette action ne peut pas être annulée.',
      confirmLabel: 'Archiver',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _submitting = true);
    try {
      await ref.read(apiServiceProvider).archiveReport(widget.reportId);
      if (mounted) { router.pop(); _showSnack(messenger, 'Rapport archivé.', success: true); }
    } catch (e) {
      if (mounted) { _showSnack(messenger, e.toString()); setState(() => _submitting = false); }
    }
  }

  Future<void> _aiGenerateSummary() async {
    final messenger = getMessengerBeforeAsync();
    setState(() { _aiLoading = true; _aiSummary = null; });
    try {
      final summary = await ref.read(apiServiceProvider).aiSummary(widget.reportId);
      if (mounted) setState(() { _aiSummary = summary; _aiLoading = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _aiLoading = false);
        showSnackBarSafely(messenger, SnackBar(
          content: Row(children: [
            const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(e.toString())),
          ]),
          backgroundColor: AppColors.error,
        ));
      }
    }
  }

  Future<void> _exportPdf() async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ExportProgressDialog(),
    );

    try {
      final api  = ref.read(apiServiceProvider);
      final data = await api.exportReport(widget.reportId);

      if (!mounted) return;
      navigator.pop();

      final st     = data['status'] as String? ?? '';
      final rawUrl = data['download_url'] as String?;

      if (st != 'done' || rawUrl == null) {
        _showSnack(messenger, data['error'] as String? ?? 'Échec de la génération PDF.');
        return;
      }

      // Télécharger le PDF et l'ouvrir dans le lecteur natif de l'appareil
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const _DownloadProgressDialog(),
      );

      final localPath = await api.downloadPdf(rawUrl);

      if (!mounted) return;
      navigator.pop();

      final result = await OpenFile.open(localPath);
      if (result.type != ResultType.done && mounted) {
        // Le lecteur natif n'a pas pu ouvrir → proposer le partage
        _shareFile(localPath);
      }
    } catch (e) {
      if (!mounted) return;
      navigator.pop();
      _showSnack(messenger, e.toString());
    }
  }

  /// Partager le rapport : génère le PDF puis ouvre la feuille de partage native.
  Future<void> _shareReport() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ExportProgressDialog(),
    );

    try {
      final api  = ref.read(apiServiceProvider);
      final data = await api.exportReport(widget.reportId);

      if (!mounted) return;
      navigator.pop();

      final st     = data['status'] as String? ?? '';
      final rawUrl = data['download_url'] as String?;

      if (st != 'done' || rawUrl == null) {
        _showSnack(messenger, data['error'] as String? ?? 'Échec de la génération PDF.');
        return;
      }

      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const _DownloadProgressDialog(),
      );

      final localPath = await api.downloadPdf(rawUrl);

      if (!mounted) return;
      navigator.pop();

      _shareFile(localPath);
    } catch (e) {
      if (!mounted) return;
      navigator.pop();
      _showSnack(messenger, e.toString());
    }
  }

  void _shareFile(String localPath) {
    final title = _report?.title ?? 'Rapport';
    Share.shareXFiles(
      [XFile(localPath, mimeType: 'application/pdf')],
      subject: title,
      text: 'Rapport ChantierPro : $title',
    );
  }

  void _openAutofillSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AutofillSheet(
        reportId: widget.reportId,
        onApplied: () => _load(),
      ),
    );
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    
    final messenger = getMessengerBeforeAsync();
    final previousText = _commentCtrl.text;
    
    // Clear immédiatement pour feedback utilisateur
    _commentCtrl.text = '';
    
    try {
      final c = await ref.read(apiServiceProvider).addComment(widget.reportId, text);
      if (mounted) setState(() => _comments.insert(0, c));
    } catch (e) {
      // Restaurer le texte en cas d'erreur pour que l'utilisateur puisse réessayer
      if (mounted) {
        _commentCtrl.text = previousText;
        showSnackBarSafely(messenger, SnackBar(
          content: Row(children: [
            const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(e.toString())),
          ]),
          backgroundColor: AppColors.error,
        ));
      }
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

  Future<bool> _confirmDialog(String title, String content,
      {required String confirmLabel, bool destructive = false}) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(title),
            content: Text(content, style: const TextStyle(color: AppColors.muted)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: destructive ? AppColors.error : AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 18),
          onPressed: () => context.pop(),
        ),
        title: Text(
          _report?.title ?? 'Rapport',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          if (_report != null) ...[
            // Bouton ajout photo rapide (pas pour le super admin)
            if (_report!.status == 'draft' && user?.isSuperAdmin != true)
              IconButton(
                icon: Stack(
                  children: [
                    const Icon(Icons.add_a_photo_rounded, size: 22),
                    if (_uploadingImage)
                      Positioned(
                        right: 0, top: 0,
                        child: Container(
                          width: 8, height: 8,
                          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                        ),
                      ),
                  ],
                ),
                onPressed: _uploadingImage ? null : _openPhotoPicker,
              ),
            PopupMenuButton<String>(
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.more_horiz_rounded, size: 18),
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              onSelected: (v) {
                if (v == 'archive') _archive();
                if (v == 'export')  _exportPdf();
                if (v == 'share')   _shareReport();
                if (v == 'versions') ref.read(routerProvider).push('/reports/${widget.reportId}/versions', extra: _report!.title);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'versions',
                  child: Row(children: [
                    Icon(Icons.history_rounded, size: 16, color: AppColors.muted),
                    SizedBox(width: 10),
                    Text('Historique des versions', style: TextStyle(fontSize: 14)),
                  ]),
                ),
                const PopupMenuItem(
                  value: 'export',
                  child: Row(children: [
                    Icon(Icons.picture_as_pdf_rounded, size: 16, color: AppColors.primary),
                    SizedBox(width: 10),
                    Text('Ouvrir en PDF', style: TextStyle(fontSize: 14)),
                  ]),
                ),
                const PopupMenuItem(
                  value: 'share',
                  child: Row(children: [
                    Icon(Icons.share_rounded, size: 16, color: AppColors.muted),
                    SizedBox(width: 10),
                    Text('Partager le rapport', style: TextStyle(fontSize: 14)),
                  ]),
                ),
                if (user?.isSuperAdmin != true) ...[
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'archive',
                    child: Row(children: [
                      Icon(Icons.archive_outlined, size: 16, color: AppColors.muted),
                      SizedBox(width: 10),
                      Text('Archiver', style: TextStyle(fontSize: 14)),
                    ]),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const _DetailSkeleton()
          : _error != null
              ? _ErrorView(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _HeaderCard(report: _report!),
                            const SizedBox(height: 16),

                            // ── IA Panel ──────────────────────────────
                            _AiPanel(
                              reportId: widget.reportId,
                              status: _report!.status,
                              canEdit: user?.isSuperAdmin != true,
                              summary: _aiSummary,
                              isLoading: _aiLoading,
                              onAutofill: _openAutofillSheet,
                              onSummary: _aiGenerateSummary,
                            ),
                            const SizedBox(height: 16),

                            if (_report!.sections.isNotEmpty) ...[
                              ..._report!.sections.asMap().entries.map(
                                (e) => _SectionCard(section: e.value, index: e.key + 1),
                              ),
                              const SizedBox(height: 16),
                            ],

                            // ── Photos panel ──────────────────────
                            _PhotosPanel(
                              images: _images,
                              isUploading: _uploadingImage,
                              isDraft: _report!.status == 'draft' && user?.isSuperAdmin != true,
                              onAddPhoto: _openPhotoPicker,
                              onDeletePhoto: _deleteImage,
                            ),
                            const SizedBox(height: 16),

                            _CommentsSection(
                              comments: _comments,
                              commentCtrl: _commentCtrl,
                              onSend: _sendComment,
                              onVoice: _openVoiceSheet,
                            ),
                            const SizedBox(height: 80),
                          ],
                        ),
                      ),
                    ),

                    _ActionBar(
                      report: _report!,
                      user: user,
                      submitting: _submitting,
                      onSubmit: _submit,
                      onApprove: _approve,
                    ),
                  ],
                ),
    );
  }
}

// ── Header card ───────────────────────────────────────────────────────────────

class _HeaderCard extends StatelessWidget {
  final ReportDetail report;
  const _HeaderCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final (accentColor, _) = AppColors.statusColors(report.status);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Accent bar + status
            Container(
              height: 4,
              decoration: BoxDecoration(color: accentColor),
            ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    AppBadge.status(report.status),
                    const Spacer(),
                    Text(
                      DateFormat('dd MMM yyyy', 'fr').format(report.createdAt),
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Text(
                    report.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.foreground,
                      letterSpacing: -0.3,
                      height: 1.3,
                    ),
                  ),

                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 14),

                  // Meta info
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _MetaChip(icon: Icons.person_outline, label: report.authorName),
                      if (report.teamName != null && report.teamName!.isNotEmpty)
                        _MetaChip(icon: Icons.group_outlined, label: report.teamName!),
                      if (report.organizationName != null)
                        _MetaChip(icon: Icons.business_outlined, label: report.organizationName!),
                    ],
                  ),

                  if (report.submittedAt != null || report.approvedAt != null) ...[
                    const SizedBox(height: 10),
                    if (report.submittedAt != null)
                      _EventChip(
                        icon: Icons.send_rounded,
                        label: 'Soumis le ${DateFormat('dd/MM/yyyy', 'fr').format(report.submittedAt!)}',
                        color: AppColors.statusSubmittedText,
                        bg: AppColors.statusSubmittedBg,
                      ),
                    if (report.approvedAt != null) ...[
                      const SizedBox(height: 6),
                      _EventChip(
                        icon: Icons.check_circle_rounded,
                        label: 'Approuvé le ${DateFormat('dd/MM/yyyy', 'fr').format(report.approvedAt!)}',
                        color: AppColors.statusApprovedText,
                        bg: AppColors.statusApprovedBg,
                      ),
                    ],
                  ],

                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(children: [
                    _CountBadge(icon: Icons.image_outlined, value: report.imagesCount, label: 'photos'),
                    const SizedBox(width: 8),
                    _CountBadge(icon: Icons.chat_bubble_outline, value: report.commentsCount, label: 'comments'),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MetaChip({required this.icon, required this.label});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: AppColors.muted),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
    ],
  );
}

class _EventChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color, bg;
  const _EventChip({required this.icon, required this.label, required this.color, required this.bg});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.full)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 12, color: color),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    ]),
  );
}

class _CountBadge extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  const _CountBadge({required this.icon, required this.value, required this.label});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(AppRadius.full)),
    child: Row(children: [
      Icon(icon, size: 13, color: AppColors.muted),
      const SizedBox(width: 4),
      Text('$value $label', style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w500)),
    ]),
  );
}

// ── Section card ──────────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final ReportSection section;
  final int index;
  const _SectionCard({required this.section, required this.index});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header with gradient
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E40AF), Color(0xFF3B82F6)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
            ),
            child: Row(
              children: [
                Container(
                  width: 24, height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$index',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    section.title,
                    style: const TextStyle(
                      color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${section.fields.length} champ${section.fields.length > 1 ? 's' : ''}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11),
                ),
              ],
            ),
          ),

          // Fields
          ...section.fields.asMap().entries.map((e) {
            final isLast = e.key == section.fields.length - 1;
            return Column(
              children: [
                _FieldRow(field: e.value),
                if (!isLast) const Divider(height: 1, indent: 16, endIndent: 16),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  final ReportField field;
  const _FieldRow({required this.field});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(
              field.label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
                letterSpacing: 0.3,
              ),
            ),
            if (field.required)
              const Text(' *', style: TextStyle(fontSize: 11, color: AppColors.error)),
          ]),
          const SizedBox(height: 6),
          _FieldValue(field: field),
        ],
      ),
    );
  }
}

class _FieldValue extends StatelessWidget {
  final ReportField field;
  const _FieldValue({required this.field});

  @override
  Widget build(BuildContext context) {
    final value = field.value;

    if (value == null || (value is String && value.isEmpty)) {
      return const Text('—', style: TextStyle(fontSize: 14, color: AppColors.mutedLight));
    }

    if (field.type == 'checklist') {
      final checked = (value is List) ? value.map((e) => e.toString()).toSet() : <String>{};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: field.options.map((opt) {
          final isChecked = checked.contains(opt);
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Container(
                width: 20, height: 20,
                decoration: BoxDecoration(
                  color: isChecked ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 13,
                  color: isChecked ? Colors.white : Colors.transparent,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                opt,
                style: TextStyle(
                  fontSize: 13,
                  color: isChecked ? AppColors.foreground : AppColors.muted,
                ),
              ),
            ]),
          );
        }).toList(),
      );
    }

    if (field.type == 'select' || field.type == 'radio') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.primaryMid,
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
        child: Text(
          value.toString(),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
        ),
      );
    }

    return Text(
      value.toString(),
      style: const TextStyle(fontSize: 14, color: AppColors.foreground, height: 1.5),
    );
  }
}

// ── Photos panel ─────────────────────────────────────────────────────────────

class _PhotosPanel extends StatelessWidget {
  final List<ReportImage> images;
  final bool isUploading;
  final bool isDraft;
  final VoidCallback onAddPhoto;
  final void Function(ReportImage) onDeletePhoto;
  const _PhotosPanel({
    required this.images,
    required this.isUploading,
    required this.isDraft,
    required this.onAddPhoto,
    required this.onDeletePhoto,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: AppColors.successLight, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.photo_library_rounded, size: 16, color: AppColors.success),
          ),
          const SizedBox(width: 10),
          Text(
            'Photos${images.isNotEmpty ? ' (${images.length})' : ''}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground),
          ),
          const Spacer(),
          if (isDraft)
            GestureDetector(
              onTap: isUploading ? null : onAddPhoto,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: isUploading
                    ? const SizedBox(width: 14, height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary))
                    : const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.add_rounded, size: 14, color: AppColors.primary),
                        SizedBox(width: 4),
                        Text('Ajouter', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                      ]),
              ),
            ),
        ]),
        const SizedBox(height: 12),

        if (images.isEmpty && !isUploading)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.border),
            ),
            child: Center(child: Column(children: [
              const Icon(Icons.add_photo_alternate_outlined, size: 36, color: AppColors.border),
              const SizedBox(height: 8),
              const Text('Aucune photo', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              if (isDraft) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: onAddPhoto,
                  child: const Text('Appuyez pour en ajouter',
                      style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ])),
          )
        else
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length + (isDraft ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                // Bouton "Ajouter"
                if (isDraft && i == images.length) {
                  return GestureDetector(
                    onTap: isUploading ? null : onAddPhoto,
                    child: Container(
                      width: 90, height: 110,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(color: AppColors.border, style: BorderStyle.solid),
                      ),
                      child: isUploading
                          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                          : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Icons.add_rounded, size: 24, color: AppColors.muted),
                              SizedBox(height: 4),
                              Text('Photo', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                            ]),
                    ),
                  );
                }

                final img = images[i];
                return GestureDetector(
                  onLongPress: isDraft ? () => onDeletePhoto(img) : null,
                  onTap: () => _openFullImage(ctx, img, images),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        child: CachedNetworkImage(
                          imageUrl: img.fileUrl,
                          width: 90, height: 110,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(
                            width: 90, height: 110,
                            color: AppColors.surfaceVariant,
                            child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                          ),
                          errorWidget: (_, __, ___) => Container(
                            width: 90, height: 110,
                            color: AppColors.surfaceVariant,
                            child: const Icon(Icons.broken_image_outlined, color: AppColors.muted),
                          ),
                        ),
                      ),
                      if (isDraft)
                        Positioned(
                          top: 4, right: 4,
                          child: GestureDetector(
                            onTap: () => onDeletePhoto(img),
                            child: Container(
                              width: 22, height: 22,
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 13, color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  void _openFullImage(BuildContext context, ReportImage current, List<ReportImage> all) {
    final startIndex = all.indexWhere((i) => i.id == current.id);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _FullImageViewer(images: all, initialIndex: startIndex),
    ));
  }
}

class _FullImageViewer extends StatefulWidget {
  final List<ReportImage> images;
  final int initialIndex;
  const _FullImageViewer({required this.images, required this.initialIndex});

  @override
  State<_FullImageViewer> createState() => _FullImageViewerState();
}

class _FullImageViewerState extends State<_FullImageViewer> {
  late final PageController _ctrl;
  late int _current;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final img = widget.images[_current];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          '${_current + 1} / ${widget.images.length}',
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
        actions: [
          if (img.caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: Text(img.caption, style: const TextStyle(color: Colors.white70, fontSize: 12))),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _ctrl,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _current = i),
        itemBuilder: (_, i) => InteractiveViewer(
          child: Center(
            child: CachedNetworkImage(
              imageUrl: widget.images[i].fileUrl,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Comments section ──────────────────────────────────────────────────────────

class _CommentsSection extends StatelessWidget {
  final List<Comment> comments;
  final TextEditingController commentCtrl;
  final VoidCallback onSend;
  final VoidCallback onVoice;
  const _CommentsSection({
    required this.comments,
    required this.commentCtrl,
    required this.onSend,
    required this.onVoice,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.chat_bubble_outline_rounded, size: 16, color: AppColors.primary),
          ),
          const SizedBox(width: 10),
          Text(
            'Commentaires${comments.isNotEmpty ? ' (${comments.length})' : ''}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground),
          ),
        ]),
        const SizedBox(height: 14),

        // Comment input
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.sm,
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: commentCtrl,
                decoration: const InputDecoration(
                  hintText: 'Ajouter un commentaire…',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  hintStyle: TextStyle(fontSize: 14, color: AppColors.mutedLight),
                ),
                maxLines: null,
                style: const TextStyle(fontSize: 14, color: AppColors.foreground),
              ),
            ),
            // Bouton vocal
            Material(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: onVoice,
                borderRadius: BorderRadius.circular(10),
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.mic_rounded, size: 18, color: AppColors.muted),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: onSend,
                borderRadius: BorderRadius.circular(10),
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.send_rounded, size: 18, color: Colors.white),
                ),
              ),
            ),
          ]),
        ),

        if (comments.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...comments.map((c) => _CommentBubble(comment: c)),
        ] else ...[
          const SizedBox(height: 20),
          Center(
            child: Column(children: [
              const Icon(Icons.chat_bubble_outline_rounded, size: 28, color: AppColors.border),
              const SizedBox(height: 8),
              const Text(
                'Aucun commentaire pour l\'instant',
                style: TextStyle(fontSize: 13, color: AppColors.mutedLight),
              ),
            ]),
          ),
        ],
      ],
    );
  }
}

class _CommentBubble extends StatelessWidget {
  final Comment comment;
  const _CommentBubble({required this.comment});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            initials: comment.authorInitials ?? comment.authorName.substring(0, 1),
            size: 32,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(
                    comment.authorName,
                    style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    DateFormat('dd/MM · HH:mm', 'fr').format(comment.createdAt),
                    style: const TextStyle(fontSize: 11, color: AppColors.mutedLight),
                  ),
                ]),
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: const BorderRadius.only(
                      topRight:    Radius.circular(14),
                      bottomLeft:  Radius.circular(14),
                      bottomRight: Radius.circular(14),
                    ),
                  ),
                  child: Text(
                    comment.body,
                    style: const TextStyle(fontSize: 13, color: AppColors.foreground, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Action bar ────────────────────────────────────────────────────────────────

class _ActionBar extends StatelessWidget {
  final ReportDetail report;
  final dynamic user;
  final bool submitting;
  final VoidCallback onSubmit, onApprove;
  const _ActionBar({
    required this.report, required this.user,
    required this.submitting, required this.onSubmit, required this.onApprove,
  });

  @override
  Widget build(BuildContext context) {
    // Le super admin est en lecture seule
    if (user?.isSuperAdmin == true) return const SizedBox.shrink();
    if (report.status == 'archived') return const SizedBox.shrink();

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (report.status == 'draft') ...[
            Expanded(
              child: AppButton(
                label: 'Modifier',
                variant: AppButtonVariant.outline,
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => context.push('/reports/${report.id}/edit'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: 'Soumettre',
                icon: const Icon(Icons.send_rounded),
                isLoading: submitting,
                onPressed: submitting ? null : onSubmit,
              ),
            ),
          ] else if (report.status == 'submitted' && user?.canApprove == true) ...[
            Expanded(
              child: AppButton(
                label: 'Approuver le rapport',
                icon: const Icon(Icons.check_circle_outline_rounded),
                isLoading: submitting,
                onPressed: submitting ? null : onApprove,
              ),
            ),
          ] else ...[
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.info_outline, size: 16, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Text(
                      report.status == 'submitted' ? 'En attente d\'approbation' : 'Aucune action disponible',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Skeleton ──────────────────────────────────────────────────────────────────

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Column(children: [
        KpiCardSkeleton(),
        SizedBox(height: 12),
        ReportCardSkeleton(),
        ReportCardSkeleton(),
        ReportCardSkeleton(),
      ]),
    );
  }
}

// ── IA Panel ──────────────────────────────────────────────────────────────────

class _AiPanel extends StatelessWidget {
  final int reportId;
  final String status;
  final bool canEdit;
  final String? summary;
  final bool isLoading;
  final VoidCallback onAutofill;
  final VoidCallback onSummary;

  const _AiPanel({
    required this.reportId,
    required this.status,
    required this.canEdit,
    this.summary,
    required this.isLoading,
    required this.onAutofill,
    required this.onSummary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.auto_awesome_rounded, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Assistant IA', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                Text('Autofill & résumé intelligents', style: TextStyle(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ]),
          const SizedBox(height: 14),

          // Buttons row
          Row(children: [
            if (status == 'draft' && canEdit)
              Expanded(
                child: _AiBtn(
                  icon: Icons.auto_fix_high_rounded,
                  label: 'Auto-remplir',
                  onTap: onAutofill,
                ),
              ),
            if (status == 'draft' && canEdit) const SizedBox(width: 10),
            Expanded(
              child: _AiBtn(
                icon: isLoading ? null : Icons.summarize_rounded,
                label: isLoading ? 'Génération…' : 'Résumé IA',
                isLoading: isLoading,
                onTap: isLoading ? null : onSummary,
              ),
            ),
          ]),

          // Summary display
          if (summary != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Text(
                summary!,
                style: const TextStyle(fontSize: 12, color: Colors.white, height: 1.6),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AiBtn extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool isLoading;
  final VoidCallback? onTap;

  const _AiBtn({this.icon, required this.label, this.isLoading = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: onTap == null ? 0.08 : 0.18),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            else if (icon != null)
              Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ── Autofill bottom sheet ─────────────────────────────────────────────────────

class _AutofillSheet extends ConsumerStatefulWidget {
  final int reportId;
  final VoidCallback onApplied;
  const _AutofillSheet({required this.reportId, required this.onApplied});

  @override
  ConsumerState<_AutofillSheet> createState() => _AutofillSheetState();
}

class _AutofillSheetState extends ConsumerState<_AutofillSheet> {
  final _contextCtrl = TextEditingController();
  List<AiSuggestion> _suggestions = [];
  bool _generating = false;
  bool _applying   = false;
  String? _error;

  @override
  void dispose() {
    _contextCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() { _generating = true; _error = null; _suggestions = []; });
    try {
      final suggestions = await ref.read(apiServiceProvider).aiAutofill(
        widget.reportId,
        context: _contextCtrl.text.trim(),
      );
      if (mounted) {
        setState(() { _suggestions = suggestions; _generating = false; });
        if (suggestions.isEmpty) {
          setState(() => _error = 'Tous les champs sont déjà remplis ou l\'IA n\'a pas de suggestion.');
        }
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _generating = false; });
    }
  }

  Future<void> _apply() async {
    if (_suggestions.isEmpty) return;
    setState(() => _applying = true);
    // L'application des suggestions est faite via updateReport depuis l'écran parent
    // Ici on ferme la sheet et reload le rapport
    Navigator.of(context).pop();
    widget.onApplied();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),

          // Header
          Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.auto_fix_high_rounded, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Auto-remplissage IA', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.foreground)),
                Text('L\'IA remplit les champs vides', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ]),
          const SizedBox(height: 20),

          // Error
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error)),
            ),
            const SizedBox(height: 12),
          ],

          // Context input
          const Text('Contexte supplémentaire (optionnel)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
          const SizedBox(height: 6),
          TextField(
            controller: _contextCtrl,
            enabled: !_generating && _suggestions.isEmpty,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Ex: chantier nord, dalle béton, 3 ouvriers présents…',
            ),
          ),
          const SizedBox(height: 16),

          // Suggestions preview
          if (_suggestions.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: Row(children: [
                const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_suggestions.length} suggestion${_suggestions.length > 1 ? 's' : ''} prête${_suggestions.length > 1 ? 's' : ''} à appliquer.',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _applying ? null : _apply,
                icon: _applying
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_rounded, size: 18),
                label: Text(_applying ? 'Application…' : 'Appliquer les suggestions'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                ),
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _generating ? null : _generate,
                icon: _generating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(_generating ? 'Analyse en cours…' : 'Générer les suggestions'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Error view ────────────────────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(color: AppColors.errorLight, shape: BoxShape.circle),
              child: const Icon(Icons.cloud_off_rounded, size: 34, color: AppColors.error),
            ),
            const SizedBox(height: 16),
            const Text('Chargement impossible', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 20),
            AppButton(label: 'Réessayer', onPressed: onRetry, size: AppButtonSize.sm),
          ],
        ),
      ),
    );
  }
}

// ── Voice Sheet ────────────────────────────────────────────────────────────────

class _VoiceSheet extends ConsumerStatefulWidget {
  final int reportId;
  final void Function(String text) onTranscribed;
  final void Function(Comment comment) onAddedAsComment;
  const _VoiceSheet({
    required this.reportId,
    required this.onTranscribed,
    required this.onAddedAsComment,
  });

  @override
  ConsumerState<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends ConsumerState<_VoiceSheet>
    with SingleTickerProviderStateMixin {
  final _recorder = AudioRecorder();
  bool   _isRecording    = false;
  bool   _isTranscribing = false;
  String? _audioPath;
  String? _transcript;
  String? _error;
  int     _seconds = 0;
  Timer?  _timer;

  late AnimationController _pulseCtrl;
  late Animation<double>   _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.18)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      if (mounted) setState(() => _error = 'Permission micro refusée. Activez-la dans les paramètres.');
      return;
    }
    final dir  = await getTemporaryDirectory();
    _audioPath = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100),
      path: _audioPath!,
    );

    _seconds = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
    _pulseCtrl.repeat(reverse: true);

    if (mounted) setState(() { _isRecording = true; _error = null; _transcript = null; });
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    _pulseCtrl.stop();
    await _recorder.stop();
    if (mounted) setState(() { _isRecording = false; _isTranscribing = true; });
    await _transcribe();
  }

  Future<void> _transcribe() async {
    if (_audioPath == null) return;
    final file = File(_audioPath!);
    if (!file.existsSync()) {
      if (mounted) setState(() { _isTranscribing = false; _error = 'Fichier audio introuvable.'; });
      return;
    }
    try {
      final result = await ref.read(apiServiceProvider).transcribeAudio(
        widget.reportId, file, addAsComment: false,
      );
      final text = result['transcript'] as String? ?? '';
      if (mounted) setState(() { _transcript = text; _isTranscribing = false; });
    } catch (e) {
      if (mounted) setState(() { _isTranscribing = false; _error = e.toString(); });
    }
  }

  Future<void> _addAsComment() async {
    if (_audioPath == null) return;
    setState(() => _isTranscribing = true);
    try {
      final result = await ref.read(apiServiceProvider).transcribeAudio(
        widget.reportId, File(_audioPath!), addAsComment: true,
      );
      final commentData = result['comment'] as Map<String, dynamic>?;
      if (commentData != null && mounted) {
        widget.onAddedAsComment(Comment.fromJson(commentData));
        if (mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) setState(() { _isTranscribing = false; _error = e.toString(); });
    }
  }

  String get _timeLabel {
    final m = _seconds ~/ 60;
    final s = _seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),

          // Header
          Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.mic_rounded, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Message vocal', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
                Text('Transcription automatique Fish Audio', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ]),
          const SizedBox(height: 28),

          // Error
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error)),
            ),
            const SizedBox(height: 16),
          ],

          // Transcription result
          if (_transcript != null && !_isTranscribing) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(children: [
                    Icon(Icons.format_quote_rounded, size: 14, color: AppColors.muted),
                    SizedBox(width: 4),
                    Text('Transcription', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted)),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    _transcript!.isEmpty ? '(silence ou inaudible)' : _transcript!,
                    style: TextStyle(
                      fontSize: 14,
                      color: _transcript!.isEmpty ? AppColors.muted : AppColors.foreground,
                      height: 1.5,
                      fontStyle: _transcript!.isEmpty ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_transcript!.isNotEmpty) Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onTranscribed(_transcript!);
                  },
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: const Text('Copier dans commentaire'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isTranscribing ? null : _addAsComment,
                  icon: const Icon(Icons.send_rounded, size: 15),
                  label: const Text('Envoyer'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ]),
          ],

          // Recording state
          if (_transcript == null) ...[
            if (_isTranscribing) ...[
              const SizedBox(height: 8),
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              const Text('Transcription en cours…', style: TextStyle(color: AppColors.muted, fontSize: 14)),
              const SizedBox(height: 8),
            ] else ...[
              // Pulse mic button
              ScaleTransition(
                scale: _isRecording ? _pulseAnim : const AlwaysStoppedAnimation(1.0),
                child: GestureDetector(
                  onTap: _isRecording ? _stopRecording : _startRecording,
                  child: Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: _isRecording
                            ? [AppColors.error, const Color(0xFFDC2626)]
                            : [const Color(0xFF4F46E5), const Color(0xFF7C3AED)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (_isRecording ? AppColors.error : const Color(0xFF4F46E5))
                              .withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Icon(
                      _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                      size: 36,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _isRecording ? _timeLabel : 'Appuyez pour enregistrer',
                style: TextStyle(
                  fontSize: _isRecording ? 20 : 14,
                  fontWeight: _isRecording ? FontWeight.w800 : FontWeight.w500,
                  color: _isRecording ? AppColors.error : AppColors.muted,
                  letterSpacing: _isRecording ? 2 : 0,
                ),
              ),
              if (_isRecording)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Appuyez pour arrêter',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ),
            ],
          ],

          // Re-record button
          if (_transcript != null && !_isTranscribing) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => setState(() { _transcript = null; _audioPath = null; _error = null; }),
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Réenregistrer'),
              style: TextButton.styleFrom(foregroundColor: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Export — progress dialog ───────────────────────────────────────────────────

class _ExportProgressDialog extends StatelessWidget {
  const _ExportProgressDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60, height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1E40AF), Color(0xFF3B82F6)],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.picture_as_pdf_rounded, size: 28, color: Colors.white),
            ),
            const SizedBox(height: 20),
            const Text(
              'Génération du PDF',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.foreground),
            ),
            const SizedBox(height: 6),
            const Text(
              'Rendu en cours, veuillez patienter…',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            const LinearProgressIndicator(
              backgroundColor: AppColors.border,
              color: AppColors.primary,
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Téléchargement — dialog de progression ────────────────────────────────────

class _DownloadProgressDialog extends StatelessWidget {
  const _DownloadProgressDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60, height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF059669), Color(0xFF10B981)],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.download_rounded, size: 28, color: Colors.white),
            ),
            const SizedBox(height: 20),
            const Text(
              'Téléchargement',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.foreground),
            ),
            const SizedBox(height: 6),
            const Text(
              'Récupération du PDF…',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            const LinearProgressIndicator(
              backgroundColor: AppColors.border,
              color: AppColors.success,
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ],
        ),
      ),
    );
  }
}
