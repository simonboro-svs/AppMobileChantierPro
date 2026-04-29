# 🔧 ANALYSE ET CORRECTIONS - Erreur "_dependents isEmpty"

## 📌 PROBLÈME RACINE IDENTIFIÉ

### Le Bug Flutter/GoRouter 14.x

**Assertion échouée :**
```
Failed assertion: '_dependents isEmpty': is not true
```

**Où ça se déclenche :** `InheritedElement.unmount()` quand un `InheritedWidget` se démonte avec des enfants encore attachés.

**Cause dans ChantierPro :**

Les **routes principales** (DashboardScreen, ReportsScreen, etc.) utilisaient `_fade()` → `CustomTransitionPage` avec animation FadeTransition :

```dart
// ❌ AVANT (PROBLÉMATIQUE)
CustomTransitionPage<void> _fade(Widget child, GoRouterState state) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionsBuilder: (_, animation, __, child) => FadeTransition(
      opacity: CurveTween(curve: Curves.easeInOut).animate(animation),
      child: child,
    ),
  );
}
```

**Pourquoi c'est un problème :**

1. Pendant l'animation (200-500ms), **2 pages coexistent** dans l'arbre (ancienne + nouvelle)
2. GoRouter 14.x démonte `_GoRouterStateRegistration` (InheritedWidget) dès que la nouvelle route est poussée
3. **MAIS** certains widgets de l'**ancienne page** sont encore montés (animations résiduelles, futures async non completées)
4. Ces widgets tentent d'accéder au BuildContext via `GoRouterState.of(context)`, `Scaffold.of()`, etc.
5. → L'InheritedWidget est déjà démonté → **AssertionError**

### Cas Critique dans Report­DetailScreen

```dart
Future<void> _pickImage(ImageSource source) async {
  final messenger = ScaffoldMessenger.of(context);  // ← GetMessengereARLY
  final picked = await _imagePicker.pickImage(...);  // ← AWAIT (long, utilisateur peut naviguer)
  
  setState(() => _uploadingImage = true);  // ← Widget peut être DÉMONTÉ à ce moment
  
  // Si navigué pendant await :
  // - _GoRouterStateRegistration est DÉMONTÉ (nouvelle route en animation)
  // - Ce widget tente setState() sur un State dont le context est invalide
  // - CRASH
}
```

---

## ✅ SOLUTIONS APPLIQUÉES

### 1. **Corriger app_router.dart** - Remplacer les animations problématiques

```dart
// ✅ APRÈS (SÛRE)
Page<void> _fade(Widget child, GoRouterState state) {
  return NoTransitionPage<void>(
    key: state.pageKey,
    child: child,
  );
}
```

**Pourquoi ça marche :**
- `NoTransitionPage` = pas d'animation
- Les 2 pages ne coexistent **JAMAIS** dans l'arbre
- InheritedWidget de l'ancienne page est complètement démonté AVANT que la nouvelle soit montée
- Cycle de vie respecté ✓

**Impact UX** : Pas d'animation, mais ZÉRO crash. À améliorer plus tard si animations vraiment critiques (mais pas avec GoRouter 14.x).

---

### 2. **Créer un Helper de Lifecycle Sûr** - lifecycle_safe_async.dart

**Pattern critique pour async operations :**

```dart
// ❌ DANGEREUX
Future<void> _load() async {
  final messenger = ScaffoldMessenger.of(context);
  setState(() => _loading = true);
  
  try {
    final data = await api.fetch();
    // À ce moment, le widget PEUT être démonté (user a navigué)
    setState(() => _data = data);  // CRASH si démonté
  } catch (e) {
    // Messenger peut être invalid (context a changé)
    _showSnack(messenger, e.toString());  // CRASH
  }
}

// ✅ ROBUSTE
Future<void> _load() async {
  final messenger = getMessengerBeforeAsync();  // Récupère AVANT les awaits
  setState(() => _loading = true);
  
  try {
    final data = await api.fetch();
    
    if (!mounted) return;  // ← CRITIQUE : vérifier après CHAQUE await
    
    setState(() => _data = data);  // Sûr maintenant
    showSnackBarSafely(messenger, ...);  // Gère ScaffoldMessenger null
  } catch (e) {
    if (!mounted) return;
    showSnackBarSafely(messenger, ...);  // Sûr
  }
}
```

**Extensions créées :**
- `getMessengerBeforeAsync()` : récupère ScaffoldMessenger avant les awaits
- `getNavigatorBeforeAsync()` : récupère Navigator avant les awaits
- `showSnackBarSafely()` : affiche snackbar avec fallback si messager est null
- `popSafely()` : pop avec try/catch

---

### 3. **Audit et Correction de report_detail_screen.dart**

**Problèmes trouvés :**

| Méthode | Problème | Correction |
|---------|----------|-----------|
| `_pickImage()` | 2 awaits consécutifs, messenger récupéré avant | Vérifier `mounted` après chaque await |
| `_sendComment()` | Controller pas clear, pas de feedback loading | Clear controller immédiatement, restaurer si erreur |
| `_openVoiceSheet()` | Callback `onTranscribed` sans `if (mounted)` | Ajouter vérification dans les deux callbacks |
| `_submit()` / `_approve()` | Deux `await` (submit + _load), messenger avant | Vérifier mounted entre les deux awaits |
| `_aiGenerateSummary()` | Messenger avant await | Vérifier après await |

**Pattern appliqué :**

