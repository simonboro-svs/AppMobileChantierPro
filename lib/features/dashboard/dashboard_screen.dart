import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/report.dart';
import '../../shared/widgets/app_badge.dart';
import '../../shared/widgets/skeleton_loader.dart';
import '../../shared/widgets/report_card_widget.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _analytics;
  bool _loading = true;
  String? _error;
  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _load();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final api    = ref.read(apiServiceProvider);
      final user   = ref.read(currentUserProvider);
      final result = user?.isSuperAdmin == true
          ? await api.getSuperAdminAnalytics()
          : await api.getDashboardStats();
      if (mounted) {
        setState(() { _analytics = result; _loading = false; });
        _animCtrl.forward(from: 0);
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Map<String, dynamic> get _kpis =>
      (_analytics?['kpis'] as Map<String, dynamic>?) ?? {};

  List<ReportListItem> get _recentReports {
    final raw = _analytics?['recent_reports'] as List<dynamic>? ?? [];
    return raw.map((e) => ReportListItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  List<Map<String, dynamic>> get _reportsOverTime {
    final raw = _analytics?['reports_over_time'] as List<dynamic>? ?? [];
    return raw.map((e) => e as Map<String, dynamic>).toList();
  }

  // Super admin data
  List<Map<String, dynamic>> get _platformGrowth {
    final raw = _analytics?['platform_growth'] as List<dynamic>? ?? [];
    return raw.map((e) => e as Map<String, dynamic>).toList();
  }

  List<Map<String, dynamic>> get _topOrgs {
    final raw = _analytics?['top_organizations'] as List<dynamic>? ?? [];
    return raw.map((e) => e as Map<String, dynamic>).toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: Colors.white,
        backgroundColor: AppColors.primary,
        displacement: 60,
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            // ── Gradient header ──────────────────────────────────────────
            SliverToBoxAdapter(
              child: _GradientHeader(user: user),
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_loading) ...[
                    const SizedBox(height: 20),
                    _LoadingGrid(),
                  ] else if (_error != null) ...[
                    const SizedBox(height: 20),
                    _ErrorCard(message: _error!, onRetry: _load),
                  ] else ...[
                    const SizedBox(height: 20),

                    // KPI Grid
                    FadeTransition(
                      opacity: _fadeAnim,
                      child: user?.isSuperAdmin == true
                          ? _SuperAdminKpiGrid(kpis: _kpis)
                          : _KpiGrid(kpis: _kpis),
                    ),
                    const SizedBox(height: 20),

                    // Quick Actions
                    FadeTransition(
                      opacity: _fadeAnim,
                      child: _QuickActions(user: user, context: context),
                    ),
                    const SizedBox(height: 20),

                    if (user?.isSuperAdmin == true) ...[
                      // Super admin : graphique de croissance plateforme
                      if (_platformGrowth.isNotEmpty) ...[
                        FadeTransition(
                          opacity: _fadeAnim,
                          child: _PlatformGrowthChart(data: _platformGrowth),
                        ),
                        const SizedBox(height: 20),
                      ],
                      // Top organisations
                      if (_topOrgs.isNotEmpty) ...[
                        FadeTransition(
                          opacity: _fadeAnim,
                          child: _TopOrgsCard(orgs: _topOrgs),
                        ),
                      ],
                    ] else ...[
                      // Regular user : chart rapports + recent reports
                      if (_reportsOverTime.isNotEmpty) ...[
                        FadeTransition(
                          opacity: _fadeAnim,
                          child: _ReportsBarChart(data: _reportsOverTime),
                        ),
                        const SizedBox(height: 20),
                      ],

                      _SectionRow(
                        title: 'Rapports récents',
                        onSeeAll: () => context.go('/reports'),
                      ),
                      const SizedBox(height: 12),

                      if (_recentReports.isEmpty)
                        _EmptyReportsCard(onTap: () => context.push('/reports/create'))
                      else
                        ..._recentReports.map((r) => ReportCardWidget(
                          report: r,
                          onTap: () => context.push('/reports/${r.id}'),
                        )),
                    ],
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Gradient Header ─────────────────────────────────────────────────────────

class _GradientHeader extends StatelessWidget {
  final dynamic user;
  const _GradientHeader({this.user});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Bonjour';
    if (h < 18) return 'Bon après-midi';
    return 'Bonsoir';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E40AF), Color(0xFF2563EB), Color(0xFF3B82F6)],
        ),
      ),
      child: Stack(
        children: [
          // Decorative circle
          Positioned(
            top: -30,
            right: -30,
            child: Container(
              width: 160, height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            bottom: 10,
            left: -40,
            child: Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),

          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Row(
                children: [
                  // Avatar
                  Container(
                    width: 50, height: 50,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      user?.initials ?? '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_greeting()}${user != null ? ', ${user.name.split(' ').first}' : ''} 👋',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (user != null) AppBadge.role(user!.role),
                      ],
                    ),
                  ),

                  // Notification icon
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.notifications_outlined, color: Colors.white, size: 20),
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

// ── KPI Grid ─────────────────────────────────────────────────────────────────

class _KpiGrid extends StatelessWidget {
  final Map<String, dynamic> kpis;
  const _KpiGrid({required this.kpis});

  @override
  Widget build(BuildContext context) {
    final items = [
      _KpiItem('Total', '${kpis['total_reports'] ?? 0}',
          Icons.description_rounded,
          const Color(0xFF2563EB), const Color(0xFF93C5FD), const Color(0xFFEFF6FF)),
      _KpiItem('Ce mois', '${kpis['reports_this_month'] ?? 0}',
          Icons.calendar_month_rounded,
          const Color(0xFF7C3AED), const Color(0xFFC4B5FD), const Color(0xFFF5F3FF)),
      _KpiItem('Équipes', '${kpis['active_teams'] ?? 0}',
          Icons.groups_rounded,
          const Color(0xFF059669), const Color(0xFF6EE7B7), const Color(0xFFF0FDF4)),
      _KpiItem('Membres', '${kpis['active_members'] ?? 0}',
          Icons.people_rounded,
          const Color(0xFFD97706), const Color(0xFFFCD34D), const Color(0xFFFFFBEB)),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 2.0,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => _KpiCard(item: items[i]),
    );
  }
}

class _KpiItem {
  final String label, value;
  final IconData icon;
  final Color accent, iconBg, cardBg;
  const _KpiItem(this.label, this.value, this.icon, this.accent, this.iconBg, this.cardBg);
}

class _KpiCard extends StatelessWidget {
  final _KpiItem item;
  const _KpiCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: item.cardBg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: item.iconBg.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: item.accent.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              color: item.iconBg.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(item.icon, size: 18, color: item.accent),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                item.value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: item.accent,
                  height: 1,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 11,
                  color: item.accent.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Quick Actions ─────────────────────────────────────────────────────────────

class _QuickActions extends StatelessWidget {
  final dynamic user;
  final BuildContext context;
  const _QuickActions({this.user, required this.context});

  @override
  Widget build(BuildContext _) {
    final isSuperAdmin = user?.isSuperAdmin == true;
    final canManage    = !isSuperAdmin && (user?.canManageTeams == true);

    // Tuiles selon le rôle :
    // super_admin  → Rapports  | Modèles
    // manager/owner → Nouveau rapport | Collecte terrain | Membres
    // team_member/standalone → Nouveau rapport | Collecte terrain | Modèles
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionRow(title: 'Actions rapides'),
        const SizedBox(height: 12),
        Row(children: [
          if (isSuperAdmin) ...[
            Expanded(child: _ActionTile(
              icon: Icons.description_rounded,
              label: 'Rapports',
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              onTap: () => context.go('/reports'),
            )),
            const SizedBox(width: 10),
            Expanded(child: _ActionTile(
              icon: Icons.grid_view_rounded,
              label: 'Modèles',
              gradient: const LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFF6D28D9)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              onTap: () => context.go('/templates'),
            )),
          ] else ...[
            Expanded(child: _ActionTile(
              icon: Icons.add_circle_rounded,
              label: 'Nouveau\nrapport',
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              onTap: () => context.push('/reports/create'),
            )),
            const SizedBox(width: 10),
            Expanded(child: _ActionTile(
              icon: Icons.add_a_photo_rounded,
              label: 'Collecte\nterrain',
              gradient: const LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFF6D28D9)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              onTap: () => context.push('/reports/field'),
            )),
            const SizedBox(width: 10),
            Expanded(child: _ActionTile(
              icon: canManage ? Icons.people_rounded : Icons.grid_view_rounded,
              label: canManage ? 'Membres' : 'Modèles',
              gradient: LinearGradient(
                colors: canManage
                    ? [const Color(0xFF059669), const Color(0xFF047857)]
                    : [const Color(0xFF0891B2), const Color(0xFF0E7490)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              onTap: () => canManage ? context.go('/members') : context.go('/templates'),
            )),
          ],
        ]),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Gradient gradient;
  final VoidCallback onTap;
  const _ActionTile({required this.icon, required this.label, required this.gradient, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: Colors.white),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white, height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Bar chart ─────────────────────────────────────────────────────────────────

class _ReportsBarChart extends StatelessWidget {
  final List<Map<String, dynamic>> data;
  const _ReportsBarChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final maxY = data
        .map((e) => (e['reports'] as num?)?.toDouble() ?? 0)
        .fold(0.0, (a, b) => a > b ? a : b);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32, height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.bar_chart_rounded, size: 18, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              const Text(
                'Activité sur 6 mois',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.foreground),
              ),
              const Spacer(),
              Row(children: [
                _Dot(color: AppColors.primary),
                const SizedBox(width: 4),
                const Text('Approuvés', style: TextStyle(fontSize: 10, color: AppColors.muted)),
                const SizedBox(width: 10),
                _Dot(color: AppColors.primaryMid),
                const SizedBox(width: 4),
                const Text('Total', style: TextStyle(fontSize: 10, color: AppColors.muted)),
              ]),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 130,
            child: BarChart(
              BarChartData(
                maxY: (maxY + 2).ceilToDouble(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: AppColors.border,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(enabled: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      getTitlesWidget: (value, _) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= data.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            data[idx]['month'] as String? ?? '',
                            style: const TextStyle(fontSize: 10, color: AppColors.muted, fontWeight: FontWeight.w500),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: data.asMap().entries.map((e) {
                  final total    = (e.value['reports']  as num?)?.toDouble() ?? 0;
                  final approved = (e.value['approved'] as num?)?.toDouble() ?? 0;
                  return BarChartGroupData(
                    x: e.key,
                    barRods: [
                      BarChartRodData(
                        toY: total,
                        width: 16,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                        color: AppColors.primaryMid,
                        rodStackItems: [
                          BarChartRodStackItem(0, approved, AppColors.primary),
                        ],
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});
  @override
  Widget build(BuildContext context) => Container(
    width: 8, height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyReportsCard extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptyReportsCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primaryLight, Color(0xFFDBEAFE)],
          ),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.primaryMid),
        ),
        child: const Column(children: [
          Icon(Icons.add_circle_outline_rounded, size: 40, color: AppColors.primary),
          SizedBox(height: 12),
          Text(
            'Créer votre premier rapport',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.primary),
          ),
          SizedBox(height: 6),
          Text(
            'Appuyez pour commencer',
            style: TextStyle(fontSize: 12, color: AppColors.primaryDark),
          ),
        ]),
      ),
    );
  }
}

// ── Loading state ─────────────────────────────────────────────────────────────

class _LoadingGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 2.0,
        children: const [KpiCardSkeleton(), KpiCardSkeleton(), KpiCardSkeleton(), KpiCardSkeleton()],
      ),
      const SizedBox(height: 20),
      const ReportListSkeleton(count: 3),
    ]);
  }
}

// ── Error card ────────────────────────────────────────────────────────────────

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.2)),
      ),
      child: Column(children: [
        const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.error),
        const SizedBox(height: 12),
        const Text(
          'Impossible de charger le tableau de bord',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.error),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          message,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: onRetry,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Text('Réessayer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    );
  }
}

