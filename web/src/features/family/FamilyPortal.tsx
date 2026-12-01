import { useCallback, useEffect, useRef, useState } from "react";
import { useNavigate, useParams } from "react-router";
import { LogOut, RefreshCw, UserCheck, Users, WifiOff } from "lucide-react";
import { Brand } from "@/components/app/brand";
import { LevelDot } from "@/components/app/level-badge";
import { LangSwitcher, ThemeToggle } from "@/components/app/prefs-controls";
import { DemoBanner, ErrorState, LoadingState } from "@/components/app/states";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { AuthScreen } from "@/features/auth/AuthScreen";
import { pick } from "@/i18n";
import { t } from "@/i18n/family";
import {
  clearTokens,
  fetchRelativeView,
  getDemoRelativeView,
  getStoredPatients,
  getStoredToken,
  isRelativeDemoSession,
  loginRelative,
  startDemoRelativeSession,
} from "@/lib/family-api";
import { usePrefs } from "@/lib/prefs";
import { loadTelegram } from "@/lib/telegram";
import type { AlertLevel, RelativePatientItem, RelativeView } from "@/lib/types";
import { cn } from "@/lib/utils";
import { FamilyDashboard } from "./FamilyDashboard";

const PENDING_TOKEN_KEY = "wmax_pending_token";

function readPending(): string | null {
  try {
    return sessionStorage.getItem(PENDING_TOKEN_KEY);
  } catch {
    return null;
  }
}

function writePending(token: string | null) {
  try {
    if (token) sessionStorage.setItem(PENDING_TOKEN_KEY, token);
    else sessionStorage.removeItem(PENDING_TOKEN_KEY);
  } catch {
    // storage blocked in some webviews
  }
}

