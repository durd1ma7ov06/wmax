import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../api/patient_record_api.dart';
import '../models/models.dart';
import '../widgets/wmax_3d_icon.dart';
import '../widgets/wmax_surface.dart';

/// Patient-scoped, ephemeral assistant. Clinical records remain on the server;
/// this route never persists conversations or carries them to another patient.
class PatientAssistantScreen extends StatefulWidget {
  final PatientSummary patient;
  final bool isUzbek;
  final PatientRecordApi? api;
  final bool embedded;

  const PatientAssistantScreen({
    super.key,
    required this.patient,
    required this.isUzbek,
    this.api,
    this.embedded = false,
  });

  @override
  State<PatientAssistantScreen> createState() => _PatientAssistantScreenState();
}

class _PatientAssistantScreenState extends State<PatientAssistantScreen> {
  late PatientRecordApi _api;
  final _draft = TextEditingController();
  final _messagesScroll = ScrollController();
  final _analysisScroll = ScrollController();
  final List<Map<String, String>> _messages = [];
  Map<String, dynamic>? _analysis;
  String? _analysisError;
  String? _chatError;
  String? _explanation;
  String? _explanationError;
  bool _explanationBusy = false;
  bool _analysisBusy = false;
  bool _chatBusy = false;
  bool _chatSelected = false;
  bool _contextConsent = false;
  int _generation = 0;

