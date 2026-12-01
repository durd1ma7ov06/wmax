import { useCallback, useEffect, useState } from "react";
import { Link, useParams } from "react-router";
import { toast } from "sonner";
import {
  Activity,
  AlertTriangle,
  ArrowLeft,
  Building2,
  CheckCircle2,
  ClipboardCheck,
  Clock,
  ExternalLink,
  Info,
  Lightbulb,
  Loader2,
  LogOut,
  MapPin,
  Pill,
  Plus,
  Printer,
  Ban,
  Stethoscope,
  User,
} from "lucide-react";
import { LevelBadge, LevelDot } from "@/components/app/level-badge";
import { EmptyState, ErrorState, LoadingState } from "@/components/app/states";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useNow } from "@/hooks/use-now";
import { pick } from "@/i18n";
import { t } from "@/i18n/clinic";
import {
  approveBaseline,
  confirmTask,
  dischargePatient,
  fetchNurseHandover,
  fetchPatientDetail,
  fetchPatientFullProfile,
  prescribeMedication,
  stopMedication,
} from "@/lib/clinic-api";
import { formatAgo, formatCountdown, formatDate, formatDateTime, msUntil } from "@/lib/format";
import { usePrefs } from "@/lib/prefs";
import type { NurseHandoverSBAR, PatientDetail, PatientFullProfile } from "@/lib/types";
import { cn } from "@/lib/utils";
import { ConfirmTaskDialog } from "./ConfirmTaskDialog";
import { NurseHandoverPanel } from "./NurseHandoverPanel";
import { ParamChart } from "./ParamChart";
import { useClinicData, useClinicSession } from "./session";

function errText(err: unknown) {
  return err instanceof Error ? err.message : String(err);
}

function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="space-y-0.5">
      <dt className="text-muted-foreground text-xs">{label.replace(/:$/, "")}</dt>
      <dd className="text-sm font-medium">{children}</dd>
    </div>
  );
}

