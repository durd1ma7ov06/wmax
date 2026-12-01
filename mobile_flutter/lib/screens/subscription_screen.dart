import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';

class SubscriptionScreen extends StatefulWidget {
  final PatientSummary? patient;
  final bool isUzbek;
  final Future<Map<String, dynamic>> Function({String? patientId})? subscriptionLoader;
  final Future<Map<String, dynamic>> Function()? plansLoader;
  final Future<Map<String, dynamic>> Function({
    required String plan,
    String provider,
    String? patientId,
    String? cardToken,
  })? subscribeHandler;

  const SubscriptionScreen({
    super.key,
    this.patient,
    required this.isUzbek,
    this.subscriptionLoader,
    this.plansLoader,
    this.subscribeHandler,
  });

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _subscription;
  Map<String, dynamic> _plans = {};

  String _selectedPlan = 'premium';
  String _selectedProvider = 'payme';
  bool _isSubmitting = false;

  bool get uz => widget.isUzbek;

  @override
  void initState() {
    super.initState();
    _loadBillingData();
  }

  Future<void> _loadBillingData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final pid = widget.patient?.id;
      final subFuture = widget.subscriptionLoader != null
          ? widget.subscriptionLoader!(patientId: pid)
          : ApiService.fetchSubscription(patientId: pid);
      final plansFuture = widget.plansLoader != null
          ? widget.plansLoader!()
          : ApiService.fetchBillingPlans();

      final results = await Future.wait([subFuture, plansFuture]);
      if (!mounted) return;

