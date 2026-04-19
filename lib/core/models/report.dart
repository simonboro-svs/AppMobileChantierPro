class ReportListItem {
  final int id;
  final String title;
  final String authorName;
  final String? teamName;
  final String type;
  final String status;
  final int imagesCount;
  final int commentsCount;
  final DateTime createdAt;

  const ReportListItem({
    required this.id,
    required this.title,
    required this.authorName,
    this.teamName,
    required this.type,
    required this.status,
    required this.imagesCount,
    required this.commentsCount,
    required this.createdAt,
  });

  factory ReportListItem.fromJson(Map<String, dynamic> json) => ReportListItem(
    id:            json['id'] as int,
    title:         json['title'] as String? ?? '',
    authorName:    json['author_name'] as String? ?? '',
    teamName:      json['team_name'] as String?,
    type:          json['type'] as String? ?? 'free',
    status:        json['status'] as String? ?? 'draft',
    imagesCount:   json['images_count'] as int? ?? 0,
    commentsCount: json['comments_count'] as int? ?? 0,
    createdAt:     DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
  );

  String get statusLabel => switch (status) {
    'submitted' => 'Soumis',
    'approved'  => 'Approuvé',
    'archived'  => 'Archivé',
    _           => 'Brouillon',
  };
}

class ReportSection {
  final String id;
  final String title;
  final int order;
  final bool required;
  final bool isCustom;
  final List<ReportField> fields;

  const ReportSection({
    required this.id,
    required this.title,
    required this.order,
    required this.required,
    required this.isCustom,
    required this.fields,
  });

  factory ReportSection.fromJson(Map<String, dynamic> json) => ReportSection(
    id:       json['id'] as String? ?? '',
    title:    json['title'] as String? ?? '',
    order:    json['order'] as int? ?? 0,
    required: json['required'] as bool? ?? false,
    isCustom: json['is_custom'] as bool? ?? false,
    fields:   (json['fields'] as List<dynamic>? ?? [])
        .map((f) => ReportField.fromJson(f as Map<String, dynamic>))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id':        id,
    'title':     title,
    'order':     order,
    'required':  required,
    'is_custom': isCustom,
    'fields':    fields.map((f) => f.toJson()).toList(),
  };
}

class ReportField {
  final String id;
  final String type;
  final String label;
  final bool required;
  final int order;
  final dynamic value;
  final List<String> options;
  final String? placeholder;
  final String? helpText;

  const ReportField({
    required this.id,
    required this.type,
    required this.label,
    required this.required,
    required this.order,
    this.value,
    required this.options,
    this.placeholder,
    this.helpText,
  });

  factory ReportField.fromJson(Map<String, dynamic> json) => ReportField(
    id:          json['id'] as String? ?? '',
    type:        json['type'] as String? ?? 'text',
    label:       json['label'] as String? ?? '',
    required:    json['required'] as bool? ?? false,
    order:       json['order'] as int? ?? 0,
    value:       json['value'],
    options:     (json['options'] as List<dynamic>? ?? [])
        .map((o) => o.toString())
        .toList(),
    placeholder: json['placeholder'] as String?,
    helpText:    json['help_text'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id':          id,
    'type':        type,
    'label':       label,
    'required':    required,
    'order':       order,
    'value':       value,
    'options':     options,
    if (placeholder != null) 'placeholder': placeholder,
    if (helpText != null)    'help_text':   helpText,
  };

  ReportField copyWith({dynamic value}) => ReportField(
    id:          id,
    type:        type,
    label:       label,
    required:    required,
    order:       order,
    value:       value ?? this.value,
    options:     options,
    placeholder: placeholder,
    helpText:    helpText,
  );
}

class ReportDetail {
  final int id;
  final String title;
  final String authorName;
  final String? teamName;
  final String? organizationName;
  final int? template;
  final String type;
  final String typeDisplay;
  final String status;
  final String statusDisplay;
  final Map<String, dynamic> content;
  final int imagesCount;
  final int commentsCount;
  final DateTime createdAt;
  final DateTime? submittedAt;
  final DateTime? approvedAt;

  const ReportDetail({
    required this.id,
    required this.title,
    required this.authorName,
    this.teamName,
    this.organizationName,
    this.template,
    required this.type,
    required this.typeDisplay,
    required this.status,
    required this.statusDisplay,
    required this.content,
    required this.imagesCount,
    required this.commentsCount,
    required this.createdAt,
    this.submittedAt,
    this.approvedAt,
  });

