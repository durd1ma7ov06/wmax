import React, { useState } from "react";
import { Link, useNavigate } from "react-router";
import {
  AlertCircle,
  ArrowLeft,
  ArrowRight,
  Eye,
  EyeOff,
  HeartHandshake,
  KeyRound,
  Loader2,
  Lock,
  Phone,
  ShieldCheck,
  Sparkles,
  Stethoscope,
} from "lucide-react";
import { LangSwitcher, ThemeToggle } from "@/components/app/prefs-controls";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { pick } from "@/i18n";
import { t as tc } from "@/i18n/clinic";
import { t as tf } from "@/i18n/family";
import { usePrefs } from "@/lib/prefs";
import { cn } from "@/lib/utils";

type ClinicRole = "doctor" | "nurse";

const CLINIC_DEMO: Record<ClinicRole, { phone: string; password: string }> = {
  doctor: { phone: "+998901234567", password: "wmax123" },
  nurse: { phone: "+998901234568", password: "wmax123" },
};

const FAMILY_DEMO = { phone: "+998901110011", pin: "112233" };

/** Normalizes phone string to E.164 (+998901234567) before sending to backend */
function normalizePhoneInput(raw: string): string {
  const digits = raw.replace(/\D/g, "");
  if (digits.startsWith("998") && digits.length === 12) {
    return `+${digits}`;
  }
  if (digits.length === 9) {
    return `+998${digits}`;
  }
  if (raw.trim().startsWith("+")) {
    return `+${digits}`;
  }
  return raw.trim();
}

interface ClinicProps {
  audience: "clinic";
  onLogin: (phone: string, password: string) => Promise<unknown>;
  onDemo: (role: ClinicRole) => void;
}

interface FamilyProps {
  audience: "family";
  onLogin: (phone: string, pin: string) => Promise<unknown>;
  onDemo: () => void;
}

