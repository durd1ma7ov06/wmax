import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';

class SurveyScreen extends StatefulWidget {
  final String surveyId;
  final PatientSummary patient;
  final bool isUzbek;
  final Future<Map<String, dynamic>> Function(String surveyId)? surveyLoader;
  final Future<Map<String, dynamic>> Function({
    required String surveyId,
    required String patientId,
    required Map<String, dynamic> answers,
    Map<String, int>? perQuestionMs,
    double? score,
  })? submitHandler;

  const SurveyScreen({
    super.key,
    required this.surveyId,
    required this.patient,
    required this.isUzbek,
    this.surveyLoader,
    this.submitHandler,
  });

  @override
  State<SurveyScreen> createState() => _SurveyScreenState();
}

class _SurveyScreenState extends State<SurveyScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _surveyData;

  int _currentIndex = 0;
  final Map<String, dynamic> _answers = {};
  final Map<String, int> _perQuestionMs = {};
  DateTime? _questionEnterTime;

  bool _isSubmitting = false;
  bool _submitted = false;

  bool get uz => widget.isUzbek;
  String _t(String uzText, String ruText) => uz ? uzText : ruText;

  @override
  void initState() {
    super.initState();
    _loadSurvey();
  }

  Future<void> _loadSurvey() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = widget.surveyLoader != null
          ? await widget.surveyLoader!(widget.surveyId)
          : await ApiService.fetchSurvey(widget.surveyId);
      if (!mounted) return;
      setState(() {
        _surveyData = data;
        _isLoading = false;
        _questionEnterTime = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _questionItems {
    final questions = _surveyData?['questions'];
    if (questions is Map<String, dynamic> && questions['items'] is List) {
      return (questions['items'] as List).whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  String get _surveyTitle {
    final questions = _surveyData?['questions'];
    if (questions is Map<String, dynamic>) {
      final t = uz ? questions['title_uz'] : questions['title_ru'];
      if (t != null && t.toString().isNotEmpty) return t.toString();
    }
    final tUz = _surveyData?['title_uz'];
    final tRu = _surveyData?['title_ru'];
    if (uz && tUz != null && tUz.toString().isNotEmpty) return tUz.toString();
    if (!uz && tRu != null && tRu.toString().isNotEmpty) return tRu.toString();
    return _t('Salomatlik so\'rovnomasi', 'Клинический опрос');
  }

  String get _surveyDescription {
    final questions = _surveyData?['questions'];
    if (questions is Map<String, dynamic>) {
      final d = uz ? questions['description_uz'] : questions['description_ru'];
      if (d != null && d.toString().isNotEmpty) return d.toString();
    }
    return _t(
      'Klinik monitoring va xavf darajasini baholash uchun qisqa savollarga javob bering.',
      'Ответьте на несколько коротких вопросов для оценки вашего состояния.',
    );
  }

  void _recordTimeForCurrentQuestion() {
    if (_questionEnterTime != null && _currentIndex < _questionItems.length) {
      final q = _questionItems[_currentIndex];
      final qId = q['id']?.toString() ?? 'q_$_currentIndex';
      final elapsed = DateTime.now().difference(_questionEnterTime!).inMilliseconds;
      _perQuestionMs[qId] = (_perQuestionMs[qId] ?? 0) + elapsed;
    }
    _questionEnterTime = DateTime.now();
  }

  void _handleOptionSelect(String questionId, Map<String, dynamic> option) {
    setState(() {
      _answers[questionId] = option['id'];
    });
  }

  Future<void> _submitSurvey() async {
    _recordTimeForCurrentQuestion();

    final items = _questionItems;
    // Calculate total clinical score
    double totalScore = 0;
    for (final q in items) {
      final qId = q['id']?.toString() ?? '';
      final selectedOptId = _answers[qId];
      final options = (q['options'] as List?)?.whereType<Map<String, dynamic>>() ?? [];
      for (final opt in options) {
        if (opt['id'] == selectedOptId) {
          final s = opt['score'];
          if (s is num) totalScore += s.toDouble();
          break;
        }
      }
    }

    setState(() => _isSubmitting = true);

    try {
      if (widget.submitHandler != null) {
        await widget.submitHandler!(
          surveyId: widget.surveyId,
          patientId: widget.patient.id,
          answers: _answers,
          perQuestionMs: _perQuestionMs,
          score: totalScore,
        );
      } else {
        await ApiService.submitSurvey(
          surveyId: widget.surveyId,
          patientId: widget.patient.id,
          answers: _answers,
          perQuestionMs: _perQuestionMs,
          score: totalScore,
        );
      }

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitted = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          _surveyTitle,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(_submitted),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorView()
              : _submitted
                  ? _buildSuccessView()
                  : _buildQuestionnaireView(),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFEF4444)),
            const SizedBox(height: 12),
            Text(
              _t("So'rovnomani yuklab bo'lmadi", "Не удалось загрузить опрос"),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadSurvey,
              child: Text(_t("Qayta urinish", "Повторить")),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF10B981),
                size: 48,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _t("Rahmat! Javoblar qabul qilindi", "Спасибо! Ответы приняты"),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                "Sizning javoblaringiz tahlil qilinib, shifokor nazorat paneliga uzatildi. Salomatligingiz doimiy himoyada!",
                "Ваши ответы переданы лечащему врачу. Мониторинг продолжается в штатном режиме.",
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                _t("Bosh sahifaga qaytish", "Вернуться на главную"),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionnaireView() {
    final items = _questionItems;
    if (items.isEmpty) {
      return Center(
        child: Text(_t("Savollar mavjud emas", "Вопросы не найдены")),
      );
    }

    final total = items.length;
    final currentQ = items[_currentIndex];
    final qId = currentQ['id']?.toString() ?? 'q_$_currentIndex';
    final qText = (uz ? currentQ['text_uz'] : currentQ['text_ru'])?.toString() ?? '';
    final options = (currentQ['options'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];
    final selectedOptionId = _answers[qId];

    final isFirst = _currentIndex == 0;
    final isLast = _currentIndex == total - 1;
    final hasAnsweredCurrent = selectedOptionId != null;

    return Column(
      children: [
        // Progress header
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _t('Savol ${_currentIndex + 1} dan $total', 'Вопрос ${_currentIndex + 1} из $total'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  Text(
                    '${((_currentIndex + 1) / total * 100).toInt()}%',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (_currentIndex + 1) / total,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0284C7)),
                  minHeight: 6,
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isFirst) ...[
                  Text(
                    _surveyDescription,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF64748B),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        qText,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 18),

                      ...options.map((opt) {
                        final optId = opt['id']?.toString() ?? '';
                        final optText = (uz ? opt['text_uz'] : opt['text_ru'])?.toString() ?? '';
                        final isSelected = selectedOptionId == optId;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            onTap: () => _handleOptionSelect(qId, opt),
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected ? const Color(0xFF3B82F6) : const Color(0xFFE2E8F0),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                    color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF94A3B8),
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      optText,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                        color: isSelected ? const Color(0xFF1E3A8A) : const Color(0xFF1E293B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Navigation Footer
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Row(
            children: [
              if (!isFirst) ...[
                OutlinedButton(
                  onPressed: () {
                    _recordTimeForCurrentQuestion();
                    setState(() => _currentIndex--);
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  child: const Icon(Icons.arrow_back_rounded, color: Color(0xFF475569)),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed: !hasAnsweredCurrent || _isSubmitting
                      ? null
                      : () {
                          if (isLast) {
                            _submitSurvey();
                          } else {
                            _recordTimeForCurrentQuestion();
                            setState(() => _currentIndex++);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isLast ? const Color(0xFF10B981) : const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE2E8F0),
                    disabledForegroundColor: const Color(0xFF94A3B8),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          isLast
                              ? _t("Yakunlash va yuborish", "Завершить и отправить")
                              : _t("Keyingisi", "Далее"),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
