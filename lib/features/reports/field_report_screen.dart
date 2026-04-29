import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/template.dart';
import '../../core/models/member.dart';
import '../../core/models/report.dart';
import '../../shared/navigation/app_router.dart';

// ─── Model ────────────────────────────────────────────────────────────────────

class _PhotoEntry {
  final File   photo;
  final String description;
  const _PhotoEntry({required this.photo, required this.description});
}

// ─── Screen ──────────────────────────────────────────────────────────────────

class FieldReportScreen extends ConsumerStatefulWidget {
  const FieldReportScreen({super.key});

  @override
  ConsumerState<FieldReportScreen> createState() => _FieldReportScreenState();
}

class _FieldReportScreenState extends ConsumerState<FieldReportScreen>
    with SingleTickerProviderStateMixin {
  final _titleCtrl   = TextEditingController();
  final _descCtrl    = TextEditingController(); // description du photo en attente
  final _imagePicker = ImagePicker();
  final _pageCtrl    = PageController();

  // Entrées collectées (photo + description)
  final List<_PhotoEntry> _entries = [];
  File? _pendingPhoto;
  bool  _showDescribe = false;

  // Templates & équipes
  List<AppTemplate> _templates  = [];
  List<Team>        _teams      = [];
  AppTemplate?      _selectedTpl;
  Team?             _selectedTeam;
  bool              _loadingData = true;

  // Navigation entre étapes
  int  _step       = 0; // 0 = capture, 1 = génération
  bool _generating = false;
  String? _error;

  late AnimationController _animCtrl;
  late Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _loadData();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _pageCtrl.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final api     = ref.read(apiServiceProvider);
      final results = await Future.wait([api.getTemplates(), api.getTeams()]);
      if (mounted) {
        setState(() {
          _templates   = results[0] as List<AppTemplate>;
          _teams       = results[1] as List<Team>;
          _loadingData = false;
        });
        _animCtrl.forward();
      }
    } catch (_) {
      if (mounted) setState(() => _loadingData = false);
    }
  }

  // ── Flux photo ────────────────────────────────────────────────────────────

  void _openPhotoSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _PhotoSourceSheet(
        onCamera:  () => _pickPhoto(ImageSource.camera),
        onGallery: () => _pickPhoto(ImageSource.gallery),
      ),
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await _imagePicker.pickImage(source: source, imageQuality: 85);
    if (picked != null && mounted) {
      _descCtrl.clear();
      setState(() {
        _pendingPhoto = File(picked.path);
        _showDescribe = true;
      });
    }
  }

  // Confirme la paire photo + description et revient à la liste de capture.
  void _confirmEntry() {
    if (_pendingPhoto == null) return;
    setState(() {
      _entries.add(_PhotoEntry(
        photo:       _pendingPhoto!,
        description: _descCtrl.text.trim(),
      ));
      _pendingPhoto = null;
      _showDescribe = false;
    });
    _descCtrl.clear();
  }

  // Annule la photo en attente et revient à la liste.
  void _discardPending() {
    setState(() { _pendingPhoto = null; _showDescribe = false; });
    _descCtrl.clear();
  }

  void _removeEntry(int index) => setState(() => _entries.removeAt(index));

  // ── Dictée vocale — titre ─────────────────────────────────────────────────

  void _openTitleVoice() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VoiceSheet(
        title: 'Dicter le titre',
        transcribeFn: (file) => ref.read(apiServiceProvider).transcribeStandalone(file),
        onTranscribed: (text) {
          _titleCtrl.text = text;
          _titleCtrl.selection = TextSelection.fromPosition(TextPosition(offset: text.length));
          setState(() {});
        },
      ),
    );
  }

  // ── Dictée vocale — description de la photo ───────────────────────────────

  void _openDescVoice() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VoiceSheet(
        title: 'Décrire la photo',
        transcribeFn: (file) => ref.read(apiServiceProvider).transcribeStandalone(file),
        onTranscribed: (text) {
          final current = _descCtrl.text;
          _descCtrl.text = current.isEmpty ? text : '$current $text';
          _descCtrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _descCtrl.text.length));
          setState(() {});
        },
      ),
    );
  }

  // ── Navigation ────────────────────────────────────────────────────────────

  void _goToGenerate() {
    if (_titleCtrl.text.trim().isEmpty) {
      _snack('Le titre du rapport est obligatoire.');
      return;
    }
    setState(() => _step = 1);
    _pageCtrl.animateToPage(1,
        duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
  }

  void _backToCapture() {
    setState(() => _step = 0);
    _pageCtrl.animateToPage(0,
        duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
  }

  // ── Génération ────────────────────────────────────────────────────────────

  Future<void> _generate() async {
    final router    = ref.read(routerProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() { _generating = true; _error = null; });

    try {
      final api  = ref.read(apiServiceProvider);
      final user = ref.read(currentUserProvider);

      // Construire le contexte IA depuis les descriptions de photos
      final aiContext = _entries
          .asMap()
          .entries
          .where((e) => e.value.description.isNotEmpty)
          .map((e) => 'Photo ${e.key + 1}: ${e.value.description}')
          .join('\n');

      ReportDetail report;

      if (aiContext.isNotEmpty) {
        final aiRes = await api.aiGenerateReport(
          title:       _titleCtrl.text.trim(),
          description: aiContext,
          templateId:  _selectedTpl?.id,
          teamId:      _selectedTeam?.id,
        );
        report = aiRes.report;
      } else {
        Map<String, dynamic> initialContent = {'sections': []};
        if (_selectedTpl != null) {
          try {
            final initRes = await api.initializeTemplate(
                _selectedTpl!.id, teamId: _selectedTeam?.id);
            initialContent =
                initRes['content'] as Map<String, dynamic>? ?? {'sections': []};
          } catch (_) {}
        }
        report = await api.createReport({
          'title':  _titleCtrl.text.trim(),
          'type':   user?.effectivePlan ?? 'free',
          if (_selectedTeam != null) 'team':     _selectedTeam!.id,
          if (_selectedTpl  != null) 'template': _selectedTpl!.id,
          'content': initialContent,
        });
      }

      // Uploader les photos dans l'ordre
      for (final entry in _entries) {
        try { await api.uploadReportImage(report.id, entry.photo); } catch (_) {}
      }

      if (mounted) {
        messenger.showSnackBar(SnackBar(
          content: Row(children: [
            Icon(
              aiContext.isNotEmpty
                  ? Icons.auto_awesome_rounded
                  : Icons.check_circle_rounded,
              color: Colors.white, size: 18,
            ),
            const SizedBox(width: 10),
            Text(aiContext.isNotEmpty
                ? 'Rapport généré par l\'IA !'
                : 'Rapport créé avec succès !'),
          ]),
          backgroundColor: const Color(0xFF7C3AED),
        ));
        router.go('/reports/${report.id}');
      }
    } catch (e) {
      if (mounted) setState(() { _generating = false; _error = e.toString(); });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.error));
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _FieldHeader(
            isDescribeMode: _showDescribe,
            step:   _step,
            onBack: _showDescribe
                ? _discardPending
                : _step == 0
                    ? () => ref.read(routerProvider).pop()
                    : _backToCapture,
          ),

          if (!_showDescribe) _StepIndicator(current: _step),

          Expanded(
            child: _showDescribe
                ? _DescribeStep(
                    photo:     _pendingPhoto!,
                    descCtrl:  _descCtrl,
                    onVoice:   _openDescVoice,
                    onConfirm: _confirmEntry,
                    onDiscard: _discardPending,
                  )
                : PageView(
                    controller: _pageCtrl,
                    physics:    const NeverScrollableScrollPhysics(),
                    children: [
                      // Page 0 — Capture
                      _CaptureStep(
                        titleCtrl:      _titleCtrl,
                        entries:        _entries,
                        onAddPhoto:     _openPhotoSheet,
                        onRemoveEntry:  _removeEntry,
                        onTitleVoice:   _openTitleVoice,
                        onTitleChanged: () => setState(() {}),
                      ),
                      // Page 1 — Génération
                      _loadingData
                          ? const Center(
                              child: CircularProgressIndicator(
                                  color: AppColors.primary))
                          : FadeTransition(
                              opacity: _fadeAnim,
                              child: _GenerationStep(
                                title:        _titleCtrl.text,
                                photoCount:   _entries.length,
                                templates:    _templates,
                                teams:        _teams,
                                selectedTpl:  _selectedTpl,
                                selectedTeam: _selectedTeam,
                                error:        _error,
                                onSelectTpl:  (t) => setState(() => _selectedTpl  = t),
                                onSelectTeam: (t) => setState(() => _selectedTeam = t),
                              ),
                            ),
                    ],
                  ),
          ),
        ],
      ),

      // La barre du bas est gérée par _DescribeStep lui-même
      bottomNavigationBar: _showDescribe
          ? null
          : _BottomBar(
              step:       _step,
              generating: _generating,
              canProceed: _titleCtrl.text.trim().isNotEmpty,
              onNext:     _goToGenerate,
              onGenerate: _generate,
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────────────

class _FieldHeader extends StatelessWidget {
  final bool isDescribeMode;
  final int step;
  final VoidCallback onBack;
  const _FieldHeader({
    required this.isDescribeMode,
    required this.step,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final String title = isDescribeMode
        ? 'Décrire la photo'
        : step == 0 ? 'Collecte terrain' : 'Finaliser le rapport';
    final String subtitle = isDescribeMode
        ? 'Ajoutez une description à votre photo'
        : step == 0
            ? 'Photos + descriptions → rapport IA'
            : 'Choisissez un modèle et générez';
    final IconData icon = isDescribeMode
        ? Icons.edit_rounded
        : step == 0 ? Icons.add_a_photo_rounded : Icons.auto_awesome_rounded;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E40AF), Color(0xFF2563EB), Color(0xFF3B82F6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 20, 16),
          child: Row(children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_ios_rounded,
                  size: 18, color: Colors.white),
              onPressed: onBack,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800,
                          color: Colors.white, letterSpacing: -0.3)),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.8))),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 18, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step indicator
