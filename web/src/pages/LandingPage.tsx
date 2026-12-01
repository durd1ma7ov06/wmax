import React, { useState } from 'react';
import {
  Activity,
  Heart,
  Stethoscope,
  HeartHandshake,
  ArrowRight,
  Sparkles,
  Zap,
  CheckCircle2,
  PlayCircle,
  ChevronDown,
  Rocket,
  Menu,
  X,
  Shield,
  Clock,
  Radio,
  Watch,
  UserCheck,
} from 'lucide-react';
import type { Lang } from '../i18n';
import { LangSwitcher, ThemeToggle } from '@/components/app/prefs-controls';
import { cn } from '@/lib/utils';
import { PitchChat } from './pitch/PitchChat';

interface LandingPageProps {
  onNavigate: (route: string) => void;
  lang: Lang;
  onOpenLogin: () => void;
}

/** Animated Live ECG Waveform */
function LiveEcgWave({
  state = 'green',
  className = '',
}: {
  state?: 'green' | 'amber' | 'red';
  className?: string;
}) {
  const strokeColor =
    state === 'red'
      ? '#f43f5e'
      : state === 'amber'
      ? '#f59e0b'
      : '#10b981';

  return (
    <div className={cn('relative overflow-hidden h-10 w-full flex items-center', className)}>
      <svg
        className="w-full h-full"
        viewBox="0 0 300 40"
        fill="none"
        preserveAspectRatio="none"
      >
        <path
          d={
            state === 'red'
              ? 'M0,20 L25,20 L33,12 L41,28 L49,20 L62,20 L68,4 L76,36 L84,16 L92,20 L120,20 L128,12 L136,28 L144,20 L157,20 L163,4 L171,36 L179,16 L187,20 L215,20 L223,12 L231,28 L239,20 L252,20 L258,4 L266,36 L274,16 L282,20 L300,20'
              : state === 'amber'
              ? 'M0,20 L40,20 L50,14 L58,26 L66,20 L84,20 L92,7 L102,33 L112,18 L122,20 L170,20 L180,14 L188,26 L196,20 L214,20 L222,7 L232,33 L242,18 L252,20 L300,20'
              : 'M0,20 L55,20 L66,16 L74,24 L82,20 L104,20 L112,8 L122,32 L132,18 L142,20 L200,20 L211,16 L219,24 L227,20 L249,20 L257,8 L267,32 L277,18 L287,20 L300,20'
          }
          stroke={strokeColor}
          strokeWidth="2.2"
          strokeLinecap="round"
          strokeLinejoin="round"
          className="transition-all duration-500"
        />
      </svg>
      <div
        className={cn(
          'pointer-events-none absolute inset-y-0 w-24 bg-gradient-to-r from-transparent via-white/20 to-transparent animate-shimmer',
          state === 'red' ? 'duration-700' : state === 'amber' ? 'duration-1000' : 'duration-1500'
        )}
      />
    </div>
  );
}