export function PatientDetailPage() {
  const { id = "" } = useParams();
  const { lang } = usePrefs();
  const { isDemo, logout } = useClinicSession();
  const { revision, reloadPatients } = useClinicData();
  const now = useNow(15000);

  const [patient, setPatient] = useState<PatientDetail | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [profile, setProfile] = useState<PatientFullProfile | null>(null);
  const [profileError, setProfileError] = useState(false);
  const [handover, setHandover] = useState<NurseHandoverSBAR | null | undefined>(undefined);
  const [handoverLoading, setHandoverLoading] = useState(false);
  const [dialog, setDialog] = useState<"confirm" | "approve" | "discharge" | null>(null);
  const [busy, setBusy] = useState(false);

  // Medication prescribing state
  const [isPrescribeOpen, setIsPrescribeOpen] = useState(false);
  const [medName, setMedName] = useState("");
  const [medDose, setMedDose] = useState("");
  const [medFreq, setMedFreq] = useState("");
  const [medAffects, setMedAffects] = useState<"none" | "sbp" | "hr" | "both">("sbp");
  const [medSubmitting, setMedSubmitting] = useState(false);

  // Medication stopping state
  const [stoppingMed, setStoppingMed] = useState<{ id: string; name: string } | null>(null);
  const [stopReason, setStopReason] = useState("");
  const [stopSubmitting, setStopSubmitting] = useState(false);

  const handleAuth = useCallback(
    (err: unknown) => {
      if (errText(err) === "UNAUTHORIZED") {
        logout();
        return true;
      }
      return false;
    },
    [logout],
  );

  const load = useCallback(async () => {
    try {
      const data = await fetchPatientDetail(id, isDemo);
      setPatient(data);
      setError(null);
    } catch (err) {
      if (!handleAuth(err)) setError(errText(err));
    }
  }, [id, isDemo, handleAuth]);

  const loadProfile = useCallback(async () => {
    try {
      const p = await fetchPatientFullProfile(id, isDemo);
      setProfile(p);
      setProfileError(false);
    } catch (err) {
      if (!handleAuth(err)) setProfileError(true);
    }
  }, [id, isDemo, handleAuth]);

  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect -- detail refetches on route change and realtime ticks
    void load();
  }, [load, revision]);

  useEffect(() => {
    void loadProfile();
  }, [loadProfile]);

  const handlePrescribeMed = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!medName.trim() || !medDose.trim()) {
      toast.error(pick(lang, { uz: "Dori nomi va dozasini kiriting", ru: "Укажите название и дозу", en: "Please enter name and dose" }));
      return;
    }
    setMedSubmitting(true);
    try {
      const affects_params: Record<string, "lowers" | "raises"> = {};
      if (medAffects === "sbp") affects_params.sbp = "lowers";
      if (medAffects === "hr") affects_params.hr = "lowers";
      if (medAffects === "both") {
        affects_params.sbp = "lowers";
        affects_params.hr = "lowers";
      }

      await prescribeMedication(
        id,
        {
          name: medName.trim(),
          dose: medDose.trim(),
          frequency: medFreq.trim() || "Kuniga 1 marta (ertalab 08:00)",
          route: "oral",
          affects_params,
          started_at: new Date().toISOString().slice(0, 10),
        },
        isDemo,
      );
      toast.success(pick(lang, { uz: "Dori muvaffaqiyatli tayinlandi", ru: "Препарат успешно назначен", en: "Medication prescribed successfully" }));
      setIsPrescribeOpen(false);
      setMedName("");
      setMedDose("");
      setMedFreq("");
      await loadProfile();
    } catch (err) {
      if (!handleAuth(err)) toast.error(errText(err));
    } finally {
      setMedSubmitting(false);
    }
  };

  const handleConfirmStopMed = async () => {
    if (!stoppingMed) return;
    setStopSubmitting(true);
    try {
      await stopMedication(
        id,
        stoppingMed.id,
        stopReason.trim() || "Shifokor ko'rsatmasi bilan bekor qilindi",
        isDemo,
      );
      toast.success(pick(lang, { uz: "Dori qabuli to'xtatildi", ru: "Приём препарата прекращён", en: "Medication discontinued" }));
      setStoppingMed(null);
      setStopReason("");
      await loadProfile();
    } catch (err) {
      if (!handleAuth(err)) toast.error(errText(err));
    } finally {
      setStopSubmitting(false);
    }
  };

  const loadHandover = useCallback(async () => {
    setHandoverLoading(true);
    try {
      setHandover(await fetchNurseHandover(id, isDemo));
    } catch (err) {
      if (!handleAuth(err)) setHandover(null);
    } finally {
      setHandoverLoading(false);
    }
  }, [id, isDemo, handleAuth]);

  const run = async (action: () => Promise<void>, success: string) => {
    setBusy(true);
    try {
      await action();
      toast.success(success);
      setDialog(null);
      await Promise.all([load(), reloadPatients(true)]);
    } catch (err) {
      if (!handleAuth(err)) toast.error(errText(err));
    } finally {
      setBusy(false);
    }
  };

  if (error && !patient) {
    return (
      <div className="space-y-4">
        <BackLink />
        <ErrorState title={t("error.server_connection", lang)} description={error} onRetry={() => void load()} retryLabel={t("error.retry", lang)} />
      </div>
    );
  }
  if (!patient) return <LoadingState label={t("app.loading", lang)} />;

  const activeTask = patient.tasks.find((task) => task.status !== "done" && task.type === "active_call");
  const remaining = activeTask ? msUntil(activeTask.due_at, now) : null;
  const overdue = remaining !== null && remaining <= 0;
  const urgent = remaining !== null && remaining > 0 && remaining < 4 * 3600 * 1000;
  const code = `K-2026/${patient.id.replace(/-/g, "").slice(0, 4).toUpperCase()}`;

  return (
    <div className="space-y-6">
      <BackLink />

      {/* Clinical passport */}
      <div className="liquid-glass-card p-6 border-white/40 dark:border-white/15">
        <div className="space-y-4">
          <div className="flex flex-col gap-4 lg:flex-row lg:items-start lg:justify-between">
            <div className="min-w-0 space-y-2">
              <div className="text-muted-foreground flex items-center gap-2 text-xs">
                <span className="font-mono">№ {code}</span>
                <span>·</span>
                <span>
                  {pick(lang, { uz: "Oxirgi o'lchov", ru: "Последнее измерение", en: "Last reading" })}: {formatAgo(patient.last_reading_at, lang, now)}
                </span>
              </div>
              <div className="flex flex-wrap items-center gap-3">
                <h1 className="font-display text-2xl font-bold tracking-tight">{patient.full_name}</h1>
                <LevelBadge level={patient.level} label={t(`state.${patient.level}`, lang)} className="text-sm" />
              </div>
            </div>
            <div className="no-print flex flex-wrap gap-2">
              <Button variant="outline" size="sm" className="liquid-glass-pill hover:bg-white/70 dark:hover:bg-white/10" onClick={() => window.print()}>
                <Printer />
                {t("detail.print", lang)}
              </Button>
              {patient.phase === "learning" && !patient.baseline_approved && (
                <Button size="sm" className="liquid-glow-sky font-medium" onClick={() => setDialog("approve")}>
                  <CheckCircle2 />
                  {t("detail.approve_baseline", lang)}
                </Button>
              )}
              {!activeTask && (
                <Button variant="outline" size="sm" className="liquid-glass-pill hover:bg-white/70 dark:hover:bg-white/10" onClick={() => setDialog("discharge")}>
                  <LogOut />
                  {t("detail.discharge_action", lang)}
                </Button>
              )}
              {patient.baseline_approved && (
                <Badge variant="good" className="liquid-glass-pill h-8 px-2.5 text-good-ink">
                  <CheckCircle2 />
                  {t("detail.baseline_approved", lang)}
                </Badge>
              )}
            </div>
          </div>
          <dl className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4 pt-2 border-t border-white/20 dark:border-white/10">
            <Field label={t("detail.passport_age_sex", lang)}>
              {t("patients.age_years", lang, { age: patient.age })}, {patient.sex === "m" ? t("patients.sex_male", lang) : t("patients.sex_female", lang)}
            </Field>
            <Field label={t("detail.passport_address", lang)}>{patient.district}</Field>
            <Field label={t("detail.passport_phase", lang)}>
              <Badge variant="secondary" className="liquid-glass-pill border-0 font-normal">{t(`detail.phase_${patient.phase}`, lang)}</Badge>
            </Field>
            <Field label={pick(lang, { uz: "Kompozit og'ish", ru: "Композитное отклонение", en: "Composite deviation" })}>
              <span className="tabular font-mono font-semibold">{patient.composite_score.toFixed(1)}σ</span>
            </Field>
            <div className="sm:col-span-2 lg:col-span-4">
              <Field label={t("detail.passport_diag", lang)}>
                <span className="font-normal leading-relaxed">{patient.diagnosis}</span>
              </Field>
            </div>
          </dl>
        </div>
      </div>

      {activeTask && (
        <div
          className={cn(
            "liquid-glass-card flex flex-col gap-3 p-4 sm:flex-row sm:items-center",
            overdue
              ? "liquid-glass-danger border-rose-500/50 liquid-glow-rose"
              : urgent
                ? "liquid-glass-warning border-amber-500/50 liquid-glow-amber"
                : "liquid-glass border-sky-500/40 liquid-glow-sky",
          )}
        >
          <Clock className={cn("size-6 shrink-0", overdue ? "text-rose-600 dark:text-rose-400 animate-pulse" : "text-amber-600 dark:text-amber-400")} />
          <div className="flex-1 space-y-1">
            <div className="flex flex-wrap items-center gap-2 font-semibold">
              <span>{t("detail.emergency_patrol_call", lang)}</span>
              {overdue && <Badge variant="risk" className="liquid-glow-rose shadow-xs">{t("detail.overdue", lang)}</Badge>}
              {urgent && <Badge variant="attention" className="liquid-glow-amber shadow-xs">{t("detail.urgent_sub_4h", lang)}</Badge>}
            </div>
            <div className="text-sm">
              <span className="tabular text-base font-bold mr-2">{remaining !== null ? formatCountdown(remaining, lang) : "—"}</span>
              <span className="text-muted-foreground">{t("detail.active_call_desc", lang)}</span>
            </div>
          </div>
          <Button className="no-print shrink-0 liquid-glow-sky font-medium" onClick={() => setDialog("confirm")}>
            <ClipboardCheck />
            {t("detail.submit_report_btn", lang)}
          </Button>
        </div>
      )}

      <Tabs defaultValue="telemetry" onValueChange={(v) => v === "nurse" && handover === undefined && !handoverLoading && void loadHandover()}>
        <TabsList className="liquid-glass-dock no-print flex w-full flex-wrap justify-start p-1.5 rounded-2xl gap-1 border-white/30 dark:border-white/10 sm:w-fit">
          <TabsTrigger value="telemetry" className="data-[state=active]:liquid-glass-card data-[state=active]:shadow-xs rounded-xl">
            <Activity />
            {t("detail.tab_telemetry", lang)}
          </TabsTrigger>
          <TabsTrigger value="profile" className="data-[state=active]:liquid-glass-card data-[state=active]:shadow-xs rounded-xl">
            <User />
            {t("detail.tab_profile", lang)}
          </TabsTrigger>
          <TabsTrigger value="medications" className="data-[state=active]:liquid-glass-card data-[state=active]:shadow-xs rounded-xl">
            <Pill />
            {t("detail.tab_medications", lang)}
          </TabsTrigger>
          <TabsTrigger value="risks" className="data-[state=active]:liquid-glass-card data-[state=active]:shadow-xs rounded-xl">
            <AlertTriangle />
            {t("detail.tab_risks", lang)}
          </TabsTrigger>
          <TabsTrigger value="nurse" className="data-[state=active]:liquid-glass-card data-[state=active]:shadow-xs rounded-xl">
            <Stethoscope />
            {t("detail.tab_nurse", lang)}
          </TabsTrigger>
        </TabsList>

        <TabsContent value="telemetry" className="space-y-6">
          {patient.prognosis && (
            <div className="liquid-glass-card p-6 border-primary/30 liquid-glow-sky space-y-4">
              <div>
                <h3 className="font-display flex items-center gap-2 text-base font-semibold">
                  <Lightbulb className="text-primary size-5" />
                  {t("detail.cdss_badge", lang)}
                </h3>
                <p className="text-muted-foreground text-xs mt-0.5">{t(`trend.${patient.trend.direction}`, lang)} · {t(patient.trend.recommendation_key, lang)}</p>
              </div>
              <div className="space-y-4">
                <div className="grid gap-3 md:grid-cols-2">
                  <div className="bg-white/40 dark:bg-slate-800/50 rounded-xl p-4 text-sm leading-relaxed border border-white/20 dark:border-white/10 backdrop-blur-md">{patient.prognosis.summary}</div>
                  <div className="bg-primary/10 text-foreground rounded-xl p-4 text-sm leading-relaxed border border-primary/25 backdrop-blur-md">
                    <span className="font-semibold text-primary">{t("detail.recommended_actions", lang)} </span>
                    {patient.prognosis.recommendation}
                  </div>
                </div>
                {patient.prognosis.uncertainty_note && (
                  <p className="text-muted-foreground flex items-start gap-2 text-xs">
                    <Info className="mt-0.5 size-3.5 shrink-0" />
                    {patient.prognosis.uncertainty_note}
                  </p>
                )}
                {patient.problems && patient.problems.length > 0 && (
                  <div className="divide-y divide-white/15 dark:divide-white/10 rounded-xl border border-white/20 dark:border-white/10 bg-white/25 dark:bg-black/20 backdrop-blur-md">
                    {patient.problems.map((pr, i) => (
                      <div key={i} className="grid gap-1 p-3 text-sm sm:grid-cols-[10rem_7rem_1fr] sm:items-center sm:gap-4">
                        <span className="font-medium">{pr.label}</span>
                        <Badge variant={pr.severity === "severe" ? "risk" : pr.severity === "moderate" ? "attention" : "secondary"} className="liquid-glass-pill w-fit border-0">{pr.deviation}</Badge>
                        <span className="text-muted-foreground">
                          <span className="tabular text-foreground">{t("detail.measured_vs_baseline", lang, { curr: pr.current_value, base: pr.baseline_range })}</span>
                          {" — "}
                          {pr.explanation}
                        </span>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </div>
          )}

          <section className="space-y-3">
            <div>
              <h2 className="font-display text-lg font-semibold">{pick(lang, { uz: "Telemetriya grafiklari", ru: "Графики телеметрии", en: "Telemetry charts" })}</h2>
              <p className="text-muted-foreground text-xs">{t("detail.vitals_shaded_note", lang)}</p>
            </div>
            {patient.series.length === 0 ? (
              <EmptyState icon={Activity} title={pick(lang, { uz: "Hali o'lchovlar yo'q", ru: "Измерений пока нет", en: "No readings yet" })} />
            ) : (
              <div className="grid gap-4 lg:grid-cols-2">
                {patient.series.map((s) => (
                  <ParamChart key={s.param} series={s} lang={lang} />
                ))}
              </div>
            )}
          </section>

          {patient.alerts.length > 0 && (
            <div className="liquid-glass-card overflow-hidden py-0">
              <div className="border-b border-white/20 dark:border-white/10 px-5 py-4">
                <h3 className="font-display text-base font-semibold">{t("detail.alerts_heading", lang)}</h3>
              </div>
              <Table>
                <TableHeader>
                  <TableRow className="border-b border-white/20 bg-white/30 hover:bg-white/30 dark:border-white/10 dark:bg-white/5 dark:hover:bg-white/5 backdrop-blur-md">
                    <TableHead className="pl-5">{pick(lang, { uz: "Vaqt", ru: "Время", en: "Time" })}</TableHead>
                    <TableHead>{pick(lang, { uz: "Sabab", ru: "Причина", en: "Reason" })}</TableHead>
                    <TableHead className="pr-5 text-right">Z</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {patient.alerts.map((a) => (
                    <TableRow key={a.id} className="border-b border-white/15 dark:border-white/5 hover:bg-white/40 dark:hover:bg-white/5 transition-colors">
                      <TableCell className="pl-5 whitespace-nowrap">
                        <span className="flex items-center gap-2">
                          <LevelDot level={a.level} className={a.level === "red" ? "liquid-glow-rose" : a.level === "amber" ? "liquid-glow-amber" : "liquid-glow-emerald"} />
                          <span className="tabular text-xs font-medium">{formatDateTime(a.ts, lang)}</span>
                        </span>
                      </TableCell>
                      <TableCell className="text-sm">
                        {a.reason}
                        {a.anomaly_score !== null && (
                          <span className="text-muted-foreground ml-2 text-xs">
                            ({t("detail.isolation_forest_idx", lang, { score: Math.round(a.anomaly_score * 100) })})
                          </span>
                        )}
                      </TableCell>
                      <TableCell className="tabular pr-5 text-right font-mono font-semibold">{a.composite_score}</TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </div>
          )}
        </TabsContent>

        <TabsContent value="profile">
          <ProfileSection profile={profile} failed={profileError} />
        </TabsContent>

        <TabsContent value="medications" className="space-y-4">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 p-1">
            <div>
              <h3 className="font-display text-base font-semibold text-foreground flex items-center gap-2">
                <Pill className="size-4 text-emerald-500" />
                <span>{pick(lang, { uz: "Tayinlangan dori vositalari", ru: "Назначенные препараты", en: "Prescribed Medications" })}</span>
              </h3>
              <p className="text-xs text-muted-foreground mt-0.5">
                {pick(lang, {
                  uz: "Bemorning faol dori vositalari, doza va qabul jadvali. Telemetriya me'yorlari doriga qarab moslashtiriladi.",
                  ru: "Активные препараты пациента, дозы и график. Нормы телеметрии адаптируются с учётом терапии.",
                  en: "Patient's active medications, doses and schedule. Telemetry baseline adjusts with therapy.",
                })}
              </p>
            </div>
            <Button
              size="sm"
              onClick={() => setIsPrescribeOpen(true)}
              className="gap-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white shadow-sm font-semibold shrink-0 cursor-pointer self-start sm:self-auto"
            >
              <Plus className="size-4" />
              <span>{pick(lang, { uz: "Dori tayinlash", ru: "Назначить препарат", en: "Prescribe Medication" })}</span>
            </Button>
          </div>

          {!profile ? (
            <ProfileSection profile={null} failed={profileError} />
          ) : profile.medications.length === 0 ? (
            <div className="liquid-glass-card p-8 flex flex-col items-center justify-center text-center space-y-3">
              <div className="size-12 rounded-2xl bg-slate-100 dark:bg-white/5 flex items-center justify-center text-muted-foreground">
                <Pill className="size-6" />
              </div>
              <div className="space-y-1">
                <p className="font-semibold text-sm">{pick(lang, { uz: "Hozircha dorilar kiritilmagan", ru: "Препараты пока не внесены", en: "No medications recorded" })}</p>
                <p className="text-xs text-muted-foreground max-w-sm">
                  {pick(lang, {
                    uz: "Bemorga individual dori vositasi va qabul jadvalini biriktirish uchun quyidagi tugmani bosing.",
                    ru: "Нажмите кнопку ниже, чтобы назначить пациенту препарат и график приёма.",
                    en: "Click the button below to prescribe medications and intake schedule for this patient.",
                  })}
                </p>
              </div>
              <Button
                size="sm"
                variant="outline"
                onClick={() => setIsPrescribeOpen(true)}
                className="gap-1.5 rounded-xl border-emerald-500/40 text-emerald-700 dark:text-emerald-400 font-semibold cursor-pointer"
              >
                <Plus className="size-4" />
                <span>{pick(lang, { uz: "Dori tayinlash", ru: "Назначить препарат", en: "Prescribe Medication" })}</span>
              </Button>
            </div>
          ) : (
            <div className="liquid-glass-card overflow-hidden py-0">
              <Table>
                <TableHeader>
                  <TableRow className="border-b border-white/20 bg-white/30 hover:bg-white/30 dark:border-white/10 dark:bg-white/5 dark:hover:bg-white/5 backdrop-blur-md">
                    <TableHead className="pl-5">{t("detail.med_th_name", lang)}</TableHead>
                    <TableHead>{t("detail.med_th_dose", lang)}</TableHead>
                    <TableHead>{t("detail.med_th_freq", lang)}</TableHead>
                    <TableHead>{t("detail.med_th_param", lang)}</TableHead>
                    <TableHead>{t("detail.med_th_status", lang)}</TableHead>
                    <TableHead className="pr-5 text-right">{pick(lang, { uz: "Amallar", ru: "Действия", en: "Actions" })}</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {profile.medications.map((m) => (
                    <TableRow key={m.id} className="border-b border-white/15 dark:border-white/5 hover:bg-white/40 dark:hover:bg-white/5 transition-colors">
                      <TableCell className="pl-5">
                        <div className="flex flex-col">
                          <span className="font-semibold text-sm">{m.name}</span>
                          <span className="text-[11px] text-muted-foreground">{m.route === "oral" ? "Ichishga" : m.route || "Oral"}</span>
                        </div>
                      </TableCell>
                      <TableCell className="font-medium text-sm">{m.dose || "—"}</TableCell>
                      <TableCell className="text-sm">
                        <div className="flex items-center gap-1.5">
                          <Clock className="size-3.5 text-amber-500/80 shrink-0" />
                          <span>{m.frequency || "—"}</span>
                        </div>
                      </TableCell>
                      <TableCell>
                        <div className="flex flex-wrap gap-1">
                          {Object.keys(m.affects_params || {}).length === 0 ? (
                            <span className="text-xs text-muted-foreground">—</span>
                          ) : (
                            Object.entries(m.affects_params || {}).map(([param, eff]) => (
                              <Badge key={param} variant="outline" className="liquid-glass-pill tabular border-white/30 font-normal dark:border-white/10 text-[11px]">
                                {param.toUpperCase()} {eff === "lowers" ? "↓" : "↑"}
                              </Badge>
                            ))
                          )}
                        </div>
                      </TableCell>
                      <TableCell>
                        <Badge variant={m.stopped_at ? "secondary" : "good"} className="liquid-glass-pill border-0 text-[11px]">
                          {m.stopped_at ? t("detail.med_stopped", lang) : t("detail.med_active", lang)}
                        </Badge>
                      </TableCell>
                      <TableCell className="pr-5 text-right">
                        {!m.stopped_at ? (
                          <Button
                            variant="ghost"
                            size="sm"
                            onClick={() => {
                              setStoppingMed({ id: m.id, name: m.name });
                              setStopReason("");
                            }}
                            className="h-8 px-2.5 text-xs text-rose-600 dark:text-rose-400 hover:bg-rose-500/10 hover:text-rose-700 dark:hover:text-rose-300 rounded-lg cursor-pointer"
                          >
                            <Ban className="size-3.5 mr-1" />
                            <span>{pick(lang, { uz: "To'xtatish", ru: "Отменить", en: "Discontinue" })}</span>
                          </Button>
                        ) : (
                          <span className="text-xs text-muted-foreground tabular">{m.stopped_at}</span>
                        )}
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </div>
          )}
        </TabsContent>

        <TabsContent value="risks">
          {!profile ? (
            <ProfileSection profile={null} failed={profileError} />
          ) : (
            <div className="grid gap-4 lg:grid-cols-3">
              <div className="liquid-glass-card p-5 space-y-3">
                <h3 className="font-display text-base font-semibold">{t("detail.allergies_heading", lang)}</h3>
                <div className="space-y-2">
                  {profile.allergies.length === 0 ? (
                    <p className="text-muted-foreground text-sm">{t("detail.none", lang)}</p>
                  ) : (
                    profile.allergies.map((al) => (
                      <div
                        key={al.id}
                        className={cn(
                          "rounded-xl border p-3.5 backdrop-blur-md transition-all",
                          al.severity === "severe" || al.severity === "life_threatening"
                            ? "liquid-glass-danger border-rose-500/50 liquid-glow-rose text-rose-950 dark:text-rose-100"
                            : "liquid-glass-warning border-amber-500/40 text-amber-950 dark:text-amber-100",
                        )}
                      >
                        <div className="flex items-center justify-between gap-2">
                          <strong className="text-sm font-semibold">{al.substance}</strong>
                          <Badge variant={al.severity === "mild" ? "secondary" : al.severity === "moderate" ? "attention" : "risk"} className="liquid-glass-pill border-0 shadow-xs">
                            {al.severity.replace("_", " ")}
                          </Badge>
                        </div>
                        {al.reaction && <p className="text-muted-foreground mt-1 text-xs">{al.reaction}</p>}
                      </div>
                    ))
                  )}
                </div>
              </div>

              <div className="liquid-glass-card p-5 space-y-3">
                <h3 className="font-display text-base font-semibold">{t("detail.risk_factors", lang)}</h3>
                {!profile.risk_factors ? (
                  <p className="text-muted-foreground text-sm">{t("detail.no_data", lang)}</p>
                ) : (
                  <dl className="divide-y divide-white/15 dark:divide-white/10 text-sm">
                    {[
                      [t("detail.lives_alone", lang), profile.risk_factors.lives_alone ? t("detail.yes", lang) : t("detail.no", lang)],
                      [t("detail.mobility", lang), profile.risk_factors.mobility],
                      [t("detail.diabetes", lang), profile.risk_factors.diabetes ? t("detail.yes", lang) : t("detail.no", lang)],
                      [t("detail.ckd", lang), profile.risk_factors.ckd ? t("detail.yes", lang) : t("detail.no", lang)],
                      [t("detail.smoking", lang), profile.risk_factors.smoking],
                    ].map(([k, v]) => (
                      <div key={k} className="flex justify-between gap-3 py-2.5">
                        <dt className="text-muted-foreground">{k.replace(/:$/, "")}</dt>
                        <dd className="font-semibold">{v}</dd>
                      </div>
                    ))}
                  </dl>
                )}
              </div>

              <div className="liquid-glass-card p-5 space-y-3">
                <h3 className="font-display text-base font-semibold">{t("detail.weight_heading", lang)}</h3>
                {profile.measurements.length === 0 ? (
                  <p className="text-muted-foreground text-sm">{t("detail.no_data", lang)}</p>
                ) : (
                  <ul className="divide-y divide-white/15 dark:divide-white/10 text-sm">
                    {profile.measurements.map((m) => (
                      <li key={m.id} className="flex items-center justify-between gap-3 py-2.5">
                        <span className="text-muted-foreground text-xs">{formatDate(m.measured_at, lang)}</span>
                        <span className="tabular font-semibold">{m.weight_kg ? `${m.weight_kg} kg` : "—"}</span>
                        {m.systolic_bp && m.diastolic_bp ? (
                          <span className="tabular text-muted-foreground text-xs font-mono">
                            {m.systolic_bp}/{m.diastolic_bp}
                          </span>
                        ) : null}
                        <Badge variant="outline" className="liquid-glass-pill tabular font-normal border-white/30 dark:border-white/10 text-xs">
                          {m.source}
                        </Badge>
                      </li>
                    ))}
                  </ul>
                )}
              </div>
            </div>
          )}
        </TabsContent>

        <TabsContent value="nurse">
          {handoverLoading && handover === undefined ? (
            <LoadingState label={t("detail.sbar_loading", lang)} />
          ) : handover ? (
            <NurseHandoverPanel key={handover.generated_at ?? "h"} handover={handover} refreshing={handoverLoading} onRefresh={() => void loadHandover()} lang={lang} />
          ) : (
            <EmptyState
              icon={Building2}
              title={t("detail.sbar_empty_title", lang)}
              description={t("detail.sbar_empty_desc", lang)}
              action={
                <Button variant="outline" className="liquid-glass-pill" onClick={() => void loadHandover()} disabled={handoverLoading}>
                  {handoverLoading && <Loader2 className="animate-spin" />}
                  {t("error.retry", lang)}
                </Button>
              }
            />
          )}
        </TabsContent>
      </Tabs>

      <ConfirmTaskDialog
        open={dialog === "confirm"}
        onOpenChange={(open) => setDialog(open ? "confirm" : null)}
        lang={lang}
        onConfirm={async (note) => {
          if (!activeTask) return;
          await run(() => confirmTask(activeTask.id, note, isDemo), t("confirm_modal.toast_confirmed", lang));
        }}
      />

      <Dialog open={dialog === "approve"} onOpenChange={(open) => !busy && setDialog(open ? "approve" : null)}>
        <DialogContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl">
          <DialogHeader>
            <DialogTitle>{t("detail.approve_modal_title", lang)}</DialogTitle>
            <DialogDescription>{t("detail.approve_modal_desc", lang)}</DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="outline" className="liquid-glass-pill" onClick={() => setDialog(null)} disabled={busy}>
              {t("detail.approve_modal_cancel", lang)}
            </Button>
            <Button className="liquid-glow-sky font-medium" onClick={() => void run(() => approveBaseline(patient.id, isDemo), t("toast.baseline_success", lang))} disabled={busy}>
              {busy && <Loader2 className="animate-spin" />}
              {t("detail.approve_modal_submit", lang)}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={dialog === "discharge"} onOpenChange={(open) => !busy && setDialog(open ? "discharge" : null)}>
        <DialogContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl">
          <DialogHeader>
            <DialogTitle>{t("detail.discharge_confirm_title", lang)}</DialogTitle>
            <DialogDescription>{t("detail.discharge_confirm_desc", lang)}</DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="outline" className="liquid-glass-pill" onClick={() => setDialog(null)} disabled={busy}>
              {t("detail.discharge_modal_cancel", lang)}
            </Button>
            <Button variant="destructive" className="liquid-glow-rose font-medium" onClick={() => void run(() => dischargePatient(patient.id, isDemo), t("toast.discharge_success", lang))} disabled={busy}>
              {busy && <Loader2 className="animate-spin" />}
              {t("detail.discharge_confirm_submit", lang)}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      {/* PRESCRIBE MEDICATION DIALOG */}
      <Dialog open={isPrescribeOpen} onOpenChange={setIsPrescribeOpen}>
        <DialogContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl sm:max-w-md">
          <form onSubmit={handlePrescribeMed}>
            <DialogHeader>
              <DialogTitle className="flex items-center gap-2">
                <Pill className="size-5 text-emerald-500" />
                <span>{pick(lang, { uz: "Yangi dori vositasi tayinlash", ru: "Назначение препарата", en: "Prescribe Medication" })}</span>
              </DialogTitle>
              <DialogDescription>
                {pick(lang, {
                  uz: "Bemor uchun dori nomi, doza, qabul vaqti va ta'sir parametrini belgilang.",
                  ru: "Укажите название, дозировку, график приёма и целевой параметр.",
                  en: "Specify medication name, dose, schedule, and targeted physiological parameter.",
                })}
              </DialogDescription>
            </DialogHeader>

            <div className="space-y-4 py-3">
              {/* Quick Picks */}
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold text-muted-foreground">
                  {pick(lang, { uz: "Tezkor tanlovlar:", ru: "Быстрый выбор:", en: "Quick pick:" })}
                </Label>
                <div className="flex flex-wrap gap-1.5">
                  {[
                    { name: "Bisoprolol", dose: "5 mg", freq: "Kuniga 1 marta (ertalab 08:00)", eff: "both" },
                    { name: "Ramipril", dose: "2.5 mg", freq: "Kuniga 1 marta (ertalab 08:00)", eff: "sbp" },
                    { name: "Amlodipin", dose: "5 mg", freq: "Kuniga 1 marta (kechqurun 20:00)", eff: "sbp" },
                    { name: "Kardiomagnil", dose: "75 mg", freq: "Kuniga 1 marta (kechki ovqatdan so'ng)", eff: "none" },
                    { name: "Metoprolol", dose: "25 mg", freq: "Kuniga 2 marta (08:00, 20:00)", eff: "both" },
                    { name: "Atorvastatin", dose: "20 mg", freq: "Kuniga 1 marta (uyqudan oldin)", eff: "none" },
                  ].map((chip) => (
                    <button
                      key={chip.name}
                      type="button"
                      onClick={() => {
                        setMedName(chip.name);
                        setMedDose(chip.dose);
                        setMedFreq(chip.freq);
                        setMedAffects(chip.eff as "none" | "sbp" | "hr" | "both");
                      }}
                      className="px-2.5 py-1 rounded-full text-xs font-medium border border-white/40 dark:border-white/10 hover:bg-emerald-500/10 hover:border-emerald-500/30 transition cursor-pointer"
                    >
                      {chip.name}
                    </button>
                  ))}
                </div>
              </div>

              {/* Medication Name */}
              <div className="space-y-1">
                <Label htmlFor="med-name" className="text-xs font-semibold">
                  {pick(lang, { uz: "Dori nomi", ru: "Название препарата", en: "Medication Name" })}
                </Label>
                <Input
                  id="med-name"
                  placeholder="Masalan: Bisoprolol"
                  value={medName}
                  onChange={(e) => setMedName(e.target.value)}
                  required
                />
              </div>

              {/* Dose */}
              <div className="space-y-1">
                <Label htmlFor="med-dose" className="text-xs font-semibold">
                  {pick(lang, { uz: "Dozasi", ru: "Дозировка", en: "Dosage" })}
                </Label>
                <Input
                  id="med-dose"
                  placeholder="Masalan: 5 mg yoki 1 tabletka"
                  value={medDose}
                  onChange={(e) => setMedDose(e.target.value)}
                  required
                />
              </div>

              {/* Frequency / Schedule */}
              <div className="space-y-1">
                <Label htmlFor="med-freq" className="text-xs font-semibold">
                  {pick(lang, { uz: "Qabul qilish vaqti va tartibi", ru: "График и время приёма", en: "Schedule & Timing" })}
                </Label>
                <Input
                  id="med-freq"
                  placeholder="Masalan: Kuniga 1 marta (ertalab 08:00)"
                  value={medFreq}
                  onChange={(e) => setMedFreq(e.target.value)}
                  required
                />
              </div>

              {/* Physiological parameter effect */}
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">
                  {pick(lang, {
                    uz: "AI telemetriyaga ta'siri (og'ish koridori uchun)",
                    ru: "Влияние на телеметрию ИИ (для коридора нормы)",
                    en: "AI telemetry impact (baseline corridor)",
                  })}
                </Label>
                <div className="grid grid-cols-2 gap-2 text-xs">
                  {[
                    { id: "sbp", label: "Qon bosimini pasaytiradi" },
                    { id: "hr", label: "Pulsni sekinlashtiradi" },
                    { id: "both", label: "Bosim va pulsga ta'sir" },
                    { id: "none", label: "Vital parametrlarga ta'sirsiz" },
                  ].map((opt) => (
                    <button
                      key={opt.id}
                      type="button"
                      onClick={() => setMedAffects(opt.id as "none" | "sbp" | "hr" | "both")}
                      className={cn(
                        "p-2 rounded-xl border text-left font-medium transition cursor-pointer",
                        medAffects === opt.id
                          ? "border-emerald-500 bg-emerald-500/10 text-emerald-950 dark:text-emerald-200"
                          : "border-white/30 dark:border-white/10 hover:bg-white/30 dark:hover:bg-white/5",
                      )}
                    >
                      {opt.label}
                    </button>
                  ))}
                </div>
              </div>
            </div>

            <DialogFooter className="gap-2 sm:gap-0">
              <Button
                type="button"
                variant="outline"
                className="liquid-glass-pill"
                onClick={() => setIsPrescribeOpen(false)}
                disabled={medSubmitting}
              >
                {pick(lang, { uz: "Bekor qilish", ru: "Отмена", en: "Cancel" })}
              </Button>
              <Button
                type="submit"
                className="bg-emerald-600 hover:bg-emerald-500 text-white font-semibold"
                disabled={medSubmitting}
              >
                {medSubmitting && <Loader2 className="size-4 animate-spin mr-1.5" />}
                <span>{pick(lang, { uz: "Tayinlash", ru: "Назначить", en: "Prescribe" })}</span>
              </Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>

      {/* DISCONTINUE MEDICATION DIALOG */}
      <Dialog open={!!stoppingMed} onOpenChange={(open) => !open && setStoppingMed(null)}>
        <DialogContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl sm:max-w-md">
          <DialogHeader>
            <DialogTitle className="flex items-center gap-2 text-rose-600 dark:text-rose-400">
              <Ban className="size-5" />
              <span>{pick(lang, { uz: "Dorini qabul qilishni to'xtatish", ru: "Прекращение приёма препарата", en: "Discontinue Medication" })}</span>
            </DialogTitle>
            <DialogDescription>
              {pick(lang, {
                uz: `«${stoppingMed?.name}» dori vositasini to'xtatish sababini ko'rsating. Bu telemetriya bazasini avtomatik qayta kalibrlaydi.`,
                ru: `Укажите причину отмены «${stoppingMed?.name}». Это автоматически перекалибрует базовый коридор.`,
                en: `Specify the reason for stopping "${stoppingMed?.name}". This will recalibrate the telemetry baseline.`,
              })}
            </DialogDescription>
          </DialogHeader>

          <div className="space-y-3 py-2">
            <Label htmlFor="stop-reason" className="text-xs font-semibold">
              {pick(lang, { uz: "To'xtatish sababi", ru: "Причина отмены", en: "Discontinue Reason" })}
            </Label>
            <Input
              id="stop-reason"
              placeholder="Masalan: Kurs yakunlandi yoki dozani almashtirish"
              value={stopReason}
              onChange={(e) => setStopReason(e.target.value)}
            />
            <div className="flex flex-wrap gap-1.5">
              {[
                "Davo kursi yakunlandi",
                "Boshqa doriga almashtirildi",
                "Nojo'ya ta'sir kuzatildi",
                "Klinik barqarorlikka erishildi",
              ].map((r) => (
                <button
                  key={r}
                  type="button"
                  onClick={() => setStopReason(r)}
                  className="px-2 py-0.5 rounded-lg text-xs bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 transition cursor-pointer"
                >
                  {r}
                </button>
              ))}
            </div>
          </div>

          <DialogFooter className="gap-2 sm:gap-0">
            <Button
              type="button"
              variant="outline"
              className="liquid-glass-pill"
              onClick={() => setStoppingMed(null)}
              disabled={stopSubmitting}
            >
              {pick(lang, { uz: "Ortga", ru: "Назад", en: "Back" })}
            </Button>
            <Button
              type="button"
              onClick={handleConfirmStopMed}
              className="bg-rose-600 hover:bg-rose-500 text-white font-semibold"
              disabled={stopSubmitting}
            >
              {stopSubmitting && <Loader2 className="size-4 animate-spin mr-1.5" />}
              <span>{pick(lang, { uz: "To'xtatishni tasdiqlash", ru: "Подтвердить отмену", en: "Confirm Discontinue" })}</span>
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}

function BackLink() {
  const { lang } = usePrefs();
  return (
    <Button variant="ghost" size="sm" className="liquid-glass-pill no-print -ml-1 hover:bg-white/70 dark:hover:bg-white/10" asChild>
      <Link to="/doctor">
        <ArrowLeft />
        {t("detail.back", lang).replace(/^←\s*/, "")}
      </Link>
    </Button>
  );
}

function ProfileSection({ profile, failed }: { profile: PatientFullProfile | null; failed: boolean }) {
  const { lang } = usePrefs();
  if (!profile) {
    return failed ? (
      <EmptyState icon={AlertTriangle} title={pick(lang, { uz: "Profilni yuklab bo'lmadi", ru: "Не удалось загрузить профиль", en: "Could not load the profile" })} />
    ) : (
      <LoadingState label={t("app.loading", lang)} />
    );
  }
  if (profile.addresses.length === 0) {
    return <EmptyState icon={MapPin} title={pick(lang, { uz: "Manzil kiritilmagan", ru: "Адрес не указан", en: "No address on file" })} />;
  }
  return (
    <div className="grid gap-4 md:grid-cols-2">
      {profile.addresses.map((addr) => (
        <div key={addr.id} className={cn("liquid-glass-card p-5 space-y-3 transition-all", addr.is_primary && "border-primary/50 liquid-glow-sky")}>
          <div className="flex items-center gap-2">
            <Badge variant="secondary" className="liquid-glass-pill uppercase text-xs font-semibold">
              {addr.kind}
            </Badge>
            {addr.is_primary && <Badge className="liquid-glow-sky border-0">{t("detail.primary_badge", lang)}</Badge>}
          </div>
          <div className="space-y-2 text-sm">
            <p className="font-semibold">
              {[addr.region, addr.district, addr.street].filter(Boolean).join(", ")}
              {addr.house ? ` №${addr.house}` : ""}
              {addr.flat ? `, ${addr.flat}-xonadon` : ""}
            </p>
            {addr.mahalla && (
              <p>
                <span className="text-muted-foreground">Mahalla: </span>
                {addr.mahalla}
              </p>
            )}
            {addr.landmark && (
              <p className="liquid-glass-warning text-amber-950 dark:text-amber-100 rounded-xl px-3 py-1.5 text-xs font-medium">
                <span className="opacity-75">{t("sos.landmark", lang)} </span>
                {addr.landmark}
              </p>
            )}
            {addr.entrance_note && (
              <p className="text-xs">
                <span className="text-muted-foreground">{t("sos.entrance", lang)} </span>
                {addr.entrance_note}
              </p>
            )}
            {addr.lat != null && addr.lon != null && (
              <Button variant="outline" size="sm" className="liquid-glass-pill hover:bg-white/70 dark:hover:bg-white/10" asChild>
                <a href={`https://maps.google.com/?q=${addr.lat},${addr.lon}`} target="_blank" rel="noopener noreferrer">
                  {t("detail.map_view", lang)}
                  <ExternalLink />
                </a>
              </Button>
            )}
          </div>
        </div>
      ))}
    </div>
  );
}
