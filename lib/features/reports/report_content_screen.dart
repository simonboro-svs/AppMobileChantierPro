import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/navigation/app_router.dart';

// ─── Photo models ──────────────────────────────────────────────────────────────

/// Photo locale (pas encore uploadée).
class _LocalPhoto {
  final File file;
  String caption;
  bool uploading;
  String? uploadError;

  _LocalPhoto(this.file) : caption = '', uploading = false;
}

/// Photo déjà uploadée sur le serveur (reprise d'un brouillon).
class _RemotePhoto {
  final int id;
  final String url;
  String caption;
  bool deleting;

  _RemotePhoto({required this.id, required this.url, required this.caption})
      : deleting = false;
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class ReportContentScreen extends ConsumerStatefulWidget {
  final int reportId;
  final String reportTitle;

  const ReportContentScreen({
    super.key,
    required this.reportId,
    required this.reportTitle,
  });

  @override
  ConsumerState<ReportContentScreen> createState() => _ReportContentScreenState();
}

class _ReportContentScreenState extends ConsumerState<ReportContentScreen> {
  final _picker              = ImagePicker();
  final _globalCommentCtrl   = TextEditingController();

  List<_RemotePhoto> _remotePhotos = [];
  final List<_LocalPhoto>  _localPhotos  = [];

  bool _loadingDraft  = true;
  bool _saving        = false;
  bool _generating    = false;
  bool _showGlobalComment = false;

  // ─── Init ────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  @override
  void dispose() {
    _globalCommentCtrl.dispose();
    super.dispose();
  }

  /// Charge les photos déjà uploadées (reprise d'un brouillon).
  Future<void> _loadDraft() async {
    try {
      final images = await ref.read(apiServiceProvider).getReportImages(widget.reportId);
      if (!mounted) return;
      setState(() {
        _remotePhotos = images
            .map((img) => _RemotePhoto(id: img.id, url: img.fileUrl, caption: img.caption))
            .toList();
        _loadingDraft = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingDraft = false);
    }
  }

  // ─── Photo capture ────────────────────────────────────────────────────────────

  Future<void> _takePhoto() async {
    final xf = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
    if (xf == null || !mounted) return;

    final photo = _LocalPhoto(File(xf.path));
    setState(() => _localPhotos.add(photo));

    await _showPhotoChoiceSheet(photo);
  }

  Future<void> _pickFromGallery() async {
    final picked = await _picker.pickMultiImage(imageQuality: 85);
    if (picked.isEmpty || !mounted) return;

    final photos = picked.map((xf) => _LocalPhoto(File(xf.path))).toList();
    setState(() => _localPhotos.addAll(photos));

    if (photos.length == 1) {
      await _showPhotoChoiceSheet(photos.first);
    } else {
      await _showBatchChoiceSheet(photos);
    }
  }

  // ─── Feuilles de commentaire ──────────────────────────────────────────────────

  Future<void> _showCommentSheet(_LocalPhoto photo, {
    String title = 'Décrire la photo',
    bool showSkip = false,
  }) async {
    final ctrl = TextEditingController(text: photo.caption);
    await showModalBottomSheet(
      context:         context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible:   true,
      builder: (_) => _CommentSheet(
        ctrl:         ctrl,
        thumbnailFile: photo.file,
        title:        title,
        hint:         'Décrivez ce que vous observez…',
        transcribeFn: (f) => ref.read(apiServiceProvider).transcribeStandalone(f),
        onConfirm:    () {},
        onSkip:       showSkip ? () {} : null,
      ),
    );
    if (mounted) {
      setState(() => photo.caption = ctrl.text.trim());
    }
    ctrl.dispose();
  }

  Future<void> _showPhotoChoiceSheet(_LocalPhoto photo) async {
    final describe = await showModalBottomSheet<bool>(
      context:         context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PhotoChoiceSheet(thumbnailFile: photo.file),
    );
    if (!mounted || describe != true) return;
    await _showCommentSheet(photo);
  }

  Future<void> _showBatchChoiceSheet(List<_LocalPhoto> photos) async {
    final describe = await showModalBottomSheet<bool>(
      context:         context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BatchChoiceSheet(photoFiles: photos.map((p) => p.file).toList()),
    );
    if (!mounted || describe != true) return;
    for (final photo in photos) {
      if (!mounted) return;
      await _showCommentSheet(photo, showSkip: true);
    }
  }

  Future<void> _describeUndescribed() async {
    final undescribed = _localPhotos.where((p) => p.caption.isEmpty).toList();
    for (final photo in undescribed) {
      if (!mounted) return;
      await _showCommentSheet(photo, showSkip: true);
    }
  }

  /// Feuille pour ajouter un commentaire global à un lot de photos.
  /// Feuille pour modifier le commentaire d'une photo distante (déjà uploadée).
  Future<void> _editRemoteCaption(_RemotePhoto photo) async {
    final ctrl = TextEditingController(text: photo.caption);
    await showModalBottomSheet(
      context:         context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CommentSheet(
        ctrl:          ctrl,
        thumbnailUrl:  photo.url,
        title:         'Modifier le commentaire',
        hint:          'Commentaire…',
        transcribeFn:  (f) => ref.read(apiServiceProvider).transcribeStandalone(f),
        onConfirm:     () {},
      ),
    );
    if (!mounted) { ctrl.dispose(); return; }
    final newCaption = ctrl.text.trim();
    ctrl.dispose();
    if (newCaption == photo.caption) return;
    setState(() => photo.caption = newCaption);
    try {
      await ref.read(apiServiceProvider)
          .updateReportImageCaption(widget.reportId, photo.id, newCaption);
    } catch (_) {}
  }

  // ─── Suppression ─────────────────────────────────────────────────────────────

  void _deleteLocal(_LocalPhoto photo) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (_) => _ConfirmDeleteDialog(
        onConfirm: () {
          Navigator.of(context).pop();
          setState(() => _localPhotos.remove(photo));
        },
        onCancel: () => Navigator.of(context).pop(),
      ),
    );
  }

