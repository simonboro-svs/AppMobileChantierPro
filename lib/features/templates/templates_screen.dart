import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/template.dart';
import '../../shared/widgets/app_badge.dart';
import '../../shared/widgets/empty_state.dart';

// ─── Category helpers ─────────────────────────────────────────────────────────

const _categories = ['all', 'daily', 'safety', 'structural', 'mep', 'management', 'other'];

String _catLabel(String c) => switch (c) {
  'daily'      => 'Journalier',
  'safety'     => 'Sécurité',
  'structural' => 'Structure',
  'mep'        => 'CVC/Élec',
  'management' => 'Direction',
  'other'      => 'Autre',
  _            => 'Tous',
};

IconData _catIcon(String c) => switch (c) {
  'daily'      => Icons.calendar_today_rounded,
  'safety'     => Icons.health_and_safety_rounded,
  'structural' => Icons.architecture_rounded,
  'mep'        => Icons.electrical_services_rounded,
  'management' => Icons.bar_chart_rounded,
  'other'      => Icons.folder_outlined,
  _            => Icons.grid_view_rounded,
};

Color _catColor(String c) => switch (c) {
  'daily'      => const Color(0xFF059669),
  'safety'     => const Color(0xFFDC2626),
  'structural' => const Color(0xFF92400E),
  'mep'        => const Color(0xFF7C3AED),
  'management' => const Color(0xFF0891B2),
  'other'      => const Color(0xFF64748B),
  _            => AppColors.primary,
};

// ─── Screen ───────────────────────────────────────────────────────────────────

class TemplatesScreen extends ConsumerStatefulWidget {
  const TemplatesScreen({super.key});

  @override
  ConsumerState<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends ConsumerState<TemplatesScreen> {
  List<AppTemplate> _templates   = [];
  String _activeCategory         = 'all';
  bool   _loading                = true;
  String? _error;
  final   _searchCtrl            = TextEditingController();
  Timer?  _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearch() {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await ref.read(apiServiceProvider).getTemplates(
        category: _activeCategory,
        search:   _searchCtrl.text.trim(),
      );
      if (mounted) setState(() { _templates = result; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _setCategory(String c) {
    if (c == _activeCategory) return;
    setState(() => _activeCategory = c);
    _load();
  }

  void _openCreateSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateTemplateSheet(onCreated: _load),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canCreate = user?.isSuperAdmin == true || user?.isOrgOwner == true;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Header ───────────────────────────────────────────────────
          _Header(
            count: _templates.length,
            isLoading: _loading,
            canCreate: canCreate,
            onCreateTap: _openCreateSheet,
          ),

          // ── Search ───────────────────────────────────────────────────
          Container(
            color:   AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText:   'Rechercher un modèle…',
                fillColor:  AppColors.background,
                prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.muted),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon:      const Icon(Icons.close_rounded, size: 16, color: AppColors.muted),
                        onPressed: () { _searchCtrl.clear(); _load(); },
                      )
                    : null,
              ),
            ),
          ),

          // ── Category filters ─────────────────────────────────────────
          _CategoryFilters(active: _activeCategory, onSelect: _setCategory),

          // ── Content ──────────────────────────────────────────────────
          Expanded(child: _buildContent()),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) return const _ListSkeleton();
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);
    if (_templates.isEmpty) {
      return EmptyState(
        icon:     Icons.grid_view_outlined,
        title:    'Aucun modèle',
        subtitle: _searchCtrl.text.isNotEmpty
            ? 'Aucun résultat pour "${_searchCtrl.text}"'
            : 'Aucun modèle dans cette catégorie.',
      );
    }
    return RefreshIndicator(
      color:     AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount:   _templates.length,
        itemBuilder: (_, i) => _TemplateListTile(
          template:  _templates[i],
          onTap: () async {
            final result = await context.push<bool>('/templates/${_templates[i].id}', extra: _templates[i]);
            if (result == true && mounted) _load();
          },
        ),
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final int count;
  final bool isLoading;
  final bool canCreate;
  final VoidCallback? onCreateTap;
  const _Header({
    required this.count,
    required this.isLoading,
    this.canCreate = false,
    this.onCreateTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Modèles',
                    style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800,
                      color: AppColors.foreground, letterSpacing: -0.4,
                    ),
                  ),
                  if (!isLoading && count > 0)
                    Text(
                      '$count modèle${count > 1 ? 's' : ''}',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                ],
              ),
              const Spacer(),
              if (canCreate) ...[
                GestureDetector(
                  onTap: onCreateTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 16, color: Colors.white),
                        SizedBox(width: 5),
                        Text(
                          'Nouveau',
                          style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.grid_view_rounded, size: 18, color: AppColors.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Category filters ─────────────────────────────────────────────────────────

class _CategoryFilters extends StatelessWidget {
  final String active;
  final void Function(String) onSelect;
  const _CategoryFilters({required this.active, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: _categories.map((c) {
                final isActive = c == active;
                final color    = _catColor(c);
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () => onSelect(c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color:        isActive ? color : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(AppRadius.full),
                        border:       Border.all(color: isActive ? color : AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_catIcon(c), size: 12, color: isActive ? Colors.white : color),
                          const SizedBox(width: 5),
                          Text(
                            _catLabel(c),
                            style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700,
                              color: isActive ? Colors.white : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

// ─── Template list tile ───────────────────────────────────────────────────────

class _TemplateListTile extends StatelessWidget {
  final AppTemplate template;
  final VoidCallback? onTap;
  const _TemplateListTile({required this.template, this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = _catColor(template.category);
    final catIcon = _catIcon(template.category);

    return GestureDetector(
      onTap: onTap,
      child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Color accent bar ──────────────────────────────────────
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppRadius.lg)),
              ),
            ),

            // ── Category icon ─────────────────────────────────────────
            Container(
              width: 48,
              alignment: Alignment.center,
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(catIcon, size: 18, color: color),
              ),
            ),

            // ── Info ──────────────────────────────────────────────────
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      template.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground,
                      ),
                    ),
                    if (template.description != null && template.description!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        template.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Row(children: [
                      AppBadge.plan(template.plan),
                      const SizedBox(width: 8),
                      Container(
                        width: 3, height: 3,
                        decoration: const BoxDecoration(color: AppColors.border, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.layers_outlined, size: 11, color: AppColors.mutedLight),
                      const SizedBox(width: 3),
                      Text(
                        '${template.sectionsCount} section${template.sectionsCount > 1 ? 's' : ''}',
                        style: const TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.trending_up_rounded, size: 11, color: AppColors.mutedLight),
                      const SizedBox(width: 3),
                      Text(
                        '${template.usageCount}',
                        style: const TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                    ]),
                  ],
                ),
              ),
            ),

            // ── Chevron ───────────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.mutedLight),
              ),
            ),
          ],
        ),
      ),
    ));
  }
}