// ─────────────────────────────────────────────────────────────────────────────

class _StepIndicator extends StatelessWidget {
  final int current;
  const _StepIndicator({required this.current});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(children: [
        _Dot(label: '1', active: current == 0, done: current > 0, text: 'Capture'),
        Expanded(
          child: Container(
            height: 2,
            color: current > 0 ? AppColors.primary : AppColors.border,
          ),
        ),
        _Dot(label: '2', active: current == 1, done: false, text: 'Génération'),
      ]),
    );
  }
}

class _Dot extends StatelessWidget {
  final String label, text;
  final bool active, done;
  const _Dot(
      {required this.label, required this.text,
       required this.active, required this.done});

  @override
  Widget build(BuildContext context) {
    final filled = active || done;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 28, height: 28,
          decoration: BoxDecoration(
            color:  filled ? AppColors.primary : AppColors.surfaceVariant,
            shape:  BoxShape.circle,
            border: Border.all(
              color: filled ? AppColors.primary : AppColors.border, width: 2),
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
              : Text(label,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: active ? Colors.white : AppColors.muted)),
        ),
        const SizedBox(height: 4),
        Text(text,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w600,
                color: filled ? AppColors.primary : AppColors.muted)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Page 0 — Capture (liste des entrées photo+description)
// ─────────────────────────────────────────────────────────────────────────────

class _CaptureStep extends StatelessWidget {
  final TextEditingController titleCtrl;
  final List<_PhotoEntry>     entries;
  final VoidCallback          onAddPhoto;
  final void Function(int)    onRemoveEntry;
  final VoidCallback          onTitleVoice;
  final VoidCallback          onTitleChanged;

