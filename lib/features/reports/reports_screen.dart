import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/report.dart';
import '../../shared/navigation/app_router.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/report_card_widget.dart';
import '../../shared/widgets/skeleton_loader.dart';

// ─── Helpers ──────────────────────────────────────────────────────────────────

const _statuses = ['all', 'draft', 'submitted', 'approved', 'archived'];

String _statusLabel(String s) => switch (s) {
  'draft'     => 'Brouillons',
  'submitted' => 'Soumis',
  'approved'  => 'Approuvés',
  'archived'  => 'Archivés',
  _           => 'Tous',
};

IconData _statusIcon(String s) => switch (s) {
  'draft'     => Icons.edit_note_rounded,
  'submitted' => Icons.send_rounded,
  'approved'  => Icons.check_circle_outline_rounded,
  'archived'  => Icons.inventory_2_outlined,
  _           => Icons.list_rounded,
};

/// Utilise les mêmes couleurs que ReportCardWidget pour cohérence avec les statuts réels
Color _statusAccent(String s) {
  final (_, textColor) = AppColors.statusColors(s);
  return textColor;
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  String _activeStatus       = 'all';
  List<ReportListItem> _reports = [];
  bool _loading     = true;
  bool _loadingMore = false;
  String? _error;
  int _page       = 1;
  int _total      = 0;
  int _generation = 0; // incremented on every fresh load to discard stale responses
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _scrollCtrl.addListener(_onScroll);
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) _loadFresh();
    });
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  /// Charge la première page. Incrémente _generation pour invalider toute
  /// réponse en vol issue d'une requête précédente (filtre, recherche…).
  Future<void> _load() async {
    final gen = ++_generation;
    setState(() {
      _loading  = true;
      _error    = null;
      _page     = 1;
      _total    = 0;   // réinitialise le compteur immédiatement
      _reports  = [];  // vide la liste pour ne pas afficher de données périmées
    });
    try {
      final result = await ref.read(apiServiceProvider).getReports(
        status: _activeStatus,
        search: _searchCtrl.text.trim(),
        page:   1,
      );
      // Ignorer si un chargement plus récent a déjà démarré
      if (!mounted || gen != _generation) return;
      setState(() {
        _reports = result.results;
        _total   = result.count;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  // _load réinitialise déjà _page = 1 ; _loadFresh est un alias pour la clarté
  Future<void> _loadFresh() => _load();

  Future<void> _loadMore() async {
    if (_loadingMore || _reports.length >= _total) return;
    final gen = _generation; // capture avant l'await
    setState(() => _loadingMore = true);
    try {
      final result = await ref.read(apiServiceProvider).getReports(
        status: _activeStatus,
        search: _searchCtrl.text.trim(),
        page:   _page + 1,
      );
      // Ignorer si le filtre a changé pendant le chargement
      if (!mounted || gen != _generation) {
        if (mounted) setState(() => _loadingMore = false);
        return;
      }
      setState(() {
        _reports.addAll(result.results);
        _page++;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setStatus(String s) {
    if (s == _activeStatus) return;
    setState(() => _activeStatus = s);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Header ───────────────────────────────────────────────────
          _Header(
            total:     _total,
            isLoading: _loading,
            canCreate: user != null && user.isSuperAdmin != true,
          ),

          // ── Search bar ───────────────────────────────────────────────
          _SearchBar(
            ctrl:    _searchCtrl,
            onClear: () { _searchCtrl.clear(); _loadFresh(); },
          ),

          // ── Status filters ───────────────────────────────────────────
          _StatusFilters(
            active:   _activeStatus,
            onSelect: _setStatus,
          ),

          // ── List ─────────────────────────────────────────────────────
          Expanded(child: _buildContent(context, user)),
        ],
      ),

      floatingActionButton: user != null && user.isSuperAdmin != true
          ? _CreateFab(
              onField:   () async { await ref.read(routerProvider).push('/reports/field');   if (mounted) _loadFresh(); },
              onClassic: () async { await ref.read(routerProvider).push('/reports/create');  if (mounted) _loadFresh(); },
            )
          : null,
    );
  }

  Widget _buildContent(BuildContext context, dynamic user) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: ReportListSkeleton(),
      );
    }
    if (_error != null) {
      return ErrorState(message: _error!, onRetry: _load);
    }
    if (_reports.isEmpty) {
      final isSuperAdmin = user?.isSuperAdmin == true;
      final inFilter     = _activeStatus != 'all';
      final filterName   = _statusLabel(_activeStatus).toLowerCase();

      final subtitle = _searchCtrl.text.isNotEmpty
          ? 'Aucun résultat pour "${_searchCtrl.text}"'
          : inFilter
              ? 'Aucun rapport "$filterName" pour le moment'
              : isSuperAdmin
                  ? 'Aucun rapport à afficher'
                  : 'Créez votre premier rapport en appuyant sur +';

      return EmptyState(
        icon:        Icons.description_outlined,
        title:       inFilter ? 'Aucun rapport $filterName' : 'Aucun rapport',
        subtitle:    subtitle,
        actionLabel: isSuperAdmin ? null : 'Créer un rapport',
        onAction:    isSuperAdmin ? null : () async {
          await ref.read(routerProvider).push('/reports/create');
          if (mounted) _loadFresh();
        },
      );
    }
    return RefreshIndicator(
      color:     AppColors.primary,
      onRefresh: _loadFresh,
      child: ListView.builder(
        controller: _scrollCtrl,
        padding:    const EdgeInsets.fromLTRB(16, 14, 16, 100),
        itemCount:  _reports.length + (_loadingMore ? 1 : 0),
        itemBuilder: (_, i) {
          if (i == _reports.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: SizedBox(
                  width: 24, height: 24,
                  child: CircularProgressIndicator(
                    color: AppColors.primary, strokeWidth: 2.5,
                  ),
                ),
              ),
            );
          }
          final r = _reports[i];
          // Tous les brouillons peuvent être repris (avec ou sans photos)
          // sauf le super admin qui est en lecture seule
          final isDraft   = r.status == 'draft';
          final canEdit   = user?.isSuperAdmin != true;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ReportCardWidget(
                report: r,
                onTap:  () => ref.read(routerProvider).push('/reports/${r.id}'),
              ),
              if (isDraft && canEdit)
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 12, top: -4),
                  child: GestureDetector(
                    onTap: () async {
                      await ref.read(routerProvider).push('/reports/${r.id}/content', extra: r.title);
                      if (mounted) _loadFresh();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.add_photo_alternate_outlined, size: 12, color: Color(0xFF6366F1)),
                        const SizedBox(width: 5),
                        Text(
                          r.imagesCount > 0
                              ? 'Reprendre la collecte · ${r.imagesCount} photo${r.imagesCount > 1 ? 's' : ''}'
                              : 'Ajouter des photos',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF6366F1)),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward_rounded, size: 11, color: Color(0xFF6366F1)),
                      ]),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ─── Widgets internes ─────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final int total;
  final bool isLoading;
  final bool canCreate;

  const _Header({required this.total, required this.isLoading, this.canCreate = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Rapports',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.foreground,
                      letterSpacing: -0.5,
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: !isLoading && total > 0
                        ? Text(
                            '$total rapport${total > 1 ? 's' : ''}',
                            key: ValueKey(total),
                            style: const TextStyle(fontSize: 13, color: AppColors.muted),
                          )
                        : const SizedBox(height: 18, key: ValueKey('empty')),
                  ),
                ],
              ),
              const Spacer(),
              // Le bouton "Nouveau" dans le header n'est plus nécessaire
              // car le FAB expandable gère les deux modes de création
            ],
          ),
        ),
      ),
    );
  }
}