  void _deleteRemote(_RemotePhoto photo) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (_) => _ConfirmDeleteDialog(
        onConfirm: () async {
          Navigator.of(context).pop();
          setState(() => photo.deleting = true);
          try {
            await ref.read(apiServiceProvider).deleteReportImage(widget.reportId, photo.id);
            if (mounted) setState(() => _remotePhotos.remove(photo));
          } catch (e) {
            if (mounted) {
              setState(() => photo.deleting = false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Erreur : $e'), backgroundColor: AppColors.error),
              );
            }
          }
        },
        onCancel: () => Navigator.of(context).pop(),
      ),
    );
  }

  // ─── Visualisation plein écran ────────────────────────────────────────────────

  void _openFullscreen(int index) {
    // Construit la liste complète pour le viewer
    final items = <_ViewerItem>[
      ..._remotePhotos.map((p) => _ViewerItem(networkUrl: p.url, caption: p.caption)),
      ..._localPhotos.map((p) => _ViewerItem(localFile: p.file, caption: p.caption)),
    ];
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullscreenViewer(items: items, initialIndex: index),
      ),
    );
  }

  // ─── Sauvegarde ──────────────────────────────────────────────────────────────

  int get _totalPhotos => _remotePhotos.length + _localPhotos.length;
  int get _pendingUploads => _localPhotos.where((p) => !p.uploading).length;
  int get _undescribedLocalCount => _localPhotos.where((p) => p.caption.isEmpty).length;

  Future<bool> _uploadPending() async {
    final api = ref.read(apiServiceProvider);
    bool allOk = true;

    // On itère sur une copie pour pouvoir modifier _localPhotos pendant la boucle
    for (final photo in List<_LocalPhoto>.from(_localPhotos)) {
      if (photo.uploading) continue; // déjà en cours ou déjà uploadé
      setState(() => photo.uploading = true);
      try {
        final uploaded = await api.uploadReportImage(
          widget.reportId,
          photo.file,
          caption: photo.caption.isEmpty ? null : photo.caption,
        );
        if (mounted) {
          setState(() {
            _localPhotos.remove(photo);
            _remotePhotos.add(_RemotePhoto(
              id:      uploaded.id,
              url:     uploaded.fileUrl,
              caption: uploaded.caption,
            ));
          });
        }
      } catch (e) {
        allOk = false;
        if (mounted) setState(() { photo.uploading = false; photo.uploadError = e.toString(); });
      }
    }
    return allOk;
  }

  Future<void> _save() async {
    final router = ref.read(routerProvider); // Riverpod pur — zéro dépendance InheritedGoRouter
    final messenger = ScaffoldMessenger.of(context);
    if (_pendingUploads == 0) {
      router.go('/reports/${widget.reportId}');
      return;
    }
    setState(() => _saving = true);
    final ok = await _uploadPending();
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Certaines photos n\'ont pas pu être envoyées.'),
        backgroundColor: AppColors.error,
      ));
      setState(() => _saving = false);
      return;
    }
    router.go('/reports/${widget.reportId}');
  }

  // ─── Génération IA ────────────────────────────────────────────────────────────

  Future<void> _generateWithAi() async {
    final router = ref.read(routerProvider); // Riverpod pur — zéro dépendance InheritedGoRouter
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _generating = true);

    // 1. Uploader les photos locales non encore envoyées
    if (_localPhotos.isNotEmpty) {
      await _uploadPending();
      if (!mounted) return;
    }

    // 2. Vérifier qu'on a bien des photos sur le serveur (les uploads déplacent vers _remotePhotos)
    if (_remotePhotos.isEmpty) {
      setState(() => _generating = false);
      messenger.showSnackBar(const SnackBar(
        content: Text('Ajoutez au moins une photo avant de générer.'),
        backgroundColor: AppColors.error,
      ));
      return;
    }

    // 3. Appeler l'IA
    try {
      await ref.read(apiServiceProvider).aiReformulatePhotos(
        widget.reportId,
        globalComment: _globalCommentCtrl.text.trim().isEmpty
            ? null
            : _globalCommentCtrl.text.trim(),
      );
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(
        content: Text('Rapport généré avec succès !'),
        backgroundColor: AppColors.success,
      ));
      router.go('/reports/${widget.reportId}');
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Erreur IA : $e'), backgroundColor: AppColors.error),
      );
      setState(() => _generating = false);
    }
  }

  // ─── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _generating;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          _AppBar(
            title: widget.reportTitle,
            onBack: () => ref.read(routerProvider).pop(),
          ),
          Expanded(
            child: _loadingDraft
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _totalPhotos == 0
                    ? _EmptyState(onCamera: _takePhoto, onGallery: _pickFromGallery)
                    : _buildPhotoList(),
          ),
          if (_undescribedLocalCount > 0)
            _UndescribedBanner(
              count: _undescribedLocalCount,
              onDescribe: _describeUndescribed,
            ),
          _BottomActions(
            totalPhotos:       _totalPhotos,
            pendingCount:      _pendingUploads,
            saving:            _saving,
            generating:        _generating,
            showGlobalComment: _showGlobalComment,
            globalCommentCtrl: _globalCommentCtrl,
            transcribeFn:      (f) => ref.read(apiServiceProvider).transcribeStandalone(f),
            onToggleComment:   () => setState(() => _showGlobalComment = !_showGlobalComment),
            onSave:            busy ? null : _save,
            onGenerate:        busy || _totalPhotos == 0 ? null : _generateWithAi,
            onSkip:            busy ? null : () => ref.read(routerProvider).go('/reports/${widget.reportId}'),
          ),
        ]),
      ),
    );
  }

  Widget _buildPhotoList() {
    final allItems = <_GridItem>[
      ..._remotePhotos.asMap().entries.map(
        (e) => _GridItem(remoteIndex: e.key, localIndex: -1,
                         globalIndex: e.key)),
      ..._localPhotos.asMap().entries.map(
        (e) => _GridItem(remoteIndex: -1, localIndex: e.key,
                         globalIndex: _remotePhotos.length + e.key)),
    ];

    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.78,
            ),
            itemCount: allItems.length,
            itemBuilder: (_, i) {
              final item = allItems[i];
              if (item.remoteIndex >= 0) {
                final photo = _remotePhotos[item.remoteIndex];
                return _RemotePhotoCard(
                  photo:    photo,
                  number:   item.globalIndex + 1,
                  onTap:    () => _openFullscreen(item.globalIndex),
                  onEdit:   () => _editRemoteCaption(photo),
                  onDelete: () => _deleteRemote(photo),
                );
              } else {
                final photo = _localPhotos[item.localIndex];
                return _LocalPhotoCard(
                  photo:    photo,
                  number:   item.globalIndex + 1,
                  onTap:    () => _openFullscreen(item.globalIndex),
                  onEdit:   () => _showCommentSheet(photo, title: 'Modifier la description'),
                  onDelete: () => _deleteLocal(photo),
                );
              }
            },
          ),
        ),

        // Boutons d'ajout de photos
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(children: [
            Expanded(child: _AddBtn(
              icon: Icons.camera_alt_rounded, label: 'Caméra', onTap: _takePhoto)),
            const SizedBox(width: 10),
            Expanded(child: _AddBtn(
              icon: Icons.photo_library_rounded, label: 'Galerie', onTap: _pickFromGallery)),
          ]),
        ),
      ],
    );
  }
}

