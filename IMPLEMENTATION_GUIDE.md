# 📋 Guide d'Application - Corriger autres écrans

## Pattern Template à Utiliser

Copier/adapter ce template pour TOUS les appels async dans StatefulWidgets :

```dart
import '../../shared/utils/lifecycle_safe_async.dart';  // ← ADD THIS IMPORT

Future<void> _yourAsyncMethod() async {
  // ÉTAPE 1: Récupérer les services UI AVANT les awaits
  final messenger = getMessengerBeforeAsync();
  final navigator = getNavigatorBeforeAsync();
  
  // ÉTAPE 2: Set loading || initial state
  setState(() {
    _loading = true;
    _error = null;
  });
  
  try {
    // ÉTAPE 3: Si MULTIPLE operations, faire une par une
    // =============================
    
    // A. First operation
    final result1 = await operation1();
    if (!mounted) return;  // ← CRÍTICO après chaque await long!
    
    // B. Second operation
    final result2 = await operation2();
    if (!mounted) return;  // ← Doublement important pour Future.wait
    
    // ou si c'est des APIs en parallèle:
    final results = await Future.wait([
      api.getA(),
      api.getB(),
      api.getC(),
    ]);
    if (!mounted) return;  // ← Vérifier immédiatement après
    
    // ÉTAPE 4: SUCCESS - setState seulement si mounted
    setState(() {
      _data1 = result1;
      _data2 = result2;
      _loading = false;
    });
    
    // ÉTAPE 5: Show feedback avec helpers SAFE
    showSnackBarSafely(messenger, SnackBar(
      content: const Row(children: [
        Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
        SizedBox(width: 10),
        Expanded(child: Text('Succès !')),
      ]),
      backgroundColor: AppColors.success,
    ));
    
    // ÉTAPE 6: Si besoin naviguer, utiliser helper safe
    popSafely(navigator);
    
  } catch (e) {
    // ERROR HANDLER - Aussi vérifier mounted
    if (mounted) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
      
      showSnackBarSafely(messenger, SnackBar(
        content: Row(children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(e.toString())),
        ]),
        backgroundColor: AppColors.error,
      ));
    }
  }
  
  // ÉTAPE 7: Finally - cleanup seulement si mounted
  finally {
    if (mounted) {
      setState(() => _loading = false);
    }
  }
}
```

---

## Écrans à Corriger - Priorité

### 🔴 HAUTE PRIORITÉ (Future.wait - très sensible)

Appliquer le pattern **complet** avec vérification after `Future.wait`:

1. **edit_report_screen.dart** - `_load()`
   ```dart
   final results = await Future.wait([
     api.getReport(widget.reportId),
     api.getTeams(),
   ]);
   if (!mounted) return;  // ← AJOUTER CETTE LIGNE
   ```

2. **field_report_screen.dart** - `_load()` (si existe)
   ```dart
   // Chercher Future.wait patterns
   ```

3. **dashboard_screen.dart** - `_load()`
   ```dart
   final results = await Future.wait([...]);
   if (!mounted) return;  // ← AJOUTER
   ```

4. **report_content_screen.dart** - `_loadDraft()`
   ```dart
   // Vérifier pattern Future.wait
   ```

### 🟠 MOYENNE PRIORITÉ (Modals + callbacks)

Ajouter `if (mounted)` dans callbacks:

5. **create_report_screen.dart** - `_AiGenerateSheet`
   ```dart
   onTranscribed: (text) {
     if (mounted) {  // ← AJOUTER
       _titleCtrl.text = text;
     }
   },
   ```

6. **template_detail_screen.dart** - Callbacks des modals

7. **settings_screen.dart** - `_CreateOrgSheet`, password dialog, etc.

8. **members_screen.dart** - `_InviteBottomSheet`, delete dialogs

### 🟡 BASSE PRIORITÉ (Single awaits - moins critique)

Mais toujours appliquer le pattern pour consistency:

9. **reports_screen.dart** - Si `_load()` existe
10. **templates_screen.dart** - Si async operations
11. **login_screen.dart** - Si async auth
12. **register_screen.dart** - Si async auth

---

## Checklist par Fichier

### 1. report_content_screen.dart

**À chercher :**
```dart
// Dans _loadDraft() ou autres méthodes async
```

**Correction :**
- [ ] Ajouter import: `import '../../shared/utils/lifecycle_safe_async.dart';`
- [ ] Chercher tous les `await`
- [ ] Après chaque `await`, ajouter: `if (!mounted) return;`
- [ ] Remplacer `ScaffoldMessenger.of(context)` par `getMessengerBeforeAsync()`
- [ ] Remplacer `_showSnack()` par `showSnackBarSafely()`
- [ ] Vérifier `dispose()` dispose tous les controllers

**Tests :**
- Ouvrir screen, appuyer back avant chargement fini
- Répéter 5x rapidement
- ✓ Pas de crash

---

### 2. edit_report_screen.dart

**À chercher :**
```dart
// Future.wait dans _load()
final results = await Future.wait([
  api.getReport(widget.reportId),
  api.getTeams(),
]);
// AJOUTER if (!mounted) return; ICI
```

