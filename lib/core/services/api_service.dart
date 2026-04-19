import 'dart:io';
import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';
import '../models/user.dart';
import '../models/report.dart';
import '../models/template.dart';
import '../models/member.dart';
import 'storage_service.dart';

/// URL de base — modifiable selon l'environnement.
/// Android emulator : http://10.0.2.2:8000/api/
/// iOS simulator    : http://localhost:8000/api/
/// Physique (wifi)  : http://192.168.x.x:8000/api/
/// Exposed for settings display
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://192.168.11.131:8000/api/',
);

const String _kBaseUrl = kApiBaseUrl;

class ApiException implements Exception {
  final int? statusCode;
  final String message;
  /// Erreurs par champ extraites du bloc `details` du backend.
  /// Clé = nom du champ (ex: "email"), valeur = premier message d'erreur.
  final Map<String, String>? fieldErrors;

  const ApiException(this.message, {this.statusCode, this.fieldErrors});

  @override
  String toString() => message;
}

class _PaginatedResponse<T> {
  final List<T> results;
  final int count;
  _PaginatedResponse({required this.results, required this.count});
}

class ApiService {
  late final Dio _dio;

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl: _kBaseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 120),
      sendTimeout:    const Duration(seconds: 30),
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
    ));

    _dio.interceptors.addAll([
      _AuthInterceptor(this),
      LogInterceptor(requestBody: false, responseBody: false),
    ]);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Auth
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final res = await _dio.post('auth/login/', data: {
        'email': email,
        'password': password,
      });
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final res = await _dio.post('auth/register/', data: {
        'name': name,
        'email': email,
        'password': password,
        'confirm_password': password,
      });
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Map<String, dynamic>> createOrganization(Map<String, dynamic> data) async {
    try {
      final res = await _dio.post('organization/create/', data: data);
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Map<String, dynamic>> refreshToken(String refreshToken) async {
    final res = await _dio.post('auth/token/refresh/', data: {
      'refresh': refreshToken,
    });
    return res.data as Map<String, dynamic>;
  }

  Future<User> getMe() async {
    try {
      final res = await _dio.get('auth/me/');
      return User.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.post('auth/password/change/', data: {
        'old_password': oldPassword,
        'new_password': newPassword,
      });
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Reports
  // ─────────────────────────────────────────────────────────────────────────

  Future<_PaginatedResponse<ReportListItem>> getReports({
    String? status,
    String? search,
    int page = 1,
  }) async {
    try {
      final params = <String, dynamic>{'page': page};
      if (status != null && status != 'all') params['status'] = status;
      if (search != null && search.isNotEmpty) params['search'] = search;

      final res = await _dio.get('reports/', queryParameters: params);
      final data = res.data as Map<String, dynamic>;
      final results = (data['results'] as List<dynamic>)
          .map((e) => ReportListItem.fromJson(e as Map<String, dynamic>))
          .toList();
      return _PaginatedResponse(results: results, count: data['count'] as int? ?? 0);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<ReportDetail> getReport(int id) async {
    try {
      final res = await _dio.get('reports/$id/');
      return ReportDetail.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<ReportDetail> createReport(Map<String, dynamic> data) async {
    try {
      final res = await _dio.post('reports/', data: data);
      return ReportDetail.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<ReportDetail> updateReport(int id, Map<String, dynamic> data) async {
    try {
      final res = await _dio.patch('reports/$id/', data: data);
      return ReportDetail.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> submitReport(int id) async {
    try {
      await _dio.post('reports/$id/submit/');
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> approveReport(int id) async {
    try {
      await _dio.post('reports/$id/approve/');
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> archiveReport(int id) async {
    try {
      await _dio.post('reports/$id/archive/');
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> deleteReport(int id) async {
    try {
      await _dio.delete('reports/$id/');
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<List<Comment>> getComments(int reportId) async {
    try {
      final res = await _dio.get('reports/$reportId/comments/');
      final data = res.data;
      final list = data is Map ? (data['results'] as List<dynamic>? ?? []) : (data as List<dynamic>? ?? []);
      return list
          .map((e) => Comment.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Comment> addComment(int reportId, String body) async {
    try {
      final res = await _dio.post(
        'reports/$reportId/comments/',
        data: {'body': body},
      );
      return Comment.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<ReportImage> uploadReportImage(
    int reportId,
    File file, {
    String? caption,
    int? sectionIndex,
  }) async {
    try {
      final formData = FormData.fromMap({
        'file':    await MultipartFile.fromFile(file.path, filename: file.path.split('/').last),
        if (caption != null && caption.isNotEmpty) 'caption': caption,
        if (sectionIndex != null) 'section_index': sectionIndex.toString(),
      });
      final res = await _dio.post('reports/$reportId/images/', data: formData);
      return ReportImage.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<List<ReportImage>> getReportImages(int reportId) async {
    try {
      final res = await _dio.get('reports/$reportId/images/');
      final list = res.data is List
          ? res.data as List<dynamic>
          : (res.data as Map<String, dynamic>?)?['results'] as List<dynamic>? ?? [];
      return list.map((e) => ReportImage.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> deleteReportImage(int reportId, int imageId) async {
    try {
      await _dio.delete('reports/$reportId/images/', data: {'image_id': imageId});
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> updateReportImageCaption(int reportId, int imageId, String caption) async {
    try {
      await _dio.patch('reports/$reportId/images/$imageId/', data: {'caption': caption});
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  /// Transcription vocale via Fish Audio ASR.
  /// [addAsComment] : si true, le texte est automatiquement ajouté en commentaire.
  Future<Map<String, dynamic>> transcribeAudio(
    int reportId,
    File audioFile, {
    bool addAsComment = false,
  }) async {
    try {
      final filename = audioFile.path.split('/').last;
      final formData = FormData.fromMap({
        'audio':           await MultipartFile.fromFile(
          audioFile.path,
          filename: filename,
          contentType: MediaType('audio', 'mp4'),
        ),
        'add_as_comment': addAsComment ? 'true' : 'false',
      });
      final res = await _dio.post(
        'reports/$reportId/transcribe/',
        data: formData,
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  /// Transcription vocale standalone (sans rapport associé).
  Future<String> transcribeStandalone(File audioFile) async {
    try {
      final filename = audioFile.path.split('/').last;
      final formData = FormData.fromMap({
        'audio': await MultipartFile.fromFile(
          audioFile.path,
          filename: filename,
          contentType: MediaType('audio', 'mp4'),
        ),
      });
      final res = await _dio.post(
        'reports/transcribe-standalone/',
        data: formData,
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      final data = res.data as Map<String, dynamic>;
      return data['transcript'] as String? ?? '';
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<List<ReportVersion>> getVersions(int reportId) async {
    try {
      final res = await _dio.get('reports/$reportId/versions/');
      final list = res.data is List
          ? res.data as List<dynamic>
          : (res.data as Map<String, dynamic>?)?['results'] as List<dynamic>? ?? [];
      return list.map((e) => ReportVersion.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> saveVersion(int reportId, {String note = ''}) async {
    try {
      await _dio.post('reports/$reportId/versions/', data: {'note': note});
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<ReportDetail> restoreVersion(int reportId, int versionId) async {
    try {
      final res = await _dio.post('reports/$reportId/versions/$versionId/restore/');
      return ReportDetail.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Templates
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<AppTemplate>> getTemplates({String? category, String? search}) async {
    try {
      final params = <String, dynamic>{};
      if (category != null && category != 'all') params['category'] = category;
      if (search != null && search.isNotEmpty) params['search'] = search;
      final res = await _dio.get('templates/', queryParameters: params);
      final data = res.data as Map<String, dynamic>;
      return (data['results'] as List<dynamic>)
          .map((e) => AppTemplate.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<AppTemplate> getTemplate(int id) async {
    try {
      final res = await _dio.get('templates/$id/');
      return AppTemplate.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  /// Initialise un template en contenu de rapport (ajoute order, required, is_custom…).
  /// Retourne { "content": { "sections": [...] } }
  Future<Map<String, dynamic>> initializeTemplate(int templateId, {int? teamId}) async {
    try {
      final params = <String, dynamic>{};
      if (teamId != null) params['team_id'] = teamId;
      final res = await _dio.post(
        'templates/$templateId/initialize/',
        queryParameters: params.isNotEmpty ? params : null,
      );
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Members
  // ─────────────────────────────────────────────────────────────────────────

  Future<_PaginatedResponse<Member>> getMembers({
    String? search,
    String? role,
    int page = 1,
  }) async {
    try {
      final params = <String, dynamic>{'page': page};
      if (search != null && search.isNotEmpty) params['search'] = search;
      if (role != null && role != 'all') params['role'] = role;
      final res = await _dio.get('members/', queryParameters: params);
      final data = res.data as Map<String, dynamic>;
      final results = (data['results'] as List<dynamic>)
          .map((e) => Member.fromJson(e as Map<String, dynamic>))
          .toList();
      return _PaginatedResponse(results: results, count: data['count'] as int? ?? 0);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> inviteMember(String email, String role) async {
    try {
      await _dio.post('members/invite/', data: {'email': email, 'role': role});
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Member> getMember(int id) async {
    try {
      final res = await _dio.get('members/$id/');
      return Member.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Member> activateMember(int id) async {
    try {
      final res = await _dio.post('members/$id/activate/');
      return Member.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Member> deactivateMember(int id) async {
    try {
      final res = await _dio.post('members/$id/deactivate/');
      return Member.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Teams
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<Team>> getTeams() async {
    try {
      final res = await _dio.get('teams/');
      final data = res.data as Map<String, dynamic>;
      return (data['results'] as List<dynamic>)
          .map((e) => Team.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Analytics
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getDashboardStats() async {
    try {
      final res = await _dio.get('analytics/dashboard/');
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  /// Métriques globales de la plateforme (super_admin uniquement).
  Future<Map<String, dynamic>> getSuperAdminAnalytics() async {
    try {
      final res = await _dio.get('superadmin/analytics/');
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Templates — CRUD super_admin
  // ─────────────────────────────────────────────────────────────────────────

  Future<AppTemplate> updateTemplate(int id, Map<String, dynamic> data) async {
    try {
      final res = await _dio.patch('templates/$id/', data: data);
      return AppTemplate.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<void> deleteTemplate(int id) async {
    try {
      await _dio.delete('templates/$id/');
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // IA — Génération de rapport
  // POST /api/ai/reports/generate/
  // Body: { title, description, template_id?, team_id? }
  // ─────────────────────────────────────────────────────────────────────────

  Future<AiGeneratedReport> aiGenerateReport({
    required String title,
    required String description,
    int? templateId,
    int? teamId,
  }) async {
    try {
      final res = await _dio.post('ai/reports/generate/', data: {
        'title':       title,
        'description': description,
        if (templateId != null) 'template_id': templateId,
        if (teamId     != null) 'team_id':     teamId,
      });
      return AiGeneratedReport.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // IA — Auto-remplissage d'un rapport
  // POST /api/ai/reports/{id}/autofill/
  // Body: { context?, section_ids? }
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<AiSuggestion>> aiAutofill(
    int reportId, {
    String? context,
    List<String>? sectionIds,
  }) async {
    try {
      final res = await _dio.post('ai/reports/$reportId/autofill/', data: {
        if (context    != null && context.isNotEmpty) 'context':     context,
        if (sectionIds != null && sectionIds.isNotEmpty) 'section_ids': sectionIds,
      });
      final data = res.data as Map<String, dynamic>;
      return (data['suggestions'] as List<dynamic>? ?? [])
          .map((e) => AiSuggestion.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // IA — Reformulation des photos en contenu structuré
  // POST /api/ai/reports/{id}/reformulate-photos/
  // Body: { global_comment? }
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> aiReformulatePhotos(
    int reportId, {
    String? globalComment,
  }) async {
    try {
      final res = await _dio.post(
        'ai/reports/$reportId/reformulate-photos/',
        data: {
          if (globalComment != null && globalComment.isNotEmpty)
            'global_comment': globalComment,
        },
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // IA — Résumé exécutif d'un rapport
  // POST /api/ai/reports/{id}/summary/
  // ─────────────────────────────────────────────────────────────────────────

  Future<String> aiSummary(int reportId) async {
    try {
      final res = await _dio.post('ai/reports/$reportId/summary/');
      final data = res.data as Map<String, dynamic>;
      return data['summary'] as String? ?? '';
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // IA — Génération de template
  // POST /api/ai/templates/generate/
  // Body: { name, description, category? }
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> aiGenerateTemplate({
    required String name,
    required String description,
    String category = 'other',
  }) async {
    try {
      final res = await _dio.post('ai/templates/generate/', data: {
        'name':        name,
        'description': description,
        'category':    category,
        'save':        true,
      });
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Export PDF
  // POST /api/reports/{id}/export/    → { export_id, status }
  // GET  /api/reports/{id}/export/{export_id}/ → { export_id, status, download_url? }
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> exportReport(int reportId) async {
    try {
      final res = await _dio.post('reports/$reportId/export/');
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  Future<Map<String, dynamic>> getExportStatus(int reportId, int exportId) async {
    try {
      final res = await _dio.get('reports/$reportId/export/$exportId/');
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PDF download
  // ─────────────────────────────────────────────────────────────────────────

  /// Télécharge le PDF depuis une URL relative (/media/…) et retourne
  /// le chemin local du fichier temporaire.
  Future<String> downloadPdf(String relativeUrl) async {
    try {
      final url      = buildMediaUrl(relativeUrl);
      final filename = relativeUrl.split('/').last;
      final dir      = Directory.systemTemp;
      final savePath = '${dir.path}/$filename';
      await _dio.download(url, savePath);
      return savePath;
    } on DioException catch (e) {
      throw _handleDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // URL helpers
  // ─────────────────────────────────────────────────────────────────────────

  /// Convertit une URL relative renvoyée par le backend (ex: /media/exports/…)
  /// en URL absolue en utilisant la base du serveur configurée dans l'app.
  /// kApiBaseUrl = "http://192.168.11.134:8000/api/"
  ///           →  "http://192.168.11.134:8000" + "/media/…"
  String buildMediaUrl(String relativePath) {
    final base = _kBaseUrl.endsWith('/api/')
        ? _kBaseUrl.substring(0, _kBaseUrl.length - 5) // retire "/api/"
        : _kBaseUrl.replaceAll(RegExp(r'/api/?$'), '');
    final path = relativePath.startsWith('/') ? relativePath : '/$relativePath';
    return '$base$path';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Error handling
  // ─────────────────────────────────────────────────────────────────────────

  ApiException _handleDio(DioException e) {
    final code = e.response?.statusCode;
    final data = e.response?.data;

    if (data is Map) {
      // Format custom de notre exception handler :
      // { "error": "bad_request", "message": "...", "details": { champ: [...] } }
      final message = data['message'] as String?
          ?? data['detail'] as String?
          ?? _statusMessage(code)
          ?? 'Erreur ${code ?? "inconnue"}';

      final fieldErrors = _extractFieldErrors(data['details']);
      return ApiException(message, statusCode: code, fieldErrors: fieldErrors);
    }

    // Pas de corps JSON (timeout, réseau, etc.)
    final message = _statusMessage(code) ?? e.message ?? 'Erreur réseau. Vérifiez votre connexion.';
    return ApiException(message, statusCode: code);
  }

  /// Extrait la première erreur par champ depuis le bloc `details`.
  Map<String, String>? _extractFieldErrors(dynamic details) {
    if (details is! Map) return null;
    final result = <String, String>{};
    for (final entry in details.entries) {
      final key = entry.key as String;
      if (key == 'detail' || key == 'non_field_errors') continue;
      final val = entry.value;
      String msg;
      if (val is List && val.isNotEmpty) {
        msg = val.first.toString();
      } else {
        msg = val.toString();
      }
      result[key] = msg;
    }
    return result.isEmpty ? null : result;
  }

  String? _statusMessage(int? code) => switch (code) {
    400 => 'Données invalides.',
    401 => 'Session expirée. Reconnectez-vous.',
    403 => 'Vous n\'avez pas les droits pour cette action.',
    404 => 'Ressource introuvable.',
    409 => 'Cette ressource existe déjà.',
    429 => 'Trop de tentatives. Réessayez dans un moment.',
    500 => 'Erreur serveur. Réessayez plus tard.',
    _   => null,
  };
}

/// Intercepteur d'authentification — ajoute le Bearer token et gère le refresh.
class _AuthInterceptor extends Interceptor {
  final ApiService _api;
  _AuthInterceptor(this._api);

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await StorageService.getAccessToken();
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      final refresh = await StorageService.getRefreshToken();
      if (refresh != null) {
        try {
          final data = await _api.refreshToken(refresh);
          final newAccess = data['access'] as String;
          await StorageService.saveTokens(
            access: newAccess,
            refresh: data['refresh'] as String? ?? refresh,
          );
          // Retry original request
          final opts = err.requestOptions
            ..headers['Authorization'] = 'Bearer $newAccess';
          final response = await _api._dio.fetch(opts);
          handler.resolve(response);
          return;
        } catch (_) {
          await StorageService.clearTokens();
        }
      }
    }
    handler.next(err);
  }
}
