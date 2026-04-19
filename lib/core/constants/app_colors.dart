import 'package:flutter/material.dart';

/// Design tokens — traduits depuis les variables CSS OKLch du web.
/// Même identité visuelle que la plateforme Next.js.
abstract class AppColors {
  // ── Brand ─────────────────────────────────────────────────────────────────
  static const primary        = Color(0xFF2563EB);
  static const primaryLight   = Color(0xFFEFF6FF);
  static const primaryMid     = Color(0xFFDBEAFE);
  static const primaryDark    = Color(0xFF1D4ED8);
  static const onPrimary      = Color(0xFFFFFFFF);

  // ── Surfaces ───────────────────────────────────────────────────────────────
  static const background     = Color(0xFFF8FAFC);
  static const surface        = Color(0xFFFFFFFF);
  static const surfaceVariant = Color(0xFFF1F5F9);

  // ── Text ───────────────────────────────────────────────────────────────────
  static const foreground     = Color(0xFF0F172A);
  static const foregroundSub  = Color(0xFF334155);
  static const muted          = Color(0xFF64748B);
  static const mutedLight     = Color(0xFF94A3B8);

  // ── UI chrome ──────────────────────────────────────────────────────────────
  static const border         = Color(0xFFE2E8F0);
  static const borderLight    = Color(0xFFF1F5F9);
  static const inputFill      = Color(0xFFF8FAFC);

  // ── Semantic ───────────────────────────────────────────────────────────────
  static const error          = Color(0xFFEF4444);
  static const errorLight     = Color(0xFFFEF2F2);
  static const success        = Color(0xFF22C55E);
  static const successLight   = Color(0xFFF0FDF4);
  static const warning        = Color(0xFFF59E0B);
  static const warningLight   = Color(0xFFFFFBEB);
  static const info           = Color(0xFF3B82F6);
  static const infoLight      = Color(0xFFEFF6FF);

  // ── Navigation ─────────────────────────────────────────────────────────────
  static const navBar         = Color(0xFFFFFFFF);
  static const navBarBorder   = Color(0xFFE2E8F0);
  static const navActive      = Color(0xFF2563EB);
  static const navInactive    = Color(0xFF94A3B8);

  // ── Status report ─────────────────────────────────────────────────────────
  static const statusDraftBg        = Color(0xFFF1F5F9);
  static const statusDraftText      = Color(0xFF475569);
  static const statusSubmittedBg    = Color(0xFFDBEAFE);
  static const statusSubmittedText  = Color(0xFF1D4ED8);
  static const statusApprovedBg     = Color(0xFFDCFCE7);
  static const statusApprovedText   = Color(0xFF15803D);
  static const statusArchivedBg     = Color(0xFFF3F4F6);
  static const statusArchivedText   = Color(0xFF6B7280);

  // ── Role badges ────────────────────────────────────────────────────────────
  static const roleSuperAdminBg    = Color(0xFFFDF2F8);
  static const roleSuperAdminText  = Color(0xFFBE185D);
  static const roleOrgOwnerBg      = Color(0xFFFEF3C7);
  static const roleOrgOwnerText    = Color(0xFF92400E);
  static const roleManagerBg       = Color(0xFFDBEAFE);
  static const roleManagerText     = Color(0xFF1D4ED8);
  static const roleMemberBg        = Color(0xFFF0FDF4);
  static const roleMemberText      = Color(0xFF15803D);
  static const roleStandaloneBg    = Color(0xFFFFFBEB);
  static const roleStandaloneText  = Color(0xFFB45309);

  // ── Plan badges ────────────────────────────────────────────────────────────
  static const planFreeBg         = Color(0xFFF1F5F9);
  static const planFreeText       = Color(0xFF64748B);
  static const planStandardBg     = Color(0xFFDBEAFE);
  static const planStandardText   = Color(0xFF1D4ED8);
  static const planPremiumBg      = Color(0xFFFAF5FF);
  static const planPremiumText    = Color(0xFF7C3AED);
  static const planEnterpriseBg   = Color(0xFFFFF7ED);
  static const planEnterpriseText = Color(0xFFC2410C);

  // ── Chart colors ───────────────────────────────────────────────────────────
  static const chart1 = Color(0xFF2563EB);
  static const chart2 = Color(0xFF06B6D4);
  static const chart3 = Color(0xFF10B981);
  static const chart4 = Color(0xFF8B5CF6);
  static const chart5 = Color(0xFFF59E0B);

  // ── Shadows ────────────────────────────────────────────────────────────────
  static const shadowColor = Color(0xFF0F172A);

  /// Renvoie bg/text pour un statut de rapport donné.
  static (Color bg, Color text) statusColors(String status) => switch (status) {
    'submitted' => (statusSubmittedBg, statusSubmittedText),
    'approved'  => (statusApprovedBg,  statusApprovedText),
    'archived'  => (statusArchivedBg,  statusArchivedText),
    _           => (statusDraftBg,     statusDraftText),       // draft
  };

  /// Renvoie bg/text pour un rôle utilisateur.
  static (Color bg, Color text) roleColors(String role) => switch (role) {
    'super_admin'  => (roleSuperAdminBg,   roleSuperAdminText),
    'org_owner'    => (roleOrgOwnerBg,     roleOrgOwnerText),
    'team_manager' => (roleManagerBg,      roleManagerText),
    'standalone'   => (roleStandaloneBg,   roleStandaloneText),
    _              => (roleMemberBg,       roleMemberText),
  };

  /// Renvoie bg/text pour un plan.
  static (Color bg, Color text) planColors(String plan) => switch (plan) {
    'standard'   => (planStandardBg,   planStandardText),
    'premium'    => (planPremiumBg,    planPremiumText),
    'enterprise' => (planEnterpriseBg, planEnterpriseText),
    _            => (planFreeBg,       planFreeText),
  };
}