class _GridItem {
  final int remoteIndex;
  final int localIndex;
  final int globalIndex;
  _GridItem({required this.remoteIndex, required this.localIndex, required this.globalIndex});
}

// ─── AppBar ───────────────────────────────────────────────────────────────────

class _AppBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  const _AppBar({required this.title, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(4, 10, 16, 12),
      child: Row(children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          color: AppColors.foreground,
          onPressed: onBack,
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Photos & Collecte',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800,
                  color: AppColors.foreground, letterSpacing: -0.3)),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
      ]),
    );
  }
}

// ─── Empty state ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  const _EmptyState({required this.onCamera, required this.onGallery});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 80, height: 80,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Icon(Icons.add_photo_alternate_outlined, size: 40, color: AppColors.primary),
          ),
          const SizedBox(height: 20),
          const Text('Aucune photo ajoutée',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.foreground)),
          const SizedBox(height: 8),
          const Text(
            'Prenez des photos du chantier et ajoutez\nvos observations. L\'IA rédigera le rapport.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5),
          ),
          const SizedBox(height: 28),
          Row(children: [
            Expanded(child: _AddBtn(icon: Icons.camera_alt_rounded, label: 'Caméra', onTap: onCamera)),
            const SizedBox(width: 12),
            Expanded(child: _AddBtn(icon: Icons.photo_library_rounded, label: 'Galerie', onTap: onGallery)),
          ]),
        ]),
      ),
    );
  }
}

