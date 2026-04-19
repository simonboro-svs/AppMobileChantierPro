import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart' show ApiException;

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen>
    with TickerProviderStateMixin {
  final _formKey    = GlobalKey<FormState>();
  final _nameCtrl   = TextEditingController();
  final _emailCtrl  = TextEditingController();
  final _passCtrl   = TextEditingController();
  final _confCtrl   = TextEditingController();
  bool _obscure     = true;
  bool _obscureConf = true;
  // Erreurs inline par champ (remontées du backend)
  String? _nameError;
  String? _emailError;
  String? _passError;

  late AnimationController _bgCtrl;
  late AnimationController _cardCtrl;
  late Animation<double>   _fadeAnim;
  late Animation<Offset>   _slideAnim;

  @override
  void initState() {
    super.initState();
    _bgCtrl   = AnimationController(vsync: this, duration: const Duration(seconds: 8))
      ..repeat(reverse: true);
    _cardCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _fadeAnim  = CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _cardCtrl, curve: Curves.easeOutCubic));
    _cardCtrl.forward();
  }

  @override
  void dispose() {
    _bgCtrl.dispose();
    _cardCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    // Efface les erreurs backend avant chaque tentative
    setState(() { _nameError = null; _emailError = null; _passError = null; });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    try {
      await ref.read(authProvider.notifier).register(
        name:     _nameCtrl.text.trim(),
        email:    _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
    } on ApiException catch (e) {
      // Redistribue les erreurs champ par champ si disponibles
      if (e.fieldErrors != null && mounted) {
        setState(() {
          _nameError  = e.fieldErrors!['name'];
          _emailError = e.fieldErrors!['email'];
          _passError  = e.fieldErrors!['password'] ?? e.fieldErrors!['confirm_password'];
        });
      }
      // Le banner d'erreur global est géré par authProvider.error
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final isLoading = authState.isLoading;
    final error     = authState.error;
    final size      = MediaQuery.of(context).size;

    return Scaffold(
      body: AnimatedBuilder(
        animation: _bgCtrl,
        builder: (_, __) => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: const [Color(0xFF1E40AF), Color(0xFF2563EB), Color(0xFF3B82F6)],
              stops: [0, _bgCtrl.value * 0.4 + 0.3, 1],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -80, right: -60,
                child: _GlowCircle(size: 260, opacity: 0.12),
              ),
              Positioned(
                bottom: size.height * 0.35, left: -100,
                child: _GlowCircle(size: 300, opacity: 0.08),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            SizedBox(height: size.height * 0.05),

                            // Logo
                            Container(
                              width: 72, height: 72,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(22),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 30,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.construction_rounded,
                                size: 36,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'ChantierPro',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Créez votre compte gratuitement',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withValues(alpha: 0.75),
                              ),
                            ),

                            SizedBox(height: size.height * 0.04),

                            // Form card
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(28),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 40,
                                    offset: const Offset(0, 16),
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Créer un compte',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Vous serez ajouté en tant qu\'utilisateur indépendant',
                                    style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4),
                                  ),
                                  const SizedBox(height: 24),

                                  // Name
                                  _Label('Nom complet'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller:      _nameCtrl,
                                    textInputAction: TextInputAction.next,
                                    textCapitalization: TextCapitalization.words,
                                    style: const TextStyle(fontSize: 15, color: AppColors.foreground),
                                    onChanged: (_) { if (_nameError != null) setState(() => _nameError = null); },
                                    decoration: InputDecoration(
                                      hintText:  'Jean Dupont',
                                      prefixIcon: _FieldIcon(Icons.person_outline_rounded),
                                      errorText:  _nameError,
                                    ),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) return 'Nom requis';
                                      if (v.trim().length < 2) return 'Minimum 2 caractères';
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 16),

                                  // Email
                                  _Label('Adresse email'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller:      _emailCtrl,
                                    keyboardType:    TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autocorrect:     false,
                                    style: const TextStyle(fontSize: 15, color: AppColors.foreground),
                                    onChanged: (_) { if (_emailError != null) setState(() => _emailError = null); },
                                    decoration: InputDecoration(
                                      hintText:   'vous@example.com',
                                      prefixIcon: _FieldIcon(Icons.email_outlined),
                                      errorText:  _emailError,
                                    ),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) return 'Email requis';
                                      if (!RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(v.trim())) {
                                        return 'Email invalide';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 16),

                                  // Password
                                  _Label('Mot de passe'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller:      _passCtrl,
                                    obscureText:     _obscure,
                                    textInputAction: TextInputAction.next,
                                    style: const TextStyle(fontSize: 15, color: AppColors.foreground),
                                    onChanged: (_) { if (_passError != null) setState(() => _passError = null); },
                                    decoration: InputDecoration(
                                      hintText:   '••••••••',
                                      prefixIcon: _FieldIcon(Icons.lock_outline_rounded),
                                      errorText:  _passError,
                                      suffixIcon: IconButton(
                                        icon: Icon(
                                          _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                          size: 18,
                                          color: AppColors.muted,
                                        ),
                                        onPressed: () => setState(() => _obscure = !_obscure),
                                      ),
                                    ),
                                    validator: (v) {
                                      if (v == null || v.isEmpty) return 'Mot de passe requis';
                                      if (v.length < 8) return 'Minimum 8 caractères';
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 16),

                                  // Confirm password
                                  _Label('Confirmer le mot de passe'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller:      _confCtrl,
                                    obscureText:     _obscureConf,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _submit(),
                                    style: const TextStyle(fontSize: 15, color: AppColors.foreground),
                                    decoration: InputDecoration(
                                      hintText: '••••••••',
                                      prefixIcon: _FieldIcon(Icons.lock_outline_rounded),
                                      suffixIcon: IconButton(
                                        icon: Icon(
                                          _obscureConf ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                          size: 18,
                                          color: AppColors.muted,
                                        ),
                                        onPressed: () => setState(() => _obscureConf = !_obscureConf),
                                      ),
                                    ),
                                    validator: (v) {
                                      if (v == null || v.isEmpty) return 'Confirmation requise';
                                      if (v != _passCtrl.text) return 'Les mots de passe ne correspondent pas';
                                      return null;
                                    },
                                  ),

                                  // Error banner
                                  if (error != null) ...[
                                    const SizedBox(height: 16),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: AppColors.errorLight,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              error,
                                              style: const TextStyle(fontSize: 13, color: AppColors.error, fontWeight: FontWeight.w500),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 24),

                                  // Submit
                                  _GradientButton(
                                    label:     isLoading ? 'Création…' : 'Créer mon compte',
                                    isLoading: isLoading,
                                    onPressed: isLoading ? null : _submit,
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 24),

                            // Login link
                            GestureDetector(
                              onTap: () => context.go('/login'),
                              child: RichText(
                                text: TextSpan(
                                  style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.75)),
                                  children: const [
                                    TextSpan(text: 'Déjà un compte ? '),
                                    TextSpan(
                                      text: 'Se connecter',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.underline,
                                        decorationColor: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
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

class _FieldIcon extends StatelessWidget {
  final IconData icon;
  const _FieldIcon(this.icon);
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(10),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(icon, size: 16, color: AppColors.primary),
  );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground),
  );
}

class _GlowCircle extends StatelessWidget {
  final double size;
  final double opacity;
  const _GlowCircle({required this.size, required this.opacity});
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: opacity),
    ),
  );
}

class _GradientButton extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;
  const _GradientButton({required this.label, required this.isLoading, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width:  double.infinity,
        height: 52,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: onPressed == null
                ? [AppColors.mutedLight, AppColors.muted]
                : [AppColors.primary, AppColors.primaryDark],
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: onPressed == null ? [] : [
            BoxShadow(
              color:  AppColors.primary.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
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
              const Icon(Icons.person_add_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
