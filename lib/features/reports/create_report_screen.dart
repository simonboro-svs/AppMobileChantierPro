import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/template.dart';
import '../../core/models/member.dart';
import '../../core/models/report.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/navigation/app_router.dart';

class CreateReportScreen extends ConsumerStatefulWidget {
  const CreateReportScreen({super.key});

  @override
  ConsumerState<CreateReportScreen> createState() => _CreateReportScreenState();
}

class _CreateReportScreenState extends ConsumerState<CreateReportScreen>
    with SingleTickerProviderStateMixin {
  final _formKey   = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();

  List<AppTemplate> _templates  = [];
  List<Team>        _teams      = [];
  AppTemplate?      _selectedTpl;
  Team?             _selectedTeam;
  bool              _loading    = true;
  bool              _saving     = false;
  String?           _error;

  late AnimationController _animCtrl;
  late Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _loadData();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);
      final results = await Future.wait([
        api.getTemplates(),
        api.getTeams(),
      ]);
      if (mounted) {
        setState(() {
          _templates = results[0] as List<AppTemplate>;
          _teams     = results[1] as List<Team>;
          _loading   = false;
        });
        _animCtrl.forward();
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  /// Enregistre un brouillon et revient en arrière.
  Future<void> _saveDraft() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    // Capturer router ET messenger avant tout await — Riverpod pur, zéro dépendance InheritedWidget.
    final router    = ref.read(routerProvider);
    final messenger = ScaffoldMessenger.of(context);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { _saving = true; _error = null; });

    try {
      final api  = ref.read(apiServiceProvider);
      final user = ref.read(currentUserProvider);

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

      await api.createReport({
        'title':    _titleCtrl.text.trim(),
        'type':     user?.effectivePlan ?? 'free',
        if (_selectedTeam != null) 'team':     _selectedTeam!.id,
        if (_selectedTpl  != null) 'template': _selectedTpl!.id,
        'content':  initialContent,
      });

      if (mounted) {
        router.pop();
        messenger.showSnackBar(const SnackBar(
          content: Row(children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            SizedBox(width: 10),
            Text('Brouillon enregistré.'),
          ]),
          backgroundColor: AppColors.success,
        ));
      }
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  /// Crée un brouillon puis navigue vers l'écran d'ajout de contenu.
  Future<void> _continue() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    // ref.read(routerProvider) : accès Riverpod pur, ZÉRO dépendance InheritedWidget.
    // GoRouter.of(context) enregistrerait un dépendant sur InheritedGoRouter —
    // quand la navigation démonte l'écran, cette dépendance déclenche _dependents.isEmpty.
    final router = ref.read(routerProvider);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { _saving = true; _error = null; });

    try {
      final api  = ref.read(apiServiceProvider);
      final user = ref.read(currentUserProvider);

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

      final report = await api.createReport({
        'title':    _titleCtrl.text.trim(),
        'type':     user?.effectivePlan ?? 'free',
        if (_selectedTeam != null) 'team':     _selectedTeam!.id,
        if (_selectedTpl  != null) 'template': _selectedTpl!.id,
        'content':  initialContent,
      });

      if (mounted) router.go('/reports/${report.id}/content', extra: report.title);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  /// Ouvre le dialog de génération IA.
  void _openAiDialog() {
    final router    = ref.read(routerProvider);
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AiGenerateSheet(
        initialTitle: _titleCtrl.text.trim(),
        selectedTemplate: _selectedTpl,
        selectedTeam: _selectedTeam,
        onGenerated: (report) {
          if (mounted) {
            messenger.showSnackBar(const SnackBar(
                content: Row(children: [
                  Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 10),
                  Text('Rapport généré par l\'IA !'),
                ]),
                backgroundColor: Color(0xFF7C3AED),
              ));
              router.go('/reports/${report.id}');
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Header ───────────────────────────────────────────────────
          _CreateHeader(onBack: () => ref.read(routerProvider).pop()),

          // ── Content ──────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: AppColors.primary),
                        SizedBox(height: 16),
                        Text('Chargement…', style: TextStyle(color: AppColors.muted)),
                      ],
                    ),
                  )
                : FadeTransition(
                    opacity: _fadeAnim,
                    child: Form(
                      key: _formKey,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 20),

                            // Error banner
                            if (_error != null) ...[
                              _ErrorBanner(message: _error!),
                              const SizedBox(height: 16),
                            ],

                            // IA banner
                            _AiBanner(onTap: _openAiDialog),
                            const SizedBox(height: 16),

                            // Title
                            _FormSection(
                              icon: Icons.title_rounded,
                              title: 'Titre du rapport',
                              child: TextFormField(
                                controller: _titleCtrl,
                                autofocus: true,
                                textCapitalization: TextCapitalization.sentences,
                                decoration: const InputDecoration(
                                  hintText: 'Ex: Rapport journalier — Chantier Nord — Lot A',
                                ),
                                validator: (v) =>
                                    v == null || v.trim().isEmpty ? 'Titre requis' : null,
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Team picker
                            if (_teams.isNotEmpty) ...[
                              _FormSection(
                                icon: Icons.group_rounded,
                                title: 'Équipe (optionnel)',
                                child: DropdownButtonFormField<Team?>(
                                  value: _selectedTeam,
                                  decoration: const InputDecoration(
                                    hintText: 'Sélectionner une équipe',
                                    prefixIcon: Icon(Icons.group_outlined, size: 18),
                                  ),
                                  items: [
                                    const DropdownMenuItem(value: null, child: Text('Aucune équipe')),
                                    ..._teams.map((t) => DropdownMenuItem(
                                      value: t,
                                      child: Text(t.name),
                                    )),
                                  ],
                                  onChanged: (t) => setState(() => _selectedTeam = t),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],

                            // Template picker
                            if (_templates.isNotEmpty)
                              _TemplatePicker(
                                templates: _templates,
                                selected: _selectedTpl,
                                onSelect: (tpl) => setState(() => _selectedTpl = tpl),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),

      // ── Bottom action bar ─────────────────────────────────────────────
      bottomNavigationBar: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.fromLTRB(
          16, 14, 16, MediaQuery.of(context).padding.bottom + 14,
        ),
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
            Expanded(
              child: AppButton(
                label: 'Brouillon',
                variant: AppButtonVariant.outline,
                icon: const Icon(Icons.save_outlined),
                isLoading: _saving,
                onPressed: (_saving || _loading) ? null : _saveDraft,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _GradientContinueBtn(
                isLoading: _saving,
                onPressed: (_saving || _loading) ? null : _continue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── IA Banner ─────────────────────────────────────────────────────────────────

class _AiBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _AiBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.auto_awesome_rounded, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Générer avec l\'IA',
                    style: TextStyle(
                      color: Colors.white, fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Décrivez votre chantier, l\'IA crée le rapport',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

// ── IA Generate bottom sheet ──────────────────────────────────────────────────

class _AiGenerateSheet extends ConsumerStatefulWidget {
  final String initialTitle;
  final AppTemplate? selectedTemplate;
  final Team? selectedTeam;
  final void Function(ReportDetail) onGenerated;

  const _AiGenerateSheet({
    required this.initialTitle,
    this.selectedTemplate,
    this.selectedTeam,
    required this.onGenerated,
  });

  @override
  ConsumerState<_AiGenerateSheet> createState() => _AiGenerateSheetState();
}

class _AiGenerateSheetState extends ConsumerState<_AiGenerateSheet> {
  late final TextEditingController _titleCtrl;
  final _descCtrl = TextEditingController();
  bool _generating = false;
  String? _error;

  void _openVoiceForDesc() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => _VoiceInputSheet(
        onTranscribed: (text) {
          if (text.isNotEmpty && mounted) {
            final current = _descCtrl.text;
            _descCtrl.text = current.isEmpty ? text : '$current $text';
            _descCtrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _descCtrl.text.length),
            );
          }
        },
        onConfirm: () {
          if (mounted) Navigator.of(context).pop();
        },
        transcribeFn: (file) => ref.read(apiServiceProvider).transcribeStandalone(file),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final title = _titleCtrl.text.trim();
    final desc  = _descCtrl.text.trim();
    if (title.isEmpty) { setState(() => _error = 'Le titre est obligatoire.'); return; }
    if (desc.isEmpty)  { setState(() => _error = 'La description est obligatoire.'); return; }

    setState(() { _generating = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);
      final result = await api.aiGenerateReport(
        title:      title,
        description: desc,
        templateId: widget.selectedTemplate?.id,
        teamId:     widget.selectedTeam?.id,
      );
      if (mounted) {
        widget.onGenerated(result.report);
      }
    } catch (e) {
      if (mounted) setState(() { _generating = false; _error = e.toString(); });
    }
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
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.auto_awesome_rounded, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Générer avec l\'IA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
                Text('Décrivez le contexte du chantier', style: TextStyle(fontSize: 12, color: AppColors.muted)),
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
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error))),
              ]),
            ),
            const SizedBox(height: 12),
          ],

          // Title field
          const Text('Titre du rapport *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
          const SizedBox(height: 6),
          TextField(
            controller: _titleCtrl,
            enabled: !_generating,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Ex: Inspection fondations — Bloc A',
              prefixIcon: Icon(Icons.title_rounded, size: 18),
            ),
          ),
          const SizedBox(height: 14),

          // Description field
          Row(
            children: [
              const Expanded(
                child: Text('Contexte et informations disponibles *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
              ),
              GestureDetector(
                onTap: _generating ? null : _openVoiceForDesc,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mic_rounded, size: 14, color: Color(0xFF7C3AED)),
                      SizedBox(width: 4),
                      Text('Dicter', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF7C3AED))),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _descCtrl,
            enabled: !_generating,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Ex: Inspection de la dalle du niveau R+2, effectuée le 8 avril 2026. Quelques fissures côté nord-est, humidité présente…',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Plus vous donnez de détails, plus le rapport sera pertinent.',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),

          // Template info
          if (widget.selectedTemplate != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(children: [
                const Icon(Icons.grid_view_rounded, size: 14, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Template : ${widget.selectedTemplate!.name}',
                    style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 20),

          // Generate button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: GestureDetector(
              onTap: _generating ? null : _generate,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _generating
                        ? [AppColors.mutedLight, AppColors.muted]
                        : [const Color(0xFF7C3AED), const Color(0xFF4F46E5)],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  boxShadow: _generating ? [] : [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_generating)
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    else
                      const Icon(Icons.auto_awesome_rounded, size: 17, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      _generating ? 'Génération en cours…' : 'Générer le rapport',
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _CreateHeader extends StatelessWidget {
  final VoidCallback onBack;
  const _CreateHeader({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 20, 14),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 18),
                onPressed: onBack,
                color: AppColors.foreground,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nouveau rapport',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.foreground,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const Text(
                      'Renseignez les informations du rapport',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.description_rounded, size: 18, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Form section ──────────────────────────────────────────────────────────────

class _FormSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  const _FormSection({required this.icon, required this.title, required this.child});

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
              width: 30, height: 30,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.foreground,
              ),
            ),
          ]),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

// ── Template picker ───────────────────────────────────────────────────────────

class _TemplatePicker extends StatelessWidget {
  final List<AppTemplate> templates;
  final AppTemplate? selected;
  final void Function(AppTemplate?) onSelect;
  const _TemplatePicker({required this.templates, this.selected, required this.onSelect});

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
              width: 30, height: 30,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.grid_view_rounded, size: 16, color: Color(0xFF7C3AED)),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Modèle (optionnel)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground),
                  ),
                  Text(
                    'Pré-remplit la structure du rapport',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 14),

          // No template option
          _TemplateOption(
            icon: Icons.edit_rounded,
            name: 'Rapport libre',
            description: 'Structure personnalisée',
            isSelected: selected == null,
            onTap: () => onSelect(null),
          ),
          const SizedBox(height: 8),

          ...templates.take(8).map((tpl) {
            final isSelected = selected?.id == tpl.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _TemplateOption(
                icon: tpl.categoryIcon,
                name: tpl.name,
                description: tpl.description,
                isSelected: isSelected,
                onTap: () => onSelect(isSelected ? null : tpl),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _TemplateOption extends StatelessWidget {
  final IconData icon;
  final String name;
  final String? description;
  final bool isSelected;
  final VoidCallback onTap;
  const _TemplateOption({
    required this.icon,
    required this.name,
    this.description,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryLight : AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected ? [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.12),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ] : [],
        ),
        child: Row(children: [
          Icon(icon, size: 20, color: isSelected ? AppColors.primary : AppColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? AppColors.primary : AppColors.foreground,
                  ),
                ),
                if (description != null && description!.isNotEmpty)
                  Text(
                    description!,
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: isSelected
                ? const Icon(Icons.check_circle_rounded, size: 20, color: AppColors.primary, key: ValueKey(true))
                : const Icon(Icons.circle_outlined, size: 20, color: AppColors.border, key: ValueKey(false)),
          ),
        ]),
      ),
    );
  }
}

// ── Error banner ──────────────────────────────────────────────────────────────

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.error),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 13, color: AppColors.error))),
      ]),
    );
  }
}