/** Unified Patient & Family Portal: /r, /r/:token, /relative — also served as the Telegram Mini App. */
export function FamilyPortal() {
  const { lang } = usePrefs();
  const navigate = useNavigate();
  const { token: routeToken } = useParams();

  const [signedIn, setSignedIn] = useState(() => !!getStoredToken());
  const [isDemo, setIsDemo] = useState(() => isRelativeDemoSession());
  const [patients, setPatients] = useState<RelativePatientItem[]>(getStoredPatients);
  const [viewToken, setViewToken] = useState<string | null>(null);
  const [view, setView] = useState<RelativeView | null>(null);
  const [loading, setLoading] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [inTelegram, setInTelegram] = useState(false);
  const deepLinkRef = useRef<string | null>(null);

  const logout = useCallback(() => {
    clearTokens();
    writePending(null);
    setSignedIn(false);
    setIsDemo(false);
    setPatients([]);
    setViewToken(null);
    setView(null);
    setError(null);
  }, []);

  const startDemo = useCallback(async () => {
    const demo = await startDemoRelativeSession();
    setIsDemo(true);
    setSignedIn(true);
    setPatients(demo.patients);
    const initial = demo.patients[0]?.access_token || demo.patients[0]?.id || "self";
    setViewToken(initial);
  }, []);

  // Deep link: Telegram start_param, ?t=<token> or /r/<token>. Without a session it waits for login.
  useEffect(() => {
    let cancelled = false;
    const searchToken = new URLSearchParams(window.location.search).get("t");
    const wantsDemo = new URLSearchParams(window.location.search).get("demo") === "true";

    void loadTelegram().then((tg) => {
      if (cancelled) return;
      if (tg) {
        tg.ready();
        tg.expand();
        setInTelegram(!!tg.initData);
      }
      const link = tg?.initDataUnsafe?.start_param || searchToken || routeToken || null;
      deepLinkRef.current = link;
      const hasSession = !!getStoredToken();
      if (link) {
        if (hasSession) setViewToken(link);
        else writePending(link);
      } else if (hasSession) {
        const stored = getStoredPatients();
        setViewToken((current) => current ?? stored[0]?.access_token ?? stored[0]?.id ?? "self");
      }
      if (wantsDemo && !hasSession) void startDemo();
    });
    return () => {
      cancelled = true;
    };
  }, [routeToken, startDemo]);

  const load = useCallback(
    async (token: string, silent = false) => {
      if (silent) {
        setRefreshing(true);
      } else {
        setLoading(true);
      }
      setError(null);
      try {
        const data = await fetchRelativeView(token, isDemo);
        setView(data);
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        if (msg === "UNAUTHORIZED") {
          logout();
          return;
        }
        if (!silent) {
          setError(msg);
          setView(null);
        }
      } finally {
        setLoading(false);
        setRefreshing(false);
      }
    },
    [isDemo, logout],
  );

  useEffect(() => {
    if (signedIn && viewToken) {
      // oxlint-disable-next-line react/set-state-in-effect -- the selected patient's view is fetched from the API
      void load(viewToken);
    }
  }, [signedIn, viewToken, load]);

  // Telemetry auto-refresh every 20 seconds while active
  useEffect(() => {
    if (!signedIn || !viewToken) return;
    const timer = setInterval(() => {
      void load(viewToken, true);
    }, 20000);
    return () => clearInterval(timer);
  }, [signedIn, viewToken, load]);

  // Unified login handler for patient and caregiver
  const handleLogin = async (phone: string, secret: string) => {
    const res = await loginRelative(phone, secret);
    const pending = readPending();
    writePending(null);
    const patientItems = res.patients ?? [];
    setPatients(patientItems);
    setIsDemo(false);
    setSignedIn(true);

    const firstToken =
      patientItems.find((p) => p.is_self)?.access_token ||
      patientItems[0]?.access_token ||
      patientItems[0]?.id ||
      "self";

    setViewToken(pending ?? firstToken);
  };

  const exitDemo = () => {
    logout();
    navigate("/r", { replace: true });
  };

  const setDemoState = async (level: AlertLevel) => {
    setView(await getDemoRelativeView(viewToken ?? undefined, level));
  };

  if (!signedIn) {
    return <AuthScreen audience="family" onLogin={handleLogin} onDemo={() => void startDemo()} />;
  }

  const activePatient = patients.find(
    (p) =>
      (p.access_token && p.access_token === viewToken) ||
      p.id === viewToken ||
      (p.is_self && (viewToken === "self" || !viewToken)),
  );

  return (
    <div className="relative min-h-svh bg-background overflow-x-hidden selection:bg-sky-500/20 selection:text-sky-700 dark:selection:text-sky-300">
      {/* Liquid Glass Ambient Gradient Orbs (VisionOS / iOS 18 dynamic depth) */}
      <div className="pointer-events-none fixed inset-0 z-0 overflow-hidden" aria-hidden="true">
        {/* Top luminous cyan/sky orb */}
        <div className="animate-orb absolute -top-36 left-1/2 -translate-x-1/2 h-[420px] w-[620px] rounded-full bg-gradient-to-tr from-sky-400/25 via-teal-300/18 to-transparent blur-[100px] dark:from-sky-500/18 dark:via-teal-400/12 dark:to-transparent" />
        {/* Right ambient emerald/sky glow */}
        <div className="animate-orb-reverse absolute top-1/4 -right-24 h-[440px] w-[440px] rounded-full bg-gradient-to-br from-cyan-400/18 via-emerald-400/12 to-transparent blur-[110px] dark:from-cyan-500/12 dark:via-emerald-500/8 dark:to-transparent" />
        {/* Bottom subtle violet/indigo glow */}
        <div className="animate-orb absolute -bottom-24 -left-20 h-[480px] w-[480px] rounded-full bg-gradient-to-tr from-indigo-400/15 via-sky-400/10 to-transparent blur-[120px] dark:from-indigo-500/10 dark:via-sky-500/8 dark:to-transparent" />
      </div>

      {isDemo && (
        <div className="relative z-40">
          <DemoBanner
            title={t("demo.banner_title", lang)}
            text={t("demo.banner_text", lang)}
            actionLabel={t("demo.switch_to_prod", lang)}
            onExit={exitDemo}
          />
        </div>
      )}

      {/* Floating Frosted Liquid Glass Header */}
      <header
        className="liquid-glass sticky top-0 z-30 transition-all border-b border-white/40 dark:border-white/10 shadow-xs"
        style={{ paddingTop: "env(safe-area-inset-top)" }}
      >
        <div className="mx-auto flex h-14 max-w-3xl items-center gap-2 px-4">
          <Brand subtitle={t("login.title", lang)} className="mr-auto" />
          <Button
            variant="ghost"
            size="icon"
            onClick={() => viewToken && void load(viewToken)}
            disabled={loading || refreshing}
            title={pick(lang, { uz: "Yangilash", ru: "Обновить", en: "Refresh" })}
            aria-label="Refresh"
            className="hover:bg-white/50 dark:hover:bg-white/10 rounded-xl transition"
          >
            <RefreshCw className={cn("size-4", (loading || refreshing) && "animate-spin text-sky-500")} />
          </Button>
          <LangSwitcher />
          <ThemeToggle />
          {!inTelegram && (
            <Button
              variant="ghost"
              size="icon"
              onClick={logout}
              aria-label={t("logout", lang)}
              title={t("logout", lang)}
              className="hover:bg-white/50 dark:hover:bg-white/10 rounded-xl transition"
            >
              <LogOut className="size-4" />
            </Button>
          )}
        </div>
      </header>

      <main className="relative z-10 mx-auto max-w-3xl space-y-5 px-4 py-5 pb-[max(1.25rem,env(safe-area-inset-bottom))]">
        {/* Patient Switcher Header - Liquid Glass Capsule */}
        {patients.length > 1 ? (
          <div className="liquid-glass-card rounded-2xl p-3.5 sm:p-4 shadow-sm border border-white/60 dark:border-white/10 space-y-3 relative overflow-hidden backdrop-blur-2xl">
            <div className="flex items-center justify-between gap-2">
              <span className="text-muted-foreground text-xs font-medium flex items-center gap-1.5">
                <span className="flex size-5 items-center justify-center rounded-lg bg-sky-500/10 text-sky-600 dark:text-sky-400">
                  <Users className="size-3.5" />
                </span>
                {t("patients.title", lang)}
              </span>
              <span className="liquid-glass-pill px-2.5 py-0.5 rounded-full text-muted-foreground text-[11px] font-medium">
                {patients.length} {pick(lang, { uz: "ta profil", ru: "профилей", en: "profiles" })}
              </span>
            </div>

            <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-2.5">
              <Select
                value={
                  activePatient
                    ? activePatient.access_token || activePatient.id || "self"
                    : (viewToken ?? undefined)
                }
                onValueChange={(val) => setViewToken(val)}
              >
                <SelectTrigger className="liquid-glass-input w-full font-medium h-10 rounded-xl">
                  <SelectValue placeholder={t("patients.select", lang)} />
                </SelectTrigger>
                <SelectContent className="liquid-glass border-white/40 dark:border-white/15 backdrop-blur-2xl rounded-xl shadow-xl">
                  {patients.map((p) => {
                    const val = p.access_token || p.id || "self";
                    return (
                      <SelectItem key={p.id} value={val} className="py-2.5 rounded-lg focus:bg-sky-500/15 cursor-pointer">
                        <div className="flex items-center gap-2">
                          <LevelDot level={p.level} />
                          <span className="font-semibold">{p.full_name}</span>
                          {p.is_self ? (
                            <Badge variant="secondary" className="bg-sky-100/90 text-sky-800 dark:bg-sky-900/60 dark:text-sky-200 border-0 text-[10px] px-1.5 py-0 h-4">
                              {t("patients.self_badge", lang)}
                            </Badge>
                          ) : p.relationship ? (
                            <span className="text-muted-foreground text-xs font-normal">· {p.relationship}</span>
                          ) : null}
                        </div>
                      </SelectItem>
                    );
                  })}
                </SelectContent>
              </Select>

              {/* Quick toggle chips in liquid glass */}
              <div className="flex items-center gap-1.5 overflow-x-auto pb-1 sm:pb-0">
                {patients.map((p) => {
                  const val = p.access_token || p.id || "self";
                  const isSelected =
                    viewToken === val ||
                    (p.is_self && (viewToken === "self" || !viewToken)) ||
                    p.id === viewToken;
                  return (
                    <button
                      key={`chip-${p.id}`}
                      type="button"
                      onClick={() => setViewToken(val)}
                      className={cn(
                        "inline-flex shrink-0 items-center gap-1.5 rounded-xl px-3 py-1.5 text-xs font-medium transition cursor-pointer border",
                        isSelected
                          ? "liquid-glass bg-sky-500/15 dark:bg-sky-500/25 text-sky-950 dark:text-sky-100 border-sky-400/60 dark:border-sky-400/40 shadow-[0_0_15px_-2px_rgba(14,165,233,0.35)]"
                          : "liquid-glass-pill text-muted-foreground hover:text-foreground hover:bg-white/70 dark:hover:bg-slate-800/70 border-white/30 dark:border-white/10",
                      )}
                    >
                      <LevelDot level={p.level} className={cn("size-2", isSelected && "animate-pulse")} />
                      <span>{p.is_self ? pick(lang, { uz: "O'zim", ru: "Я", en: "Myself" }) : p.full_name.split(" ")[0]}</span>
                      {p.is_self && (
                        <span className="flex size-1.5 rounded-full bg-sky-500 shadow-[0_0_6px_rgba(14,165,233,0.8)]" />
                      )}
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        ) : patients.length === 1 ? (
          <div className="liquid-glass-card flex items-center justify-between rounded-2xl px-4 py-3 text-xs text-muted-foreground border border-white/60 dark:border-white/10 shadow-sm">
            <div className="flex items-center gap-2.5">
              <span className="flex size-6 items-center justify-center rounded-xl bg-sky-500/10 text-sky-600 dark:text-sky-400">
                <UserCheck className="size-3.5" />
              </span>
              <span className="font-semibold text-foreground text-sm">{patients[0].full_name}</span>
              {patients[0].is_self && (
                <Badge variant="secondary" className="bg-sky-100 text-sky-800 dark:bg-sky-900/60 dark:text-sky-200 border-0 text-[10px]">
                  {t("patients.self_badge", lang)}
                </Badge>
              )}
            </div>
            <span className="liquid-glass-pill px-2.5 py-1 rounded-full font-medium text-[11px] text-muted-foreground flex items-center gap-1.5">
              <span className="size-1.5 rounded-full bg-emerald-500 shadow-[0_0_6px_rgba(16,185,129,0.8)] animate-pulse" />
              {pick(lang, { uz: "Faol monitoring", ru: "Активный мониторинг", en: "Active monitoring" })}
            </span>
          </div>
        ) : null}

        {loading && !view ? (
          <LoadingState label={t("app.loading", lang)} />
        ) : error && !view ? (
          <ErrorState
            title={t("error.fetch_failed", lang)}
            description={error}
            retryLabel={t("error.retry", lang)}
            onRetry={viewToken ? () => void load(viewToken) : undefined}
            extra={
              <Button variant="ghost" onClick={logout}>
                <LogOut className="size-4" />
                {t("error.back_to_login", lang)}
              </Button>
            }
          />
        ) : view ? (
          <>
            {refreshing && (
              <p className="text-muted-foreground flex items-center gap-1.5 text-xs">
                <RefreshCw className="size-3 animate-spin text-sky-600" />
                {pick(lang, { uz: "Ma'lumotlar yangilanmoqda...", ru: "Данные обновляются...", en: "Refreshing data..." })}
              </p>
            )}
            <FamilyDashboard
              view={view}
              lang={lang}
              isDemo={isDemo}
              relationship={activePatient?.is_self ? t("patients.self_badge", lang) : activePatient?.relationship}
              onDemoState={isDemo ? (l) => void setDemoState(l) : undefined}
            />
          </>
        ) : (
          <ErrorState
            title={t("patients.title", lang)}
            description={pick(lang, {
              uz: "Hisobingizga hali bemor profili biriktirilmagan. Shifokor bilan bog'laning yoki PIN kodni tekshiring.",
              ru: "К вашей учётной записи пока не привязан профиль пациента. Обратитесь к врачу или проверьте PIN-код.",
              en: "No patient profile is linked to your account yet. Contact your clinic or verify your PIN.",
            })}
            retryLabel={t("error.retry", lang)}
            extra={
              <Button variant="ghost" onClick={logout}>
                <WifiOff className="size-4" />
                {t("error.back_to_login", lang)}
              </Button>
            }
          />
        )}
      </main>
    </div>
  );
}