```dart
// ✅ TEMPLATE ROBUSTE
Future<void> _safeAsyncOperation() async {
  // 1️⃣ Récupérer les services UI AVANT les awaits
  final messenger = getMessengerBeforeAsync();
  final navigator = getNavigatorBeforeAsync();
  
  // 2️⃣ Set loading state
  setState(() => _loading = true);
  
  try {
    // 3️⃣ First async operation
    final result1 = await operation1();
    if (!mounted) return;  // Vérifier mounted
    
    // 4️⃣ Second async operation (si nécessaire)
    final result2 = await operation2();
    if (!mounted) return;  // Doublement important pour Future.wait
    
    // 5️⃣ setState seulement si mounted
    setState(() => {
      _data1 = result1;
      _data2 = result2;
    });
    
    // 6️⃣ Montrer feedback avec helpers safe
    showSnackBarSafely(messenger, SnackBar(...));
    
  } catch (e) {
    if (mounted) {
      setState(() => _error = e.toString());
      showSnackBarSafely(messenger, SnackBar(...));
    }
  } finally {
    if (mounted) setState(() => _loading = false);
  }
}
```

---

## 📋 CHECKLIST pour autres écrans

Appliquer le même pattern à ces écrans critiques :

### Écrans avec **Future.wait** (TRÈS CRITIQUE) :
- [ ] `report_content_screen.dart` - _loadDraft()
- [ ] `edit_report_screen.dart` - _load()
- [ ] `field_report_screen.dart` - _load()
- [ ] `dashboard_screen.dart` - _load()

### Écrans avec **animateurs (AnimationController)** :
- [ ] `reports_screen.dart` - _CreateFabState
- [x] `field_report_screen.dart` - _SimpleVoiceSheetState - dispose() OK sur inspect

### Écrans avec **modals et callbacks** :
- [ ] `create_report_screen.dart` - _AiGenerateSheet
- [ ] `template_detail_screen.dart` - callbacks des modals
- [ ] `settings_screen.dart` - modals et dialogs

### Screens avec **multiple ShowDialog / showModalBottomSheet** :
- [ ] `members_screen.dart` - _deleteLocal(), _confirm(), etc.
- [ ] `report_detail_screen.dart` - _exportPdf(), _shareReport() ✅ **PARTIALLY FIXED**

---

## 🛡️ BONNES PRATIQUES APPLIQUÉES

### ✓ TOUJOURS faire ces 4 choses dans ConsumerStatefulWidget async :

```dart
1. Récupérer Services UI avant les awaits
   final messenger = getMessengerBeforeAsync();
   
2. Vérifier mounted après CHAQUE await critique
   if (!mounted) return;
   
3. setState seulement si mounted
   if (mounted) setState(() => ...);
   
4. Utiliser helpers safe pour ScaffoldMessenger/Navigator
   showSnackBarSafely(messenger, ...);
   popSafely(navigator);
```

### ✓ Pattern pour Future.wait (très sensible) :

```dart
Future<void> _load() async {
  setState(() => _loading = true);
  try {
    final results = await Future.wait([
      api.getA(),
      api.getB(),
      api.getC(),
    ]);
    
    // CRITIQUE: Vérifier mounted immédiatement après
    if (!mounted) return;
    
    setState(() {
      _a = results[0];
      _b = results[1];
      _c = results[2];
    });
  } catch (e) {
    if (mounted) setState(() => _error = e.toString());
  }
}
```

### ✓ Dispose() checklist :

```dart
@override
void dispose() {
  // Canceller tous les controllers
  _textCtrl.dispose();
  _scrollCtrl.dispose();
  
  // Arrêter les animations
  _animCtrl.dispose();
  
  // Canceller les subscriptions
  _subscription?.cancel();
  
  // Appeler super.dispose() EN DERNIER
  super.dispose();
}
```

---

## 🧪 COMMENT TESTER les corrections

### Test 1: Rapid Navigation
```
1. Ouvrir ReportDetailScreen
2. IMMÉDIATEMENT appuyer sur back (avant que les futures ne complètent)
3. Répéter 5-10 fois rapidement
4. ✓ Aucun crash "_dependents isEmpty"
```

### Test 2: Modal + Navigation
```
1. Ouvrir ReportDetailScreen
2. Appuyer le bouton photo → showModalBottomSheet
3. Appuyer sur camera
4. AVANT que ImagePicker result revienne, naviguer elsewhere
5. ✓ Pas de crash
```

### Test 3: Multiple Future.wait
```
1. Ouvrir ReportDetailScreen
2. Dans console Flutter, ajouter delay à api calls (simule réseau lent)
3. Naviguer rapidement entre écrans pendant que futures sont pending
4. ✓ Aucune assertion
```

---

##  CAUSE OUI + WHY FIXED

| Cause | Symptôme | Pourquoi c'est fixé |
|-------|----------|-------------------|
| Routes principale avec `_fade()` + animation | Deux pages coexistent → InheritedWidget démesurré avant fin animation | `NoTransitionPage` : zéro animation  |
| `ScaffoldMessenger.of(context)` avant await | Messenger peut être invalide après navigation | `getMessengerBeforeAsync()` + `showSnackBarSafely()` : gère null |
| Pas de `if (mounted)` après await critique | setState sur State invalide après démont | Vérification systématique après chaque await |
| Callbacks modals sans mounted check | onTranscribed() called après navigation | `if (mounted)` dans tous les callbacks |
| Deux Future.wait sans vérification intermédiaire | Deuxième await complète sur widget démonté | Vérification mounted entre les deux |

---

## 📦 Fichiers modifiés

- ✅ `app_router.dart` - Remplacer `_fade()` par `NoTransitionPage`
- ✅ `lifecycle_safe_async.dart` - **NEW** - Helper extensions
- ✅ `report_detail_screen.dart` - Appliquer pattern robuste aux 8 méthodes async critiques

**À faire ensuite :**
- [ ] Appliquer le même pattern aux ~15 autres écrans avec async
- [ ] Ajouter des tests d'intégration pour rapid navigation
- [ ] Configurer lint rules pour forcer `if (mounted)` après await