// ── Voice input bottom sheet ──────────────────────────────────────────────────

/// Feuille de bas de page pour enregistrer un message vocal et le transcrire.
/// [transcribeFn] : fonction async qui prend un File audio et retourne le texte.
/// [onTranscribed] : callback appelé avec le texte transcrit.
class _VoiceInputSheet extends StatefulWidget {
  final Future<String> Function(File) transcribeFn;
  final void Function(String) onTranscribed;
  final VoidCallback onConfirm;

  const _VoiceInputSheet({
    required this.transcribeFn,
    required this.onTranscribed,
    required this.onConfirm,
  });

  @override
  State<_VoiceInputSheet> createState() => _VoiceInputSheetState();
}

class _VoiceInputSheetState extends State<_VoiceInputSheet>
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
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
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
      setState(() => _error = 'Permission microphone refusée.');
      return;
    }
    final dir  = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _elapsed = Duration.zero;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
    setState(() { _recording = true; _transcript = null; _error = null; _audioPath = path; });
  }

  Future<void> _stopAndTranscribe() async {
    _timer?.cancel();
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() { _recording = false; _processing = true; });
    try {
      final file = File(path ?? _audioPath ?? '');
      final text = await widget.transcribeFn(file);
      if (mounted) setState(() { _transcript = text; _processing = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _processing = false; });
    }
  }


  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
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
          // Title
          const Row(children: [
            Icon(Icons.mic_rounded, size: 20, color: Color(0xFF7C3AED)),
            SizedBox(width: 8),
            Text('Dicter le contexte', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.foreground)),
          ]),
          const SizedBox(height: 4),
          const Text('Parlez clairement — Fish Audio transcrit automatiquement', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 24),

          // Error
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error))),
              ]),
            ),
            const SizedBox(height: 16),
          ],

          // Recording state
          if (_recording) ...[
            ScaleTransition(
              scale: _pulseAnim,
              child: Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFF3B30).withValues(alpha: 0.15),
                ),
                child: const Icon(Icons.mic_rounded, size: 36, color: Color(0xFFFF3B30)),
              ),
            ),
            const SizedBox(height: 12),
            Text(_formatDuration(_elapsed), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 4),
            const Text('Enregistrement…', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF3B30),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _stopAndTranscribe,
                icon: const Icon(Icons.stop_rounded, size: 18),
                label: const Text('Arrêter et transcrire', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ]

          // Processing
          else if (_processing) ...[
            const CircularProgressIndicator(color: Color(0xFF7C3AED)),
            const SizedBox(height: 16),
            const Text('Transcription en cours…', style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ]

          // Transcript result
          else if (_transcript != null) ...[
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
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () { setState(() { _transcript = null; _elapsed = Duration.zero; }); _startRecording(); },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Ré-enregistrer'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    if (mounted) {
                      widget.onTranscribed(_transcript!);
                      widget.onConfirm();
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Utiliser', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]

          // Initial state
          else ...[
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
              ),
              child: const Icon(Icons.mic_none_rounded, size: 36, color: Color(0xFF7C3AED)),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _startRecording,
                icon: const Icon(Icons.mic_rounded, size: 18),
                label: const Text('Commencer l\'enregistrement', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Gradient continue button ──────────────────────────────────────────────────

class _GradientContinueBtn extends StatelessWidget {
  final bool isLoading;
  final VoidCallback? onPressed;
  const _GradientContinueBtn({required this.isLoading, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: disabled
                ? [AppColors.mutedLight, AppColors.muted]
                : [AppColors.primary, AppColors.primaryDark],
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
          boxShadow: disabled ? [] : [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              const SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            else
              const Icon(Icons.arrow_forward_rounded, size: 17, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              isLoading ? 'Création…' : 'Continuer',
              style: const TextStyle(
                color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