// ─── Photo cards ──────────────────────────────────────────────────────────────

class _RemotePhotoCard extends StatelessWidget {
  final _RemotePhoto photo;
  final int number;
  final VoidCallback onTap, onEdit, onDelete;
  const _RemotePhotoCard({required this.photo, required this.number,
      required this.onTap, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return _PhotoCardShell(
      number: number,
      caption: photo.caption,
      isUploaded: true,
      isDeleting: photo.deleting,
      onTap: onTap,
      onEdit: onEdit,
      onDelete: onDelete,
      image: Image.network(photo.url, fit: BoxFit.cover, width: double.infinity,
        errorBuilder: (_, __, ___) => Container(
          color: AppColors.surfaceVariant,
          child: const Icon(Icons.broken_image_outlined, color: AppColors.muted, size: 32),
        ),
      ),
    );
  }
}

class _LocalPhotoCard extends StatelessWidget {
  final _LocalPhoto photo;
  final int number;
  final VoidCallback onTap, onEdit, onDelete;
  const _LocalPhotoCard({required this.photo, required this.number,
      required this.onTap, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return _PhotoCardShell(
      number: number,
      caption: photo.caption,
      isUploaded: false,
      isUploading: photo.uploading,
      hasError: photo.uploadError != null,
      onTap: onTap,
      onEdit: onEdit,
      onDelete: onDelete,
      image: Image.file(photo.file, fit: BoxFit.cover, width: double.infinity),
    );
  }
}

class _PhotoCardShell extends StatelessWidget {
  final int number;
  final String caption;
  final bool isUploaded;
  final bool isUploading;
  final bool isDeleting;
  final bool hasError;
  final VoidCallback onTap, onEdit, onDelete;
  final Widget image;