// ── Super Admin KPI Grid ──────────────────────────────────────────────────────

class _SuperAdminKpiGrid extends StatelessWidget {
  final Map<String, dynamic> kpis;
  const _SuperAdminKpiGrid({required this.kpis});

  String _fmt(dynamic v) {
    if (v == null) return '0';
    final n = (v as num).toDouble();
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return v.toString();
  }

  String _fmtMoney(dynamic v) {
    if (v == null) return '0 €';
    final n = (v as num).toDouble();
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k €';
    return '${n.toStringAsFixed(0)} €';
  }

  @override
  Widget build(BuildContext context) {
    final items = [
      _KpiItem('Utilisateurs', _fmt(kpis['total_users']),
          Icons.people_rounded,
          const Color(0xFF2563EB), const Color(0xFF93C5FD), const Color(0xFFEFF6FF)),
      _KpiItem('Organisations', _fmt(kpis['total_organizations']),
          Icons.business_rounded,
          const Color(0xFF7C3AED), const Color(0xFFC4B5FD), const Color(0xFFF5F3FF)),
      _KpiItem('Rapports', _fmt(kpis['total_reports']),
          Icons.description_rounded,
          const Color(0xFF059669), const Color(0xFF6EE7B7), const Color(0xFFF0FDF4)),
      _KpiItem('Revenus/mois', _fmtMoney(kpis['mrr']),
          Icons.euro_rounded,
          const Color(0xFFD97706), const Color(0xFFFCD34D), const Color(0xFFFFFBEB)),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 2.0,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => _KpiCard(item: items[i]),
    );
  }
}