  String _t(String uz, String ru) => widget.isUzbek ? uz : ru;
  String get _language => widget.isUzbek ? 'uz' : 'ru';

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? PatientRecordApi();
  }

  @override
  void didUpdateWidget(covariant PatientAssistantScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api) _api = widget.api ?? PatientRecordApi();
    if (widget.patient.id != oldWidget.patient.id ||
        widget.api != oldWidget.api) {
      _generation++;
      _analysis = null;
      _explanation = null;
      _explanationError = null;
      _explanationBusy = false;
      _analysisError = null;
      _chatError = null;
      _analysisBusy = false;
      _chatBusy = false;
      _messages.clear();
      _draft.clear();
      _chatSelected = false;
      _contextConsent = false;
    } else if (widget.isUzbek != oldWidget.isUzbek) {
      // An old-language response must not replace a newly requested summary.
      _generation++;
      _analysis = null;
      _explanation = null;
      _explanationError = null;
      _explanationBusy = false;
      _analysisError = null;
      _analysisBusy = false;
      _chatBusy = false;
    }
  }

  @override
  void dispose() {
    _generation++;
    _draft.dispose();
    _messagesScroll.dispose();
    _analysisScroll.dispose();
    super.dispose();
  }

  String _failure(Object error) {
    if (error is SessionExpiredException ||
        error is PatientRecordApiException && error.statusCode == 401) {
      return _t(
        'Sessiya tugadi. Qayta kiring.',
        'Сессия истекла. Войдите заново.',
      );
    }
    if (error is PatientRecordApiException && error.statusCode == 403) {
      return _t(
        'Bu bemorning ma’lumotlariga kirish ruxsati yo‘q.',
        'Нет доступа к данным этого пациента.',
      );
    }
    if (error is PatientRecordApiException && error.statusCode == 402) {
      return _t(
        'Bu AI xizmati uchun obuna talab qilinadi.',
        'Для этого сервиса AI требуется подписка.',
      );
    }
    if (error is PatientRecordApiException && error.statusCode == 503) {
      return _t(
        'AI hozir javob bera olmayapti. Keyinroq qayta urinib ko‘ring.',
        'AI сейчас недоступен. Попробуйте позже.',
      );
    }
    return _t(
      'Ma’lumot yuklanmadi. Ulanishni tekshirib, qayta urinib ko‘ring.',
      'Не удалось загрузить данные. Проверьте соединение и повторите.',
    );
  }

  Future<void> _loadAnalysis() async {
    if (_analysisBusy) return;
    final generation = _generation;
    final patientId = widget.patient.id;
    setState(() {
      _analysisBusy = true;
      _analysisError = null;
      _explanation = null;
      _explanationError = null;
    });
    try {
      final result = await _api.fetchAnalysis(patientId, language: _language);
      if (!mounted || generation != _generation) return;
      if (result['summary'] is! String || result['source'] != 'observed_data') {
        throw const FormatException('Missing observed summary');
      }
      setState(() => _analysis = result);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _analysisError = _failure(error));
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _analysisBusy = false);
      }
    }
  }

  Future<void> _send() async {
    final message = _draft.text.trim();
    if (_chatBusy ||
        message.isEmpty ||
        message.length > 2000 ||
        !_contextConsent) {
      return;
    }
    final generation = _generation;
    final patientId = widget.patient.id;
    final history = _messages
        .skip(_messages.length > 8 ? _messages.length - 8 : 0)
        .map((turn) {
          final content = turn['content']!;
          return {
            'role': turn['role']!,
            'content': content.length > 2000
                ? content.substring(0, 2000)
                : content,
          };
        })
        .toList();
    setState(() {
      _chatBusy = true;
      _chatError = null;
    });
    try {
      final result = await _api.sendChat(
        patientId,
        message: message,
        language: _language,
        history: history,
        contextConsent: _contextConsent,
      );
      if (!mounted || generation != _generation) return;
      final answer = result['answer'];
      // Never manufacture a successful response if the service is unavailable
      // or returns a malformed response.
      if (answer is! String ||
          answer.trim().isEmpty ||
          result['source'] != 'ai') {
        throw const FormatException('Missing assistant response');
      }
      setState(() {
        _messages.addAll([
          {'role': 'user', 'content': message},
          {'role': 'assistant', 'content': answer.trim()},
        ]);
        if (_messages.length > 20) {
          _messages.removeRange(0, _messages.length - 20);
        }
        _draft.clear();
      });
      _scrollToEnd(generation);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _chatError = _failure(error));
      _scrollToEnd(generation);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _chatBusy = false);
      }
    }
  }

  void _scrollToEnd(int generation, {bool analysis = false}) {
    final controller = analysis ? _analysisScroll : _messagesScroll;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation || !controller.hasClients) {
        return;
      }
      final end = controller.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        controller.jumpTo(end);
      } else {
        controller.animateTo(
          end,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _explainAnalysis() async {
    if (_explanationBusy || !_contextConsent) return;
    final generation = _generation;
    setState(() {
      _explanationBusy = true;
      _explanationError = null;
    });
    try {
      final result = await _api.explainAnalysis(
        widget.patient.id,
        language: _language,
        contextConsent: _contextConsent,
      );
      if (!mounted || generation != _generation) return;
      final answer = result['answer'];
      if (answer is! String ||
          answer.trim().isEmpty ||
          result['source'] != 'ai') {
        throw const FormatException('Missing assistant response');
      }
      setState(() => _explanation = answer.trim());
      _scrollToEnd(generation, analysis: true);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _explanationError = _failure(error));
      _scrollToEnd(generation, analysis: true);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _explanationBusy = false);
      }
    }
  }

  Widget _consentControl() => CheckboxListTile(
    key: const ValueKey('assistant-context-consent'),
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: _contextConsent,
    onChanged: _chatBusy || _explanationBusy
        ? null
        : (value) => setState(() => _contextConsent = value ?? false),
    title: Text(
      _t(
        'Tanlangan bemorning tibbiy ma’lumotlarini AI xizmatiga yuborishga roziman.',
        'Я согласен отправить медицинские данные выбранного пациента сервису AI.',
      ),
      style: const TextStyle(fontSize: 13, height: 1.4),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Scaffold removes consumed keyboard insets from its body MediaQuery.
    // The platform view remains authoritative when this screen is embedded.
    final keyboardOpen =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        View.of(context).viewInsets.bottom > 0;
    final body = SafeArea(
      top: false,
      bottom: !widget.embedded,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              if (!widget.embedded || !keyboardOpen || !_chatSelected)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!widget.embedded) ...[
                        Row(
                          children: [
                            const Wmax3DIcon.tile(
                              Icons.person_rounded,
                              color: Color(0xFF8070DB),
                              size: 32,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.patient.fullName,
                                maxLines: keyboardOpen ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: WmaxSurface.ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (!keyboardOpen || !_chatSelected)
                          const SizedBox(height: 12),
                      ],
                      if (!keyboardOpen || !_chatSelected)
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: false,
                              label: Text(
                                _t('Ma’lumotlar tahlili', 'Обзор данных'),
                              ),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text(_t('AI chat', 'AI-чат')),
                            ),
                          ],
                          selected: {_chatSelected},
                          onSelectionChanged: (value) =>
                              setState(() => _chatSelected = value.first),
                        ),
                    ],
                  ),
                ),
              Expanded(child: _chatSelected ? _chat() : _analysisView()),
              if (_chatSelected) _composer(),
            ],
          ),
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: WmaxSurface.background,
      appBar: AppBar(
        title: Text(_t('Tahlil va AI chat', 'Обзор и AI-чат')),
        backgroundColor: WmaxSurface.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: body,
    );
  }

  Widget _analysisView() {
    final data = _analysis;
    return ListView(
      key: const ValueKey('assistant-analysis-list'),
      controller: _analysisScroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Wmax3DIcon.tile(
                Icons.fact_check_rounded,
                color: Color(0xFF26A799),
                size: 42,
              ),
              const SizedBox(height: 14),
              Text(
                _t('Kuzatuv xulosasi', 'Сводка наблюдений'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: WmaxSurface.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _t(
                  'Saqlangan tibbiy karta va mavjud o‘lchovlar asosidagi izoh. Tashxis yoki kasallik ehtimoli emas.',
                  'Пояснение по медицинской карте и доступным измерениям. Это не диагноз и не вероятность болезни.',
                ),
                style: const TextStyle(color: WmaxSurface.muted, height: 1.5),
              ),
              if (data != null) ...[
                const SizedBox(height: 18),
                SelectableText(
                  data['summary']?.toString() ?? '',
                  key: const ValueKey('assistant-analysis-summary'),
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: WmaxSurface.ink,
                  ),
                ),
                _items(
                  _t('Asos bo‘lgan ma’lumotlar', 'Данные в основе'),
                  data['evidence'],
                ),
                _items(
                  _t('Yetishmayotgan ma’lumotlar', 'Недостающие данные'),
                  data['missing_data'],
                ),
                if (data['limitations'] case final String note)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      note,
                      style: const TextStyle(
                        color: WmaxSurface.muted,
                        height: 1.45,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  _t(
                    'Manba: qayd etilgan ma’lumotlar',
                    'Источник: записанные данные',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: WmaxSurface.muted,
                  ),
                ),
              ],
              if (_analysisError != null) ...[
                const SizedBox(height: 14),
                _error(_analysisError!),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('assistant-analyze'),
                onPressed: _analysisBusy || _explanationBusy
                    ? null
                    : _loadAnalysis,
                icon: _analysisBusy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Wmax3DIcon(Icons.refresh_rounded, size: 20),
                label: Text(
                  _analysisBusy
                      ? _t('Yuklanmoqda…', 'Загрузка…')
                      : data == null
                      ? _t('Xulosani ko‘rish', 'Показать сводку')
                      : _t('Xulosani yangilash', 'Обновить сводку'),
                ),
              ),
            ],
          ),
        ),
        if (data != null) ...[
          const SizedBox(height: 16),
          _surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t('AI izohi', 'Пояснение AI'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: WmaxSurface.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _t(
                    'AI qaydlarni tushuntiradi va yetishmayotgan ma’lumotlarni ajratadi.',
                    'AI пояснит записи и укажет, каких данных не хватает.',
                  ),
                  style: const TextStyle(color: WmaxSurface.muted, height: 1.4),
                ),
                _consentControl(),
                FilledButton.icon(
                  key: const ValueKey('assistant-explain'),
                  onPressed:
                      !_contextConsent || _explanationBusy || _analysisBusy
                      ? null
                      : _explainAnalysis,
                  icon: _explanationBusy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Wmax3DIcon(Icons.auto_awesome_rounded, size: 20),
                  label: Text(
                    _explanationBusy
                        ? _t('AI izoh tayyorlamoqda…', 'AI готовит пояснение…')
                        : _t('AI bilan izohlash', 'Пояснить с AI'),
                  ),
                ),
                if (_explanationError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _error(_explanationError!),
                  ),
                if (_explanation != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _t('AI yaratgan izoh', 'Пояснение, созданное AI'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: WmaxSurface.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    _explanation!,
                    key: const ValueKey('assistant-ai-explanation'),
                    style: const TextStyle(color: WmaxSurface.ink, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _items(String title, dynamic raw) {
    final items = raw is List ? raw.whereType<String>().toList() : <String>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: WmaxSurface.ink,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  ', style: TextStyle(color: WmaxSurface.muted)),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        color: WmaxSurface.ink,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _chat() {
    return ListView(
      key: const ValueKey('assistant-chat-list'),
      controller: _messagesScroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (_messages.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('assistant-clear'),
              onPressed: _chatBusy
                  ? null
                  : () => setState(() {
                      _messages.clear();
                      _chatError = null;
                    }),
              icon: const Wmax3DIcon(Icons.delete_outline_rounded, size: 20),
              label: Text(_t('Suhbatni tozalash', 'Очистить переписку')),
            ),
          ),
        _surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Wmax3DIcon.tile(
                Icons.chat_bubble_outline_rounded,
                color: Color(0xFF8070DB),
                size: 40,
              ),
              const SizedBox(height: 14),
              Text(
                _t(
                  'Tibbiy ma’lumotlar haqida so‘rang',
                  'Спросите о медицинских данных',
                ),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: WmaxSurface.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _t(
                  'AI mavjud kartani tushuntiradi; tashxis qo‘ymaydi va dori buyurmaydi. Oxirgi 10 savol-javob shu oynada vaqtincha saqlanadi.',
                  'AI объясняет имеющуюся карту, не ставит диагноз и не назначает лекарства. Последние 10 вопросов и ответов хранятся временно в этом окне.',
                ),
                style: const TextStyle(color: WmaxSurface.muted, height: 1.5),
              ),
              _consentControl(),
            ],
          ),
        ),
        for (final turn in _messages)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: turn['role'] == 'user'
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: WmaxSurface.decoration(
                  tint: turn['role'] == 'user'
                      ? WmaxSurface.blue
                      : const Color(0xFF8070DB),
                  radius: 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      turn['role'] == 'user'
                          ? _t('Siz', 'Вы')
                          : _t('AI javobi', 'Ответ AI'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: WmaxSurface.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      turn['content']!,
                      style: const TextStyle(
                        color: WmaxSurface.ink,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_chatBusy)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _t('AI javob tayyorlamoqda…', 'AI готовит ответ…'),
                    style: const TextStyle(color: WmaxSurface.muted),
                  ),
                ),
              ],
            ),
          ),
        if (_chatError != null) _error(_chatError!),
      ],
    );
  }

  Widget _composer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE7EDF6))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('assistant-message'),
              controller: _draft,
              enabled: !_chatBusy,
              onChanged: (_) => setState(() {}),
              minLines: 1,
              maxLines:
                  (View.of(context).physicalSize.height -
                              View.of(context).viewInsets.bottom) /
                          View.of(context).devicePixelRatio <
                      360
                  ? 2
                  : 4,
              maxLength: 2000,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                counterText: '',
                hintText: _t('Savolingizni yozing', 'Напишите вопрос'),
                filled: true,
                fillColor: WmaxSurface.background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox.square(
            dimension: 48,
            child: IconButton.filled(
              key: const ValueKey('assistant-send'),
              tooltip: _t('Yuborish', 'Отправить'),
              onPressed:
                  _chatBusy || !_contextConsent || _draft.text.trim().isEmpty
                  ? null
                  : _send,
              icon: const Wmax3DIcon(Icons.arrow_upward_rounded, size: 23),
            ),
          ),
        ],
      ),
    );
  }

  Widget _surface({required Widget child}) => Container(
    padding: const EdgeInsets.all(18),
    decoration: WmaxSurface.decoration(),
    child: child,
  );

  Widget _error(String message) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: WmaxSurface.decoration(
        tint: const Color(0xFFDC2626),
        radius: 14,
      ),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFF991B1B), height: 1.45),
      ),
    ),
  );
}
