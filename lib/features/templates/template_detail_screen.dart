import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/template.dart';
import '../../shared/navigation/app_router.dart';

// ─── Category helpers ─────────────────────────────────────────────────────────

const _categories = ['daily', 'safety', 'structural', 'mep', 'management', 'other'];

String _catLabel(String c) => switch (c) {
  'daily'      => 'Journalier',
  'safety'     => 'Sécurité',
  'structural' => 'Structure',
  'mep'        => 'CVC/Élec',
  'management' => 'Direction',
  _            => 'Autre',
};

IconData _catIcon(String c) => switch (c) {
  'daily'      => Icons.calendar_today_rounded,
  'safety'     => Icons.health_and_safety_rounded,
  'structural' => Icons.architecture_rounded,
  'mep'        => Icons.electrical_services_rounded,
  'management' => Icons.bar_chart_rounded,
  _            => Icons.folder_outlined,
};

Color _catColor(String c) => switch (c) {
  'daily'      => const Color(0xFF059669),
  'safety'     => const Color(0xFFDC2626),
  'structural' => const Color(0xFF92400E),
  'mep'        => const Color(0xFF7C3AED),
  'management' => const Color(0xFF0891B2),
  _            => const Color(0xFF64748B),
};

// ─── Screen ───────────────────────────────────────────────────────────────────

class TemplateDetailScreen extends ConsumerStatefulWidget {
  final AppTemplate template;

  const TemplateDetailScreen({super.key, required this.template});

  @override
  ConsumerState<TemplateDetailScreen> createState() => _TemplateDetailScreenState();
}

class _TemplateDetailScreenState extends ConsumerState<TemplateDetailScreen> {
  late AppTemplate _template;
  bool _deleting = false;
  bool _loadingFull = false;

  @override
  void initState() {
    super.initState();
    _template = widget.template;
    // La liste ne renvoie pas le champ sections (seulement sections_count).
    // Si on a un compte > 0 mais pas de données sections, on charge le détail complet.
    if (_template.sectionsCount > 0 && _template.sections.isEmpty) {
      _fetchFull();
    }
  }

  Future<void> _fetchFull() async {
    setState(() => _loadingFull = true);
    try {
      final full = await ref.read(apiServiceProvider).getTemplate(_template.id);
      if (mounted) setState(() { _template = full; _loadingFull = false; });
    } catch (_) {
      if (mounted) setState(() => _loadingFull = false);
    }
  }

  Future<void> _delete() async {
    // Capturer avant tout await — Riverpod pur, zéro dépendance InheritedWidget.
    final router    = ref.read(routerProvider);
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer le modèle'),
        content: Text('Voulez-vous supprimer "${_template.name}" ? Cette action est irréversible.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref.read(apiServiceProvider).deleteTemplate(_template.id);
      if (mounted) {
        router.pop(true); // true = liste doit se recharger
        messenger.showSnackBar(SnackBar(
          content: const Row(children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
            SizedBox(width: 8),
            Text('Modèle supprimé.'),
          ]),
          backgroundColor: AppColors.success,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _deleting = false);
        messenger.showSnackBar(SnackBar(
          content: Text('Erreur : $e'),
          backgroundColor: AppColors.error,
        ));
      }
    }
  }