  const _PhotoCardShell({
    required this.number,
    required this.caption,
    required this.isUploaded,
    this.isUploading = false,
    this.isDeleting  = false,
    this.hasError    = false,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.image,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: hasError
                ? AppColors.error
                : isUploaded
                    ? AppColors.border
                    : AppColors.primary.withValues(alpha: 0.35),
            width: isUploaded ? 1 : 1.5,
          ),
          boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 6, offset: const Offset(0, 2),
          )],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
                child: Stack(fit: StackFit.expand, children: [
                  image,

                  // Overlay busy
                  if (isUploading || isDeleting)
                    Container(
                      color: Colors.black.withValues(alpha: 0.5),
                      child: Center(child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                          const SizedBox(height: 6),
                          Text(isDeleting ? 'Suppression…' : 'Upload…',
                            style: const TextStyle(color: Colors.white, fontSize: 10)),
                        ],
                      )),
                    ),

                  // Badge numéro
                  Positioned(top: 6, left: 6,
                    child: _Badge(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (isUploaded)
                          const Icon(Icons.cloud_done_rounded, size: 9, color: Colors.white),
                        if (isUploaded) const SizedBox(width: 3),
                        Text('$number',
                          style: const TextStyle(color: Colors.white,
                              fontSize: 10, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),

                  // Boutons action (visibles si pas busy)
                  if (!isUploading && !isDeleting) ...[
                    Positioned(top: 6, right: 6,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _ActionChip(icon: Icons.edit_rounded, onTap: onEdit),
                        const SizedBox(width: 4),
                        _ActionChip(icon: Icons.delete_outline_rounded, onTap: onDelete, danger: true),
                      ]),
                    ),
                  ],

                  // Badge erreur
                  if (hasError)
                    Positioned(bottom: 0, left: 0, right: 0,
                      child: Container(
                        color: AppColors.error.withValues(alpha: 0.9),
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: const Text('Échec upload',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 10)),
                      ),
                    ),
                ]),
              ),
            ),

            // Caption
            GestureDetector(
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
                child: caption.isNotEmpty
                    ? Text(caption,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppColors.foreground, height: 1.3))
                    : Row(children: [
                        Icon(Icons.add_comment_outlined, size: 12,
                            color: AppColors.primary.withValues(alpha: 0.7)),
                        const SizedBox(width: 4),
                        const Text('Appuyez pour décrire',
                          style: TextStyle(fontSize: 11, color: AppColors.primary,
                              fontStyle: FontStyle.italic)),
                      ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final Widget child;
  const _Badge({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: child,
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  const _ActionChip({required this.icon, required this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28, height: 28,
        decoration: BoxDecoration(
          color: (danger ? AppColors.error : Colors.black).withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Icon(icon, size: 14, color: Colors.white),
      ),
    );
  }
}

// ─── Add button ───────────────────────────────────────────────────────────────

class _AddBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _AddBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 7),
          Text(label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
        ]),
      ),
    );
  }
}

// ─── Bottom actions ───────────────────────────────────────────────────────────

class _BottomActions extends StatelessWidget {
  final int totalPhotos;
  final int pendingCount;
  final bool saving, generating, showGlobalComment;
  final TextEditingController globalCommentCtrl;
  final Future<String> Function(File) transcribeFn;
  final VoidCallback? onSave, onGenerate, onSkip;
  final VoidCallback onToggleComment;

  const _BottomActions({
    required this.totalPhotos,
    required this.pendingCount,
    required this.saving,
    required this.generating,
    required this.showGlobalComment,
    required this.globalCommentCtrl,
    required this.transcribeFn,
    required this.onToggleComment,
    this.onSave,
    this.onGenerate,
    this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final busy = saving || generating;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.of(context).padding.bottom + 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 12, offset: const Offset(0, -3),
        )],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [

        // Commentaire global (repliable)
        if (showGlobalComment || globalCommentCtrl.text.isNotEmpty) ...[
          _GlobalCommentField(ctrl: globalCommentCtrl, transcribeFn: transcribeFn),
          const SizedBox(height: 10),
        ],

        // Boutons
        Row(children: [
          // Ignorer
          TextButton(
            onPressed: busy ? null : onSkip,
            child: const Text('Ignorer', style: TextStyle(color: AppColors.muted)),
          ),
          const SizedBox(width: 4),

          if (totalPhotos > 0) ...[
            // Toggle commentaire global
            _IconToggleBtn(
              icon: showGlobalComment ? Icons.comment_rounded : Icons.comment_outlined,
              active: showGlobalComment || globalCommentCtrl.text.isNotEmpty,
              onTap: busy ? null : onToggleComment,
              tooltip: 'Commentaire global',
            ),
            const SizedBox(width: 6),

            // Bouton IA (primaire)
            Expanded(
              flex: 2,
              child: _AiBtn(generating: generating, onPressed: onGenerate),
            ),

            // Bouton sauvegarder (secondaire, si photos locales)
            if (pendingCount > 0) ...[
              const SizedBox(width: 6),
              Expanded(
                child: AppButton(
                  label:     saving ? '…' : 'Sauvegarder',
                  icon:      saving ? null : const Icon(Icons.check_rounded, size: 15),
                  isLoading: saving,
                  onPressed: onSave,
                  size:      AppButtonSize.sm,
                ),
              ),
            ],
          ] else
            Expanded(
              child: AppButton(
                label:    'Continuer',
                icon:     const Icon(Icons.arrow_forward_rounded, size: 15),
                onPressed: onSkip,
                size:     AppButtonSize.sm,
              ),
            ),
        ]),
      ]),
    );
  }
}