  factory ReportDetail.fromJson(Map<String, dynamic> json) => ReportDetail(
    id:               json['id'] as int,
    title:            json['title'] as String? ?? '',
    authorName:       json['author_name'] as String? ?? '',
    teamName:         json['team_name'] as String?,
    organizationName: json['organization_name'] as String?,
    template:         json['template'] as int?,
    type:             json['type'] as String? ?? 'free',
    typeDisplay:      json['type_display'] as String? ?? '',
    status:           json['status'] as String? ?? 'draft',
    statusDisplay:    json['status_display'] as String? ?? '',
    content:          json['content'] as Map<String, dynamic>? ?? {},
    imagesCount:      json['images_count'] as int? ?? 0,
    commentsCount:    json['comments_count'] as int? ?? 0,
    createdAt:        DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    submittedAt:      json['submitted_at'] != null
        ? DateTime.tryParse(json['submitted_at'] as String)
        : null,
    approvedAt:       json['approved_at'] != null
        ? DateTime.tryParse(json['approved_at'] as String)
        : null,
  );

  List<ReportSection> get sections => (content['sections'] as List<dynamic>? ?? [])
      .map((s) => ReportSection.fromJson(s as Map<String, dynamic>))
      .toList();
}

class Comment {
  final int id;
  final String body;
  final String authorName;
  final String? authorInitials;
  final DateTime createdAt;

  const Comment({
    required this.id,
    required this.body,
    required this.authorName,
    this.authorInitials,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    final author = json['author'] as Map<String, dynamic>? ?? {};
    return Comment(
      id:             json['id'] as int,
      body:           json['body'] as String? ?? '',
      authorName:     author['name'] as String? ?? '',
      authorInitials: author['avatar_initials'] as String?,
      createdAt:      DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class ReportImage {
  final int id;
  final String fileUrl;
  final String caption;
  final String uploadedBy;
  final DateTime uploadedAt;
  final int order;
  final int? sectionIndex;

  const ReportImage({
    required this.id,
    required this.fileUrl,
    required this.caption,
    required this.uploadedBy,
    required this.uploadedAt,
    required this.order,
    this.sectionIndex,
  });

  factory ReportImage.fromJson(Map<String, dynamic> json) {
    final uploader = json['uploaded_by'] as Map<String, dynamic>? ?? {};
    return ReportImage(
      id:           json['id'] as int,
      fileUrl:      json['file'] as String? ?? '',
      caption:      json['caption'] as String? ?? '',
      uploadedBy:   uploader['name'] as String? ?? '',
      uploadedAt:   DateTime.tryParse(json['uploaded_at'] as String? ?? '') ?? DateTime.now(),
      order:        json['order'] as int? ?? 0,
      sectionIndex: json['section_index'] as int?,
    );
  }
}

class ReportVersion {
  final int id;
  final String title;
  final Map<String, dynamic> content;
  final String createdByName;
  final DateTime createdAt;
  final String note;

  const ReportVersion({
    required this.id,
    required this.title,
    required this.content,
    required this.createdByName,
    required this.createdAt,
    required this.note,
  });

  factory ReportVersion.fromJson(Map<String, dynamic> json) => ReportVersion(
    id:            json['id'] as int,
    title:         json['title'] as String? ?? '',
    content:       json['content'] as Map<String, dynamic>? ?? {},
    createdByName: json['created_by_name'] as String? ?? '',
    createdAt:     DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    note:          json['note'] as String? ?? '',
  );
}

/// Réponse d'une génération IA de rapport.
class AiGeneratedReport {
  final ReportDetail report;
  const AiGeneratedReport({required this.report});

  factory AiGeneratedReport.fromJson(Map<String, dynamic> json) =>
      AiGeneratedReport(
        report: ReportDetail.fromJson(json['report'] as Map<String, dynamic>),
      );
}

/// Suggestion d'auto-remplissage IA.
class AiSuggestion {
  final String sectionId;
  final String fieldId;
  final dynamic value;

  const AiSuggestion({
    required this.sectionId,
    required this.fieldId,
    required this.value,
  });

  factory AiSuggestion.fromJson(Map<String, dynamic> json) => AiSuggestion(
    sectionId: json['section_id'] as String? ?? '',
    fieldId:   json['field_id'] as String? ?? '',
    value:     json['value'],
  );
}