  void _openEdit() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditTemplateSheet(
        template: _template,
        onSaved: (updated) {
          setState(() => _template = updated);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user      = ref.watch(currentUserProvider);
    final isSuperAdmin = user?.isSuperAdmin == true;
    final color     = _catColor(_template.category);
    final catIcon   = _catIcon(_template.category);

    final sections = _template.sections
        .cast<Map<String, dynamic>>();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Header ───────────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color, color.withValues(alpha: 0.7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 16, 20),
                child: Row(children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_rounded, size: 18, color: Colors.white),
                    onPressed: () => ref.read(routerProvider).pop(false),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _template.name,
                          style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800,
                            color: Colors.white, letterSpacing: -0.3,
                          ),
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(children: [
                          Icon(catIcon, size: 16, color: Colors.white.withValues(alpha: 0.9)),
                          const SizedBox(width: 6),
                          Text(
                            _catLabel(_template.category),
                            style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.85)),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(AppRadius.full),
                            ),
                            child: Text(
                              _template.planLabel,
                              style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  if (isSuperAdmin) ...[
                    if (_deleting)
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    else ...[
                      IconButton(
                        icon: const Icon(Icons.edit_rounded, color: Colors.white, size: 20),
                        onPressed: _openEdit,
                        tooltip: 'Modifier',
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 20),
                        onPressed: _delete,
                        tooltip: 'Supprimer',
                      ),
                    ],
                  ],
                ]),
              ),
            ),
          ),

          // ── Content ──────────────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Info cards
                  Row(children: [
                    Expanded(child: _InfoChip(
                      icon: Icons.layers_outlined,
                      label: '${_template.sectionsCount} section${_template.sectionsCount > 1 ? 's' : ''}',
                      color: AppColors.primary,
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: _InfoChip(
                      icon: Icons.trending_up_rounded,
                      label: '${_template.usageCount} utilisation${_template.usageCount > 1 ? 's' : ''}',
                      color: const Color(0xFF059669),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: _InfoChip(
                      icon: _template.isActive ? Icons.check_circle_rounded : Icons.cancel_rounded,
                      label: _template.isActive ? 'Actif' : 'Inactif',
                      color: _template.isActive ? const Color(0xFF059669) : AppColors.error,
                    )),
                  ]),
                  const SizedBox(height: 16),

                  // Description
                  if (_template.description != null && _template.description!.isNotEmpty) ...[
                    _SectionCard(
                      title: 'Description',
                      icon: Icons.info_outline_rounded,
                      child: Text(
                        _template.description!,
                        style: const TextStyle(fontSize: 13, color: AppColors.foreground, height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Sections
                  _SectionCard(
                    title: 'Structure du modèle',
                    icon: Icons.grid_view_rounded,
                    child: _loadingFull
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)),
                          )
                        : sections.isEmpty
                            ? const Text('Aucune section définie.', style: TextStyle(color: AppColors.muted, fontSize: 13))
                            : Column(
                                children: sections.asMap().entries.map((e) {
                                  final idx = e.key;
                                  final sec = e.value;
                                  final fields = (sec['fields'] as List<dynamic>? ?? [])
                                      .cast<Map<String, dynamic>>();
                                  return _SectionTile(
                                    index: idx + 1,
                                    title: sec['title'] as String? ?? 'Section ${idx + 1}',
                                    fields: fields,
                                    isLast: idx == sections.length - 1,
                                  );
                                }).toList(),
                              ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Widgets ────────────────────────────────────────────────────────────────────

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _InfoChip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
            maxLines: 1, overflow: TextOverflow.ellipsis,
          ),
        ),
      ]),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _SectionCard({required this.title, required this.icon, required this.child});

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
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 16, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground)),
          ]),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _SectionTile extends StatefulWidget {
  final int index;
  final String title;
  final List<Map<String, dynamic>> fields;
  final bool isLast;
  const _SectionTile({required this.index, required this.title, required this.fields, required this.isLast});

  @override
  State<_SectionTile> createState() => _SectionTileState();
}

class _SectionTileState extends State<_SectionTile> {
  bool _expanded = false;

  IconData _fieldTypeIcon(String type) => switch (type) {
    'textarea'  => Icons.notes_rounded,
    'number'    => Icons.tag_rounded,
    'date'      => Icons.calendar_today_rounded,
    'select'    => Icons.unfold_more_rounded,
    'radio'     => Icons.radio_button_checked_rounded,
    'checklist' => Icons.checklist_rounded,
    _           => Icons.text_fields_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(children: [
              Container(
                width: 24, height: 24,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text('${widget.index}',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.foreground)),
              ),
              Text(
                '${widget.fields.length} champ${widget.fields.length > 1 ? 's' : ''}',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _expanded ? 0.25 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.mutedLight),
              ),
            ]),
          ),
        ),
        if (_expanded)
          Container(
            margin: const EdgeInsets.only(top: 6, left: 8, right: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: widget.fields.map((f) {
                final type  = f['type'] as String? ?? 'text';
                final label = f['label'] as String? ?? '—';
                final req   = f['required'] as bool? ?? false;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Icon(_fieldTypeIcon(type), size: 14, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(fontSize: 12, color: AppColors.foreground),
                      ),
                    ),
                    if (req)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.errorLight,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: const Text('requis',
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.error)),
                      ),
                  ]),
                );
              }).toList(),
            ),
          ),
        if (!widget.isLast) const SizedBox(height: 8),
      ],
    );
  }
}

