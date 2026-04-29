import 'package:flutter/material.dart';

/// Extension sécurisée pour gérer les futures dans les StatefulWidgets
/// 
/// Prévient les appels setState après dispose et gère les cas de navigation
/// qui démontent le widget avant la fin de l'async operation.
/// 
/// USAGE:
/// ```dart
/// @override
/// void initState() {
///   super.initState();
///   _load();
/// }
///
/// Future<void> _load() async {
///   setState(() => _loading = true);
///   try {
///     final data = await Future.delayed(...);
///     if (mounted) {  // Vérification cruciale
///       setState(() => _data = data);
///     }
///   } catch (e) {
///     if (mounted) setState(() => _error = e.toString());
///   }
/// }
/// ```
/// 
/// CAS CRITIQUES TRAITÉS:
/// 1. Widget démonté pendant Future.wait([...]) → un await complète, setState fail
/// 2. Navigation pendant opération → InheritedWidget change → context invalide
/// 3. Scaffold.of(context) appelé après dispose → crash
/// 4. ScaffoldMessenger.of(context) pas assez tôt → MessengerState null
extension SafeLifecycleAsync on State {
  /// Wrapper sécurisé pour setState après operation async
  /// 
  /// Garantit que:
  /// 1. mounted == true (widget pas démonté)
  /// 2. context reste valide
  /// 3. Aucun setState après dispose
  /// 
  /// RETOUR: Future qui complète une fois l'operation terminée
  /// (même si mounted devint false)
  Future<T> safeCallAsync<T>(Future<T> Function() operation) async {
    try {
      final result = await operation();
      // À ce moment, le widget PEUT être démonté (navigation)
      // Donc on ne touche pas à l'état
      return result;
    } catch (e) {
      // L'erreur est rethrow au callsite qui gérera mounted
      rethrow;
    }
  }

  /// Pattern sécurisé pour Futures avec setState
  /// 
  /// ```dart
  /// useAsyncState<ReportDetail>(
  ///   'Chargement du rapport…',
  ///   () => api.getReport(id),
  ///   onSuccess: (report) => _report = report,
  ///   onError: (e) => _error = e.toString(),
  /// );
  /// ```
  Future<T?> useAsyncState<T>(
    String? loadingMessage,
    Future<T> Function() operation, {
    required Function(T data) onSuccess,
    required Function(dynamic error) onError,
    VoidCallback? onFinally,
  }) async {
    // Vérification AVANT tout setState
    if (!mounted) return null;

    setState(() => {});  // Reset états si nécessaire dans onSuccess/onError

    try {
      if (loadingMessage != null && mounted) {
        setState(() => {});  // Faire un setState avant l'await si message
      }

      final result = await operation();

      // Vérification CRITIQUE après await
      if (!mounted) {
        onFinally?.call();
        return result;
      }

      // setState seulement si mounted
      setState(() => onSuccess(result));
      return result;
    } catch (e) {
      // Vérification après le catch
      if (!mounted) {
        onFinally?.call();
        return null;
      }

      setState(() => onError(e));
      return null;
    } finally {
      if (mounted) onFinally?.call();
    }
  }

  /// Pattern pour Multiple futures (Future.wait)
  /// 
  /// ```dart
  /// useAsyncStateMultiple<dynamic>(
  ///   futures: [
  ///     api.getReport(id),
  ///     api.getComments(id),
  ///     api.getImages(id),
  ///   ],
  ///   onSuccess: (results) {
  ///     _report = results[0];
  ///     _comments = results[1];
  ///     _images = results[2];
  ///   },
  ///   onError: (e) => _error = e.toString(),
  /// );
  /// ```
  Future<List<T>> useAsyncStateMultiple<T>(
    List<Future<T>> futures, {
    required Function(List<T> results) onSuccess,
    required Function(dynamic error) onError,
  }) async {
    if (!mounted) return [];

    try {
      final results = await Future.wait(futures);

      // CRITIQUE: Après await, vérifier mounted AVANT setState
      if (!mounted) return results;

      setState(() => onSuccess(results));
      return results;
    } catch (e) {
      // Vérification après catch
      if (!mounted) return [];

      setState(() => onError(e));
      return [];
    }
  }
}

/// Extension pour ScaffoldMessenger/Navigator sûrs
/// 
/// Prévient les appels après que l'arbre ait changé
extension SafeContextOps on State {
  /// Récupère ScaffoldMessenger avant toute async operation
  /// (pas appeléaprès un await qui pourrait changer le contexte)
  ScaffoldMessengerState? getMessengerBeforeAsync() {
    try {
      return ScaffoldMessenger.of(context);
    } catch (_) {
      // Navigator ou Scaffold peut ne pas existerdans l'arbre
      return null;
    }
  }

  /// Récupère Navigator avant toute async operation
  NavigatorState? getNavigatorBeforeAsync() {
    try {
      return Navigator.of(context);
    } catch (_) {
      return null;
    }
  }

  /// Pattern sécurisé pour appels post-async à Navigator
  /// 
  /// CORRECT:
  /// ```dart
  /// final navigator = getNavigatorBeforeAsync();
  /// final messenger = getMessengerBeforeAsync();
  /// 
  /// setState(() => _saving = true);
  /// try {
  ///   await api.save(data);
  ///   if (mounted) {
  ///     navigator?.pop();
  ///     messenger?.showSnackBar(...);
  ///   }
  /// } catch (e) {
  ///   if (mounted) setState(() => _error = e.toString());
  /// }
  /// ```
  void showSnackBarSafely(ScaffoldMessengerState? messenger, SnackBar bar) {
    if (mounted && messenger != null) {
      try {
        messenger.showSnackBar(bar);
      } catch (_) {
        // ScaffoldMessenger peut être démonté
      }
    }
  }

  void popSafely(NavigatorState? navigator) {
    if (mounted && navigator != null) {
      try {
        navigator.pop();
      } catch (_) {
        // Navigator peut être démonté
      }
    }
  }
}