  const _CaptureStep({
    required this.titleCtrl,
    required this.entries,
    required this.onAddPhoto,
    required this.onRemoveEntry,
    required this.onTitleVoice,
    required this.onTitleChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Titre ─────────────────────────────────────────────────
          _SectionCard(
            icon: Icons.title_rounded,
            iconColor: AppColors.primary,
            title: 'Titre du rapport',
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: titleCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => onTitleChanged(),
                  decoration: const InputDecoration(
                    hintText: 'Ex: Inspection fondations — Bloc A',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600,
                      color: AppColors.foreground),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onTitleVoice,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
                  ),
                  child: const Icon(Icons.mic_rounded,
                      size: 18, color: Color(0xFF7C3AED)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),

          // ── Photos collectées ──────────────────────────────────────
          _SectionCard(
            icon: Icons.photo_library_rounded,
            iconColor: const Color(0xFF059669),
            title: 'Photos terrain',
            badge: entries.isNotEmpty ? '${entries.length}' : null,
            child: Column(
              children: [
                // Liste des entrées existantes
                ...entries.asMap().entries.map((e) {
                  final entry = e.value;
                  final idx   = e.key;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Miniature
                        ClipRRect(
                          borderRadius: const BorderRadius.only(
                            topLeft:    Radius.circular(AppRadius.lg - 1),
                            bottomLeft: Radius.circular(AppRadius.lg - 1),
                          ),
                          child: Image.file(entry.photo,
                              width: 80, height: 80, fit: BoxFit.cover),
                        ),
                        // Description
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Photo ${idx + 1}',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.muted)),
                                const SizedBox(height: 3),
                                Text(
                                  entry.description.isEmpty
                                      ? 'Aucune description'
                                      : entry.description,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: entry.description.isEmpty
                                          ? AppColors.mutedLight
                                          : AppColors.foreground,
                                      height: 1.4),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Supprimer
                        GestureDetector(
                          onTap: () => onRemoveEntry(idx),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.close_rounded,
                                size: 16, color: AppColors.mutedLight),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                // Bouton ajouter une photo
                GestureDetector(
                  onTap: onAddPhoto,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                          color: const Color(0xFF059669).withValues(alpha: 0.35),
                          style: BorderStyle.solid),
                    ),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_a_photo_rounded,
                            size: 28, color: Color(0xFF059669)),
                        SizedBox(height: 6),
                        Text('Ajouter une photo',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600,
                                color: Color(0xFF059669))),
                        Text('La photo sera accompagnée de sa description',
                            style: TextStyle(
                                fontSize: 11, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Étape "Décrire" — affichée après la prise de photo (avant confirmation)
// ─────────────────────────────────────────────────────────────────────────────

class _DescribeStep extends StatelessWidget {
  final File                   photo;
  final TextEditingController  descCtrl;
  final VoidCallback           onVoice;
  final VoidCallback           onConfirm;
  final VoidCallback           onDiscard;

  const _DescribeStep({
    required this.photo,
    required this.descCtrl,
    required this.onVoice,
    required this.onConfirm,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 16 + bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Aperçu de la photo
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  child: Image.file(
                    photo,
                    width: double.infinity,
                    height: 240,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 16),

                // Champ description
                _SectionCard(
                  icon: Icons.notes_rounded,
                  iconColor: const Color(0xFF7C3AED),
                  title: 'Description de la photo',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: descCtrl,
                        autofocus:  true,
                        maxLines:   4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText:
                              'Décrivez ce que montre cette photo : état, localisation, problème observé…',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          alignLabelWithHint: true,
                        ),
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.foreground,
                            height: 1.5),
                      ),
                      const SizedBox(height: 10),
                      // Bouton dicter
                      GestureDetector(
                        onTap: onVoice,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F3FF),
                            borderRadius:
                                BorderRadius.circular(AppRadius.full),
                            border: Border.all(
                                color: const Color(0xFF7C3AED)
                                    .withValues(alpha: 0.3)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.mic_rounded,
                                  size: 14, color: Color(0xFF7C3AED)),
                              SizedBox(width: 5),
                              Text('Dicter la description',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF7C3AED))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Barre de confirmation ──────────────────────────────────────────
        Container(
          padding: EdgeInsets.fromLTRB(
              16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: const Border(top: BorderSide(color: AppColors.border)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -2)),
            ],
          ),
          child: Row(
            children: [
              // Annuler
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onDiscard,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Annuler'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: AppColors.border),
                    foregroundColor: AppColors.muted,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Confirmer
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: onConfirm,
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Confirmer',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md)),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Page 1 — Génération
// ─────────────────────────────────────────────────────────────────────────────

class _GenerationStep extends StatelessWidget {
  final String           title;
  final int              photoCount;
  final List<AppTemplate> templates;
  final List<Team>        teams;
  final AppTemplate?     selectedTpl;
  final Team?            selectedTeam;
  final String?          error;
  final void Function(AppTemplate?) onSelectTpl;
  final void Function(Team?)        onSelectTeam;

  const _GenerationStep({
    required this.title,
    required this.photoCount,
    required this.templates,
    required this.teams,
    this.selectedTpl,
    this.selectedTeam,
    this.error,
    required this.onSelectTpl,
    required this.onSelectTeam,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Récapitulatif ─────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E40AF), Color(0xFF3B82F6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Collecte terrain',
                    style: TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  title.isEmpty ? 'Sans titre' : title,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                _SummaryChip(
                  icon: Icons.photo_rounded,
                  label: '$photoCount photo${photoCount != 1 ? 's' : ''}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Erreur ────────────────────────────────────────────────
          if (error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded,
                    size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(error!,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.error))),
              ]),
            ),
            const SizedBox(height: 16),
          ],

          // ── Mode génération ───────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: photoCount > 0
                  ? const Color(0xFFF5F3FF)
                  : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: photoCount > 0
                    ? const Color(0xFF7C3AED).withValues(alpha: 0.3)
                    : AppColors.primaryMid,
              ),
            ),
            child: Row(children: [
              Icon(
                photoCount > 0
                    ? Icons.auto_awesome_rounded
                    : Icons.description_rounded,
                size: 20,
                color: photoCount > 0
                    ? const Color(0xFF7C3AED)
                    : AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      photoCount > 0
                          ? 'Génération IA activée'
                          : 'Création standard',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: photoCount > 0
                              ? const Color(0xFF7C3AED)
                              : AppColors.primary),
                    ),
                    Text(
                      photoCount > 0
                          ? 'Les descriptions de vos $photoCount photo${photoCount != 1 ? 's' : ''} guideront l\'IA'
                          : 'Rapport créé depuis le modèle sélectionné',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),

          // ── Équipe ────────────────────────────────────────────────
          if (teams.isNotEmpty) ...[
            _SectionCard(
              icon: Icons.groups_rounded,
              iconColor: const Color(0xFF059669),
              title: 'Équipe (optionnel)',
              child: DropdownButtonFormField<Team?>(
                value: selectedTeam,
                decoration: const InputDecoration(
                  hintText: 'Sélectionner une équipe',
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                items: [
                  const DropdownMenuItem(
                      value: null, child: Text('Aucune équipe')),
                  ...teams.map((t) =>
                      DropdownMenuItem(value: t, child: Text(t.name))),
                ],
                onChanged: onSelectTeam,
              ),
            ),
            const SizedBox(height: 16),
          ],

          // ── Modèle ────────────────────────────────────────────────
          _SectionCard(
            icon: Icons.grid_view_rounded,
            iconColor: const Color(0xFF7C3AED),
            title: 'Modèle (optionnel)',
            child: Column(
              children: [
                _TplOption(
                  icon: Icons.edit_rounded,
                  name: 'Rapport libre',
                  desc: 'Structure personnalisée',
                  selected: selectedTpl == null,
                  onTap: () => onSelectTpl(null),
                ),
                const SizedBox(height: 8),
                ...templates.take(6).map((tpl) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _TplOption(
                        icon:     tpl.categoryIcon,
                        name:     tpl.name,
                        desc:     tpl.description ?? '',
                        selected: selectedTpl?.id == tpl.id,
                        onTap:    () => onSelectTpl(
                            selectedTpl?.id == tpl.id ? null : tpl),
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final IconData icon;
  final String   label;
  const _SummaryChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: Colors.white),
        const SizedBox(width: 5),
        Text(label,
            style: const TextStyle(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _TplOption extends StatelessWidget {
  final IconData icon;
  final String   name, desc;
  final bool     selected;
  final VoidCallback onTap;
  const _TplOption(
      {required this.icon, required this.name, required this.desc,
       required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryLight : AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
              width:  selected ? 1.5 : 1),
        ),
        child: Row(children: [
          Icon(icon,
              size:  18,
              color: selected ? AppColors.primary : AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? AppColors.primary
                            : AppColors.foreground)),
                if (desc.isNotEmpty)
                  Text(desc,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: selected
                ? const Icon(Icons.check_circle_rounded,
                    size: 18, color: AppColors.primary, key: ValueKey(true))
                : const Icon(Icons.circle_outlined,
                    size: 18, color: AppColors.border, key: ValueKey(false)),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom bar
// ─────────────────────────────────────────────────────────────────────────────

class _BottomBar extends StatelessWidget {
  final int  step;
  final bool generating, canProceed;
  final VoidCallback onNext, onGenerate;
  const _BottomBar({
    required this.step, required this.generating,
    required this.canProceed, required this.onNext, required this.onGenerate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -2)),
        ],
      ),
      child: step == 0
          ? _NextButton(enabled: canProceed, onTap: onNext)
          : _GenerateButton(loading: generating, onTap: generating ? null : onGenerate),
    );
  }
}

class _NextButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _NextButton({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 52,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: enabled
                ? [AppColors.primary, AppColors.primaryDark]
                : [AppColors.mutedLight, AppColors.muted],
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
          boxShadow: enabled
              ? [BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 12, offset: const Offset(0, 4))]
              : [],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Continuer',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }
}

class _GenerateButton extends StatelessWidget {
  final bool loading;
  final VoidCallback? onTap;
  const _GenerateButton({required this.loading, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 52,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: loading
                ? [AppColors.mutedLight, AppColors.muted]
                : [const Color(0xFF7C3AED), const Color(0xFF4F46E5)],
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
          boxShadow: loading
              ? []
              : [BoxShadow(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                  blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
            else
              const Icon(Icons.auto_awesome_rounded,
                  size: 18, color: Colors.white),
            const SizedBox(width: 8),
            Text(loading ? 'Génération en cours…' : 'Générer le rapport',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section card (shared)
// ─────────────────────────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final Color    iconColor;
  final String   title;
  final String?  badge;
  final Widget   child;
  const _SectionCard(
      {required this.icon, required this.iconColor, required this.title,
       this.badge, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color:        AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border:       Border.all(color: AppColors.border),
        boxShadow:    AppShadows.sm,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 17, color: iconColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.foreground)),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(badge!,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: iconColor)),
              ),
          ]),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Photo source sheet
// ─────────────────────────────────────────────────────────────────────────────

class _PhotoSourceSheet extends StatelessWidget {
  final VoidCallback onCamera, onGallery;
  const _PhotoSourceSheet({required this.onCamera, required this.onGallery});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin:  const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
          color: AppColors.surface, borderRadius: BorderRadius.circular(24)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
              color: AppColors.border, borderRadius: BorderRadius.circular(2)),
        ),
        const Text('Ajouter une photo',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.foreground)),
        const SizedBox(height: 20),
        _SheetTile(
          icon: Icons.camera_alt_rounded, color: AppColors.primary,
          title: 'Prendre une photo', subtitle: 'Appareil photo',
          onTap: () { Navigator.pop(context); onCamera(); },
        ),
        const SizedBox(height: 10),
        _SheetTile(
          icon: Icons.photo_library_rounded, color: const Color(0xFF059669),
          title: 'Importer depuis la galerie', subtitle: 'Photos existantes',
          onTap: () { Navigator.pop(context); onGallery(); },
        ),
      ]),
    );
  }
}

class _SheetTile extends StatelessWidget {
  final IconData icon;
  final Color    color;
  final String   title, subtitle;
  final VoidCallback onTap;
  const _SheetTile(
      {required this.icon, required this.color, required this.title,
       required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: color)),
            Text(subtitle,
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
          const Spacer(),
          Icon(Icons.arrow_forward_ios_rounded,
              size: 14, color: color.withValues(alpha: 0.5)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Voice sheet (dictée vocale réutilisable)
// ─────────────────────────────────────────────────────────────────────────────

class _VoiceSheet extends StatefulWidget {
  final String                       title;
  final Future<String> Function(File) transcribeFn;
  final void Function(String)         onTranscribed;

  const _VoiceSheet({
    required this.title,
    required this.transcribeFn,
    required this.onTranscribed,
  });

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet>
    with SingleTickerProviderStateMixin {
  final _recorder = AudioRecorder();
  bool      _recording   = false;
  bool      _processing  = false;
  String?   _transcript;
  String?   _error;
  String?   _audioPath;
  Duration  _elapsed     = Duration.zero;
  Timer?    _timer;

  late AnimationController _pulseCtrl;
  late Animation<double>   _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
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

  Future<void> _start() async {
    final ok = await _recorder.hasPermission();
    if (!mounted) return;
    if (!ok) { setState(() => _error = 'Permission microphone refusée.'); return; }
    final dir  = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _elapsed = Duration.zero;
    _timer   = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
    if (mounted) {
      setState(() { _recording = true; _transcript = null; _error = null; _audioPath = path; });
    }
  }

  Future<void> _stop() async {
    _timer?.cancel();
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() { _recording = false; _processing = true; });
    try {
      final text = await widget.transcribeFn(File(path ?? _audioPath ?? ''));
      if (mounted) setState(() { _transcript = text; _processing = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _processing = false; });
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      margin:  const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      decoration: BoxDecoration(
          color: AppColors.surface, borderRadius: BorderRadius.circular(24)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
                color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),
          Row(children: [
            const Icon(Icons.mic_rounded, size: 20, color: Color(0xFF7C3AED)),
            const SizedBox(width: 8),
            Text(widget.title,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.foreground)),
          ]),
          const SizedBox(height: 4),
          const Text('Fish Audio transcrit automatiquement',
              style: TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 24),

          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded,
                    size: 14, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.error))),
              ]),
            ),
          ],

          if (_recording) ...[
            ScaleTransition(
              scale: _pulseAnim,
              child: Container(
                width: 70, height: 70,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFFF3B30).withValues(alpha: 0.12)),
                child: const Icon(Icons.mic_rounded,
                    size: 34, color: Color(0xFFFF3B30)),
              ),
            ),
            const SizedBox(height: 10),
            Text(_fmt(_elapsed),
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.foreground)),
            const SizedBox(height: 4),
            const Text('En cours…',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF3B30),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _stop,
                icon: const Icon(Icons.stop_rounded, size: 18),
                label: const Text('Arrêter et transcrire',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ] else if (_processing) ...[
            const CircularProgressIndicator(color: Color(0xFF7C3AED)),
            const SizedBox(height: 14),
            const Text('Transcription…',
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ] else if (_transcript != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
              ),
              child: Text(_transcript!,
                  style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.foreground,
                      height: 1.5)),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: () {
                  setState(() { _transcript = null; _elapsed = Duration.zero; });
                  _start();
                },
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: const Text('Ré-enregistrer'),
              )),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  widget.onTranscribed(_transcript!);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.check_rounded, size: 15),
                label: const Text('Utiliser',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              )),
            ]),
          ] else ...[
            Container(
              width: 70, height: 70,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.1)),
              child: const Icon(Icons.mic_none_rounded,
                  size: 34, color: Color(0xFF7C3AED)),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _start,
                icon: const Icon(Icons.mic_rounded, size: 18),
                label: const Text('Commencer l\'enregistrement',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