**Correction :**
- [ ] Dans `_load()`, après `Future.wait()`, ajouter `if (!mounted) return;`
- [ ] Dans `_save()`, après `api.updateReport()`, ajouter `if (!mounted) return;`
- [ ] Remplacer `Navigator.of(context).pop()` par capturer avant + `popSafely()`
- [ ] Remplacer `ScaffoldMessenger.of(context).showSnackBar()` par `showSnackBarSafely()`

**Exemple concret :**
```dart
// AVANT
Future<void> _save() async {
  final router = ref.read(routerProvider);
  final navigator = Navigator.of(context);  // ← DANGER
  setState(() => _saving = true);
  try {
    await api.updateReport(...);
    // DANGER: navigator peut être invalid ici
    navigator.pop(true);
  }
}

// APRÈS
Future<void> _save() async {
  final router = ref.read(routerProvider);
  final navigator = getNavigatorBeforeAsync();  // ← SAFE
  setState(() => _saving = true);
  try {
    await api.updateReport(...);
    if (mounted) {
      popSafely(navigator);  // ← SAFE
    }
  }
}
```

---

### 3. create_report_screen.dart - _AiGenerateSheet

**Pattern dans le code :**
```dart
class _AiGenerateSheetState extends ConsumerState<_AiGenerateSheet> {
  late final TextEditingController _titleCtrl;
  final _descCtrl = TextEditingController();
  
  void _openVoiceForDesc() {
    showModalBottomSheet(
      builder: (_) => _VoiceInputSheet(
        onTranscribed: (text) {
          // ← ICI: ajouter if (mounted)
          _descCtrl.text = text;
        },
      ),
    );
  }
  
  Future<void> _generate() async {
    setState(() => _generating = true);
    try {
      final result = await api.aiGenerateReport(...);
      if (mounted) {  // ← AJOUTER SI PAS PRÉSENT
        Navigator.of(context).pop();
        widget.onGenerated(result);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }
}
```

**Corrections :**
- [ ] `onTranscribed` callback: wrapper dans `if (mounted) { ... }`
- [ ] `_generate()`: après `await api.aiGenerateReport()`, ajouter `if (mounted) return;`

---

### 4. dashboard_screen.dart

**À chercher :**
```dart
Future<void> _load() async {
  setState(() => _loading = true);
  try {
    final results = await Future.wait([
      api.getSuperAdminAnalytics(),  // ou getDashboardStats()
    ]);
    // ← AJOUTER if (!mounted) return;
    setState(() => _analytics = results[0]);
  }
}
```

**Corrections :**
- [ ] Après `Future.wait()`, ajouter `if (!mounted) return;`
- [ ] Ajouter import à `lifecycle_safe_async.dart`

---

### 5. members_screen.dart

**Patterns problématiques :**
```dart
// Pattern 1: Delete dialog
Future<void> _deleteLocal(_LocalPhoto photo) {
  final ok = await _confirmDialog(...);  // ← Dialog peut bloquer
  if (!ok || !mounted) return;  // ← Vérifier mounted après await
  // continuer
}

// Pattern 2: Invite sheet
class _InviteBottomSheetState extends State<_InviteBottomSheet> {
  Future<void> _submit() async {
    setState(() => _sending = true);
    try {
      await widget.onInvite(...);
      if (mounted) {
        Navigator.pop(context);  // ← Peut crash
      }
    }
  }
}
```

**Corrections :**
- [ ] Chercher tous les `showDialog()` + `await`
- [ ] Après le `await`, ajouter `if (!mounted) return;`
- [ ] Dans `_InviteBottomSheet._submit()`, ajouter `if (mounted)` avant Navigator.pop

---

## Quick Search Commands

Utiliser dans VS Code pour trouver les problèmes:

```regex
// Chercher tous les ScaffoldMessenger.of sans variable locale
(?<!final )ScaffoldMessenger\.of\(context\)\.show

// Chercher tous les Navigator.of sans variable locale
(?<!final )Navigator\.of\(context\)\.pop

// Chercher tous les setState sans if (mounted)
setState\(\(\) => (?!.*if \(mounted\))

// Chercher tous les Future.wait sans vérification après
Future\.wait\(\[\n(.*\n){1,10}?\]\);(?![\s\n]*if \(!mounted\))
```

---

## Tests d'Intégration à Ajouter

**Créer** `test/navigation_stress_test.dart`:

```dart
// Simuler rapid navigation + async completion race condition
void main() {
  testWidgets('Rapid navigation during async should not crash', 
    (WidgetTester tester) async {
    
    // Navigate 10x back-and-forth while futures pending
    for (int i = 0; i < 10; i++) {
      // Navigate to screen
      // Trigger async (photo pick, API call, etc.)
      // IMMEDIATELY pop/navigate
      // ✓ Assert no "_dependents isEmpty" crash
    }
  });
}
```

Pour chaque écran corrigé, tester:
1. Ouvrir screen
2. Trigger async operation
3. Appuyer back RAPIDEMENT (avant completion)
4. Répéter 10 fois
5. ✓ Aucun crash

---

## Validation Finale

Après avoir corrigé tous les écrans:

- [ ] Compiler sans erreurs
- [ ] Run on device (Android + iOS) pour vérifier
- [ ] Rapid navigation stress test → 0 crashes
- [ ] Check console pour "_dependents isEmpty" → 0 occurrences
- [ ] Check DevTools Memory → aucune fuite après navigation
- [ ] Performance: navigation doit être smooth (pas de jank)

✅ **Done!**