class _GlobalCommentField extends StatelessWidget {
  final TextEditingController ctrl;
  final Future<String> Function(File) transcribeFn;
  const _GlobalCommentField({required this.ctrl, required this.transcribeFn});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.muted),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: ctrl,
            minLines: 1, maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Contexte global pour l\'IA (optionnel)…',
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        GestureDetector(
          onTap: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => _VoiceSheet(
              onTranscribed: (t) {
                if (t.isNotEmpty) {
                  final c = ctrl.text;
                  ctrl.text = c.isEmpty ? t : '$c $t';
                }
              },
              transcribeFn: transcribeFn,
            ),
          ),
          child: Container(
            width: 32, height: 32,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.mic_rounded, size: 16, color: AppColors.primary),
          ),
        ),
      ]),
    );
  }
}

class _IconToggleBtn extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback? onTap;
  final String tooltip;
  const _IconToggleBtn({required this.icon, required this.active, this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.primary.withValues(alpha: 0.12) : AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: active ? AppColors.primary.withValues(alpha: 0.35) : AppColors.border),
          ),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
      ),
    );
  }
}

class _AiBtn extends StatelessWidget {
  final bool generating;
  final VoidCallback? onPressed;
  const _AiBtn({required this.generating, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || generating;
    return GestureDetector(
      onTap: disabled ? null : onPressed,
      child: AnimatedOpacity(
        opacity: disabled ? 0.55 : 1.0,
        duration: const Duration(milliseconds: 150),
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
            ),
            borderRadius: BorderRadius.circular(AppRadius.md),
            boxShadow: disabled ? [] : [
              BoxShadow(
                color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                blurRadius: 8, offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: generating
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.auto_awesome_rounded, size: 14, color: Colors.white),
                    SizedBox(width: 6),
                    Text('Générer le rapport',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
          ),
        ),
      ),
    );
  }
}

// ─── Confirm delete dialog ────────────────────────────────────────────────────