      setState(() {
        _subscription = results[0];
        _plans = results[1];
        final currentPlan = _subscription?['plan']?.toString() ?? 'free';
        _selectedPlan = currentPlan == 'free' ? 'premium' : currentPlan;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _getPlanPrice(String code, String fallback) {
    final p = _plans[code];
    if (p is Map && p['price_uzs'] is num) {
      final num price = p['price_uzs'];
      if (price == 0) return uz ? "0 so'm / umrbod" : "0 сум / навсегда";
      return uz ? "${price.toInt()} so'm / oyiga" : "${price.toInt()} сум / месяц";
    }
    return fallback;
  }

  Future<void> _handleSubscribe() async {
    setState(() => _isSubmitting = true);
    try {
      if (widget.subscribeHandler != null) {
        await widget.subscribeHandler!(
          plan: _selectedPlan,
          provider: _selectedProvider,
          patientId: widget.patient?.id,
        );
      } else {
        await ApiService.subscribePlan(
          plan: _selectedPlan,
          provider: _selectedProvider,
          patientId: widget.patient?.id,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            uz
                ? "Tarif muvaffaqiyatli faollashtirildi!"
                : "Тариф успешно активирован!",
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
      await _loadBillingData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          uz ? "Tariflar va Obuna" : "Тарифы и Подписка",
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 48, color: Color(0xFFEF4444)),
                    const SizedBox(height: 12),
                    Text(
                      uz
                          ? "Ma'lumotlarni yuklab bo'lmadi"
                          : "Не удалось загрузить данные",
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _loadBillingData,
                      child: Text(uz ? "Qayta urinish" : "Повторить"),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadBillingData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildCurrentSubscriptionCard(),
                    const SizedBox(height: 20),
                    Text(
                      uz ? "Mavjud tarif rejalari" : "Доступные тарифные планы",
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildPlanOption(
                      code: 'free',
                      title: uz ? "Free (Baza)" : "Free (Базовый)",
                      price: _getPlanPrice('free', uz ? "0 so'm / umrbod" : "0 сум / навсегда"),
                      desc: uz
                          ? "Asosiy fiziologik monitoring, soat ulanishi va SOS signali"
                          : "Базовый мониторинг, подключение часов и сигнал SOS",
                      color: const Color(0xFF64748B),
                      features: [
                        uz ? "24/7 Telemetriya qabuli" : "Приём телеметрии 24/7",
                        uz ? "SOS favqulodda tugmasi" : "Кнопка SOS",
                        uz ? "Kritik qizil ogohlantirishlar" : "Критические оповещения",
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildPlanOption(
                      code: 'premium',
                      title: uz ? "Premium (Tahliliy)" : "Premium (Аналитический)",
                      price: _getPlanPrice('premium', uz ? "59,000 so'm / oyiga" : "59 000 сум / месяц"),
                      desc: uz
                          ? "AI 72-soatlik prognoz, dori ta'siri, to'liq tarix va PDF xulosalar"
                          : "AI прогноз на 72ч, отклик на лекарства, полная история и PDF",
                      color: const Color(0xFF3B82F6),
                      badge: uz ? "Tavsiya etiladi" : "Рекомендуется",
                      features: [
                        uz ? "Barcha Free imkoniyatlari" : "Все функции Free",
                        uz ? "AI 72-soatlik xavf prognozi" : "AI прогноз риска на 72ч",
                        uz ? "Dori vositalarining ta'siri tahlili" : "Анализ отклика на лекарства",
                        uz ? "Shifokor uchun PDF klinik hisobot" : "Клинический PDF-отчет для врача",
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildPlanOption(
                      code: 'premium_doc',
                      title: uz
                          ? "Premium + Shifokor"
                          : "Premium + Врач",
                      price: _getPlanPrice('premium_doc', uz ? "249,000 so'm / oyiga" : "249 000 сум / месяц"),
                      desc: uz
                          ? "Navbatchi kardiolog doimiy nazorati va qizil signalda 15 daqiqada shifokor qo'ng'irog'i"
                          : "Постоянный контроль кардиолога и звонок врача при красном сигнале",
                      color: const Color(0xFF10B981),
                      features: [
                        uz ? "Barcha Premium imkoniyatlari" : "Все функции Premium",
                        uz ? "Shaxsiy kardiolog doimiy nazorati" : "Постоянный контроль кардиолога",
                        uz ? "Kritik holatda 15 daqiqada qo'ng'iroq" : "Звонок врача при критическом статусе",
                        uz ? "Klinik davolash rejasini moslashtirish" : "Коррекция плана лечения",
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      uz ? "To'lov tizimi" : "Способ оплаты",
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildProviderSelector(),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _isSubmitting ? null : _handleSubscribe,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              uz ? "Tarifni tasdiqlash" : "Подтвердить выбор",
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildCurrentSubscriptionCard() {
    final sub = _subscription;
    final planName = sub?['plan_name']?.toString() ?? 'Free (Baza)';
    final isTrial = sub?['is_trial'] == true;
    final daysLeft = sub?['trial_days_left'] as int? ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                uz ? "Joriy tarif holati" : "Текущая подписка",
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isTrial
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                      : const Color(0xFF10B981).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isTrial
                      ? (uz ? "Sinov davri: $daysLeft kun qoldi" : "Пробный: $daysLeft дн.")
                      : (uz ? "Faol" : "Активна"),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isTrial ? const Color(0xFFFBBF24) : const Color(0xFF34D399),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.workspace_premium_rounded,
                  color: Color(0xFFF59E0B), size: 28),
              const SizedBox(width: 10),
              Text(
                planName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            uz
                ? "SOS tugmasi va kritik ogohlantirishlar har doim bepul va uzluksiz ishlaydi."
                : "Кнопка SOS и экстренные оповещения всегда бесплатны и непрерывны.",
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanOption({
    required String code,
    required String title,
    required String price,
    required String desc,
    required Color color,
    required List<String> features,
    String? badge,
  }) {
    final isSelected = _selectedPlan == code;

    return GestureDetector(
      onTap: () => setState(() => _selectedPlan = code),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected ? color : const Color(0xFFCBD5E1),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              price,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              desc,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            ...features.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(Icons.check_rounded, size: 14, color: color),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        f,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProviderSelector() {
    final providers = [
      {'id': 'payme', 'name': 'Payme'},
      {'id': 'click', 'name': 'Click'},
      {'id': 'uzum', 'name': 'Uzum Bank'},
    ];

    return Row(
      children: providers.map((p) {
        final isSelected = _selectedProvider == p['id'];
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedProvider = p['id']!),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFEFF6FF) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF3B82F6)
                      : const Color(0xFFE2E8F0),
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: Center(
                child: Text(
                  p['name']!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