// ─── FAB de création ──────────────────────────────────────────────────────────

class _CreateFab extends StatefulWidget {
  final Future<void> Function() onField;
  final Future<void> Function() onClassic;
  const _CreateFab({required this.onField, required this.onClassic});

  @override
  State<_CreateFab> createState() => _CreateFabState();
}

class _CreateFabState extends State<_CreateFab> with SingleTickerProviderStateMixin {
  bool _open = false;
  late AnimationController _ctrl;
  late Animation<double> _fadeAnim, _scaleAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
    _fadeAnim  = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _scaleAnim = Tween<double>(begin: 0.7, end: 1.0)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _ctrl.forward() : _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // ── Options (visibles quand ouvert) ──────────────────────────
        FadeTransition(
          opacity: _fadeAnim,
          child: ScaleTransition(
            scale: _scaleAnim,
            alignment: Alignment.bottomRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _FabOption(
                  icon: Icons.add_a_photo_rounded,
                  label: 'Collecte terrain',
                  subtitle: 'Photos + notes + IA',
                  color: const Color(0xFF7C3AED),
                  onTap: () { _toggle(); widget.onField(); },
                ),
                const SizedBox(height: 10),
                _FabOption(
                  icon: Icons.description_rounded,
                  label: 'Rapport classique',
                  subtitle: 'Formulaire standard',
                  color: AppColors.primary,
                  onTap: () { _toggle(); widget.onClassic(); },
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),

        // ── FAB principal ─────────────────────────────────────────────
        GestureDetector(
          onTap: _toggle,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 58, height: 58,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _open
                    ? [AppColors.muted, AppColors.mutedLight]
                    : [AppColors.primary, AppColors.primaryDark],
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: (_open ? AppColors.muted : AppColors.primary).withValues(alpha: 0.4),
                  blurRadius: 16, offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: AnimatedRotation(
                turns: _open ? 0.125 : 0,
                duration: const Duration(milliseconds: 220),
                child: Icon(
                  _open ? Icons.close_rounded : Icons.add_rounded,
                  size: 28, color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FabOption extends StatelessWidget {
  final IconData icon;
  final String label, subtitle;
  final Color color;
  final VoidCallback onTap;
  const _FabOption({required this.icon, required this.label, required this.subtitle, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
            Text(subtitle, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
          ]),
          const SizedBox(width: 10),
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final TextEditingController ctrl;
  final VoidCallback onClear;

  const _SearchBar({required this.ctrl, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Container(
      color:   AppColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child:   TextField(
        controller: ctrl,
        decoration: InputDecoration(
          hintText:   'Rechercher un rapport…',
          fillColor:  AppColors.background,
          prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.muted),
          suffixIcon: ctrl.text.isNotEmpty
              ? IconButton(
                  icon:      const Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                  onPressed: onClear,
                )
              : null,
        ),
      ),
    );
  }
}

class _StatusFilters extends StatelessWidget {
  final String active;
  final void Function(String) onSelect;

  const _StatusFilters({required this.active, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: _statuses.map((s) {
                final isActive = s == active;
                final accent   = _statusAccent(s);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FilterChip(
                    label:    _statusLabel(s),
                    icon:     _statusIcon(s),
                    accent:   accent,
                    isActive: isActive,
                    onTap:    () => onSelect(s),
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

class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accent;
  final bool isActive;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.icon,
    required this.accent,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve:    Curves.easeInOut,
        padding:  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color:        isActive ? accent : accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.full),
          border:       Border.all(
            color: isActive ? accent : accent.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: isActive ? Colors.white : accent),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize:   12,
                fontWeight: FontWeight.w700,
                color:      isActive ? Colors.white : accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