// ── Platform Growth Chart ─────────────────────────────────────────────────────

class _PlatformGrowthChart extends StatelessWidget {
  final List<Map<String, dynamic>> data;
  const _PlatformGrowthChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final maxY = data
        .map((e) => (e['users'] as num?)?.toDouble() ?? 0)
        .fold(0.0, (a, b) => a > b ? a : b);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.trending_up_rounded, size: 18, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            const Text('Croissance (6 mois)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const Spacer(),
            Row(children: [
              _Dot(color: AppColors.primary),
              const SizedBox(width: 4),
              const Text('Utilisateurs', style: TextStyle(fontSize: 10, color: AppColors.muted)),
              const SizedBox(width: 8),
              _Dot(color: const Color(0xFF7C3AED)),
              const SizedBox(width: 4),
              const Text('Rapports', style: TextStyle(fontSize: 10, color: AppColors.muted)),
            ]),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            height: 120,
            child: BarChart(
              BarChartData(
                maxY: (maxY + 2).ceilToDouble(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [4, 4]),
                ),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(enabled: false),
                titlesData: FlTitlesData(
                  leftTitles:   AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles:  AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles:    AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      getTitlesWidget: (value, _) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= data.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(data[idx]['month'] as String? ?? '',
                            style: const TextStyle(fontSize: 10, color: AppColors.muted, fontWeight: FontWeight.w500)),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: data.asMap().entries.map((e) {
                  final users   = (e.value['users']   as num?)?.toDouble() ?? 0;
                  final reports = (e.value['reports']  as num?)?.toDouble() ?? 0;
                  return BarChartGroupData(x: e.key, barRods: [
                    BarChartRodData(toY: users, width: 10, color: AppColors.primary,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                    BarChartRodData(toY: reports, width: 10, color: const Color(0xFF7C3AED),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                  ], barsSpace: 4);
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Top Organisations Card ────────────────────────────────────────────────────

class _TopOrgsCard extends StatelessWidget {
  final List<Map<String, dynamic>> orgs;
  const _TopOrgsCard({required this.orgs});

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
              decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.leaderboard_rounded, size: 18, color: Color(0xFFD97706)),
            ),
            const SizedBox(width: 10),
            const Text('Top organisations',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.foreground)),
          ]),
          const SizedBox(height: 12),
          ...orgs.asMap().entries.map((e) {
            final org = e.value;
            final idx = e.key;
            final medals = ['🥇', '🥈', '🥉'];
            final badge  = idx < 3 ? medals[idx] : '${idx + 1}.';
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(children: [
                Text(badge, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        org['name'] as String? ?? '—',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        org['owner_email'] as String? ?? '',
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Text(
                    '${org['report_count'] ?? 0} rapports',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary),
                  ),
                ),
              ]),
            );
          }),
        ],
      ),
    );
  }
}

// ── Section row ───────────────────────────────────────────────────────────────

class _SectionRow extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;
  const _SectionRow({required this.title, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.foreground),
      ),
      const Spacer(),
      if (onSeeAll != null)
        GestureDetector(
          onTap: onSeeAll,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            child: const Text(
              'Voir tout',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
            ),
          ),
        ),
    ]);
  }
}