export function AuthScreen(props: ClinicProps | FamilyProps) {
  const { lang } = usePrefs();
  const navigate = useNavigate();
  const isClinic = props.audience === "clinic";

  const [clinicRole, setClinicRole] = useState<ClinicRole>("doctor");
  const [phone, setPhone] = useState("");
  const [secret, setSecret] = useState("");
  const [showSecret, setShowSecret] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submitWithCredentials = async (phoneToSubmit: string, secretToSubmit: string) => {
    setError(null);
    setBusy(true);
    const cleanedPhone = normalizePhoneInput(phoneToSubmit);
    try {
      if (props.audience === "clinic") {
        if (cleanedPhone === "+998901110011") {
          throw new Error("Bu raqam (+998901110011) Bemor va Oila portaliga tegishli. Iltimos, «Bemor va oila» bo'limini tanlang.");
        }
        await props.onLogin(cleanedPhone, secretToSubmit);
      } else {
        if (cleanedPhone === "+998901234567" || cleanedPhone === "+998901234568") {
          throw new Error("Bu raqam Shifokor / Hamshira klinik stansiyasi hisobiga tegishli. Iltimos, «Klinika» bo'limini tanlang.");
        }
        await props.onLogin(cleanedPhone, secretToSubmit.trim());
      }
    } catch (err) {
      const fallback = isClinic ? tc("login.error", lang) : tf("login.error", lang);
      setError(err instanceof Error && err.message ? err.message : fallback);
    } finally {
      setBusy(false);
    }
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    await submitWithCredentials(phone, secret);
  };

  const handleQuickLogin = async (type: "doctor" | "nurse" | "family") => {
    if (type === "doctor") {
      setClinicRole("doctor");
      setPhone(CLINIC_DEMO.doctor.phone);
      setSecret(CLINIC_DEMO.doctor.password);
      await submitWithCredentials(CLINIC_DEMO.doctor.phone, CLINIC_DEMO.doctor.password);
    } else if (type === "nurse") {
      setClinicRole("nurse");
      setPhone(CLINIC_DEMO.nurse.phone);
      setSecret(CLINIC_DEMO.nurse.password);
      await submitWithCredentials(CLINIC_DEMO.nurse.phone, CLINIC_DEMO.nurse.password);
    } else {
      setPhone(FAMILY_DEMO.phone);
      setSecret(FAMILY_DEMO.pin);
      await submitWithCredentials(FAMILY_DEMO.phone, FAMILY_DEMO.pin);
    }
  };

  return (
    <div className="relative min-h-dvh flex flex-col justify-between overflow-x-hidden bg-slate-50/70 dark:bg-slate-950 text-foreground selection:bg-emerald-500 selection:text-white transition-colors">
      {/* =========================================================================
          BACKGROUND VISIONOS AMBIENT LIGHTING ORBS
          ========================================================================= */}
      <div className="pointer-events-none fixed inset-0 overflow-hidden z-0">
        <div className="animate-orb absolute -top-24 -left-20 size-[420px] rounded-full bg-cyan-400/20 dark:bg-cyan-500/12 blur-[90px] will-change-transform" />
        <div className="animate-orb-reverse absolute top-1/3 -right-24 size-[460px] rounded-full bg-blue-500/20 dark:bg-blue-600/12 blur-[95px] will-change-transform" />
        <div className="animate-orb-diagonal absolute -bottom-28 left-1/3 size-[440px] rounded-full bg-emerald-400/18 dark:bg-emerald-500/12 blur-[95px] will-change-transform" />
        <div className="absolute inset-0 bg-[radial-gradient(#94a3b8_1px,transparent_1px)] dark:bg-[radial-gradient(#1e293b_1px,transparent_1px)] [background-size:24px_24px] opacity-20" />
      </div>

      {/* =========================================================================
          TOP NAVIGATION HEADER
          ========================================================================= */}
      <header className="relative z-10 w-full max-w-6xl mx-auto px-4 sm:px-8 py-5 flex items-center justify-between">
        <Button
          variant="ghost"
          size="sm"
          asChild
          className="liquid-glass-pill rounded-full px-4 text-xs font-semibold hover:bg-white/80 dark:hover:bg-slate-800/80 transition shadow-sm border border-white/60 dark:border-white/10 backdrop-blur-md"
        >
          <Link to="/" className="flex items-center gap-2">
            <ArrowLeft className="size-3.5" />
            <span>{pick(lang, { uz: "Bosh sahifa", ru: "Главная", en: "Home" })}</span>
          </Link>
        </Button>

        <Link to="/" className="flex items-center gap-2.5 group">
          <span className="flex size-9 items-center justify-center rounded-xl bg-gradient-to-tr from-emerald-500 to-teal-400 text-white shadow-md shadow-emerald-500/25 group-hover:scale-105 transition">
            <svg viewBox="0 0 24 24" className="size-5" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
              <polyline points="2 12 6 12 9 4 14 20 17 12 22 12" />
            </svg>
          </span>
          <div className="flex flex-col text-left">
            <span className="font-display text-lg font-black tracking-tight leading-none text-slate-900 dark:text-white">WMAX</span>
            <span className="text-[10px] uppercase font-mono tracking-wider text-emerald-600 dark:text-emerald-400 font-bold">Telehealth</span>
          </div>
        </Link>

        <div className="liquid-glass-pill flex items-center gap-1.5 rounded-full p-1 border border-white/60 dark:border-white/10 backdrop-blur-md shadow-sm">
          <LangSwitcher />
          <ThemeToggle />
        </div>
      </header>

      {/* =========================================================================
          AUTHENTICATION CENTER CARD
          ========================================================================= */}
      <main className="relative z-10 flex-1 flex items-center justify-center px-4 py-8 sm:px-6">
        <div className="w-full max-w-[430px] space-y-4">

          {/* MAIN CARD */}
          <div className="liquid-glass-card relative overflow-hidden rounded-3xl p-6 sm:p-8 border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-2xl">
            {/* Top Specular Edge Glow */}
            <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/90 dark:via-white/40 to-transparent" />
            {/* Corner Subtle Halo */}
            <div className="pointer-events-none absolute -top-16 -right-16 size-40 rounded-full bg-cyan-400/15 dark:bg-cyan-500/10 blur-2xl" />

            {/* Segmented Control: Clinic vs Family */}
            <div className="liquid-glass grid grid-cols-2 p-1 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-xl shadow-sm mb-6">
              <button
                type="button"
                onClick={() => navigate("/doctor")}
                className={cn(
                  "py-2 px-3 rounded-xl font-bold text-xs sm:text-sm flex items-center justify-center gap-2 transition-all cursor-pointer",
                  isClinic
                    ? "bg-white dark:bg-white/15 text-slate-900 dark:text-white shadow-md border border-white/80 dark:border-white/20"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                <Stethoscope className={cn("size-4", isClinic ? "text-emerald-600 dark:text-emerald-400" : "")} />
                <span>{pick(lang, { uz: "Klinika", ru: "Клиника", en: "Clinic" })}</span>
              </button>

              <button
                type="button"
                onClick={() => navigate("/r")}
                className={cn(
                  "py-2 px-3 rounded-xl font-bold text-xs sm:text-sm flex items-center justify-center gap-2 transition-all cursor-pointer",
                  !isClinic
                    ? "bg-white dark:bg-white/15 text-slate-900 dark:text-white shadow-md border border-white/80 dark:border-white/20"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                <HeartHandshake className={cn("size-4", !isClinic ? "text-sky-600 dark:text-sky-400" : "")} />
                <span>{pick(lang, { uz: "Bemor va oila", ru: "Пациент и семья", en: "Patient & Family" })}</span>
              </button>
            </div>

            {/* Header info */}
            <div className="text-left mb-6 space-y-1">
              <div className="flex items-center gap-2">
                <span className={cn("size-2 rounded-full", isClinic ? "bg-emerald-500 animate-pulse" : "bg-sky-500 animate-pulse")} />
                <span className="text-[11px] font-bold uppercase tracking-wider text-muted-foreground">
                  {isClinic
                    ? pick(lang, { uz: "Himoyalangan klinik stansiya", ru: "Защищенный доступ", en: "Protected Station" })
                    : pick(lang, { uz: "Yagona oilaviy hisob", ru: "Единый семейный аккаунт", en: "Unified Family Account" })}
                </span>
              </div>
              <h1 className="text-2xl font-black tracking-tight text-foreground font-display">
                {isClinic
                  ? pick(lang, { uz: "Klinik ish stansiyasi", ru: "Вход для врачей", en: "Clinician Login" })
                  : pick(lang, { uz: "Bemor va oila portali", ru: "Портал пациента и семьи", en: "Patient & Family Portal" })}
              </h1>
              <p className="text-xs text-muted-foreground leading-relaxed">
                {isClinic
                  ? pick(lang, {
                      uz: "Telemetriya, triaj va bemorlar monitoringi tizimi",
                      ru: "Телеметрия, триаж и мониторинг пациентов",
                      en: "Telemetry, triage, and patient monitoring station",
                    })
                  : pick(lang, {
                      uz: "O'z salomatligingiz va yaqinlaringiz holati bitta joyda",
                      ru: "Состояние вашего здоровья и близких в одном месте",
                      en: "Personal health and loved ones' vitals in one place",
                    })}
              </p>
            </div>

            {/* Clinic Role Selection (Doctor vs Nurse) */}
            {isClinic && (
              <div className="liquid-glass grid grid-cols-2 gap-1 rounded-xl p-1 border border-white/50 dark:border-white/10 backdrop-blur-md mb-4">
                {(["doctor", "nurse"] as const).map((role) => (
                  <button
                    key={role}
                    type="button"
                    onClick={() => setClinicRole(role)}
                    className={cn(
                      "rounded-lg py-1.5 text-xs font-semibold transition cursor-pointer flex items-center justify-center gap-1.5",
                      clinicRole === role
                        ? "bg-white/95 dark:bg-white/20 text-foreground shadow-sm border border-white/60 dark:border-white/20"
                        : "text-muted-foreground hover:text-foreground",
                    )}
                  >
                    {role === "doctor" ? (
                      <Stethoscope className="size-3.5 text-emerald-600 dark:text-emerald-400" />
                    ) : (
                      <ShieldCheck className="size-3.5 text-teal-600 dark:text-teal-400" />
                    )}
                    <span>{tc(role === "doctor" ? "login.role_doctor" : "login.role_nurse", lang)}</span>
                  </button>
                ))}
              </div>
            )}

            {/* Error banner */}
            {error && (
              <Alert variant="destructive" className="liquid-glass border-rose-500/40 bg-rose-500/10 text-rose-900 dark:text-rose-200 backdrop-blur-md rounded-2xl mb-4 py-2.5">
                <AlertCircle className="size-4 text-rose-600 dark:text-rose-400 shrink-0 mt-0.5" />
                <div className="flex-1 space-y-2 text-left">
                  <AlertDescription className="text-xs font-medium leading-relaxed">{error}</AlertDescription>
                  {(error.includes("Bemor va Oila") || error.includes("Klinika")) && (
                    <Button
                      type="button"
                      size="sm"
                      variant="outline"
                      onClick={() => navigate(isClinic ? "/r" : "/doctor")}
                      className="h-7 text-xs px-2.5 rounded-lg border-rose-400/50 bg-white/40 dark:bg-black/40 hover:bg-white/80 dark:hover:bg-white/10 text-foreground cursor-pointer"
                    >
                      <span>{isClinic ? "Bemor va oila portaliga o'tish →" : "Klinik stansiyaga o'tish →"}</span>
                    </Button>
                  )}
                </div>
              </Alert>
            )}

            {/* Form */}
            <form onSubmit={submit} className="space-y-4 text-left">
              <div className="space-y-1.5">
                <Label htmlFor="auth-phone" className="text-xs font-semibold text-foreground">
                  {pick(lang, { uz: "Telefon raqami", ru: "Номер телефона", en: "Phone number" })}
                </Label>
                <div className="relative">
                  <Phone className="text-muted-foreground/70 pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2" />
                  <Input
                    id="auth-phone"
                    type="tel"
                    inputMode="tel"
                    autoComplete="tel"
                    className="liquid-glass-input h-11 pl-10 pr-4 text-sm rounded-xl font-medium"
                    placeholder="+998 90 123 45 67"
                    value={phone}
                    onChange={(e) => setPhone(e.target.value)}
                    required
                  />
                </div>
              </div>

              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <Label htmlFor="auth-secret" className="text-xs font-semibold text-foreground">
                    {isClinic
                      ? pick(lang, { uz: "Maxfiy parol", ru: "Пароль", en: "Password" })
                      : pick(lang, { uz: "Maxfiy PIN kod", ru: "PIN-код", en: "PIN code" })}
                  </Label>
                  {!isClinic && (
                    <span className="text-[11px] font-mono text-muted-foreground">
                      {pick(lang, { uz: "6 xonali PIN", ru: "6-значный PIN", en: "6 digits" })}
                    </span>
                  )}
                </div>
                <div className="relative">
                  {isClinic ? (
                    <Lock className="text-muted-foreground/70 pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2" />
                  ) : (
                    <KeyRound className="text-muted-foreground/70 pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2" />
                  )}
                  <Input
                    id="auth-secret"
                    type={showSecret ? "text" : "password"}
                    autoComplete={isClinic ? "current-password" : "one-time-code"}
                    inputMode={isClinic ? undefined : "numeric"}
                    maxLength={isClinic ? undefined : 6}
                    className={cn(
                      "liquid-glass-input h-11 pl-10 pr-10 text-sm rounded-xl font-medium",
                      !isClinic && "tracking-[0.2em] font-mono font-bold text-base",
                    )}
                    placeholder={isClinic ? "••••••••" : "••••••"}
                    value={secret}
                    onChange={(e) => setSecret(e.target.value)}
                    required
                  />
                  <button
                    type="button"
                    onClick={() => setShowSecret((prev) => !prev)}
                    className="text-muted-foreground hover:text-foreground absolute top-1/2 right-2.5 -translate-y-1/2 cursor-pointer p-1.5 rounded-lg hover:bg-white/20 transition"
                    tabIndex={-1}
                    aria-label={showSecret ? "Hide secret" : "Show secret"}
                  >
                    {showSecret ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
                  </button>
                </div>
              </div>

              {/* Submit Button */}
              <Button
                type="submit"
                size="lg"
                className="relative overflow-hidden h-11 w-full gap-2 rounded-xl font-bold text-sm text-white bg-gradient-to-r from-emerald-600 via-teal-600 to-sky-600 hover:from-emerald-500 hover:via-teal-500 hover:to-sky-500 shadow-md shadow-emerald-500/25 border border-white/30 backdrop-blur-md transition-all cursor-pointer mt-2"
                disabled={busy}
              >
                <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-white/40" />
                {busy ? <Loader2 className="size-4 animate-spin" /> : <ArrowRight className="size-4" />}
                <span>
                  {busy
                    ? pick(lang, { uz: "Tekshirilmoqda...", ru: "Вход...", en: "Authenticating..." })
                    : pick(lang, { uz: "Tizimga kirish", ru: "Войти в систему", en: "Sign In" })}
                </span>
              </Button>
            </form>

            {/* Quick Test Accounts 1-Click Access */}
            <div className="mt-5 pt-4 border-t border-white/40 dark:border-white/10 flex flex-col items-center gap-3 text-xs text-muted-foreground">
              <div className="flex items-center gap-1.5 font-semibold text-slate-700 dark:text-slate-300">
                <Sparkles className="size-3.5 text-amber-500" />
                <span>{pick(lang, { uz: "Tezkor sinov (1-bosishda kirish):", ru: "Быстрый вход (в 1 клик):", en: "1-Click Quick Access:" })}</span>
              </div>

              <div className="grid w-full gap-2 text-left">
                {isClinic ? (
                  <>
                    <button
                      type="button"
                      onClick={() => void handleQuickLogin("doctor")}
                      disabled={busy}
                      className="w-full flex items-center justify-between p-2.5 rounded-2xl border border-emerald-500/30 bg-emerald-500/5 hover:bg-emerald-500/15 dark:hover:bg-emerald-500/15 transition cursor-pointer text-left group"
                    >
                      <div className="flex items-center gap-2.5">
                        <div className="size-8 rounded-xl bg-emerald-500/20 text-emerald-600 dark:text-emerald-400 flex items-center justify-center font-bold text-xs">
                          DI
                        </div>
                        <div>
                          <p className="font-semibold text-xs text-foreground group-hover:text-emerald-600 dark:group-hover:text-emerald-400 transition">
                            Doktor Islom Yusupov
                          </p>
                          <p className="text-[11px] text-muted-foreground font-mono">+998 90 123 45 67 · Kardiolog</p>
                        </div>
                      </div>
                      <span className="text-[11px] font-semibold text-emerald-600 dark:text-emerald-400 group-hover:underline flex items-center gap-1">
                        Kirish <ArrowRight className="size-3" />
                      </span>
                    </button>

                    <button
                      type="button"
                      onClick={() => void handleQuickLogin("nurse")}
                      disabled={busy}
                      className="w-full flex items-center justify-between p-2.5 rounded-2xl border border-teal-500/30 bg-teal-500/5 hover:bg-teal-500/15 dark:hover:bg-teal-500/15 transition cursor-pointer text-left group"
                    >
                      <div className="flex items-center gap-2.5">
                        <div className="size-8 rounded-xl bg-teal-500/20 text-teal-600 dark:text-teal-400 flex items-center justify-center font-bold text-xs">
                          ZO
                        </div>
                        <div>
                          <p className="font-semibold text-xs text-foreground group-hover:text-teal-600 dark:group-hover:text-teal-400 transition">
                            Hamshira Zilola Otajonova
                          </p>
                          <p className="text-[11px] text-muted-foreground font-mono">+998 90 123 45 68 · Hamshira</p>
                        </div>
                      </div>
                      <span className="text-[11px] font-semibold text-teal-600 dark:text-teal-400 group-hover:underline flex items-center gap-1">
                        Kirish <ArrowRight className="size-3" />
                      </span>
                    </button>
                  </>
                ) : (
                  <button
                    type="button"
                    onClick={() => void handleQuickLogin("family")}
                    disabled={busy}
                    className="w-full flex items-center justify-between p-2.5 rounded-2xl border border-sky-500/30 bg-sky-500/5 hover:bg-sky-500/15 dark:hover:bg-sky-500/15 transition cursor-pointer text-left group"
                  >
                    <div className="flex items-center gap-2.5">
                      <div className="size-8 rounded-xl bg-sky-500/20 text-sky-600 dark:text-sky-400 flex items-center justify-center font-bold text-xs">
                        DR
                      </div>
                      <div>
                        <p className="font-semibold text-xs text-foreground group-hover:text-sky-600 dark:group-hover:text-sky-400 transition">
                          Dilnoza Ro'zmetova
                        </p>
                        <p className="text-[11px] text-muted-foreground font-mono">+998 90 111 00 11 · PIN: 112233</p>
                      </div>
                    </div>
                    <span className="text-[11px] font-semibold text-sky-600 dark:text-sky-400 group-hover:underline flex items-center gap-1">
                      Kirish <ArrowRight className="size-3" />
                    </span>
                  </button>
                )}
              </div>

              {/* Demo Mode Link */}
              <button
                type="button"
                onClick={() => (props.audience === "clinic" ? props.onDemo(clinicRole) : props.onDemo())}
                className="text-[11px] text-amber-600 dark:text-amber-400 hover:underline font-semibold cursor-pointer pt-1"
              >
                {pick(lang, {
                  uz: "Yoki serverga ulanmasdan Demo rejimida ko'rish →",
                  ru: "Или войти в автономный Демо-режим →",
                  en: "Or enter offline Demo sandbox →",
                })}
              </button>
            </div>

          </div>

          {/* Under card note */}
          <p className="text-[11px] text-slate-500 dark:text-slate-400 text-center flex items-center justify-center gap-1.5">
            <ShieldCheck className="size-3.5 text-emerald-500 shrink-0" />
            <span>
              {pick(lang, {
                uz: "WMAX — klinik protokollar asosidagi masofaviy monitoring platformasi.",
                ru: "WMAX — платформа дистанционного мониторинга на базе протоколов.",
                en: "WMAX — remote monitoring platform governed by clinical protocols.",
              })}
            </span>
          </p>

        </div>
      </main>

      {/* =========================================================================
          FOOTER COPYRIGHT
          ========================================================================= */}
      <footer className="relative z-10 w-full max-w-6xl mx-auto px-4 py-4 text-center text-[11px] text-slate-400">
        WMAX Telehealth Platform © 2026
      </footer>
    </div>
  );
}
