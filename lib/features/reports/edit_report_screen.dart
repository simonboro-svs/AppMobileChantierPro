import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_theme.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/models/report.dart';
import '../../core/models/member.dart';
import '../../shared/navigation/app_router.dart';

class EditReportScreen extends ConsumerStatefulWidget {
  final int reportId;
  const EditReportScreen({super.key, required this.reportId});

  @override
  ConsumerState<EditReportScreen> createState() => _EditReportScreenState();
}

class _EditReportScreenState extends ConsumerState<EditReportScreen> {
  ReportDetail? _report;
  final _titleCtrl = TextEditingController();

  List<Team> _teams     = [];
  Team?      _selectedTeam;
  bool       _loading   = true;
  bool       _saving    = false;
  String?    _error;

  // Sections modifiables (copie mutable)
  List<ReportSection> _sections = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);
      final results = await Future.wait([
        api.getReport(widget.reportId),
        api.getTeams(),
      ]);
      final report = results[0] as ReportDetail;
      final teams  = results[1] as List<Team>;
      if (mounted) {
        setState(() {
          _report   = report;
          _teams    = teams;
          _titleCtrl.text = report.title;
          _sections = List.from(report.sections);
          _selectedTeam = teams.where((t) => t.name == report.teamName).firstOrNull;
          _loading  = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      _snack('Le titre est obligatoire.');
      return;
    }
    final router = ref.read(routerProvider); // capturer avant tout await
    setState(() { _saving = true; _error = null; });
    try {
      final api = ref.read(apiServiceProvider);
      await api.updateReport(widget.reportId, {
        'title':   _titleCtrl.text.trim(),
        if (_selectedTeam != null) 'team': _selectedTeam!.id,
        'content': {
          'sections': _sections.map((s) => s.toJson()).toList(),
        },
      });
      if (mounted) {
        _snack('Rapport enregistré !', success: true);
        router.pop(true);
      }
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString(); });
    }
  }

  void _updateFieldValue(String sectionId, String fieldId, dynamic value) {
    setState(() {
      _sections = _sections.map((s) {
        if (s.id != sectionId) return s;
        return ReportSection(
          id: s.id, title: s.title, order: s.order,
          required: s.required, isCustom: s.isCustom,
          fields: s.fields.map((f) {
            if (f.id != fieldId) return f;
            return f.copyWith(value: value);
          }).toList(),
        );
      }).toList();
    });
  }

  void _snack(String msg, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: Colors.white, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ]),
      backgroundColor: success ? AppColors.success : AppColors.error,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 18),
          onPressed: () => ref.read(routerProvider).pop(),
          color: AppColors.foreground,
        ),
        title: const Text('Modifier le rapport', style: TextStyle(fontSize: 16)),
        actions: [
          if (!_loading && _report != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_rounded, size: 18),
                label: const Text('Enregistrer', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null && _report == null
              ? Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 40, color: AppColors.error),
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: AppColors.error)),
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: _load, child: const Text('Réessayer')),
                  ],
                ))
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Error banner
                      if (_error != null) ...[
                        _ErrorBanner(message: _error!),
                        const SizedBox(height: 16),
                      ],

                      // ── Informations ─────────────────────────────────
                      _SectionContainer(
                        title: 'Informations',
                        icon: Icons.info_outline_rounded,
                        child: Column(
                          children: [
                            TextField(
                              controller: _titleCtrl,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Titre du rapport',
                                prefixIcon: Icon(Icons.title_rounded, size: 18),
                              ),
                            ),
                            if (_teams.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              DropdownButtonFormField<Team?>(
                                value: _selectedTeam,
                                decoration: const InputDecoration(
                                  labelText: 'Équipe (optionnel)',
                                  prefixIcon: Icon(Icons.group_outlined, size: 18),
                                ),
                                items: [
                                  const DropdownMenuItem(value: null, child: Text('Aucune équipe')),
                                  ..._teams.map((t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(t.name),
                                  )),
                                ],
                                onChanged: (t) => setState(() => _selectedTeam = t),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ── Sections ─────────────────────────────────────
                      ..._sections.asMap().entries.map((entry) {
                        final idx     = entry.key;
                        final section = entry.value;
                        return _EditableSectionCard(
                          section: section,
                          index: idx + 1,
                          reportId: widget.reportId,
                          onFieldChanged: (fid, val) =>
                              _updateFieldValue(section.id, fid, val),
                        );
                      }),
                    ],
                  ),
                ),
    );
  }
}

