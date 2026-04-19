import 'package:flutter/material.dart';

class AppTemplate {
  final int id;
  final String name;
  final String? description;
  final String category;
  final String categoryDisplay;
  final String plan;
  final int usageCount;
  final bool isActive;
  final List<dynamic> sections;
  final int sectionsCount;

  const AppTemplate({
    required this.id,
    required this.name,
    this.description,
    required this.category,
    required this.categoryDisplay,
    required this.plan,
    required this.usageCount,
    required this.isActive,
    required this.sections,
    required this.sectionsCount,
  });

  factory AppTemplate.fromJson(Map<String, dynamic> json) {
    final sections = json['sections'] as List<dynamic>? ?? [];
    return AppTemplate(
      id:             json['id'] as int,
      name:           json['name'] as String? ?? '',
      description:    json['description'] as String?,
      category:       json['category'] as String? ?? 'other',
      categoryDisplay:json['category_display'] as String? ?? '',
      plan:           json['plan'] as String? ?? 'free',
      usageCount:     json['usage_count'] as int? ?? 0,
      isActive:       json['is_active'] as bool? ?? true,
      sections:       sections,
      // sections_count retourné par le list serializer, sinon on calcule depuis sections
      sectionsCount:  json['sections_count'] as int? ?? sections.length,
    );
  }

  IconData get categoryIcon => switch (category) {
    'daily'      => Icons.calendar_today_rounded,
    'safety'     => Icons.health_and_safety_rounded,
    'structural' => Icons.architecture_rounded,
    'mep'        => Icons.electrical_services_rounded,
    'management' => Icons.bar_chart_rounded,
    _            => Icons.description_rounded,
  };

  String get planLabel => switch (plan) {
    'standard'   => 'Standard',
    'premium'    => 'Premium',
    'enterprise' => 'Enterprise',
    _            => 'Free',
  };
}
