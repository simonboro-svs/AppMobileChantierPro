import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/template.dart';
import '../../core/models/member.dart';
import '../../core/models/report.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Modèle local d'une note terrain
// ─────────────────────────────────────────────────────────────────────────────

enum _NoteType { text, voice }

class _FieldNote {
  final String text;
  final _NoteType type;
  const _FieldNote({required this.text, required this.type});
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────

class FieldReportScreen extends ConsumerStatefulWidget {
  const FieldReportScreen({super.key});

  @override
  ConsumerState<FieldReportScreen> createState() => _FieldReportScreenState();
}

class _FieldReportScreenState extends ConsumerState<FieldReportScreen>
    with SingleTickerProviderStateMixin {
  final _titleCtrl   = TextEditingController();
  final _imagePicker = ImagePicker();
  final _pageCtrl    = PageController();

  // ── Données locales ──────────────────────────────────────────────────────
  final List<File>        _photos = [];
  final List<_FieldNote>  _notes  = [];

  // ── Modèles & équipes ────────────────────────────────────────────────────
  List<AppTemplate> _templates  = [];
  List<Team>        _teams      = [];
  AppTemplate?      _selectedTpl;
  Team?             _selectedTeam;
  bool              _loadingData = true;

  // ── Étapes ──────────────────────────────────────────────────────────────
  int  _step       = 0; // 0 = capture, 1 = génération
  bool _generating = false;
  String? _error;

  // ── Animation ────────────────────────────────────────────────────────────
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

  // ── Photo ────────────────────────────────────────────────────────────────

  void _openPhotoSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _PhotoSourceSheet(
        onCamera:  () => _addPhoto(ImageSource.camera),
        onGallery: () => _addPhoto(ImageSource.gallery),
      ),
    );
  }

  Future<void> _addPhoto(ImageSource source) async {
    final picked = await _imagePicker.pickImage(source: source, imageQuality: 85);
    if (picked != null && mounted) {
      setState(() => _photos.add(File(picked.path)));
    }
  }

  void _removePhoto(int index) {
    setState(() => _photos.removeAt(index));
  }

  // ── Note ─────────────────────────────────────────────────────────────────

  void _openNoteSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddNoteSheet(
        onTextNote:  (text) => setState(() => _notes.add(_FieldNote(text: text, type: _NoteType.text))),
        onVoiceNote: (text) => setState(() => _notes.add(_FieldNote(text: text, type: _NoteType.voice))),
        transcribeFn: (file) => ref.read(apiServiceProvider).transcribeStandalone(file),
      ),
    );
  }

  void _removeNote(int index) => setState(() => _notes.removeAt(index));

  // ── Navigation entre étapes ───────────────────────────────────────────────

  void _goToStep(int step) {
    if (step == 1 && _titleCtrl.text.trim().isEmpty) {
      _snack('Le titre du rapport est obligatoire.');
      return;
    }
    setState(() => _step = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  // ── Génération du rapport ─────────────────────────────────────────────────

  Future<void> _generate() async {
    setState(() { _generating = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);

      // 1. Construire le contexte depuis les notes
      final notesContext = _notes.map((n) => n.text).join('\n');

      // 2. Créer le rapport brouillon
      final user   = ref.read(currentUserProvider);
      Map<String, dynamic> initialContent = {'sections': []};
      if (_selectedTpl != null) {
        try {
          final initRes = await api.initializeTemplate(
            _selectedTpl!.id,
            teamId: _selectedTeam?.id,
          );
          initialContent = initRes['content'] as Map<String, dynamic>? ?? {'sections': []};
        } catch (_) {}
      }

      ReportDetail report;

      if (notesContext.isNotEmpty && _selectedTpl != null) {
        // 3a. Générer avec IA (contexte + template)
        final aiRes = await api.aiGenerateReport(
          title:       _titleCtrl.text.trim(),
          description: notesContext,
          templateId:  _selectedTpl?.id,
          teamId:      _selectedTeam?.id,
        );
        report = aiRes.report;
      } else if (notesContext.isNotEmpty) {
        // 3b. Générer avec IA sans template
        final aiRes = await api.aiGenerateReport(
          title:       _titleCtrl.text.trim(),
          description: notesContext,
          teamId:      _selectedTeam?.id,
        );
        report = aiRes.report;
      } else {
        // 3c. Créer un rapport vide
        final plain = await api.createReport({
          'title':   _titleCtrl.text.trim(),
          'type':    user?.effectivePlan ?? 'free',
          if (_selectedTeam != null) 'team':     _selectedTeam!.id,
          if (_selectedTpl  != null) 'template': _selectedTpl!.id,
          'content': initialContent,
        });
        report = plain;
      }

      // 4. Uploader les photos
      for (final photo in _photos) {
        try {
          await api.uploadReportImage(report.id, photo);
        } catch (_) {}
      }

      // 5. Naviguer vers le détail
      if (mounted) {
        context.go('/reports/${report.id}');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Row(children: [
            Icon(
              _notes.isNotEmpty ? Icons.auto_awesome_rounded : Icons.check_circle_rounded,
              color: Colors.white, size: 18,
            ),
            const SizedBox(width: 10),
            Text(_notes.isNotEmpty
                ? 'Rapport généré par l\'IA !'
                : 'Rapport créé avec succès !'),
          ]),
          backgroundColor: const Color(0xFF7C3AED),
        ));
      }
    } catch (e) {
      if (mounted) setState(() { _generating = false; _error = e.toString(); });
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: AppColors.error,
    ));
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _FieldHeader(
            step:    _step,
            onBack:  _step == 0 ? () => context.pop() : () => _goToStep(0),
          ),

          // Step indicator
          _StepIndicator(current: _step),

          Expanded(
            child: PageView(
              controller: _pageCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                // ── Page 0 : Capture ─────────────────────────────────
                _CaptureStep(
                  titleCtrl:   _titleCtrl,
                  photos:      _photos,
                  notes:       _notes,
                  onAddPhoto:  _openPhotoSheet,
                  onRemovePhoto: _removePhoto,
                  onAddNote:   _openNoteSheet,
                  onRemoveNote: _removeNote,
                  transcribeFn: (file) => ref.read(apiServiceProvider).transcribeStandalone(file),
                  onTitleVoice: (text) {
                    _titleCtrl.text = text;
                    _titleCtrl.selection = TextSelection.fromPosition(
                      TextPosition(offset: text.length),
                    );
                  },
                ),

                // ── Page 1 : Génération ──────────────────────────────
                _loadingData
                    ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                    : FadeTransition(
                        opacity: _fadeAnim,
                        child: _GenerationStep(
                          title:        _titleCtrl.text,
                          photoCount:   _photos.length,
                          noteCount:    _notes.length,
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

      // ── Bottom action bar ─────────────────────────────────────────────────
      bottomNavigationBar: _BottomBar(
        step:        _step,
        generating:  _generating,
        canProceed:  _titleCtrl.text.trim().isNotEmpty,
        onNext:      () => _goToStep(1),
        onGenerate:  _generate,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────────────

class _FieldHeader extends StatelessWidget {
  final int step;
  final VoidCallback onBack;
  const _FieldHeader({required this.step, required this.onBack});

  @override
  Widget build(BuildContext context) {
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
              icon: const Icon(Icons.arrow_back_ios_rounded, size: 18, color: Colors.white),
              onPressed: onBack,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step == 0 ? 'Collecte terrain' : 'Finaliser le rapport',
                    style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800,
                      color: Colors.white, letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    step == 0
                        ? 'Ajoutez titre, photos et notes'
                        : 'Choisissez un modèle et générez',
                    style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                step == 0 ? Icons.add_a_photo_rounded : Icons.auto_awesome_rounded,
                size: 18, color: Colors.white,
              ),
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
  const _Dot({required this.label, required this.text, required this.active, required this.done});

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
            color: filled ? AppColors.primary : AppColors.surfaceVariant,
            shape: BoxShape.circle,
            border: Border.all(
              color: filled ? AppColors.primary : AppColors.border,
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
              : Text(label, style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w800,
                  color: active ? Colors.white : AppColors.muted,
                )),
        ),
        const SizedBox(height: 4),
        Text(text, style: TextStyle(
          fontSize: 10, fontWeight: FontWeight.w600,
          color: filled ? AppColors.primary : AppColors.muted,
        )),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Page 0 — Capture
// ─────────────────────────────────────────────────────────────────────────────

class _CaptureStep extends StatefulWidget {
  final TextEditingController titleCtrl;
  final List<File> photos;
  final List<_FieldNote> notes;
  final VoidCallback onAddPhoto;
  final void Function(int) onRemovePhoto;
  final VoidCallback onAddNote;
  final void Function(int) onRemoveNote;
  final Future<String> Function(File) transcribeFn;
  final void Function(String) onTitleVoice;

  const _CaptureStep({
    required this.titleCtrl,
    required this.photos,
    required this.notes,
    required this.onAddPhoto,
    required this.onRemovePhoto,
    required this.onAddNote,
    required this.onRemoveNote,
    required this.transcribeFn,
    required this.onTitleVoice,
  });

  @override
  State<_CaptureStep> createState() => _CaptureStepState();
}

class _CaptureStepState extends State<_CaptureStep> {
  void _openTitleVoice() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimpleVoiceSheet(
        title: 'Dicter le titre',
        transcribeFn: widget.transcribeFn,
        onTranscribed: (text) {
          widget.onTitleVoice(text);
          setState(() {});
        },
      ),
    );
  }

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
                  controller: widget.titleCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Ex: Inspection fondations — Bloc A',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.foreground),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _openTitleVoice,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
                  ),
                  child: const Icon(Icons.mic_rounded, size: 18, color: Color(0xFF7C3AED)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),

          // ── Photos ────────────────────────────────────────────────
          _SectionCard(
            icon: Icons.photo_library_rounded,
            iconColor: const Color(0xFF059669),
            title: 'Photos terrain',
            badge: widget.photos.isNotEmpty ? '${widget.photos.length}' : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.photos.isEmpty)
                  GestureDetector(
                    onTap: widget.onAddPhoto,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.3), style: BorderStyle.solid),
                      ),
                      child: const Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.add_a_photo_rounded, size: 32, color: Color(0xFF059669)),
                        SizedBox(height: 8),
                        Text('Ajouter une photo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF059669))),
                        Text('Appareil photo ou galerie', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                      ]),
                    ),
                  )
                else
                  SizedBox(
                    height: 110,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.photos.length + 1,
                      itemBuilder: (_, i) {
                        if (i == widget.photos.length) {
                          return GestureDetector(
                            onTap: widget.onAddPhoto,
                            child: Container(
                              width: 90, height: 100,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(AppRadius.md),
                                border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.4)),
                              ),
                              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.add_rounded, size: 28, color: Color(0xFF059669)),
                                SizedBox(height: 4),
                                Text('Ajouter', style: TextStyle(fontSize: 10, color: Color(0xFF059669), fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          );
                        }
                        return Stack(
                          children: [
                            Container(
                              width: 90, height: 100,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(AppRadius.md),
                                image: DecorationImage(
                                  image: FileImage(widget.photos[i]),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            Positioned(
                              top: 4, right: 12,
                              child: GestureDetector(
                                onTap: () => widget.onRemovePhoto(i),
                                child: Container(
                                  width: 22, height: 22,
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Notes ─────────────────────────────────────────────────
          _SectionCard(
            icon: Icons.notes_rounded,
            iconColor: const Color(0xFF7C3AED),
            title: 'Notes et observations',
            badge: widget.notes.isNotEmpty ? '${widget.notes.length}' : null,
            child: Column(
              children: [
                ...widget.notes.asMap().entries.map((e) {
                  final note = e.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: note.type == _NoteType.voice
                          ? const Color(0xFFF5F3FF)
                          : AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: note.type == _NoteType.voice
                            ? const Color(0xFF7C3AED).withValues(alpha: 0.3)
                            : AppColors.border,
                      ),
                    ),
                    child: Row(children: [
                      Icon(
                        note.type == _NoteType.voice ? Icons.mic_rounded : Icons.notes_rounded,
                        size: 14,
                        color: note.type == _NoteType.voice ? const Color(0xFF7C3AED) : AppColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(note.text,
                          style: const TextStyle(fontSize: 12, color: AppColors.foreground, height: 1.4)),
                      ),
                      GestureDetector(
                        onTap: () => widget.onRemoveNote(e.key),
                        child: const Icon(Icons.close_rounded, size: 16, color: AppColors.mutedLight),
                      ),
                    ]),
                  );
                }),
                GestureDetector(
                  onTap: widget.onAddNote,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
                    ),
                    child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.add_rounded, size: 18, color: Color(0xFF7C3AED)),
                      SizedBox(width: 6),
                      Text('Ajouter une note ou dicter',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF7C3AED))),
                    ]),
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
// Page 1 — Génération
// ─────────────────────────────────────────────────────────────────────────────

class _GenerationStep extends StatelessWidget {
  final String title;
  final int photoCount, noteCount;
  final List<AppTemplate> templates;
  final List<Team> teams;
  final AppTemplate? selectedTpl;
  final Team? selectedTeam;
  final String? error;
  final void Function(AppTemplate?) onSelectTpl;
  final void Function(Team?) onSelectTeam;

  const _GenerationStep({
    required this.title,
    required this.photoCount,
    required this.noteCount,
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
          // ── Résumé de la collecte ─────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E40AF), Color(0xFF3B82F6)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Collecte terrain',
                  style: TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  title.isEmpty ? 'Sans titre' : title,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                Row(children: [
                  _SummaryChip(icon: Icons.photo_rounded, label: '$photoCount photo${photoCount > 1 ? 's' : ''}'),
                  const SizedBox(width: 10),
                  _SummaryChip(icon: Icons.notes_rounded, label: '$noteCount note${noteCount > 1 ? 's' : ''}'),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Erreur ────────────────────────────────────────────────
          if (error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(child: Text(error!, style: const TextStyle(fontSize: 12, color: AppColors.error))),
              ]),
            ),
            const SizedBox(height: 16),
          ],

          // ── Mode de génération ────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: noteCount > 0 ? const Color(0xFFF5F3FF) : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: noteCount > 0
                    ? const Color(0xFF7C3AED).withValues(alpha: 0.3)
                    : AppColors.primaryMid,
              ),
            ),
            child: Row(children: [
              Icon(
                noteCount > 0 ? Icons.auto_awesome_rounded : Icons.description_rounded,
                size: 20,
                color: noteCount > 0 ? const Color(0xFF7C3AED) : AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      noteCount > 0 ? 'Génération IA activée' : 'Création standard',
                      style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700,
                        color: noteCount > 0 ? const Color(0xFF7C3AED) : AppColors.primary,
                      ),
                    ),
                    Text(
                      noteCount > 0
                          ? 'Vos $noteCount note${noteCount > 1 ? 's' : ''} serviront de contexte à l\'IA'
                          : 'Rapport créé depuis le modèle sélectionné',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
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
                  const DropdownMenuItem(value: null, child: Text('Aucune équipe')),
                  ...teams.map((t) => DropdownMenuItem(value: t, child: Text(t.name))),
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
                    icon: tpl.categoryIcon,
                    name: tpl.name,
                    desc: tpl.description ?? '',
                    selected: selectedTpl?.id == tpl.id,
                    onTap: () => onSelectTpl(selectedTpl?.id == tpl.id ? null : tpl),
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
  final String label;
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
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _TplOption extends StatelessWidget {
  final IconData icon;
  final String name, desc;
  final bool selected;
  final VoidCallback onTap;
  const _TplOption({required this.icon, required this.name, required this.desc, required this.selected, required this.onTap});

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
          border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.5 : 1),
        ),
        child: Row(children: [
          Icon(icon, size: 18, color: selected ? AppColors.primary : AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700,
                color: selected ? AppColors.primary : AppColors.foreground,
              )),
              if (desc.isNotEmpty)
                Text(desc, style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: selected
                ? const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.primary, key: ValueKey(true))
                : const Icon(Icons.circle_outlined, size: 18, color: AppColors.border, key: ValueKey(false)),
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
  final int step;
  final bool generating, canProceed;
  final VoidCallback onNext, onGenerate;
  const _BottomBar({
    required this.step, required this.generating,
    required this.canProceed, required this.onNext, required this.onGenerate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -2))],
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
          boxShadow: enabled ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))] : [],
        ),
        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Continuer', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          SizedBox(width: 8),
          Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
        ]),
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
          boxShadow: loading ? [] : [BoxShadow(color: const Color(0xFF7C3AED).withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (loading)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          else
            const Icon(Icons.auto_awesome_rounded, size: 18, color: Colors.white),
          const SizedBox(width: 8),
          Text(loading ? 'Génération en cours…' : 'Générer le rapport',
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared section card
// ─────────────────────────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? badge;
  final Widget child;
  const _SectionCard({required this.icon, required this.iconColor, required this.title, this.badge, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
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
              child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(badge!, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: iconColor)),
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
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(24)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
        ),
        const Text('Ajouter une photo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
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
  final Color color;
  final String title, subtitle;
  final VoidCallback onTap;
  const _SheetTile({required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap});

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
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
          const Spacer(),
          Icon(Icons.arrow_forward_ios_rounded, size: 14, color: color.withValues(alpha: 0.5)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Add note sheet — choix texte ou voix
// ─────────────────────────────────────────────────────────────────────────────

class _AddNoteSheet extends StatefulWidget {
  final void Function(String) onTextNote;
  final void Function(String) onVoiceNote;
  final Future<String> Function(File) transcribeFn;

  const _AddNoteSheet({required this.onTextNote, required this.onVoiceNote, required this.transcribeFn});

  @override
  State<_AddNoteSheet> createState() => _AddNoteSheetState();
}

class _AddNoteSheetState extends State<_AddNoteSheet> {
  // 0 = choix, 1 = texte, 2 = voix
  int _mode = 0;
  final _ctrl = TextEditingController();

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),
          if (_mode == 0) ...[
            const Text('Ajouter une note', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
            const SizedBox(height: 20),
            _SheetTile(
              icon: Icons.edit_rounded, color: AppColors.primary,
              title: 'Note écrite', subtitle: 'Saisir du texte',
              onTap: () => setState(() => _mode = 1),
            ),
            const SizedBox(height: 10),
            _SheetTile(
              icon: Icons.mic_rounded, color: const Color(0xFF7C3AED),
              title: 'Note vocale', subtitle: 'Dicter — transcription automatique',
              onTap: () => setState(() => _mode = 2),
            ),
          ] else if (_mode == 1) ...[
            const Text('Note écrite', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
            const SizedBox(height: 16),
            TextField(
              controller: _ctrl,
              autofocus: true,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Saisissez votre observation…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => setState(() => _mode = 0), child: const Text('Retour'))),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                  onPressed: () {
                    final t = _ctrl.text.trim();
                    if (t.isEmpty) return;
                    widget.onTextNote(t);
                    Navigator.pop(context);
                  },
                  child: const Text('Ajouter', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ] else ...[
            _SimpleVoiceSheet(
              title: 'Note vocale',
              transcribeFn: widget.transcribeFn,
              onTranscribed: (text) {
                widget.onVoiceNote(text);
                Navigator.pop(context);
              },
              embedded: true,
            ),
          ],
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Simple voice sheet (reusable)
// ─────────────────────────────────────────────────────────────────────────────

class _SimpleVoiceSheet extends StatefulWidget {
  final String title;
  final Future<String> Function(File) transcribeFn;
  final void Function(String) onTranscribed;
  /// Si embedded=true, pas de Container wrapper (utilisé dans _AddNoteSheet)
  final bool embedded;

  const _SimpleVoiceSheet({
    required this.title,
    required this.transcribeFn,
    required this.onTranscribed,
    this.embedded = false,
  });

  @override
  State<_SimpleVoiceSheet> createState() => _SimpleVoiceSheetState();
}

class _SimpleVoiceSheetState extends State<_SimpleVoiceSheet>
    with SingleTickerProviderStateMixin {
  final _recorder = AudioRecorder();
  bool _recording  = false;
  bool _processing = false;
  String? _transcript;
  String? _error;
  String? _audioPath;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  late AnimationController _pulseCtrl;
  late Animation<double>   _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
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
    if (!ok) { setState(() => _error = 'Permission microphone refusée.'); return; }
    final dir  = await getTemporaryDirectory();
    final path = '${dir.path}/field_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _elapsed = Duration.zero;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
    setState(() { _recording = true; _transcript = null; _error = null; _audioPath = path; });
  }

  Future<void> _stop() async {
    _timer?.cancel();
    final path = await _recorder.stop();
    setState(() { _recording = false; _processing = true; });
    try {
      final text = await widget.transcribeFn(File(path ?? _audioPath ?? ''));
      setState(() { _transcript = text; _processing = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _processing = false; });
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.embedded) ...[
          const Text('Note vocale', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
          const SizedBox(height: 4),
          const Text('Fish Audio transcrit automatiquement', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 24),
        ] else ...[
          Text(widget.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.foreground)),
          const SizedBox(height: 4),
          const Text('Fish Audio transcrit automatiquement', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 20),
        ],

        if (_error != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppColors.errorLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, size: 14, color: AppColors.error),
              const SizedBox(width: 8),
              Expanded(child: Text(_error!, style: const TextStyle(fontSize: 11, color: AppColors.error))),
            ]),
          ),
        ],

        if (_recording) ...[
          ScaleTransition(
            scale: _pulseAnim,
            child: Container(
              width: 70, height: 70,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFFF3B30).withValues(alpha: 0.12)),
              child: const Icon(Icons.mic_rounded, size: 34, color: Color(0xFFFF3B30)),
            ),
          ),
          const SizedBox(height: 10),
          Text(_fmt(_elapsed), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.foreground)),
          const SizedBox(height: 4),
          const Text('En cours…', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF3B30), foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _stop,
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: const Text('Arrêter et transcrire', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ] else if (_processing) ...[
          const CircularProgressIndicator(color: Color(0xFF7C3AED)),
          const SizedBox(height: 14),
          const Text('Transcription…', style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ] else if (_transcript != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
            ),
            child: Text(_transcript!, style: const TextStyle(fontSize: 13, color: AppColors.foreground, height: 1.5)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () { setState(() { _transcript = null; _elapsed = Duration.zero; }); _start(); },
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Ré-enregistrer'),
            )),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C3AED), foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => widget.onTranscribed(_transcript!),
              icon: const Icon(Icons.check_rounded, size: 15),
              label: const Text('Utiliser', style: TextStyle(fontWeight: FontWeight.w700)),
            )),
          ]),
        ] else ...[
          Container(
            width: 70, height: 70,
            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF7C3AED).withValues(alpha: 0.1)),
            child: const Icon(Icons.mic_none_rounded, size: 34, color: Color(0xFF7C3AED)),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C3AED), foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _start,
              icon: const Icon(Icons.mic_rounded, size: 18),
              label: const Text('Commencer l\'enregistrement', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ],
    );
  }
}