// ── Editable section ──────────────────────────────────────────────────────────

class _EditableSectionCard extends StatelessWidget {
  final ReportSection section;
  final int index;
  final int reportId;
  final void Function(String fieldId, dynamic value) onFieldChanged;

  const _EditableSectionCard({
    required this.section,
    required this.index,
    required this.reportId,
    required this.onFieldChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E40AF), Color(0xFF3B82F6)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
            ),
            child: Row(children: [
              Container(
                width: 24, height: 24,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$index',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  section.title,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
            ]),
          ),

          // Fields
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: section.fields.asMap().entries.map((e) {
                final isLast = e.key == section.fields.length - 1;
                return Column(
                  children: [
                    _EditableField(
                      field: e.value,
                      reportId: reportId,
                      onChanged: (val) => onFieldChanged(e.value.id, val),
                    ),
                    if (!isLast) const Divider(height: 24),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditableField extends ConsumerStatefulWidget {
  final ReportField field;
  final int reportId;
  final void Function(dynamic) onChanged;
  const _EditableField({required this.field, required this.reportId, required this.onChanged});

  @override
  ConsumerState<_EditableField> createState() => _EditableFieldState();
}

class _EditableFieldState extends ConsumerState<_EditableField> {
  late TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _valueAsString(widget.field.value));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _valueAsString(dynamic v) {
    if (v == null) return '';
    if (v is List) return '';
    return v.toString();
  }

  bool get _supportsVoice => widget.field.type == 'text' || widget.field.type == 'textarea';

  void _openVoice() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => _VoiceInputSheet(
        onTranscribed: (text) {
          if (text.isNotEmpty && mounted) {
            final current = _ctrl.text;
            _ctrl.text = current.isEmpty ? text : '$current $text';
            _ctrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _ctrl.text.length),
            );
            widget.onChanged(_ctrl.text);
          }
        },
        onConfirm: () {
          if (mounted) Navigator.of(context).pop();
        },
        transcribeFn: (file) async {
          final res = await ref.read(apiServiceProvider).transcribeAudio(
            widget.reportId,
            file,
            addAsComment: false,
          );
          return res['transcript'] as String? ?? '';
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.field;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text(
            f.label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted),
          ),
          if (f.required)
            const Text(' *', style: TextStyle(fontSize: 12, color: AppColors.error)),
          const Spacer(),
          if (_supportsVoice)
            GestureDetector(
              onTap: _openVoice,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F3FF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mic_rounded, size: 12, color: Color(0xFF7C3AED)),
                    SizedBox(width: 3),
                    Text('Voix', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF7C3AED))),
                  ],
                ),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        _buildInput(f),
        if (f.helpText != null && f.helpText!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(f.helpText!, style: const TextStyle(fontSize: 11, color: AppColors.mutedLight)),
        ],
      ],
    );
  }

  Widget _buildInput(ReportField f) {
    switch (f.type) {
      case 'textarea':
        return TextField(
          controller: _ctrl,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: f.placeholder ?? ''),
          onChanged: widget.onChanged,
        );

      case 'number':
        return TextField(
          controller: _ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(hintText: f.placeholder ?? ''),
          onChanged: (v) => widget.onChanged(num.tryParse(v)),
        );

      case 'date':
        return GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: DateTime.tryParse(_ctrl.text) ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              final s = picked.toIso8601String().split('T').first;
              _ctrl.text = s;
              widget.onChanged(s);
            }
          },
          child: AbsorbPointer(
            child: TextField(
              controller: _ctrl,
              decoration: const InputDecoration(
                hintText: 'JJ/MM/AAAA',
                suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
              ),
            ),
          ),
        );

      case 'select':
        final value = f.value is String ? f.value as String? : null;
        return DropdownButtonFormField<String>(
          value: f.options.contains(value) ? value : null,
          decoration: const InputDecoration(),
          hint: const Text('Sélectionner…'),
          items: f.options.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
          onChanged: widget.onChanged,
        );

      case 'radio':
        final selected = f.value is String ? f.value as String? : null;
        return Column(
          children: f.options.map((opt) {
            return RadioListTile<String>(
              value: opt,
              groupValue: selected,
              title: Text(opt, style: const TextStyle(fontSize: 13)),
              contentPadding: EdgeInsets.zero,
              dense: true,
              onChanged: widget.onChanged,
            );
          }).toList(),
        );

      case 'checklist':
        final checked = (f.value is List)
            ? (f.value as List).map((e) => e.toString()).toSet()
            : <String>{};
        return Column(
          children: f.options.map((opt) {
            final isChecked = checked.contains(opt);
            return CheckboxListTile(
              value: isChecked,
              title: Text(opt, style: const TextStyle(fontSize: 13)),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) {
                final next = Set<String>.from(checked);
                if (v == true) { next.add(opt); } else { next.remove(opt); }
                widget.onChanged(next.toList());
              },
            );
          }).toList(),
        );

      default: // text
        return TextField(
          controller: _ctrl,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: f.placeholder ?? ''),
          onChanged: widget.onChanged,
        );
    }
  }
}

