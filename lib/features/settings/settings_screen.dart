import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../shared/navigation/app_router.dart';
import '../../core/services/api_service.dart' show kApiBaseUrl, ApiException;
import '../../shared/widgets/app_badge.dart';
import '../../shared/widgets/app_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _ProfileHero(user: user)),

          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
            sliver: SliverList(
              delegate: SliverChildListDelegate([

                // ── Compte ───────────────────────────────────────────────
                _GroupHeader(icon: Icons.manage_accounts_outlined, title: 'Mon compte'),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(children: [
                    _ActionRow(
                      icon:      Icons.lock_reset_rounded,
                      iconColor: AppColors.primary,
                      label:     'Changer le mot de passe',
                      onTap:     () => _showChangePasswordSheet(context, ref),
                    ),
                  ]),
                ),
                const SizedBox(height: 20),

                // ── Organisation (standalone uniquement) ─────────────────
                if (user?.isStandalone == true) ...[
                  _GroupHeader(icon: Icons.business_rounded, title: 'Mon organisation'),
                  const SizedBox(height: 10),
                  AppCard(
                    child: _ActionRow(
                      icon:      Icons.add_business_rounded,
                      iconColor: AppColors.success,
                      label:     'Créer mon organisation',
                      onTap:     () => _showCreateOrgSheet(context, ref),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // ── Permissions ──────────────────────────────────────────
                if (user != null) ...[
                  _GroupHeader(icon: Icons.shield_outlined, title: 'Mes permissions'),
                  const SizedBox(height: 10),
                  _PermissionsCard(user: user),
                  const SizedBox(height: 20),
                ],

                // ── Application ──────────────────────────────────────────
                _GroupHeader(icon: Icons.settings_outlined, title: 'Application'),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(children: [
                    _SettingRow(
                      icon:      Icons.notifications_outlined,
                      iconColor: AppColors.warning,
                      label:     'Notifications push',
                      trailing: Switch(
                        value:            true,
                        onChanged:        (_) {},
                        activeTrackColor: AppColors.primary,
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon:      Icons.language_rounded,
                      iconColor: AppColors.info,
                      label:     'Langue',
                      trailing:  Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color:        AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: const Text(
                          'Français 🇫🇷',
                          style: TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon:      Icons.info_outline_rounded,
                      iconColor: AppColors.muted,
                      label:     'Version',
                      trailing:  Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color:        AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: const Text(
                          'v1.0.0',
                          style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 20),

                // ── Serveur ──────────────────────────────────────────────
                _GroupHeader(icon: Icons.cloud_outlined, title: 'Connexion serveur'),
                const SizedBox(height: 10),
                AppCard(
                  child: _SettingRow(
                    icon:      Icons.dns_outlined,
                    iconColor: AppColors.success,
                    label:     'API',
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color:        AppColors.successLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        kApiBaseUrl.replaceAll('http://', '').replaceAll('/api/', ''),
                        style: const TextStyle(
                          fontSize:   11,
                          color:      AppColors.success,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // ── Déconnexion ──────────────────────────────────────────
                _LogoutButton(onTap: () {
                  HapticFeedback.mediumImpact();
                  _confirmLogout(context, ref);
                }),
                const SizedBox(height: 20),

                const Center(
                  child: Text(
                    'ChantierPro · v1.0.0\nFait avec ❤️ pour les équipes terrain',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.mutedLight, height: 1.8),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  // ── Création d'organisation (standalone) ───────────────────────────────────
  void _showCreateOrgSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateOrgSheet(
        onSave: (orgName) async {
          await ref.read(apiServiceProvider).createOrganization({'name': orgName});
          await ref.read(authProvider.notifier).refreshUser();
        },
      ),
    );
  }

  // ── Changement de mot de passe ─────────────────────────────────────────────
  void _showChangePasswordSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChangePasswordSheet(
        onSave: (oldPwd, newPwd) async {
          await ref.read(apiServiceProvider).changePassword(
            oldPassword: oldPwd,
            newPassword: newPwd,
          );
        },
      ),
    );
  }

  // ── Déconnexion ────────────────────────────────────────────────────────────
  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final router = ref.read(routerProvider);
    router.go('/login');
    await ref.read(authProvider.notifier).logout();
  }
}

// ─── Create Organisation Sheet ────────────────────────────────────────────────

class _CreateOrgSheet extends StatefulWidget {
  final Future<void> Function(String orgName) onSave;
  const _CreateOrgSheet({required this.onSave});

  @override
  State<_CreateOrgSheet> createState() => _CreateOrgSheetState();
}

class _CreateOrgSheetState extends State<_CreateOrgSheet> {
  final _ctrl    = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _saving   = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() { _saving = true; _error = null; });
    try {
      await widget.onSave(_ctrl.text.trim());
      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(const SnackBar(
          content: Row(children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            SizedBox(width: 10),
            Text('Organisation créée ! Vous êtes maintenant propriétaire.'),
          ]),
          backgroundColor: AppColors.success,
        ));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _saving = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'Erreur lors de la création.'; _saving = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color:        AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24, 16, 24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 24),

            Row(children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.success, Color(0xFF16A34A)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add_business_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Créer mon organisation',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.foreground),
                  ),
                  Text(
                    'Vous deviendrez propriétaire',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ]),
            const SizedBox(height: 24),

            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color:        AppColors.errorLight,
                  borderRadius: BorderRadius.circular(10),
                  border:       Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Row(children: [
                  const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: const TextStyle(fontSize: 13, color: AppColors.error))),
                ]),
              ),
            ],

            TextFormField(
              controller:         _ctrl,
              textInputAction:    TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              onFieldSubmitted:   (_) => _submit(),
              decoration: const InputDecoration(
                labelText:  'Nom de l\'organisation',
                hintText:   'Ex: BTP Construction Sud',
                prefixIcon: Icon(Icons.business_outlined, size: 18),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Nom requis';
                if (v.trim().length < 2) return 'Minimum 2 caractères';
                return null;
              },
            ),
            const SizedBox(height: 24),

            _GradientBtn(
              label:     _saving ? 'Création…' : 'Créer l\'organisation',
              icon:      Icons.add_business_rounded,
              isLoading: _saving,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Change Password Sheet ────────────────────────────────────────────────────

class _ChangePasswordSheet extends StatefulWidget {
  final Future<void> Function(String oldPwd, String newPwd) onSave;
  const _ChangePasswordSheet({required this.onSave});

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _oldCtrl   = TextEditingController();
  final _newCtrl   = TextEditingController();
  final _confCtrl  = TextEditingController();
  final _formKey   = GlobalKey<FormState>();
  bool _obscureOld = true;
  bool _obscureNew = true;
  bool _obscureConf = true;
  bool _saving     = false;
  String? _error;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() { _saving = true; _error = null; });
    try {
      await widget.onSave(_oldCtrl.text, _newCtrl.text);
      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(const SnackBar(
          content: Row(children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            SizedBox(width: 10),
            Text('Mot de passe mis à jour !'),
          ]),
          backgroundColor: AppColors.success,
        ));
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _saving = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color:        AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24, 16, 24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color:        AppColors.border,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Title
            Row(children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.lock_reset_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Changer le mot de passe',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.foreground),
                  ),
                  Text(
                    'Entrez votre mot de passe actuel',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ]),
            const SizedBox(height: 24),

            // Error
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color:        AppColors.errorLight,
                  borderRadius: BorderRadius.circular(10),
                  border:       Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Row(children: [
                  const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: const TextStyle(fontSize: 13, color: AppColors.error))),
                ]),
              ),
            ],

            // Old password
            _PwdField(
              ctrl:       _oldCtrl,
              label:      'Mot de passe actuel',
              obscure:    _obscureOld,
              onToggle:   () => setState(() => _obscureOld = !_obscureOld),
              action:     TextInputAction.next,
              validator:  (v) => (v == null || v.isEmpty) ? 'Requis' : null,
            ),
            const SizedBox(height: 14),

            // New password
            _PwdField(
              ctrl:      _newCtrl,
              label:     'Nouveau mot de passe',
              obscure:   _obscureNew,
              onToggle:  () => setState(() => _obscureNew = !_obscureNew),
              action:    TextInputAction.next,
              validator: (v) {
                if (v == null || v.isEmpty) return 'Requis';
                if (v.length < 8) return 'Minimum 8 caractères';
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Confirm password
            _PwdField(
              ctrl:      _confCtrl,
              label:     'Confirmer le nouveau mot de passe',
              obscure:   _obscureConf,
              onToggle:  () => setState(() => _obscureConf = !_obscureConf),
              action:    TextInputAction.done,
              onSubmit:  (_) => _submit(),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Requis';
                if (v != _newCtrl.text) return 'Les mots de passe ne correspondent pas';
                return null;
              },
            ),
            const SizedBox(height: 24),

            // Submit
            _GradientBtn(
              label:     _saving ? 'Enregistrement…' : 'Mettre à jour',
              icon:      Icons.save_rounded,
              isLoading: _saving,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _PwdField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final bool obscure;
  final VoidCallback onToggle;
  final TextInputAction action;
  final String? Function(String?)? validator;
  final void Function(String)? onSubmit;

  const _PwdField({
    required this.ctrl,
    required this.label,
    required this.obscure,
    required this.onToggle,
    required this.action,
    this.validator,
    this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller:      ctrl,
      obscureText:     obscure,
      textInputAction: action,
      onFieldSubmitted: onSubmit,
      validator:       validator,
      decoration: InputDecoration(
        labelText:  label,
        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18,
            color: AppColors.muted,
          ),
          onPressed: onToggle,
        ),
      ),
    );
  }
}

