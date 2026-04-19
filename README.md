# ChantierPro Mobile — Flutter

Application mobile iOS/Android de la plateforme ChantierPro.

## Stack technique

| Couche       | Technologie |
|-------------|-------------|
| Framework    | Flutter (Dart) |
| Navigation   | go_router |
| État         | flutter_riverpod |
| HTTP         | Dio (+ intercepteur JWT auto-refresh) |
| Stockage     | flutter_secure_storage |
| Charts       | fl_chart |
| Images       | cached_network_image / image_picker |
| Chargement   | shimmer |

## Démarrage rapide

### 1. Prérequis

```bash
flutter --version   # >= 3.27.0
dart --version      # >= 3.2.0
```

### 2. Dépendances

```bash
cd MobileApp
flutter pub get
```

### 3. Configuration API

L'URL par défaut est `http://10.0.2.2:8000/api/` (émulateur Android).

Pour changer l'URL :
```bash
# iOS Simulator (localhost)
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/

# Appareil physique (même wifi que le backend)
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/
```

### 4. Lancement

```bash
# Android emulator
flutter run

# iOS simulator
flutter run -d "iPhone 16"

# Avec hot reload activé
flutter run --hot
```

## Structure du projet

```
lib/
├── main.dart                    # Point d'entrée
├── app.dart                     # MaterialApp + Router
├── core/
│   ├── constants/
│   │   ├── app_colors.dart      # Tokens couleur (identiques au web)
│   │   └── app_theme.dart       # ThemeData Material 3
│   ├── models/
│   │   ├── user.dart
│   │   ├── report.dart
│   │   ├── template.dart
│   │   └── member.dart
│   ├── services/
│   │   ├── api_service.dart     # Client Dio + intercepteur JWT
│   │   └── storage_service.dart # flutter_secure_storage
│   └── providers/
│       └── auth_provider.dart   # Riverpod auth state
├── shared/
│   ├── widgets/                 # Composants réutilisables
│   │   ├── app_button.dart
│   │   ├── app_card.dart
│   │   ├── app_badge.dart
│   │   ├── app_avatar.dart
│   │   ├── skeleton_loader.dart
│   │   ├── empty_state.dart
│   │   └── report_card_widget.dart
│   └── navigation/
│       ├── app_router.dart      # go_router config
│       └── main_scaffold.dart   # Bottom nav bar rôle-aware
└── features/
    ├── auth/
    │   └── login_screen.dart
    ├── dashboard/
    │   └── dashboard_screen.dart
    ├── reports/
    │   ├── reports_screen.dart
    │   ├── report_detail_screen.dart
    │   └── create_report_screen.dart
    ├── templates/
    │   └── templates_screen.dart
    ├── members/
    │   └── members_screen.dart
    └── settings/
        └── settings_screen.dart
```

## Rôles & Permissions (identiques au web)

| Rôle          | Rapports | Approuver | Membres | Org | Analytics |
|---------------|----------|-----------|---------|-----|-----------|
| super_admin   | ✅       | ✅        | ✅      | ✅  | ✅        |
| org_owner     | ✅       | ✅        | ✅      | ✅  | ✅        |
| team_manager  | ✅       | ✅        | ✅ (limité) | ❌ | ❌     |
| team_member   | ✅       | ❌        | ❌      | ❌  | ❌        |

La barre de navigation s'adapte automatiquement selon le rôle de l'utilisateur connecté.

## Assets requis

Ajouter dans `assets/images/` :
- `logo.png` — logo ChantierPro (512×512)
- `splash.png` — splash screen

Générer les icônes natives :
```bash
flutter pub run flutter_launcher_icons
```
