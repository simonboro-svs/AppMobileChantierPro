class User {
  final int id;
  final String email;
  final String name;
  final String role; // super_admin | org_owner | team_manager | team_member | standalone
  final String status;
  final String? avatarInitials;
  final int? organizationId;
  final String? organizationName;
  final String? teamName;
  final String? phone;
  final String? effectivePlan;

  const User({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.status,
    this.avatarInitials,
    this.organizationId,
    this.organizationName,
    this.teamName,
    this.phone,
    this.effectivePlan,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id:               json['id'] as int,
    email:            json['email'] as String,
    name:             json['name'] as String? ?? '',
    role:             json['role'] as String? ?? 'standalone',
    status:           json['status'] as String? ?? 'active',
    avatarInitials:   json['avatar_initials'] as String?,
    organizationId:   json['organization_id'] as int?,
    organizationName: json['organization_name'] as String?,
    teamName:         json['team_name'] as String?,
    phone:            json['phone'] as String?,
    effectivePlan:    json['effective_plan'] as String?,
  );

  String get initials {
    if (avatarInitials != null && avatarInitials!.isNotEmpty) {
      return avatarInitials!;
    }
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : email[0].toUpperCase();
  }

  bool get isSuperAdmin   => role == 'super_admin';
  bool get isOrgOwner     => role == 'org_owner';
  bool get isTeamManager  => role == 'team_manager';
  bool get isTeamMember   => role == 'team_member';
  bool get isStandalone   => role == 'standalone';
  bool get canManageOrg   => isSuperAdmin || isOrgOwner;
  bool get canManageTeams => isSuperAdmin || isOrgOwner || isTeamManager;
  bool get canApprove     => isSuperAdmin || isOrgOwner || isTeamManager;
  bool get canViewAnalytics => isSuperAdmin || isOrgOwner;
  bool get hasOrganization => organizationId != null;

  String get roleLabel => switch (role) {
    'super_admin'  => 'Super Admin',
    'org_owner'    => 'Propriétaire',
    'team_manager' => 'Manager',
    'team_member'  => 'Membre',
    'standalone'   => 'Indépendant',
    _              => 'Membre',
  };

  String get planLabel => switch (effectivePlan) {
    'standard'   => 'Standard',
    'premium'    => 'Premium',
    'enterprise' => 'Enterprise',
    _            => 'Gratuit',
  };
}