class _ConfirmDeleteDialog extends StatelessWidget {
  final VoidCallback onConfirm, onCancel;
  const _ConfirmDeleteDialog({required this.onConfirm, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Supprimer la photo',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.foreground)),
      content: const Text('Cette action est irréversible.',
        style: TextStyle(fontSize: 13, color: AppColors.muted)),
      actions: [
        TextButton(onPressed: onCancel, child: const Text('Annuler')),
        TextButton(
          onPressed: onConfirm,
          child: const Text('Supprimer', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

// ─── Comment sheet (1 photo) ──────────────────────────────────────────────────

class _CommentSheet extends StatefulWidget {
  final TextEditingController ctrl;
  final File? thumbnailFile;
  final String? thumbnailUrl;
  final String title, hint;
  final Future<String> Function(File) transcribeFn;
  final VoidCallback onConfirm;
  final VoidCallback? onSkip; // null = pas de bouton Ignorer

  const _CommentSheet({
    required this.ctrl,
    this.thumbnailFile,
    this.thumbnailUrl,
    required this.title,
    required this.hint,
    required this.transcribeFn,
    required this.onConfirm,
    this.onSkip,
  });

  @override
  State<_CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<_CommentSheet> {
  void _openVoice() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VoiceSheet(
        onTranscribed: (t) {
          if (t.isNotEmpty) {
            final c = widget.ctrl.text;
            widget.ctrl.text = c.isEmpty ? t : '$c $t';
            widget.ctrl.selection = TextSelection.collapsed(
                offset: widget.ctrl.text.length);
          }
        },
        transcribeFn: widget.transcribeFn,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Handle
          Center(child: Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          )),

          // Titre
          Align(
            alignment: Alignment.centerLeft,
            child: Text(widget.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.foreground)),
          ),
          const SizedBox(height: 4),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Décrivez ce que vous observez (optionnel)',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
          const SizedBox(height: 14),

          // Miniature
          if (widget.thumbnailFile != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(widget.thumbnailFile!, height: 120,
                width: double.infinity, fit: BoxFit.cover),
            )
          else if (widget.thumbnailUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(widget.thumbnailUrl!, height: 120,
                width: double.infinity, fit: BoxFit.cover),
            ),
          const SizedBox(height: 14),

          // Champ + micro
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: TextField(
                controller: widget.ctrl,
                autofocus: true,
                minLines: 2, maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: widget.hint),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _openVoice,
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.mic_rounded, size: 20, color: AppColors.primary),
              ),
            ),
          ]),
          const SizedBox(height: 16),

          // Boutons
          Row(children: [
            if (widget.onSkip != null) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onSkip?.call();
                  },
                  child: const Text('Ignorer'),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: widget.onSkip != null ? 1 : 1,
              child: AppButton(
                label:    'Confirmer',
                icon:     const Icon(Icons.check_rounded, size: 16),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onConfirm();
                },
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ─── Photo choice sheet (1 photo) ────────────────────────────────────────────

class _PhotoChoiceSheet extends StatelessWidget {
  final File thumbnailFile;
  const _PhotoChoiceSheet({required this.thumbnailFile});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
        )),

        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Photo ajoutée',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.foreground)),
        ),
        const SizedBox(height: 4),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Souhaitez-vous décrire cette photo maintenant ?',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ),
        const SizedBox(height: 14),

        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(thumbnailFile, height: 140,
            width: double.infinity, fit: BoxFit.cover),
        ),
        const SizedBox(height: 20),

        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Plus tard'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(
              label:    'Décrire l\'image',
              icon:     const Icon(Icons.edit_note_rounded, size: 16),
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ),
        ]),
      ]),
    );
  }
}

// ─── Batch choice sheet (plusieurs photos) ────────────────────────────────────

class _BatchChoiceSheet extends StatelessWidget {
  final List<File> photoFiles;
  const _BatchChoiceSheet({required this.photoFiles});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
        )),

        Text('${photoFiles.length} photos ajoutées',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.foreground)),
        const SizedBox(height: 4),
        const Text('Souhaitez-vous décrire ces photos maintenant ?',
          style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 14),

        SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photoFiles.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(photoFiles[i], width: 68, height: 68, fit: BoxFit.cover),
            ),
          ),
        ),
        const SizedBox(height: 20),

        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Plus tard'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(
              label:    'Décrire les images',
              icon:     const Icon(Icons.edit_note_rounded, size: 16),
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ),
        ]),
      ]),
    );
  }
}

// ─── Undescribed banner ───────────────────────────────────────────────────────