export const LandingPage: React.FC<LandingPageProps> = ({
  onNavigate,
  lang,
}) => {
  const [simState, setSimState] = useState<'green' | 'amber' | 'red'>('green');
  const [activeFaq, setActiveFaq] = useState<number | null>(null);
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  const t = {
    uz: {
      navSim: "Simulyator",
      navPillars: "Imkoniyatlar",
      navHow: "Qanday ishlaydi",
      navPlans: "Tariflar",
      navFaq: "Savollar",
      badge: "O'zbekistonda birinchi uzluksiz kardio-telemetriya platformasi",
      heroTitle: "Siz uzoqdasiz.",
      heroHighlight: "Ular yolg'iz emas.",
      heroSub: "Samsung Galaxy Watch 5 va sertifikatlangan datchiklar ota-onangizning puls, SpO₂ va EKG ko'rsatkichlarini 24/7 o'lchaydi. Shaxsiy normadan og'ishlar darhol kardiolog va farzandga yetkaziladi.",
      btnDoctor: "Klinikaga kirish",
      btnRelative: "Bemor va oila portali",
      btnSlides: "Taqdimot",
      stat1: "24/7",
      stat1Label: "Uzluksiz telemetriya",
      stat2: "5 daqiqa",
      stat2Label: "O'lchov oynasi",
      stat3: "Shaxsiy",
      stat3Label: "Individual me'yor",
      stat4: "100%",
      stat4Label: "Klinik shaffoflik",
      
      simBadge: "Interaktiv telemetriya arenasi",
      simTitle: "Aqlli Soat va Klinik Tizim Simulyatori",
      simSub: "Soatdagi o'zgarish qanday qilib darhol kardiolog va farzandga yetib borishini jonli sinab ko'ring",
      simGreen: "Barqaror (Yashil)",
      simAmber: "Diqqat (Sariq)",
      simRed: "Xavf (Qizil)",

      pillarsTitle: "WMAX Klinik Tamoyillari",
      pillarsSub: "Nega oddiy fitnes ilovalari emas, balki tibbiy darajadagi platforma?",
      p1Title: "Shaxsiy Baza Koridorlari",
      p1Desc: "Umumiy shablon raqamlar emas: har bir insonning shaxsiy fiziologik koridori tahlil qilinadi.",
      p2Title: "Uzluksiz Telemetriya va Zaxira",
      p2Desc: "Internet uzilsa ham Galaxy Watch 5 ma'lumotlarni xotirada saqlaydi va aloqa tiklangach to'liq uzatadi.",
      p3Title: "Tibbiy Javobgarlik Shifokorda",
      p3Desc: "AI faqat yordamchi triaj beradi, ammo barcha klinik xulosalar malakali kardiolog tomonidan tasdiqlanadi.",
      p4Title: "Yagona Bemor va Oila Portali",
      p4Desc: "Bemor va oila a'zosi bitta hisob orqali kiradi — o'z holatingiz va ota-onangiz salomatligi bitta ekranda.",

      howTitle: "Tizim Qanday Ishlaydi?",
      howSub: "3 bosqichli uzluksiz himoya zanjiri",
      step1Title: "1. Soat o'lchaydi",
      step1Desc: "Galaxy Watch 5 har 5 daqiqada yurak urishi, qondagi kislorod va harakatni aniq qayd etadi.",
      step2Title: "2. Shifokor kuzatadi",
      step2Desc: "Klinik stansiyada shaxsiy me'yordan chetga chiqishlar ko'rinadi va mas'ul kardiolog darhol nazoratga oladi.",
      step3Title: "3. Oila xotirjam",
      step3Desc: "Farzandlar o'z telefonlarida ota-onasining tinch va barqaror ekanligini ko'rib turadi.",

      plansTitle: "Shakllantirilgan Tariflar",
      plansSub: "Oila a'zolari va tibbiyot markazlari uchun shaffof yechimlar. SOS tugmasi va qizil signal ogohlantirishlari obunadan qat'i nazar har doim bepul va uzluksiz ishlaydi.",
      plan1Title: "Oila / Oddiy",
      plan1Price: "190,000 so'm",
      plan1Per: "/ oyiga",
      plan1Feat: [
        "24/7 Masofaviy telemetriya",
        "Farzandlar uchun yagona mobil portal",
        "Xavfli o'zgarishlarda tezkor SMS va Telegram",
        "Haftalik salomatlik xulosasi",
      ],
      plan2Title: "Shifokor Nazorati (Pro)",
      plan2Price: "380,000 so'm",
      plan2Per: "/ oyiga",
      plan2Feat: [
        "Samsung Galaxy Watch 5 soati taqdim etiladi",
        "Shaxsiy kardiolog doimiy nazorati",
        "Shifokor bilan kelishilgan individual reja",
        "Barcha telemetriya va EKG xulosalari",
      ],
      plan3Title: "Klinikalar uchun",
      plan3Price: "Kelishuv asosida",
      plan3Per: "/ bemor boshiga",
      plan3Feat: [
        "Ko'p shifokorli klinik ish stansiyasi",
        "Kasalxonadan keyingi 30 kunlik monitoring",
        "Bemorlar triaj jurnali va aktiv chaqiruvlar",
        "HIS va CRM integratsiyasi",
      ],
      choosePlan: "Tanlash",
      popular: "Eng ommabop",

      faqTitle: "Ko'p So'raladigan Savollar",
      faqs: [
        {
          q: "Samsung Galaxy Watch 5 qanday o'lchaydi va qanchalik aniq?",
          a: "Samsung BioActive datchigi va optik PPG sensori tibbiy standartlarga mos ravishda puls, qondagi kislorod (SpO2) va EKG parametrlarini yuqori aniqlikda uzluksiz qayd etadi."
        },
        {
          q: "Internet uzilib qolsa o'lchovlar yo'qoladimi?",
          a: "Yo'q, soat ichki flesh-xotirasida barcha o'lchovlar saqlanadi va internet qayta ulanganda avtomatik tarzda klinik serverga yuklanadi."
        },
        {
          q: "Kardiolog qachon aloqaga chiqadi?",
          a: "Agar bemor ko'rsatkichlari shaxsiy me'yordan sezilarli chetga chiqsa yoki sariq/qizil triaj holati yuzaga kelsa, mas'ul kardiolog yoki navbatchi hamshira darhol bemor yoki vasiy bilan bog'lanadi."
        },
        {
          q: "Tez yordam (103) avtomatik chaqiriladimi?",
          a: "Yo'q, WMAX tez tibbiy yordam xizmati o'rnini bosmaydi. Platforma erta ogohlantiradi va zarurat bo'lganda oila hamda shifokorga aniq tibbiy ma'lumot yetkazadi."
        }
      ]
    },
    ru: {
      navSim: "Симулятор",
      navPillars: "Преимущества",
      navHow: "Как работает",
      navPlans: "Тарифы",
      navFaq: "Вопросы",
      badge: "Первая в Узбекистане система непрерывной кардио-телеметрии",
      heroTitle: "Вы далеко.",
      heroHighlight: "Они не одни.",
      heroSub: "Samsung Galaxy Watch 5 круглосуточно измеряет пульс, SpO₂ и ЭКГ ваших родителей. Отклонения от нормы мгновенно передаются кардиологу и семье.",
      btnDoctor: "Кабинет клиники",
      btnRelative: "Портал пациента и семьи",
      btnSlides: "Презентация",
      stat1: "24/7",
      stat1Label: "Телеметрия",
      stat2: "5 минут",
      stat2Label: "Окно измерений",
      stat3: "Личная",
      stat3Label: "Базовая норма",
      stat4: "100%",
      stat4Label: "Прозрачность",

      simBadge: "Интерактивная арена",
      simTitle: "Симулятор Умных Часов и Системы",
      simSub: "Узнайте, как изменения на часах мгновенно доходят до врача и семьи",
      simGreen: "Норма (Зеленый)",
      simAmber: "Внимание (Желтый)",
      simRed: "Опасность (Красный)",

      pillarsTitle: "Клинические Принципы WMAX",
      pillarsSub: "Почему медицинская платформа, а не просто фитнес-трекер?",
      p1Title: "Персональные Коридоры Нормы",
      p1Desc: "Не абстрактные шаблоны: анализируется индивидуальный базовый профиль каждого пациента.",
      p2Title: "Автономия и Локальная Память",
      p2Desc: "При сбоях связи часы накапливают измерения в памяти и выгружают их при первом подключении.",
      p3Title: "Ответственность Врача",
      p3Desc: "ИИ помогает в триаже, но клиническое решение всегда остается за квалифицированным кардиологом.",
      p4Title: "Единый Аккаунт Семьи",
      p4Desc: "Пациент и его дети входят по единому номеру — состояние близких доступно на одном экране.",

      howTitle: "Как Это Работает?",
      howSub: "3-ступенчатая непрерывная цепь безопасности",
      step1Title: "1. Часы измеряют",
      step1Desc: "Galaxy Watch 5 каждые 5 минут оценивает пульс, SpO₂ и двигательную активность.",
      step2Title: "2. Врач наблюдает",
      step2Desc: "В рабочей станции врача видны отклонения от нормы; кардиолог держит ситуацию под контролем.",
      step3Title: "3. Семья спокойна",
      step3Desc: "Дети в мобильном приложении видят статус родителей и спокойны за их здоровье.",

      plansTitle: "Тарифные Планы",
      plansSub: "Прозрачные решения для семей и клиник. Кнопка SOS и экстренные уведомления работают всегда бесплатно.",
      plan1Title: "Семья (Базовый)",
      plan1Price: "190 000 сум",
      plan1Per: "/ месяц",
      plan1Feat: [
        "Круглосуточный телемониторинг",
        "Мобильный портал для близких",
        "SMS и Telegram при отклонениях",
        "Еженедельный отчет о здоровье",
      ],
      plan2Title: "Врачебный надзор (Pro)",
      plan2Price: "380 000 сум",
      plan2Per: "/ месяц",
      plan2Feat: [
        "Предоставляются часы Samsung Galaxy Watch 5",
        "Постоянный надзор персонального кардиолога",
        "Индивидуальный план наблюдения",
        "Полная сводка измерений и ЭКГ",
      ],
      plan3Title: "Для Клиник",
      plan3Price: "По договору",
      plan3Per: "/ за пациента",
      plan3Feat: [
        "Многопользовательская станция врача",
        "30-дневная реабилитация после выписки",
        "Триаж-журнал и активные вызовы",
        "Интеграция с МИС и CRM",
      ],
      choosePlan: "Выбрать",
      popular: "Популярный",

      faqTitle: "Часто Задаваемые Вопросы",
      faqs: [
        {
          q: "Насколько точны датчики Galaxy Watch 5?",
          a: "Датчик BioActive и оптический сенсор сертифицированы для медицинского скрининга и фиксируют пульс и SpO2 с высокой клинической точностью."
        },
        {
          q: "Что произойдет, если пропадет интернет?",
          a: "Часы сохранят все данные во внутренней памяти и передадут на сервер сразу при восстановлении связи."
        },
        {
          q: "Когда врач связывается с пациентом?",
          a: "При возникновении желтого или красного статуса триажа дежурный кардиолог немедленно связывается с пациентом или его близкими."
        },
        {
          q: "Вызывается ли скорая 103 автоматически?",
          a: "Нет, WMAX не заменяет скорую помощь. Система предупреждает о рисках и предоставляет объективные данные врачу и семье."
        }
      ]
    },
    en: {
      navSim: "Simulator",
      navPillars: "Capabilities",
      navHow: "How it works",
      navPlans: "Pricing",
      navFaq: "FAQ",
      badge: "Uzbekistan's First Continuous Cardiac Telemetry Platform",
      heroTitle: "You are away.",
      heroHighlight: "They are not alone.",
      heroSub: "Samsung Galaxy Watch 5 measures your elderly parents' pulse, SpO₂, and ECG 24/7. Baseline deviations instantly notify attending cardiologists and family.",
      btnDoctor: "Clinician Login",
      btnRelative: "Patient & Family Portal",
      btnSlides: "Slides",
      stat1: "24/7",
      stat1Label: "Telemetry",
      stat2: "5 min",
      stat2Label: "Measurement window",
      stat3: "Personal",
      stat3Label: "Baseline norm",
      stat4: "100%",
      stat4Label: "Clinical clarity",

      simBadge: "Interactive Telemetry Arena",
      simTitle: "Smartwatch & Clinical Simulator",
      simSub: "Experience how vital signs flow in real time to clinicians and family",
      simGreen: "Normal (Green)",
      simAmber: "Attention (Amber)",
      simRed: "Critical (Red)",

      pillarsTitle: "WMAX Clinical Principles",
      pillarsSub: "Why clinical-grade remote care instead of generic fitness apps?",
      p1Title: "Personalized Baselines",
      p1Desc: "No static thresholds: every patient has a tailored corridor derived from longitudinal data.",
      p2Title: "Continuous Telemetry & Buffer",
      p2Desc: "If disconnected, Galaxy Watch 5 safely stores readings in local memory and syncs seamlessly.",
      p3Title: "Physician Responsibility",
      p3Desc: "AI assists with triage, but clinical judgements remain strictly with qualified cardiologists.",
      p4Title: "Unified Patient & Family Access",
      p4Desc: "Patients and adult children access vitals through one account for uninterrupted peace of mind.",

      howTitle: "How It Works",
      howSub: "A seamless 3-step safety chain",
      step1Title: "1. Watch Measures",
      step1Desc: "Galaxy Watch 5 reads heart rate, SpO₂, and activity every 5 minutes.",
      step2Title: "2. Clinician Observes",
      step2Desc: "The workstation flags deviations from baseline; duty cardiologists monitor anomalies.",
      step3Title: "3. Family Reassured",
      step3Desc: "Children see real-time stability and stay connected to their parents anywhere.",

      plansTitle: "Membership Plans",
      plansSub: "Tailored for families and clinics. The SOS button and critical alerts work free of charge.",
      plan1Title: "Family (Standard)",
      plan1Price: "190,000 UZS",
      plan1Per: "/ month",
      plan1Feat: [
        "24/7 Continuous telemetry",
        "Unified family mobile portal",
        "SMS and Telegram critical alerts",
        "Weekly health summary",
      ],
      plan2Title: "Doctor Supervised (Pro)",
      plan2Price: "380,000 UZS",
      plan2Per: "/ month",
      plan2Feat: [
        "Samsung Galaxy Watch 5 device included",
        "Dedicated cardiologist supervision",
        "Personalized clinical care plan",
        "Complete vital signs & ECG summary",
      ],
      plan3Title: "For Clinics",
      plan3Price: "Custom quote",
      plan3Per: "/ per patient",
      plan3Feat: [
        "Multi-clinician hospital workstation",
        "30-day post-discharge rehabilitation",
        "Triage queue & active call dispatch",
        "HIS & EHR API integration",
      ],
      choosePlan: "Select Plan",
      popular: "Most Popular",

      faqTitle: "Frequently Asked Questions",
      faqs: [
        {
          q: "How accurate is the Samsung Galaxy Watch 5?",
          a: "The BioActive sensor and optical PPG sensor are validated for clinical screening and measure pulse and blood oxygen with high precision."
        },
        {
          q: "What happens if internet connectivity drops?",
          a: "The watch buffers all data in internal memory and syncs automatically once connectivity is re-established."
        },
        {
          q: "When does the cardiologist reach out?",
          a: "If amber or red triage criteria are triggered, our duty cardiologist or triage nurse contacts the patient and family promptly."
        },
        {
          q: "Is 103 ambulance dispatched automatically?",
          a: "No, WMAX does not replace emergency 103 services. It provides early warning and actionable medical insight to clinicians and family."
        }
      ]
    }
  }[lang];

  // Simulator dynamic values
  const simData = {
    green: {
      image: '/images/3d/watch-green.webp',
      badge: lang === 'uz' ? 'Barqaror (Norma)' : lang === 'ru' ? 'Стабильно (Норма)' : 'Stable (Normal)',
      badgeColor: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
      glowColor: 'from-emerald-500/25 to-teal-500/10',
      hr: '72 bpm',
      spo2: '98%',
      pressure: '120 / 80',
      temp: '36.6 °C',
      doctorAction: lang === 'uz' ? "Monitoring barqaror. Shaxsiy koridordan og'ish qayd etilmadi." : lang === 'ru' ? "Мониторинг стабилен. Отклонений от личного коридора нет." : "Monitoring stable. No baseline deviation recorded.",
      familyNotice: lang === 'uz' ? "Ota-onangiz ko'rsatkichlari me'yorda. Xavotirga o'rin yo'q." : lang === 'ru' ? "Показатели в норме. Поводов для беспокойства нет." : "Readings are well within the personal baseline."
    },
    amber: {
      image: '/images/3d/watch-amber.webp',
      badge: lang === 'uz' ? 'Diqqat (Kichik og\'ish)' : lang === 'ru' ? 'Внимание (Отклонение)' : 'Attention (Deviation)',
      badgeColor: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20',
      glowColor: 'from-amber-500/25 to-orange-500/10',
      hr: '104 bpm',
      spo2: '93%',
      pressure: '145 / 92',
      temp: '37.2 °C',
      doctorAction: lang === 'uz' ? "Mas'ul hamshiraga tekshirish vazifasi tayinlandi. Bemor bilan rejaviy aloqa." : lang === 'ru' ? "Назначена задача медсестре. Плановый контакт с пациентом." : "Check task assigned to the nurse. Follow-up contact scheduled.",
      familyNotice: lang === 'uz' ? "Puls me'yordan biroz yuqoriroq. Bemorga dam olish tavsiya etildi." : lang === 'ru' ? "Пульс выше нормы. Рекомендован отдых." : "Pulse slightly elevated. Parent advised to rest."
    },
    red: {
      image: '/images/3d/watch-red.webp',
      badge: lang === 'uz' ? 'Xavf (Klinik SOS)' : lang === 'ru' ? 'Опасность (Клинический SOS)' : 'Critical (Clinical SOS)',
      badgeColor: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
      glowColor: 'from-rose-500/30 to-red-600/15',
      hr: '138 bpm',
      spo2: '86%',
      pressure: '180 / 110',
      temp: '38.1 °C',
      doctorAction: lang === 'uz' ? "Klinik stansiyada SOS ogohlantirish ochildi va kardiologga tezkor qo'ng'iroq yo'naltirildi." : lang === 'ru' ? "Открыт тревожный экран SOS. Экстренный вызов передан кардиологу." : "SOS alert triggered in workstation. Emergency protocol initiated.",
      familyNotice: lang === 'uz' ? "Tezkor SMS va Telegram yuborildi: yaqiningiz bilan darhol bog'laning." : lang === 'ru' ? "Отправлено срочное SMS и Telegram: свяжитесь с близким немедленно." : "Instant SMS & Telegram sent: contact your parent immediately."
    }
  }[simState];

  const scrollTo = (id: string) => {
    setMobileMenuOpen(false);
    const element = document.getElementById(id);
    if (element) {
      element.scrollIntoView({ behavior: 'smooth' });
    }
  };

  return (
    <div className="relative min-h-screen bg-slate-50/70 dark:bg-slate-950 text-slate-900 dark:text-slate-100 selection:bg-emerald-500 selection:text-white transition-colors overflow-x-hidden">
      
      {/* =========================================================================
          ATMOSPHERIC LIQUID ANIMATED ORBS (VisionOS Ambient Lighting)
          ========================================================================= */}
      <div className="pointer-events-none fixed inset-0 overflow-hidden z-0">
        <div className="animate-orb absolute -top-20 left-1/4 size-[520px] rounded-full bg-cyan-400/20 dark:bg-cyan-500/10 blur-[100px] will-change-transform" />
        <div className="animate-orb-reverse absolute top-1/4 -right-24 size-[560px] rounded-full bg-blue-500/20 dark:bg-blue-600/10 blur-[110px] will-change-transform" />
        <div className="animate-orb-diagonal absolute top-2/3 -left-20 size-[500px] rounded-full bg-emerald-400/18 dark:bg-emerald-500/10 blur-[100px] will-change-transform" />
        <div className="animate-orb absolute bottom-10 right-1/4 size-[440px] rounded-full bg-violet-500/15 dark:bg-violet-600/10 blur-[100px] will-change-transform" />
        <div className="absolute inset-0 bg-[radial-gradient(#94a3b8_1px,transparent_1px)] dark:bg-[radial-gradient(#1e293b_1px,transparent_1px)] [background-size:24px_24px] opacity-20" />
      </div>

      {/* =========================================================================
          FLOATING LIQUID GLASS DOCK / NAVBAR (VisionOS Floating Bar)
          ========================================================================= */}
      <header className="fixed top-4 inset-x-0 z-50 px-3 sm:px-6 pointer-events-none">
        <div className="liquid-glass-dock max-w-6xl mx-auto rounded-full px-3.5 sm:px-5 py-2 flex items-center justify-between pointer-events-auto border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-2xl transition-all">
          {/* Logo & Brand */}
          <div className="flex items-center gap-3">
            <button
              onClick={() => window.scrollTo({ top: 0, behavior: 'smooth' })}
              className="flex items-center gap-2.5 cursor-pointer group text-left"
            >
              <span className="flex size-9 items-center justify-center rounded-xl bg-gradient-to-tr from-emerald-500 to-teal-400 text-white shadow-md shadow-emerald-500/30 group-hover:scale-105 transition">
                <Activity className="size-5" />
              </span>
              <div className="flex flex-col">
                <span className="font-display text-base sm:text-lg font-black tracking-tight leading-none text-slate-900 dark:text-white">
                  WMAX
                </span>
                <span className="text-[10px] uppercase font-mono tracking-wider text-emerald-600 dark:text-emerald-400 font-bold">
                  Telehealth
                </span>
              </div>
            </button>
          </div>

          {/* Center Navigation Links (Desktop) */}
          <nav className="hidden md:flex items-center gap-1">
            <button
              onClick={() => scrollTo('simulator')}
              className="px-3 py-1.5 rounded-full text-xs font-semibold text-slate-700 dark:text-slate-300 hover:text-slate-950 dark:hover:text-white hover:bg-white/60 dark:hover:bg-white/10 transition cursor-pointer"
            >
              {t.navSim}
            </button>
            <button
              onClick={() => scrollTo('pillars')}
              className="px-3 py-1.5 rounded-full text-xs font-semibold text-slate-700 dark:text-slate-300 hover:text-slate-950 dark:hover:text-white hover:bg-white/60 dark:hover:bg-white/10 transition cursor-pointer"
            >
              {t.navPillars}
            </button>
            <button
              onClick={() => scrollTo('how')}
              className="px-3 py-1.5 rounded-full text-xs font-semibold text-slate-700 dark:text-slate-300 hover:text-slate-950 dark:hover:text-white hover:bg-white/60 dark:hover:bg-white/10 transition cursor-pointer"
            >
              {t.navHow}
            </button>
            <button
              onClick={() => scrollTo('pricing')}
              className="px-3 py-1.5 rounded-full text-xs font-semibold text-slate-700 dark:text-slate-300 hover:text-slate-950 dark:hover:text-white hover:bg-white/60 dark:hover:bg-white/10 transition cursor-pointer"
            >
              {t.navPlans}
            </button>
            <button
              onClick={() => scrollTo('faq')}
              className="px-3 py-1.5 rounded-full text-xs font-semibold text-slate-700 dark:text-slate-300 hover:text-slate-950 dark:hover:text-white hover:bg-white/60 dark:hover:bg-white/10 transition cursor-pointer"
            >
              {t.navFaq}
            </button>
            <button
              onClick={() => onNavigate('/aifu')}
              className="liquid-glass-pill px-2.5 py-1 rounded-full text-[11px] font-bold text-emerald-700 dark:text-emerald-400 border border-emerald-500/30 hover:bg-emerald-500/10 transition cursor-pointer flex items-center gap-1 ml-1"
            >
              <Rocket className="size-3" />
              <span>Pitch</span>
            </button>
            <button
              onClick={() => onNavigate('/pptx')}
              className="liquid-glass-pill px-2.5 py-1 rounded-full text-[11px] font-bold text-purple-700 dark:text-purple-400 border border-purple-500/30 hover:bg-purple-500/10 transition cursor-pointer flex items-center gap-1"
            >
              <PlayCircle className="size-3 text-purple-500" />
              <span>{t.btnSlides}</span>
            </button>
          </nav>

          {/* Right Controls: Language, Theme & Actions */}
          <div className="flex items-center gap-2">
            <div className="hidden sm:flex items-center gap-1 rounded-full p-0.5 border border-white/60 dark:border-white/10 backdrop-blur-md">
              <LangSwitcher />
              <ThemeToggle />
            </div>

            <button
              onClick={() => onNavigate('/doctor')}
              className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold text-xs shadow-md shadow-emerald-600/30 border border-white/20 transition transform hover:-translate-y-0.5 cursor-pointer"
            >
              <Stethoscope className="size-3.5" />
              <span>{lang === 'ru' ? 'Врач' : lang === 'en' ? 'Clinic' : 'Shifokor'}</span>
            </button>

            <button
              onClick={() => onNavigate('/r')}
              className="liquid-glass-pill inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full text-xs font-semibold text-sky-700 dark:text-sky-300 hover:bg-white/80 dark:hover:bg-white/15 border border-sky-400/30 shadow-sm transition transform hover:-translate-y-0.5 cursor-pointer"
            >
              <HeartHandshake className="size-3.5 text-sky-500" />
              <span>{lang === 'ru' ? 'Семья' : lang === 'en' ? 'Family' : 'Oila'}</span>
            </button>

            {/* Mobile menu toggle */}
            <button
              onClick={() => setMobileMenuOpen(!mobileMenuOpen)}
              className="md:hidden p-1.5 rounded-full hover:bg-white/20 text-slate-700 dark:text-slate-300 transition cursor-pointer"
              aria-label="Toggle navigation menu"
            >
              {mobileMenuOpen ? <X className="size-5" /> : <Menu className="size-5" />}
            </button>
          </div>
        </div>

        {/* Mobile Dropdown Menu */}
        {mobileMenuOpen && (
          <div className="md:hidden mt-2 max-w-sm mx-auto liquid-glass-card rounded-3xl p-4 border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-2xl pointer-events-auto space-y-2 animate-in fade-in slide-in-from-top-2 duration-200">
            <div className="grid grid-cols-2 gap-2 pb-2 border-b border-white/20 dark:border-white/10">
              <button
                onClick={() => { setMobileMenuOpen(false); onNavigate('/doctor'); }}
                className="py-2.5 px-3 rounded-xl bg-emerald-600 text-white text-xs font-bold flex items-center justify-center gap-1.5 shadow"
              >
                <Stethoscope className="size-4" />
                <span>Shifokor</span>
              </button>
              <button
                onClick={() => { setMobileMenuOpen(false); onNavigate('/r'); }}
                className="py-2.5 px-3 rounded-xl bg-sky-600 text-white text-xs font-bold flex items-center justify-center gap-1.5 shadow"
              >
                <HeartHandshake className="size-4" />
                <span>Oila</span>
              </button>
            </div>
            <div className="flex flex-col gap-1 text-sm font-semibold pt-1">
              <button onClick={() => scrollTo('simulator')} className="text-left px-3 py-2 rounded-xl hover:bg-white/40 dark:hover:bg-white/10 transition">
                {t.navSim}
              </button>
              <button onClick={() => scrollTo('pillars')} className="text-left px-3 py-2 rounded-xl hover:bg-white/40 dark:hover:bg-white/10 transition">
                {t.navPillars}
              </button>
              <button onClick={() => scrollTo('how')} className="text-left px-3 py-2 rounded-xl hover:bg-white/40 dark:hover:bg-white/10 transition">
                {t.navHow}
              </button>
              <button onClick={() => scrollTo('pricing')} className="text-left px-3 py-2 rounded-xl hover:bg-white/40 dark:hover:bg-white/10 transition">
                {t.navPlans}
              </button>
              <button onClick={() => scrollTo('faq')} className="text-left px-3 py-2 rounded-xl hover:bg-white/40 dark:hover:bg-white/10 transition">
                {t.navFaq}
              </button>
              <div className="flex items-center justify-between pt-2 border-t border-white/15">
                <LangSwitcher />
                <ThemeToggle />
              </div>
            </div>
          </div>
        )}
      </header>
      
      {/* =========================================================================
          1. HERO SECTION
          ========================================================================= */}
      <section className="relative pt-28 sm:pt-36 pb-16 sm:pb-24 overflow-hidden z-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 lg:gap-8 items-center">
            
            {/* Left Hero Content */}
            <div className="lg:col-span-7 text-left space-y-6">
              <div className="liquid-glass-pill inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full text-emerald-700 dark:text-emerald-300 border border-emerald-500/30 text-xs sm:text-sm font-semibold tracking-wide backdrop-blur-xl shadow-sm">
                <Sparkles className="w-3.5 h-3.5 text-emerald-600 dark:text-emerald-400" />
                <span>{t.badge}</span>
              </div>

              <h1 className="text-4xl sm:text-6xl lg:text-7xl font-extrabold tracking-tight leading-[1.08] text-slate-950 dark:text-white font-display">
                {t.heroTitle}{' '}
                <span className="text-transparent bg-clip-text bg-gradient-to-r from-emerald-600 via-teal-500 to-sky-600 dark:from-emerald-400 dark:via-teal-300 dark:to-sky-400">
                  {t.heroHighlight}
                </span>
              </h1>

              <p className="text-base sm:text-lg text-slate-600 dark:text-slate-300 max-w-2xl leading-relaxed font-normal">
                {t.heroSub}
              </p>

              {/* Action Buttons */}
              <div className="flex flex-wrap items-center gap-3 pt-2">
                <button
                  onClick={() => onNavigate('/doctor')}
                  className="relative overflow-hidden px-6 py-3.5 rounded-2xl bg-gradient-to-r from-emerald-600 via-teal-600 to-emerald-500 hover:from-emerald-500 hover:via-teal-500 hover:to-emerald-400 text-white font-bold text-sm sm:text-base shadow-[0_10px_25px_-5px_rgba(16,185,129,0.4)] hover:shadow-[0_14px_30px_-4px_rgba(16,185,129,0.55)] border border-white/30 backdrop-blur-md flex items-center gap-2.5 transition transform hover:-translate-y-0.5 cursor-pointer"
                >
                  <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-white/40" />
                  <Stethoscope className="w-5 h-5" />
                  <span>{t.btnDoctor}</span>
                  <ArrowRight className="w-4 h-4" />
                </button>

                <button
                  onClick={() => onNavigate('/r')}
                  className="liquid-glass px-6 py-3.5 rounded-2xl border border-white/70 dark:border-white/15 text-slate-800 dark:text-slate-100 font-bold text-sm sm:text-base hover:bg-white/80 dark:hover:bg-slate-800/80 shadow-md flex items-center gap-2.5 transition transform hover:-translate-y-0.5 cursor-pointer backdrop-blur-xl"
                >
                  <HeartHandshake className="w-5 h-5 text-sky-500" />
                  <span>{t.btnRelative}</span>
                </button>

                <button
                  onClick={() => scrollTo('simulator')}
                  className="liquid-glass-pill px-4 py-3.5 rounded-2xl border border-teal-500/30 text-teal-700 dark:text-teal-400 hover:bg-teal-500/10 font-bold text-sm flex items-center gap-2 transition cursor-pointer backdrop-blur-md"
                >
                  <Radio className="w-4 h-4 text-teal-600 dark:text-teal-400 animate-pulse" />
                  <span>{t.navSim}</span>
                </button>
              </div>

              {/* Stats Bar */}
              <div className="liquid-glass rounded-2xl p-4 sm:p-5 border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm grid grid-cols-2 sm:grid-cols-4 gap-4 max-w-xl mt-6">
                <div>
                  <div className="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white font-mono">{t.stat1}</div>
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium mt-0.5">{t.stat1Label}</div>
                </div>
                <div>
                  <div className="text-2xl sm:text-3xl font-extrabold text-slate-900 dark:text-white font-mono">{t.stat2}</div>
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium mt-0.5">{t.stat2Label}</div>
                </div>
                <div>
                  <div className="text-2xl sm:text-3xl font-extrabold text-emerald-600 dark:text-emerald-400 font-mono">{t.stat3}</div>
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium mt-0.5">{t.stat3Label}</div>
                </div>
                <div>
                  <div className="text-2xl sm:text-3xl font-extrabold text-sky-600 dark:text-sky-400 font-mono">{t.stat4}</div>
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium mt-0.5">{t.stat4Label}</div>
                </div>
              </div>
            </div>

            {/* Right Hero Image (3D Watch Render with Glowing Specular Halo & Live ECG HUD) */}
            <div className="lg:col-span-5 flex justify-center relative">
              <div className="relative w-80 sm:w-96 aspect-square rounded-full bg-gradient-to-tr from-emerald-500/25 via-sky-500/20 to-purple-500/20 p-4 shadow-2xl flex items-center justify-center backdrop-blur-2xl border border-white/30 dark:border-white/10">
                <div className="absolute inset-0 rounded-full border border-emerald-500/30 animate-spin-slow pointer-events-none" />
                <img
                  src="/images/3d/watch-hero.png"
                  alt="WMAX Samsung Galaxy Watch 5"
                  className="w-full h-auto object-contain filter drop-shadow-2xl transform hover:scale-105 transition duration-500"
                />

                {/* Floating telemetry liquid glass HUD with live ECG */}
                <div className="liquid-glass-card absolute -bottom-5 sm:-bottom-2 -left-2 sm:left-2 p-3.5 sm:p-4 rounded-3xl border border-white/70 dark:border-white/15 shadow-2xl backdrop-blur-2xl w-64 space-y-2 text-left">
                  <div className="flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      <div className="size-7 rounded-lg bg-rose-500/15 text-rose-500 flex items-center justify-center shadow-inner">
                        <Heart className="size-4 fill-rose-500 animate-pulse" />
                      </div>
                      <span className="text-xs font-bold text-foreground">Puls: 74 bpm</span>
                    </div>
                    <span className="size-2 rounded-full bg-emerald-500 animate-ping" />
                  </div>

                  <LiveEcgWave state="green" className="h-7" />

                  <div className="flex items-center justify-between text-[11px] text-muted-foreground pt-0.5 border-t border-white/30 dark:border-white/10">
                    <span>SpO₂: 98%</span>
                    <span className="text-emerald-600 dark:text-emerald-400 font-semibold">Norma</span>
                  </div>
                </div>
              </div>
            </div>

          </div>
        </div>
      </section>

      {/* =========================================================================
          2. INTERACTIVE SIMULATOR (Liquid Glass Showcase)
          ========================================================================= */}
      <section id="simulator" className="py-16 sm:py-24 relative z-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
          
          <div className="text-center max-w-3xl mx-auto mb-12">
            <div className="liquid-glass-pill inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full text-sky-600 dark:text-sky-400 text-xs font-bold uppercase tracking-wider mb-3 border border-sky-400/30 backdrop-blur-md">
              <Zap className="w-3.5 h-3.5 text-sky-500" />
              <span>{t.simBadge}</span>
            </div>
            <h2 className="text-3xl sm:text-4xl font-extrabold tracking-tight text-slate-950 dark:text-white font-display">
              {t.simTitle}
            </h2>
            <p className="text-slate-600 dark:text-slate-400 text-base sm:text-lg mt-3">
              {t.simSub}
            </p>

            {/* State Switcher Buttons */}
            <div className="liquid-glass inline-flex p-1.5 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-2xl mt-8 gap-1.5 shadow-md">
              <button
                onClick={() => setSimState('green')}
                className={`px-4 sm:px-6 py-2.5 rounded-xl text-xs sm:text-sm font-bold transition flex items-center gap-2 cursor-pointer ${
                  simState === 'green'
                    ? 'bg-emerald-600 text-white shadow-lg shadow-emerald-600/35 border border-white/30'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                <span className="w-2.5 h-2.5 rounded-full bg-emerald-300" />
                <span>{t.simGreen}</span>
              </button>
              <button
                onClick={() => setSimState('amber')}
                className={`px-4 sm:px-6 py-2.5 rounded-xl text-xs sm:text-sm font-bold transition flex items-center gap-2 cursor-pointer ${
                  simState === 'amber'
                    ? 'bg-amber-500 text-white shadow-lg shadow-amber-500/35 border border-white/30'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                <span className="w-2.5 h-2.5 rounded-full bg-amber-200" />
                <span>{t.simAmber}</span>
              </button>
              <button
                onClick={() => setSimState('red')}
                className={`px-4 sm:px-6 py-2.5 rounded-xl text-xs sm:text-sm font-bold transition flex items-center gap-2 cursor-pointer ${
                  simState === 'red'
                    ? 'bg-rose-600 text-white shadow-lg shadow-rose-600/35 border border-white/30'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                <span className="w-2.5 h-2.5 rounded-full bg-rose-300 animate-ping" />
                <span>{t.simRed}</span>
              </button>
            </div>
          </div>

          {/* Simulator Visual Showcase (LIQUID GLASS CARD) */}
          <div className="liquid-glass-card rounded-3xl p-6 sm:p-10 border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-2xl relative overflow-hidden grid grid-cols-1 lg:grid-cols-12 gap-8 items-center">
            <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/80 dark:via-white/35 to-transparent" />
            <div className={`pointer-events-none absolute -bottom-20 -left-20 size-80 rounded-full bg-gradient-to-tr ${simData.glowColor} blur-3xl`} />

            {/* 3D Watch Image with dynamic wave */}
            <div className="lg:col-span-5 flex flex-col items-center justify-center relative">
              <div className="w-64 sm:w-76 h-auto relative">
                <img
                  src={simData.image}
                  alt="WMAX 3D Telemetry Watch"
                  className="w-full h-auto object-contain filter drop-shadow-2xl transition duration-500 transform hover:scale-105"
                />
              </div>
              <div className="w-full max-w-xs mt-3 px-4">
                <LiveEcgWave state={simState} className="h-8" />
              </div>
            </div>

            {/* Live Metrics & Actions */}
            <div className="lg:col-span-7 space-y-6 text-left relative z-10">
              <div className="flex items-center justify-between">
                <span className={`liquid-glass-pill px-3.5 py-1 rounded-full text-xs font-bold border ${simData.badgeColor}`}>
                  {simData.badge}
                </span>
                <span className="text-xs font-mono text-slate-500 dark:text-slate-400">BioActive PPG · Galaxy Watch 5</span>
              </div>

              {/* Vitals Grid */}
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                <div className="liquid-glass p-3.5 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm hover:border-emerald-500/40 transition">
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium">Puls (HR)</div>
                  <div className="text-xl font-bold font-mono text-slate-900 dark:text-white mt-0.5">{simData.hr}</div>
                </div>
                <div className="liquid-glass p-3.5 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm hover:border-sky-500/40 transition">
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium">Kislorod (SpO₂)</div>
                  <div className="text-xl font-bold font-mono text-slate-900 dark:text-white mt-0.5">{simData.spo2}</div>
                </div>
                <div className="liquid-glass p-3.5 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm hover:border-teal-500/40 transition">
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium">Qon bosimi</div>
                  <div className="text-xl font-bold font-mono text-slate-900 dark:text-white mt-0.5">{simData.pressure}</div>
                </div>
                <div className="liquid-glass p-3.5 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm hover:border-purple-500/40 transition">
                  <div className="text-xs text-slate-500 dark:text-slate-400 font-medium">Harorat</div>
                  <div className="text-xl font-bold font-mono text-slate-900 dark:text-white mt-0.5">{simData.temp}</div>
                </div>
              </div>

              {/* Action Cards */}
              <div className="space-y-3">
                <div className="liquid-glass p-4 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm flex items-start gap-3.5">
                  <div className="size-9 rounded-xl bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 flex items-center justify-center shrink-0 shadow-inner">
                    <Stethoscope className="w-5 h-5" />
                  </div>
                  <div>
                    <div className="text-xs font-bold text-slate-900 dark:text-white uppercase tracking-wider">
                      Shifokor javobi
                    </div>
                    <div className="text-sm text-slate-600 dark:text-slate-300 mt-0.5 leading-relaxed">
                      {simData.doctorAction}
                    </div>
                  </div>
                </div>

                <div className="liquid-glass p-4 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm flex items-start gap-3.5">
                  <div className="size-9 rounded-xl bg-sky-500/15 text-sky-600 dark:text-sky-400 flex items-center justify-center shrink-0 shadow-inner">
                    <HeartHandshake className="w-5 h-5" />
                  </div>
                  <div>
                    <div className="text-xs font-bold text-slate-900 dark:text-white uppercase tracking-wider">
                      Oila bildirishnomasi
                    </div>
                    <div className="text-sm text-slate-600 dark:text-slate-300 mt-0.5 leading-relaxed">
                      {simData.familyNotice}
                    </div>
                  </div>
                </div>
              </div>

            </div>

          </div>

        </div>
      </section>

      {/* =========================================================================
          3. CLINICAL PILLARS (Why WMAX is different)
          ========================================================================= */}
      <section id="pillars" className="py-16 sm:py-24 relative z-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 text-center">
          <div className="max-w-3xl mx-auto mb-16">
            <h2 className="text-3xl sm:text-4xl font-extrabold text-slate-950 dark:text-white font-display">
              {t.pillarsTitle}
            </h2>
            <p className="text-slate-600 dark:text-slate-400 text-base sm:text-lg mt-3">
              {t.pillarsSub}
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6 text-left">
            <div className="liquid-glass-card p-6 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-lg hover:border-emerald-500/40 transition">
              <div className="size-11 rounded-2xl bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 flex items-center justify-center mb-4">
                <Clock className="size-5" />
              </div>
              <h3 className="text-base font-bold text-slate-900 dark:text-white mb-1.5">{t.p1Title}</h3>
              <p className="text-xs sm:text-sm text-slate-600 dark:text-slate-400 leading-relaxed">{t.p1Desc}</p>
            </div>

            <div className="liquid-glass-card p-6 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-lg hover:border-sky-500/40 transition">
              <div className="size-11 rounded-2xl bg-sky-500/15 text-sky-600 dark:text-sky-400 flex items-center justify-center mb-4">
                <Watch className="size-5" />
              </div>
              <h3 className="text-base font-bold text-slate-900 dark:text-white mb-1.5">{t.p2Title}</h3>
              <p className="text-xs sm:text-sm text-slate-600 dark:text-slate-400 leading-relaxed">{t.p2Desc}</p>
            </div>

            <div className="liquid-glass-card p-6 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-lg hover:border-teal-500/40 transition">
              <div className="size-11 rounded-2xl bg-teal-500/15 text-teal-600 dark:text-teal-400 flex items-center justify-center mb-4">
                <Shield className="size-5" />
              </div>
              <h3 className="text-base font-bold text-slate-900 dark:text-white mb-1.5">{t.p3Title}</h3>
              <p className="text-xs sm:text-sm text-slate-600 dark:text-slate-400 leading-relaxed">{t.p3Desc}</p>
            </div>

            <div className="liquid-glass-card p-6 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-lg hover:border-purple-500/40 transition">
              <div className="size-11 rounded-2xl bg-purple-500/15 text-purple-600 dark:text-purple-400 flex items-center justify-center mb-4">
                <UserCheck className="size-5" />
              </div>
              <h3 className="text-base font-bold text-slate-900 dark:text-white mb-1.5">{t.p4Title}</h3>
              <p className="text-xs sm:text-sm text-slate-600 dark:text-slate-400 leading-relaxed">{t.p4Desc}</p>
            </div>
          </div>
        </div>
      </section>

      {/* =========================================================================
          4. HOW IT WORKS SECTION (Liquid Glass Steps)
          ========================================================================= */}
      <section id="how" className="py-16 sm:py-24 relative z-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 text-center">
          <div className="max-w-3xl mx-auto mb-16">
            <h2 className="text-3xl sm:text-4xl font-extrabold text-slate-950 dark:text-white font-display">
              {t.howTitle}
            </h2>
            <p className="text-slate-600 dark:text-slate-400 text-base sm:text-lg mt-3">
              {t.howSub}
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-8 text-left">
            <div className="liquid-glass-card p-8 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl relative group hover:border-emerald-500/50 hover:shadow-2xl transition duration-300 flex flex-col justify-between">
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/70 to-transparent" />
              <div>
                <div className="w-12 h-12 rounded-2xl bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 flex items-center justify-center font-bold text-lg mb-6 border border-emerald-500/30 shadow-inner">
                  1
                </div>
                <h3 className="text-xl font-bold text-slate-900 dark:text-white mb-2">
                  {t.step1Title}
                </h3>
                <p className="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
                  {t.step1Desc}
                </p>
              </div>
            </div>

            <div className="liquid-glass-card p-8 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl relative group hover:border-teal-500/50 hover:shadow-2xl transition duration-300 flex flex-col justify-between">
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/70 to-transparent" />
              <div>
                <div className="w-12 h-12 rounded-2xl bg-teal-500/15 text-teal-600 dark:text-teal-400 flex items-center justify-center font-bold text-lg mb-6 border border-teal-500/30 shadow-inner">
                  2
                </div>
                <h3 className="text-xl font-bold text-slate-900 dark:text-white mb-2">
                  {t.step2Title}
                </h3>
                <p className="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
                  {t.step2Desc}
                </p>
              </div>
            </div>

            <div className="liquid-glass-card p-8 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl relative group hover:border-sky-500/50 hover:shadow-2xl transition duration-300 flex flex-col justify-between">
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/70 to-transparent" />
              <div>
                <div className="w-12 h-12 rounded-2xl bg-sky-500/15 text-sky-600 dark:text-sky-400 flex items-center justify-center font-bold text-lg mb-6 border border-sky-500/30 shadow-inner">
                  3
                </div>
                <h3 className="text-xl font-bold text-slate-900 dark:text-white mb-2">
                  {t.step3Title}
                </h3>
                <p className="text-sm text-slate-600 dark:text-slate-400 leading-relaxed">
                  {t.step3Desc}
                </p>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* =========================================================================
          5. PRICING PLANS (Liquid Glass Pricing Cards)
          ========================================================================= */}
      <section id="pricing" className="py-16 sm:py-24 relative z-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 text-center">
          <div className="max-w-3xl mx-auto mb-16">
            <h2 className="text-3xl sm:text-4xl font-extrabold text-slate-950 dark:text-white font-display">
              {t.plansTitle}
            </h2>
            <p className="text-slate-600 dark:text-slate-400 text-base sm:text-lg mt-3">
              {t.plansSub}
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-8 text-left">
            
            {/* Plan 1: Family Standard */}
            <div className="liquid-glass-card p-8 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl flex flex-col justify-between hover:border-sky-400/50 hover:shadow-2xl transition-all duration-300 relative">
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/70 to-transparent" />
              <div>
                <h3 className="text-xl font-bold text-slate-900 dark:text-white">{t.plan1Title}</h3>
                <div className="mt-4 mb-6">
                  <span className="text-3xl font-extrabold text-slate-900 dark:text-white font-mono">{t.plan1Price}</span>
                  <span className="text-xs text-slate-500 dark:text-slate-400 ml-1.5">{t.plan1Per}</span>
                </div>
                <ul className="space-y-3 mb-8">
                  {t.plan1Feat.map((f, i) => (
                    <li key={i} className="flex items-center gap-2.5 text-xs sm:text-sm text-slate-600 dark:text-slate-300">
                      <CheckCircle2 className="w-4 h-4 text-emerald-500 shrink-0" />
                      <span>{f}</span>
                    </li>
                  ))}
                </ul>
              </div>
              <button
                onClick={() => onNavigate('/r')}
                className="liquid-glass w-full py-3 rounded-2xl border border-white/70 dark:border-white/15 text-slate-800 dark:text-white font-bold text-sm hover:bg-white/80 dark:hover:bg-slate-800/80 transition cursor-pointer shadow-sm text-center"
              >
                {t.choosePlan}
              </button>
            </div>

            {/* Plan 2: Doctor Supervised (Pro) - Most Popular */}
            <div className="liquid-glass-card p-8 rounded-3xl border-2 border-emerald-500/80 dark:border-emerald-400/80 backdrop-blur-2xl flex flex-col justify-between shadow-[0_20px_50px_rgba(16,185,129,0.22)] relative overflow-hidden md:-translate-y-2.5 transition-all duration-300">
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-white/70" />
              <div className="pointer-events-none absolute -top-12 -right-12 size-40 rounded-full bg-emerald-400/25 blur-2xl" />

              <div className="absolute top-4 right-4 px-3 py-1 rounded-full bg-gradient-to-r from-emerald-500 to-teal-500 text-white text-[11px] font-bold uppercase tracking-wider shadow-md border border-white/30">
                {t.popular}
              </div>
              <div>
                <h3 className="text-xl font-bold text-slate-900 dark:text-white">{t.plan2Title}</h3>
                <div className="mt-4 mb-6">
                  <span className="text-3xl font-extrabold text-slate-900 dark:text-white font-mono">{t.plan2Price}</span>
                  <span className="text-xs text-emerald-600 dark:text-emerald-400 ml-1.5 font-semibold">{t.plan2Per}</span>
                </div>
                <ul className="space-y-3 mb-8">
                  {t.plan2Feat.map((f, i) => (
                    <li key={i} className="flex items-center gap-2.5 text-xs sm:text-sm text-slate-700 dark:text-slate-200">
                      <CheckCircle2 className="w-4 h-4 text-emerald-500 shrink-0" />
                      <span>{f}</span>
                    </li>
                  ))}
                </ul>
              </div>
              <button
                onClick={() => onNavigate('/doctor')}
                className="relative overflow-hidden w-full py-3 rounded-2xl bg-gradient-to-r from-emerald-600 via-teal-600 to-emerald-500 hover:from-emerald-500 hover:to-teal-500 text-white font-bold text-sm shadow-lg shadow-emerald-500/30 transition transform hover:-translate-y-0.5 cursor-pointer border border-white/30 text-center"
              >
                <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-white/40" />
                <span>{t.choosePlan}</span>
              </button>
            </div>

            {/* Plan 3: Clinics */}
            <div className="liquid-glass-card p-8 rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl flex flex-col justify-between hover:border-teal-400/50 hover:shadow-2xl transition-all duration-300 relative">
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/70 to-transparent" />
              <div>
                <h3 className="text-xl font-bold text-slate-900 dark:text-white">{t.plan3Title}</h3>
                <div className="mt-4 mb-6">
                  <span className="text-3xl font-extrabold text-slate-900 dark:text-white font-mono">{t.plan3Price}</span>
                  <span className="text-xs text-slate-500 dark:text-slate-400 ml-1.5">{t.plan3Per}</span>
                </div>
                <ul className="space-y-3 mb-8">
                  {t.plan3Feat.map((f, i) => (
                    <li key={i} className="flex items-center gap-2.5 text-xs sm:text-sm text-slate-600 dark:text-slate-300">
                      <CheckCircle2 className="w-4 h-4 text-emerald-500 shrink-0" />
                      <span>{f}</span>
                    </li>
                  ))}
                </ul>
              </div>
              <button
                onClick={() => onNavigate('/doctor')}
                className="liquid-glass w-full py-3 rounded-2xl border border-white/70 dark:border-white/15 text-slate-800 dark:text-white font-bold text-sm hover:bg-white/80 dark:hover:bg-slate-800/80 transition cursor-pointer shadow-sm text-center"
              >
                {t.choosePlan}
              </button>
            </div>

          </div>
        </div>
      </section>

      {/* =========================================================================
          6. FAQ SECTION (Liquid Glass Accordion)
          ========================================================================= */}
      <section id="faq" className="py-16 sm:py-24 relative z-10">
        <div className="max-w-4xl mx-auto px-4 sm:px-6 lg:px-8">
          <div className="text-center mb-12">
            <h2 className="text-3xl sm:text-4xl font-extrabold text-slate-950 dark:text-white font-display">
              {t.faqTitle}
            </h2>
          </div>

          <div className="space-y-3">
            {t.faqs.map((faq, idx) => {
              const isOpen = activeFaq === idx;
              return (
                <div
                  key={idx}
                  className="liquid-glass rounded-2xl border border-white/70 dark:border-white/15 backdrop-blur-xl overflow-hidden shadow-sm transition"
                >
                  <button
                    onClick={() => setActiveFaq(isOpen ? null : idx)}
                    className="w-full p-5 text-left flex items-center justify-between gap-4 font-bold text-sm sm:text-base text-slate-900 dark:text-white focus:outline-none cursor-pointer"
                  >
                    <span>{faq.q}</span>
                    <ChevronDown
                      className={`w-5 h-5 text-slate-400 transition transform ${
                        isOpen ? 'rotate-180 text-emerald-500' : ''
                      }`}
                    />
                  </button>
                  {isOpen && (
                    <div className="px-5 pb-5 text-sm text-slate-600 dark:text-slate-400 leading-relaxed border-t border-white/40 dark:border-white/10 pt-3 animate-in fade-in duration-200">
                      {faq.a}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* =========================================================================
          7. FOOTER
          ========================================================================= */}
      <footer className="py-12 border-t border-white/60 dark:border-white/10 bg-white/40 dark:bg-slate-950/40 backdrop-blur-xl text-slate-500 dark:text-slate-400 text-xs sm:text-sm relative z-10">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 flex flex-col sm:flex-row items-center justify-between gap-4">
          <div className="flex items-center gap-2">
            <Activity className="w-4 h-4 text-emerald-500" />
            <span className="font-bold text-slate-900 dark:text-white">WMAX Telehealth © 2026</span>
            <span>· Masofaviy Bemor Monitoringi</span>
          </div>
          <div className="flex flex-wrap items-center gap-6">
            <button onClick={() => onNavigate('/doctor')} className="hover:text-slate-900 dark:hover:text-white transition cursor-pointer">Klinika</button>
            <button onClick={() => onNavigate('/r')} className="hover:text-slate-900 dark:hover:text-white transition cursor-pointer">Bemor va Oila</button>
            <button onClick={() => onNavigate('/pptx')} className="hover:text-slate-900 dark:hover:text-white transition cursor-pointer">Taqdimot</button>
            <button onClick={() => onNavigate('/aifu')} className="text-emerald-600 dark:text-emerald-400 font-semibold hover:underline transition cursor-pointer">Pitch Day 3.0</button>
            <button onClick={() => onNavigate('/demo')} className="text-teal-600 dark:text-teal-400 font-semibold hover:underline transition cursor-pointer">Demo Video</button>
          </div>
        </div>
      </footer>

      {/* Floating DeepSeek AI Assistant */}
      <PitchChat lang={lang} />
    </div>
  );
};