// ─── Create template sheet ────────────────────────────────────────────────────

class _CreateTemplateSheet extends ConsumerStatefulWidget {
  final VoidCallback onCreated;
  const _CreateTemplateSheet({required this.onCreated});

  @override
  ConsumerState<_CreateTemplateSheet> createState() => _CreateTemplateSheetState();
}

class _CreateTemplateSheetState extends ConsumerState<_CreateTemplateSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _category    = 'other';
  bool   _generating  = false;
  bool   _saving      = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateWithAi() async {
    final name = _nameCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    if (name.isEmpty) { setState(() => _error = 'Le nom est obligatoire.'); return; }
    if (desc.isEmpty) { setState(() => _error = 'La description est obligatoire.'); return; }

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() { _generating = true; _error = null; });
    try {
      final api    = ref.read(apiServiceProvider);
      // Générer via IA puis sauvegarder (save=true, super_admin uniquement)
      await api.aiGenerateTemplate(name: name, description: desc, category: _category);
      // L'IA génère la structure — on recharge la liste
      if (mounted) {
        navigator.pop();
        widget.onCreated();
        messenger.showSnackBar(const SnackBar(
          content: Row(children: [
            Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 16),
            SizedBox(width: 8),
            Text('Modèle généré par l\'IA !'),
          ]),
          backgroundColor: Color(0xFF7C3AED),
        ));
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
                child: const Icon(Icons.grid_view_rounded, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nouveau modèle', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground)),
                  Text('Généré par l\'IA depuis votre description', style: TextStyle(fontSize: 12, color: AppColors.muted)),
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
            const Text('Nom du modèle *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            TextField(
              controller: _nameCtrl,
              enabled: !_generating,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Ex: Rapport journalier gros œuvre'),
            ),
            const SizedBox(height: 14),

            // Category
            const Text('Catégorie', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _category,
              decoration: const InputDecoration(),
              items: _categories.where((c) => c != 'all').map((c) =>
                DropdownMenuItem(value: c, child: Row(children: [
                  Icon(_catIcon(c), size: 14, color: AppColors.muted),
                  const SizedBox(width: 8),
                  Text(_catLabel(c), style: const TextStyle(fontSize: 13)),
                ]))
              ).toList(),
              onChanged: _generating ? null : (v) => setState(() => _category = v ?? 'other'),
            ),
            const SizedBox(height: 14),

            // Description
            const Text('Description détaillée *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 6),
            TextField(
              controller: _descCtrl,
              enabled: !_generating,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Ex: Modèle pour les rapports journaliers de chantier de gros œuvre incluant les effectifs, l\'avancement des travaux, les incidents…',
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'L\'IA générera automatiquement les sections et champs adaptés.',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(height: 20),

            // Generate button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: GestureDetector(
                onTap: _generating ? null : _generateWithAi,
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
                        color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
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
                        _generating ? 'Génération en cours…' : 'Générer avec l\'IA',
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Skeleton ─────────────────────────────────────────────────────────────────

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      itemCount: 7,
      itemBuilder: (_, i) => _SkeletonTile(delay: i * 60),
    );
  }
}

class _SkeletonTile extends StatefulWidget {
  final int delay;
  const _SkeletonTile({required this.delay});
  @override
  State<_SkeletonTile> createState() => _SkeletonTileState();
}

class _SkeletonTileState extends State<_SkeletonTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        height: 66,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Color.lerp(AppColors.border, AppColors.surfaceVariant, _anim.value),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
    );
  }
}