class _UndescribedBanner extends StatelessWidget {
  final int count;
  final VoidCallback onDescribe;
  const _UndescribedBanner({required this.count, required this.onDescribe});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$count photo${count > 1 ? 's' : ''} sans description',
            style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
          ),
        ),
        GestureDetector(
          onTap: onDescribe,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text('Décrire',
              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}

// ─── Fullscreen viewer ────────────────────────────────────────────────────────

class _ViewerItem {
  final File? localFile;
  final String? networkUrl;
  final String caption;
  _ViewerItem({this.localFile, this.networkUrl, required this.caption});
}

class _FullscreenViewer extends StatefulWidget {
  final List<_ViewerItem> items;
  final int initialIndex;
  const _FullscreenViewer({required this.items, required this.initialIndex});

  @override
  State<_FullscreenViewer> createState() => _FullscreenViewerState();
}

class _FullscreenViewerState extends State<_FullscreenViewer> {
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
    final item = widget.items[_current];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_current + 1} / ${widget.items.length}',
          style: const TextStyle(fontSize: 14, color: Colors.white70)),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(children: [
        Expanded(
          child: PageView.builder(
            controller: _ctrl,
            itemCount: widget.items.length,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder: (_, i) {
              final p = widget.items[i];
              return InteractiveViewer(
                child: Center(
                  child: p.localFile != null
                      ? Image.file(p.localFile!, fit: BoxFit.contain)
                      : Image.network(p.networkUrl!, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                              Icons.broken_image_outlined, color: Colors.white38, size: 64)),
                ),
              );
            },
          ),
        ),

        // Caption
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).padding.bottom + 16),
          color: Colors.black.withValues(alpha: 0.85),
          child: item.caption.isNotEmpty
              ? Text(item.caption, textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4))
              : const Text('Aucun commentaire',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 13,
                      fontStyle: FontStyle.italic)),
        ),
      ]),
    );
  }
}

// ─── Voice sheet ──────────────────────────────────────────────────────────────

class _VoiceSheet extends StatefulWidget {
  final void Function(String) onTranscribed;
  final Future<String> Function(File) transcribeFn;
  const _VoiceSheet({required this.onTranscribed, required this.transcribeFn});

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  final _recorder = AudioRecorder();
  bool   _recording = false;
  bool   _transcribing = false;
  String? _error;
  String? _recordPath;
  String? _transcript;

  @override
  void dispose() { _recorder.dispose(); super.dispose(); }

  Future<void> _start() async {
    if (!await _recorder.hasPermission()) {
      setState(() => _error = 'Permission microphone refusée.');
      return;
    }
    final dir  = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    setState(() { _recording = true; _error = null; _recordPath = path; _transcript = null; });
  }

  Future<void> _stop() async {
    await _recorder.stop();
    setState(() { _recording = false; _transcribing = true; });
    try {
      final text = await widget.transcribeFn(File(_recordPath!));
      if (mounted) {
        setState(() { _transcript = text; _transcribing = false; });
      }
    } catch (e) {
      if (mounted) setState(() { _transcribing = false; _error = e.toString(); });
    }
  }

  void _confirm() {
    if (_transcript != null && _transcript!.isNotEmpty) {
      widget.onTranscribed(_transcript!);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(24)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
        )),
        const Text('Dictée vocale',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
        const SizedBox(height: 6),
        const Text('Appuyez sur le bouton et parlez',
          style: TextStyle(fontSize: 13, color: AppColors.muted)),
        const SizedBox(height: 28),

        // Si transcription réussie, afficher le texte
        if (_transcript != null && _transcript!.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Text(_transcript!, style: const TextStyle(fontSize: 13, color: AppColors.foreground, height: 1.5)),
          )
        // Si en cours de transcription
        else if (_transcribing)
          const Column(children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(height: 12),
            Text('Transcription en cours…', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          ])
        // État initial ou enregistrement
        else
          GestureDetector(
            onTap: _recording ? _stop : _start,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 72, height: 72,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _recording
                      ? [const Color(0xFFEF4444), const Color(0xFFDC2626)]
                      : [AppColors.primary, AppColors.primaryDark],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(
                  color: (_recording ? const Color(0xFFEF4444) : AppColors.primary)
                      .withValues(alpha: 0.4),
                  blurRadius: 16, offset: const Offset(0, 6),
                )],
              ),
              child: Icon(
                _recording ? Icons.stop_rounded : Icons.mic_rounded,
                size: 32, color: Colors.white,
              ),
            ),
          ),
        const SizedBox(height: 14),
        if (!(_transcript != null && _transcript!.isNotEmpty))
          Text(
            _recording ? 'En cours… Appuyez pour arrêter' : 'Appuyez pour démarrer',
            style: TextStyle(
              fontSize: 13,
              color: _recording ? AppColors.error : AppColors.muted,
              fontWeight: _recording ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppColors.error)),
        ],
        
        // Boutons de confirmation
        if (_transcript != null && _transcript!.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  setState(() => _transcript = null);
                  _start();
                },
                child: const Text('Ré-enregistrer'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: 'Utiliser',
                icon: const Icon(Icons.check_rounded, size: 16),
                onPressed: _confirm,
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}
