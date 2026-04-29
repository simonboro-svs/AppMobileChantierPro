import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/member.dart';
import '../../shared/widgets/app_avatar.dart';
import '../../shared/widgets/app_badge.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/skeleton_loader.dart';

const _roles = ['all', 'org_owner', 'team_manager', 'team_member', 'standalone'];
const _roleLabels = {
  'all':          'Tous',
  'org_owner':    'Propriétaires',
  'team_manager': 'Managers',
  'team_member':  'Membres',
  'standalone':   'Indépendants',
};
const _roleIcons = {
  'all':          Icons.people_rounded,
  'org_owner':    Icons.stars_rounded,
  'team_manager': Icons.manage_accounts_rounded,
  'team_member':  Icons.person_rounded,
  'standalone':   Icons.person_outline_rounded,
};

class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  List<Member> _members   = [];
  String       _activeRole = 'all';
  bool         _loading    = true;
  String?      _error;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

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
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);
      final result = await api.getMembers(
        search: _searchCtrl.text.trim(),
        role:   _activeRole,
      );
      if (mounted) setState(() { _members = result.results; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _setRole(String r) {
    setState(() => _activeRole = r);
    _load();
  }

  void _showMemberDetail(Member member, bool canManage) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MemberDetailSheet(
        member: member,
        canManage: canManage,
        onStatusChanged: (updated) {
          setState(() {
            final idx = _members.indexWhere((m) => m.id == updated.id);
            if (idx != -1) _members[idx] = updated;
          });
        },
      ),
    );
  }

  void _showInviteSheet() {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _InviteBottomSheet(
        onInvite: (email, role) async {
          try {
            await ref.read(apiServiceProvider).inviteMember(email, role);
            if (mounted) {
              messenger.showSnackBar(SnackBar(
                content: const Row(children: [
                  Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 10),
                  Text('Invitation envoyée avec succès !'),
                ]),
                backgroundColor: AppColors.success,
              ));
            }
          } catch (e) {
            if (mounted) {
              messenger.showSnackBar(SnackBar(
                content: Text(e.toString()),
                backgroundColor: AppColors.error,
              ));
            }
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canInvite = user?.canManageOrg == true || user?.isTeamManager == true;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Header ───────────────────────────────────────────────────
          _MembersHeader(
            count: _members.length,
            isLoading: _loading,
            canInvite: canInvite,
            onInvite: _showInviteSheet,
          ),

          // ── Search ───────────────────────────────────────────────────
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Rechercher par nom ou email…',
                fillColor: AppColors.background,
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.muted),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.muted),
                        onPressed: () { _searchCtrl.clear(); _load(); },
                      )
                    : null,
              ),
            ),
          ),

          // ── Role filter ──────────────────────────────────────────────
          Container(
            color: AppColors.surface,
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  child: Row(
                    children: _roles.map((r) {
                      final isActive = r == _activeRole;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => _setRole(r),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: isActive ? AppColors.primary : AppColors.surfaceVariant,
                              borderRadius: BorderRadius.circular(AppRadius.full),
                              border: Border.all(
                                color: isActive ? AppColors.primary : AppColors.border,
                              ),
                              boxShadow: isActive ? [
                                BoxShadow(
                                  color: AppColors.primary.withValues(alpha: 0.25),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ] : [],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _roleIcons[r] ?? Icons.person_rounded,
                                  size: 13,
                                  color: isActive ? Colors.white : AppColors.muted,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _roleLabels[r] ?? r,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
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
          ),

          // ── List ─────────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Padding(padding: EdgeInsets.all(16), child: ReportListSkeleton(count: 6))
                : _error != null
                    ? ErrorState(message: _error!, onRetry: _load)
                    : _members.isEmpty
                        ? EmptyState(
                            icon: Icons.people_outline_rounded,
                            title: 'Aucun membre',
                            subtitle: _searchCtrl.text.isNotEmpty
                                ? 'Aucun résultat pour "${_searchCtrl.text}"'
                                : 'Invitez des membres à rejoindre votre organisation.',
                            actionLabel: canInvite ? 'Inviter un membre' : null,
                            onAction: canInvite ? _showInviteSheet : null,
                          )
                        : RefreshIndicator(
                            color: AppColors.primary,
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
                              itemCount: _members.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final canManage = user?.isSuperAdmin == true || user?.isOrgOwner == true;
                                return _MemberCard(
                                  member: _members[i],
                                  onTap: canManage
                                      ? () => _showMemberDetail(_members[i], canManage)
                                      : null,
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _MembersHeader extends StatelessWidget {
  final int count;
  final bool isLoading;
  final bool canInvite;
  final VoidCallback onInvite;
  const _MembersHeader({
    required this.count,
    required this.isLoading,
    required this.canInvite,
    required this.onInvite,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Membres',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: AppColors.foreground,
                        letterSpacing: -0.5,
                      ),
                    ),
                    if (!isLoading && count > 0)
                      Text(
                        '$count membre${count > 1 ? 's' : ''}',
                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                  ],
                ),
              ),
              if (canInvite)
                GestureDetector(
                  onTap: onInvite,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDark],
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_add_rounded, size: 16, color: Colors.white),
                        SizedBox(width: 6),
                        Text('Inviter', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Member card ───────────────────────────────────────────────────────────────

class _MemberCard extends StatelessWidget {
  final Member member;
  final VoidCallback? onTap;
  const _MemberCard({required this.member, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.sm,
        ),
        child: Row(
          children: [
            // Avatar with status dot
            Stack(
              clipBehavior: Clip.none,
              children: [
                AppAvatar(initials: member.initials, size: 48),
                if (!member.isActive)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 14, height: 14,
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 2.5),
                      ),
                    ),
                  )
                else
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 14, height: 14,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 2.5),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          member.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.foreground,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppBadge.role(member.role),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    member.email,
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Row(children: [
                    Container(
                      width: 6, height: 6,
                      decoration: BoxDecoration(
                        color: member.isActive ? AppColors.success : AppColors.error,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      member.isActive ? 'Actif' : 'Inactif',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: member.isActive ? AppColors.success : AppColors.error,
                      ),
                    ),
                    if (member.teamName != null) ...[
                      const Text('  ·  ', style: TextStyle(fontSize: 11, color: AppColors.mutedLight)),
                      const Icon(Icons.group_outlined, size: 11, color: AppColors.mutedLight),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          member.teamName!,
                          style: const TextStyle(fontSize: 11, color: AppColors.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ]),
                ],
              ),
            ),

            // Chevron if tappable
            if (onTap != null) ...[
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.mutedLight),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Member detail sheet ───────────────────────────────────────────────────────

class _MemberDetailSheet extends ConsumerStatefulWidget {
  final Member member;
  final bool canManage;
  final void Function(Member updated) onStatusChanged;

  const _MemberDetailSheet({
    required this.member,
    required this.canManage,
    required this.onStatusChanged,
  });

  @override
  ConsumerState<_MemberDetailSheet> createState() => _MemberDetailSheetState();
}

class _MemberDetailSheetState extends ConsumerState<_MemberDetailSheet> {
  late Member _member;
  bool _toggling = false;

  @override
  void initState() {
    super.initState();
    _member = widget.member;
  }

  Future<void> _toggleStatus() async {
    final isActive = _member.isActive;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isActive ? 'Désactiver le compte' : 'Réactiver le compte'),
        content: Text(
          isActive
              ? 'Désactiver "${_member.name}" lui interdira l\'accès à l\'application.'
              : 'Réactiver "${_member.name}" lui permettra de se reconnecter.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: isActive ? AppColors.error : AppColors.success,
            ),
            child: Text(isActive ? 'Désactiver' : 'Réactiver'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _toggling = true);
    try {
      final api = ref.read(apiServiceProvider);
      final updated = isActive
          ? await api.deactivateMember(_member.id)
          : await api.activateMember(_member.id);
      if (mounted) {
        setState(() { _member = updated; _toggling = false; });
        widget.onStatusChanged(updated);
        messenger.showSnackBar(SnackBar(
          content: Text(updated.isActive
              ? '${updated.name} a été réactivé.'
              : '${updated.name} a été désactivé.'),
          backgroundColor: updated.isActive ? AppColors.success : AppColors.error,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _toggling = false);
        messenger.showSnackBar(SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppColors.error,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _member;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24, 16, 24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(AppRadius.full),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Avatar + name
          Row(children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AppAvatar(initials: m.initials, size: 64),
                Positioned(
                  right: -2, bottom: -2,
                  child: Container(
                    width: 18, height: 18,
                    decoration: BoxDecoration(
                      color: m.isActive ? AppColors.success : AppColors.error,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 2.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.name,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.foreground),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  AppBadge.role(m.role),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 20),

          // Info rows
          _InfoRow(icon: Icons.email_outlined, label: m.email),
          if (m.organizationName != null)
            _InfoRow(icon: Icons.business_outlined, label: m.organizationName!),
          if (m.teamName != null)
            _InfoRow(icon: Icons.group_outlined, label: m.teamName!),
          _InfoRow(
            icon: m.isActive ? Icons.check_circle_outline_rounded : Icons.cancel_outlined,
            label: m.isActive ? 'Compte actif' : 'Compte inactif',
            color: m.isActive ? AppColors.success : AppColors.error,
          ),
          if (m.lastActivity != null)
            _InfoRow(
              icon: Icons.access_time_rounded,
              label: 'Dernière activité : ${_formatDate(m.lastActivity!)}',
            ),
          _InfoRow(
            icon: Icons.calendar_today_outlined,
            label: 'Membre depuis ${_formatDate(m.dateJoined)}',
          ),
          const SizedBox(height: 24),

          // Deactivate / Activate button
          if (widget.canManage)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: m.isActive ? AppColors.errorLight : AppColors.successLight,
                  foregroundColor: m.isActive ? AppColors.error : AppColors.success,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                ),
                onPressed: _toggling ? null : _toggleStatus,
                icon: _toggling
                    ? SizedBox(
                        width: 16, height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: m.isActive ? AppColors.error : AppColors.success,
                        ),
                      )
                    : Icon(
                        m.isActive ? Icons.block_rounded : Icons.check_circle_rounded,
                        size: 18,
                      ),
                label: Text(
                  _toggling
                      ? 'En cours…'
                      : m.isActive
                          ? 'Désactiver le compte'
                          : 'Réactiver le compte',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final d = dt.toLocal();
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  const _InfoRow({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Icon(icon, size: 16, color: c),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
            style: TextStyle(fontSize: 13, color: color != null ? c : AppColors.foreground),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

// ── Invite bottom sheet ───────────────────────────────────────────────────────

class _InviteBottomSheet extends StatefulWidget {
  final Future<void> Function(String email, String role) onInvite;
  const _InviteBottomSheet({required this.onInvite});

  @override
  State<_InviteBottomSheet> createState() => _InviteBottomSheetState();
}

class _InviteBottomSheetState extends State<_InviteBottomSheet> {
  final _emailCtrl = TextEditingController();
  String _role     = 'team_member';
  bool _sending    = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24, 16, 24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(AppRadius.full),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Title
          Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person_add_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Inviter un membre',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.foreground),
                  ),
                  Text(
                    'Un email sera envoyé automatiquement',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Email
          const Text(
            'Adresse email',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              hintText: 'collegue@example.com',
              prefixIcon: Icon(Icons.email_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 20),

          // Role
          const Text(
            'Rôle à attribuer',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground),
          ),
          const SizedBox(height: 10),
          ...['team_member', 'team_manager', 'org_owner'].map((r) {
            final sel = r == _role;
            final label = _roleLabels[r] ?? r;
            final icon  = _roleIcons[r] ?? Icons.person_rounded;
            return GestureDetector(
              onTap: () => setState(() => _role = r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: sel ? AppColors.primaryLight : AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: sel ? AppColors.primary : AppColors.border,
                    width: sel ? 1.5 : 1,
                  ),
                ),
                child: Row(children: [
                  Icon(icon, size: 18, color: sel ? AppColors.primary : AppColors.muted),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: sel ? AppColors.primary : AppColors.foreground,
                    ),
                  ),
                  const Spacer(),
                  if (sel)
                    const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.primary),
                ]),
              ),
            );
          }),

          const SizedBox(height: 24),
          AppButton(
            label: _sending ? 'Envoi en cours…' : 'Envoyer l\'invitation',
            icon: const Icon(Icons.send_rounded),
            fullWidth: true,
            size: AppButtonSize.lg,
            isLoading: _sending,
            onPressed: _sending ? null : () async {
              final email = _emailCtrl.text.trim();
              if (email.isEmpty) return;
              setState(() => _sending = true);
              Navigator.pop(context);
              await widget.onInvite(email, _role);
            },
          ),
        ],
      ),
    );
  }
}
