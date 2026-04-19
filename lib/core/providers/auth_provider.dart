import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';

// ── Singleton ApiService ───────────────────────────────────────────────────
final apiServiceProvider = Provider<ApiService>((ref) => ApiService());

// ── Auth state ─────────────────────────────────────────────────────────────
class AuthState {
  final User? user;
  final bool isLoading;
  final String? error;

  const AuthState({this.user, this.isLoading = false, this.error});

  bool get isAuthenticated => user != null;

  AuthState copyWith({User? user, bool? isLoading, String? error}) => AuthState(
    user:      user ?? this.user,
    isLoading: isLoading ?? this.isLoading,
    error:     error,
  );

  AuthState clearError() => AuthState(user: user, isLoading: isLoading);
}

class AuthNotifier extends StateNotifier<AuthState> {
  final ApiService _api;

  AuthNotifier(this._api) : super(const AuthState(isLoading: true)) {
    _init();
  }

  Future<void> _init() async {
    final hasToken = await StorageService.hasTokens();
    if (hasToken) {
      try {
        final user = await _api.getMe();
        state = AuthState(user: user);
      } catch (_) {
        await StorageService.clearTokens();
        state = const AuthState();
      }
    } else {
      state = const AuthState();
    }
  }

  Future<void> login(String email, String password) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final data = await _api.login(email, password);
      await StorageService.saveTokens(
        access:  data['access'] as String,
        refresh: data['refresh'] as String,
      );
      final user = await _api.getMe();
      state = AuthState(user: user);
    } on ApiException catch (e) {
      state = AuthState(error: e.message);
    } catch (_) {
      state = const AuthState(error: 'Connexion impossible. Vérifiez votre réseau.');
    }
  }

  Future<void> logout() async {
    await StorageService.clearTokens();
    state = const AuthState();
  }

  Future<void> refreshUser() async {
    try {
      final user = await _api.getMe();
      state = state.copyWith(user: user);
    } catch (_) {}
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final data = await _api.register(name: name, email: email, password: password);
      await StorageService.saveTokens(
        access:  data['access'] as String,
        refresh: data['refresh'] as String,
      );
      final user = User.fromJson(data['user'] as Map<String, dynamic>);
      state = AuthState(user: user);
    } on ApiException catch (e) {
      state = AuthState(error: e.message);
      rethrow; // l'écran récupère fieldErrors pour les afficher inline
    } catch (_) {
      state = const AuthState(error: 'Inscription impossible. Vérifiez votre réseau.');
    }
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(apiServiceProvider));
});

// ── Convenience selectors ──────────────────────────────────────────────────
final currentUserProvider = Provider<User?>((ref) {
  return ref.watch(authProvider).user;
});

final isAuthenticatedProvider = Provider<bool>((ref) {
  return ref.watch(authProvider).isAuthenticated;
});