// ── Section container ─────────────────────────────────────────────────────────

class _SectionContainer extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _SectionContainer({required this.title, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 30, height: 30,
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 16, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.foreground)),
          ]),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.error),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 13, color: AppColors.error))),
      ]),
    );
  }
}

// ── Voice input bottom sheet ──────────────────────────────────────────────────

class _VoiceInputSheet extends StatefulWidget {
  final Future<String> Function(File) transcribeFn;
  final void Function(String) onTranscribed;
  final VoidCallback onConfirm;

  const _VoiceInputSheet({
    required this.transcribeFn,
    required this.onTranscribed,
    required this.onConfirm,
  });

  @override
  State<_VoiceInputSheet> createState() => _VoiceInputSheetState();
}

class _VoiceInputSheetState extends State<_VoiceInputSheet>
    with SingleTickerProviderStateMixin {
  final _recorder = AudioRecorder();
  bool _recording  = false;
  bool _processing = false;
  String? _transcript;
  String? _error;
  String? _audioPath;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  late AnimationController _pulseCtrl;
  late Animation<double>   _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      setState(() => _error = 'Permission microphone refusée.');
      return;
    }
    final dir  = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _elapsed = Duration.zero;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
    setState(() { _recording = true; _transcript = null; _error = null; _audioPath = path; });
  }

  Future<void> _stopAndTranscribe() async {
    _timer?.cancel();
    final path = await _recorder.stop();
    setState(() { _recording = false; _processing = true; });
    try {
      final file = File(path ?? _audioPath ?? '');
      final text = await widget.transcribeFn(file);
      setState(() { _transcript = text; _processing = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _processing = false; });
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),
          const Row(children: [
            Icon(Icons.mic_rounded, size: 20, color: Color(0xFF7C3AED)),
            SizedBox(width: 8),
            Text('Dicter le champ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.foreground)),
          ]),
          const SizedBox(height: 4),
          const Text('Parlez clairement — Fish Audio transcrit automatiquement', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 24),

          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error))),
              ]),
            ),
            const SizedBox(height: 16),
          ],

          if (_recording) ...[
            ScaleTransition(
              scale: _pulseAnim,
              child: Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFF3B30).withValues(alpha: 0.15),
                ),
                child: const Icon(Icons.mic_rounded, size: 36, color: Color(0xFFFF3B30)),
              ),
            ),
            const SizedBox(height: 12),
            Text(_formatDuration(_elapsed), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.foreground)),
            const SizedBox(height: 4),
            const Text('Enregistrement…', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF3B30),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _stopAndTranscribe,
                icon: const Icon(Icons.stop_rounded, size: 18),
                label: const Text('Arrêter et transcrire', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ]
          else if (_processing) ...[
            const CircularProgressIndicator(color: Color(0xFF7C3AED)),
            const SizedBox(height: 16),
            const Text('Transcription en cours…', style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ]
          else if (_transcript != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.3)),
              ),
              child: Text(_transcript!, style: const TextStyle(fontSize: 13, color: AppColors.foreground, height: 1.5)),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () { setState(() { _transcript = null; _elapsed = Duration.zero; }); _startRecording(); },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Ré-enregistrer'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    if (mounted) {
                      widget.onTranscribed(_transcript!);
                      widget.onConfirm();
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Insérer', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]
          else ...[
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
              ),
              child: const Icon(Icons.mic_none_rounded, size: 36, color: Color(0xFF7C3AED)),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _startRecording,
                icon: const Icon(Icons.mic_rounded, size: 18),
                label: const Text('Commencer l\'enregistrement', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