// ── Edit template sheet ───────────────────────────────────────────────────────

class _EditTemplateSheet extends ConsumerStatefulWidget {
  final AppTemplate template;
  final void Function(AppTemplate) onSaved;

  const _EditTemplateSheet({required this.template, required this.onSaved});

  @override
  ConsumerState<_EditTemplateSheet> createState() => _EditTemplateSheetState();
}

class _EditTemplateSheetState extends ConsumerState<_EditTemplateSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late String  _category;
  late String  _plan;
  late bool    _isActive;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.template.name);
    _descCtrl = TextEditingController(text: widget.template.description ?? '');
    _category = widget.template.category;
    _plan     = widget.template.plan;
    _isActive = widget.template.isActive;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Le nom est obligatoire.');
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() { _saving = true; _error = null; });
    try {
      final updated = await ref.read(apiServiceProvider).updateTemplate(
        widget.template.id,
        {
          'name':        _nameCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'category':    _category,
          'plan':        _plan,
          'is_active':   _isActive,
        },
      );
      if (mounted) {
        widget.onSaved(updated);
        navigator.pop();
        messenger.showSnackBar(SnackBar(
          content: const Row(children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
            SizedBox(width: 8),
            Text('Modèle mis à jour !'),
          ]),
          backgroundColor: AppColors.success,
        ));
      }
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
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
      child: SingleChildScrollView(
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

            // Title
            Row(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.edit_rounded, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Modifier le modèle', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
                  Text('Super Admin', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ]),
            const SizedBox(height: 20),

            // Error
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.errorLight,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error)),
              ),
              const SizedBox(height: 12),
            ],

            // Name
            const Text('Nom *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            TextField(
              controller: _nameCtrl,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Nom du modèle'),
            ),
            const SizedBox(height: 14),

            // Category
            const Text('Catégorie', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _category,
              decoration: const InputDecoration(),
              items: _categories.map((c) => DropdownMenuItem(
                value: c,
                child: Row(children: [
                  Icon(_catIcon(c), size: 16, color: _catColor(c)),
                  const SizedBox(width: 8),
                  Text(_catLabel(c), style: const TextStyle(fontSize: 13)),
                ]),
              )).toList(),
              onChanged: _saving ? null : (v) => setState(() => _category = v ?? 'other'),
            ),
            const SizedBox(height: 14),

            // Plan
            const Text('Plan minimum', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _plan,
              decoration: const InputDecoration(),
              items: const [
                DropdownMenuItem(value: 'free',       child: Text('Gratuit')),
                DropdownMenuItem(value: 'standard',   child: Text('Standard')),
                DropdownMenuItem(value: 'premium',    child: Text('Premium')),
                DropdownMenuItem(value: 'enterprise', child: Text('Entreprise')),
              ],
              onChanged: _saving ? null : (v) => setState(() => _plan = v ?? 'free'),
            ),
            const SizedBox(height: 14),

            // Description
            const Text('Description', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            TextField(
              controller: _descCtrl,
              enabled: !_saving,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Description du modèle…'),
            ),
            const SizedBox(height: 14),

            // Active toggle
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(children: [
                const Icon(Icons.toggle_on_rounded, size: 20, color: AppColors.primary),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Modèle actif', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.foreground)),
                ),
                Switch(
                  value: _isActive,
                  onChanged: _saving ? null : (v) => setState(() => _isActive = v),
                  activeColor: AppColors.primary,
                ),
              ]),
            ),
            const SizedBox(height: 20),

            // Save button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                ),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Enregistrer les modifications', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
