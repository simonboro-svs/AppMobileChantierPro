class Member {
  final int id;
  final String email;
  final String name;
  final String role;
  final String status;
  final String? avatarInitials;
  final String? teamName;
  final String? organizationName;
  final DateTime? lastActivity;
  final DateTime dateJoined;

  const Member({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.status,
    this.avatarInitials,
    this.teamName,
    this.organizationName,
    this.lastActivity,
    required this.dateJoined,
  });

  factory Member.fromJson(Map<String, dynamic> json) => Member(
    id:               json['id'] as int,
    email:            json['email'] as String? ?? '',
    name:             json['name'] as String? ?? '',
    role:             json['role'] as String? ?? 'team_member',
    status:           json['status'] as String? ?? 'active',
    avatarInitials:   json['avatar_initials'] as String?,
    teamName:         json['team_name'] as String?,
    organizationName: json['organization_name'] as String?,
    lastActivity:     json['last_activity'] != null
        ? DateTime.tryParse(json['last_activity'] as String)
        : null,
    dateJoined:       DateTime.tryParse(json['date_joined'] as String? ?? '') ?? DateTime.now(),
  );

  String get initials {
    if (avatarInitials != null && avatarInitials!.isNotEmpty) return avatarInitials!;
    final parts = name.trim().split(' ');
    if (parts.length >= 2) return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    return name.isNotEmpty ? name[0].toUpperCase() : email[0].toUpperCase();
  }

  String get roleLabel => switch (role) {
    'super_admin'  => 'Super Admin',
    'org_owner'    => 'Propriétaire',
    'team_manager' => 'Manager',
    _              => 'Membre',
  };

  bool get isActive => status == 'active';
}

class Team {
  final int id;
  final String name;
  final String? description;
  final int membersCount;
  final String? managerName;

  const Team({
    required this.id,
    required this.name,
    this.description,
    required this.membersCount,
    this.managerName,
  });

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id:           json['id'] as int,
    name:         json['name'] as String? ?? '',
    description:  json['description'] as String?,
    membersCount: json['members_count'] as int? ?? 0,
    managerName:  json['manager_name'] as String?,
  );
}