class _GradientBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onPressed;

  const _GradientBtn({
    required this.label,
    required this.icon,
    required this.isLoading,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width:  double.infinity,
        height: 50,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: disabled
                ? [AppColors.border, AppColors.mutedLight]
                : [AppColors.primary, AppColors.primaryDark],
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
          boxShadow: disabled ? [] : [
            BoxShadow(
              color:  AppColors.primary.withValues(alpha: 0.35),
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
                width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            else
              Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 10),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ─── Profile Hero ─────────────────────────────────────────────────────────────

class _ProfileHero extends StatelessWidget {
  final dynamic user;
  const _ProfileHero({this.user});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end:   Alignment.bottomRight,
          colors: [Color(0xFF1E40AF), Color(0xFF2563EB), Color(0xFF3B82F6)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -40, right: -40,
            child: Container(
              width: 180, height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
              child: Column(
                children: [
                  // Avatar
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                      shape:  BoxShape.circle,
                      color:  Colors.white.withValues(alpha: 0.2),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 3),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      user?.initials ?? '?',
                      style: const TextStyle(
                        color:      Colors.white,
                        fontSize:   28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    user?.name ?? '—',
                    style: const TextStyle(
                      fontSize:   22,
                      fontWeight: FontWeight.w800,
                      color:      Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user?.email ?? '',
                    style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.75)),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (user != null) ...[
                        AppBadge.role(user!.role),
                        const SizedBox(width: 8),
                        AppBadge.plan(user!.effectivePlan ?? 'free'),
                      ],
                    ],
                  ),
                  if (user?.organizationName != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color:        Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.business_rounded, size: 14, color: Colors.white),
                          const SizedBox(width: 6),
                          Text(
                            user!.organizationName!,
                            style: const TextStyle(
                              fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Permissions card ─────────────────────────────────────────────────────────

class _PermissionsCard extends StatelessWidget {
  final dynamic user;
  const _PermissionsCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final perms = [
      (Icons.description_rounded,        'Créer des rapports',        true),
      (Icons.send_rounded,               'Soumettre des rapports',     true),
      (Icons.check_circle_rounded,       'Approuver des rapports',     user.canApprove as bool),
      (Icons.people_rounded,             'Gérer les membres',          user.canManageTeams as bool),
      (Icons.business_center_rounded,    'Gérer l\'organisation',      user.canManageOrg as bool),
      (Icons.bar_chart_rounded,          'Accéder aux analytics',      user.canViewAnalytics as bool),
      if (user.isSuperAdmin as bool)
        (Icons.admin_panel_settings_rounded, 'Administration', true),
    ];

    return AppCard(
      child: Column(
        children: perms.asMap().entries.map((e) {
          final (icon, label, granted) = e.value;
          final isLast = e.key == perms.length - 1;
          return Column(children: [
            _PermRow(icon: icon, label: label, granted: granted),
            if (!isLast) const Divider(height: 1),
          ]);
        }).toList(),
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool granted;
  const _PermRow({required this.icon, required this.label, required this.granted});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(
            color:        granted ? AppColors.primaryLight : AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 17, color: granted ? AppColors.primary : AppColors.mutedLight),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize:   14,
              color:      granted ? AppColors.foreground : AppColors.mutedLight,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color:        granted ? AppColors.successLight : AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(AppRadius.full),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              granted ? Icons.check_rounded : Icons.close_rounded,
              size:  12,
              color: granted ? AppColors.success : AppColors.mutedLight,
            ),
            const SizedBox(width: 3),
            Text(
              granted ? 'OK' : 'Non',
              style: TextStyle(
                fontSize:   10,
                fontWeight: FontWeight.w700,
                color:      granted ? AppColors.success : AppColors.mutedLight,
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ─── Logout button ────────────────────────────────────────────────────────────

class _LogoutButton extends StatelessWidget {
  final VoidCallback onTap;
  const _LogoutButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color:        AppColors.errorLight,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        onTap:        onTap,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border:       Border.all(color: AppColors.error.withValues(alpha: 0.25)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: const Row(children: [
            Icon(Icons.logout_rounded, size: 20, color: AppColors.error),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Se déconnecter',
                style: TextStyle(
                  fontSize:   15,
                  fontWeight: FontWeight.w700,
                  color:      AppColors.error,
                ),
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.error),
          ]),
        ),
      ),
    );
  }
}

// ─── Shared widgets ───────────────────────────────────────────────────────────

class _GroupHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _GroupHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, size: 14, color: AppColors.muted),
    const SizedBox(width: 6),
    Text(
      title.toUpperCase(),
      style: const TextStyle(
        fontSize:   11,
        fontWeight: FontWeight.w800,
        color:      AppColors.muted,
        letterSpacing: 0.8,
      ),
    ),
  ]);
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Widget? trailing;
  const _SettingRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(children: [
      Container(
        width: 34, height: 34,
        decoration: BoxDecoration(
          color:        iconColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 17, color: iconColor),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.foreground, fontWeight: FontWeight.w600)),
      ),
      if (trailing != null) trailing!,
    ]),
  );
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(
            color:        iconColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 17, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.foreground, fontWeight: FontWeight.w600)),
        ),
        const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.mutedLight),
      ]),
    ),
  );
}
