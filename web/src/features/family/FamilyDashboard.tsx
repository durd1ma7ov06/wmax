import { useMemo, useState } from "react";
import { toast } from "sonner";
import {
  AlertTriangle,
  BatteryWarning,
  CheckCircle2,
  Droplets,
  Footprints,
  HeartPulse,
  Info,
  Loader2,
  Minus,
  Moon,
  Phone,
  Scale,
  Send,
  Siren,
  Stethoscope,
  Thermometer,
  TrendingDown,
  TrendingUp,
  Wind,
} from "lucide-react";
import { LevelBadge } from "@/components/app/level-badge";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { ParamChart } from "@/features/clinic/ParamChart";
import { useNow } from "@/hooks/use-now";
import { pick, type Lang } from "@/i18n";
import { t } from "@/i18n/family";
import { recordPatientMeasurement, triggerEmergencySos } from "@/lib/family-api";
import { formatAgo, formatDateTime } from "@/lib/format";
import { paramMeta } from "@/lib/params";
import type { AlertLevel, ProblemItem, RelativeView } from "@/lib/types";
import { cn } from "@/lib/utils";

const LEVEL_WORD: Record<AlertLevel, string> = {
  green: "state.good",
  amber: "state.attention",
  red: "state.risk",
  no_data: "state.no_data",
};

const HERO_AURA: Record<AlertLevel, string> = {
  green:
    "liquid-glow-emerald border-emerald-500/40 dark:border-emerald-500/30 bg-gradient-to-br from-emerald-500/15 via-white/60 to-emerald-500/5 dark:from-emerald-500/18 dark:via-slate-900/60 dark:to-emerald-950/25",
  amber:
    "liquid-glow-amber border-amber-500/40 dark:border-amber-500/30 bg-gradient-to-br from-amber-500/15 via-white/60 to-amber-500/5 dark:from-amber-500/18 dark:via-slate-900/60 dark:to-amber-950/25",
  red:
    "liquid-glow-rose border-rose-500/45 dark:border-rose-500/35 bg-gradient-to-br from-rose-500/18 via-white/60 to-rose-500/5 dark:from-rose-500/22 dark:via-slate-900/60 dark:to-rose-950/25",
  no_data:
    "border-slate-300/60 dark:border-slate-700/50 bg-gradient-to-br from-slate-400/12 via-white/60 to-slate-400/5 dark:from-slate-700/25 dark:via-slate-900/60 dark:to-slate-800/25",
};

const HERO_STATUS_PILL: Record<AlertLevel, string> = {
  green:
    "bg-emerald-500/15 text-emerald-800 dark:text-emerald-200 border-emerald-500/30 shadow-[0_0_12px_rgba(16,185,129,0.25)]",
  amber:
    "bg-amber-500/15 text-amber-800 dark:text-amber-200 border-amber-500/30 shadow-[0_0_12px_rgba(245,158,11,0.25)]",
  red:
    "bg-rose-500/15 text-rose-800 dark:text-rose-200 border-rose-500/35 shadow-[0_0_12px_rgba(244,63,94,0.3)]",
  no_data: "bg-slate-500/15 text-slate-700 dark:text-slate-300 border-slate-400/30",
};

type VitalState = "normal" | "attention" | "risk" | "missing";

function vitalState(kind: string, v: number | null | undefined): VitalState {
  if (v === null || v === undefined) return "missing";
  switch (kind) {
    case "hr":
      return v > 110 || v < 45 ? "risk" : v > 90 || v < 60 ? "attention" : "normal";
    case "spo2":
      return v < 90 ? "risk" : v < 95 ? "attention" : "normal";
    case "temp":
      return v >= 38 ? "risk" : v < 36 || v > 37.2 ? "attention" : "normal";
    case "rr":
      return v > 24 || v < 10 ? "risk" : v > 20 || v < 12 ? "attention" : "normal";
    case "sleep":
      return v < 7 || v > 9 ? "attention" : "normal";
    default:
      return "normal";
  }
}

export function FamilyDashboard({
  view,
  lang,
  isDemo,
  relationship,
  onDemoState,
}: {
  view: RelativeView;
  lang: Lang;
  isDemo: boolean;
  relationship?: string;
  onDemoState?: (level: AlertLevel) => void;
}) {
  const now = useNow(30000);
  const noData = view.level === "no_data";

  return (
    <div className="space-y-5">
      {/* After death only the record remains, never a live status */}
      {view.deceased_at && (
        <div className="liquid-glass rounded-2xl border border-white/40 dark:border-white/10 p-4 text-xs text-muted-foreground shadow-xs">
          {t("deceased.notice", lang, { name: view.patient_name })}
        </div>
      )}
      {view.level === "red" && !view.deceased_at && <RedBanner view={view} lang={lang} />}
      <HeroCard view={view} lang={lang} now={now} relationship={relationship} />

      {noData ? (
        <NoDataCard view={view} lang={lang} now={now} />
      ) : (
        <>
          <VitalsGrid view={view} lang={lang} />
          <ProblemsCard problems={view.problems ?? []} lang={lang} />
          <MetricsCard view={view} lang={lang} />
        </>
      )}

      <div className="grid gap-5 md:grid-cols-2">
        <WeightCard patientId={view.patient_id} lang={lang} />
        <SosCard patientId={view.patient_id} lang={lang} />
      </div>

      <ContactCard view={view} lang={lang} />

      {isDemo && onDemoState && (
        <div className="liquid-glass-card rounded-3xl p-5 border border-amber-500/40 border-dashed space-y-3 shadow-sm">
          <p className="text-amber-800 dark:text-amber-200 text-xs font-semibold tracking-wider uppercase">
            {t("demo.stage_label", lang)}
          </p>
          <div className="flex flex-wrap gap-2">
            {(["green", "amber", "red", "no_data"] as AlertLevel[]).map((level) => (
              <Button
                key={level}
                size="sm"
                variant={view.level === level ? "default" : "outline"}
                onClick={() => onDemoState(level)}
                className={cn(
                  "rounded-xl transition cursor-pointer",
                  view.level === level
                    ? "shadow-sm"
                    : "liquid-glass-pill border-white/50 dark:border-white/10",
                )}
              >
                {t(LEVEL_WORD[level], lang)}
              </Button>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}

function RedBanner({ view, lang }: { view: RelativeView; lang: Lang }) {
  const [open, setOpen] = useState(false);
  const { hr, spo2 } = view.vitals ?? { hr: null, spo2: null };
  const readings = [
    spo2 !== null && spo2 !== undefined ? `SpO₂ ${spo2}%` : null,
    hr !== null && hr !== undefined
      ? `${pick(lang, { uz: "Puls", ru: "Пульс", en: "Pulse" })} ${hr} bpm`
      : null,
  ]
    .filter(Boolean)
    .join(" · ");

  return (
    <>
      <div className="liquid-glass-danger rounded-3xl p-4 sm:p-5 border border-rose-500/50 liquid-glow-rose flex flex-col gap-3 text-rose-950 dark:text-rose-100 sm:flex-row sm:items-center shadow-lg relative overflow-hidden">
        {/* Specular sheen */}
        <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/80 to-transparent dark:via-white/30" />
        <div className="flex size-10 shrink-0 items-center justify-center rounded-2xl bg-rose-500/25 text-rose-600 dark:text-rose-300 shadow-[0_0_15px_rgba(244,63,94,0.4)]">
          <Siren className="size-6 animate-pulse" />
        </div>
        <div className="min-w-0 flex-1">
          <p className="font-display font-bold text-base">{t("sos.critical", lang)}</p>
          <p className="text-xs text-rose-900/80 dark:text-rose-200/80">
            {readings ||
              pick(lang, {
                uz: "Ko'rsatkichlar keskin og'gan.",
                ru: "Показатели резко отклонились.",
                en: "Readings deviate sharply.",
              })}
          </p>
        </div>
        <Button
          variant="secondary"
          className="liquid-glass rounded-xl text-rose-700 dark:text-rose-200 bg-white/80 dark:bg-slate-900/80 hover:bg-white border-white/60 dark:border-white/20 font-bold shrink-0 shadow-sm"
          onClick={() => setOpen(true)}
        >
          {t("sos.action_btn", lang)}
        </Button>
      </div>

      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="liquid-glass border-white/50 dark:border-white/15 backdrop-blur-2xl rounded-2xl shadow-2xl">
          <DialogHeader>
            <DialogTitle className="text-rose-600 dark:text-rose-400 flex items-center gap-2">
              <AlertTriangle className="size-5" />
              {t("sos.modal_title", lang)}
            </DialogTitle>
            {readings && <DialogDescription className="text-xs">{readings}</DialogDescription>}
          </DialogHeader>
          <div className="space-y-3 pt-1">
            <Button
              variant="destructive"
              size="lg"
              className="w-full rounded-xl bg-gradient-to-r from-rose-600 to-red-600 shadow-[0_0_16px_rgba(225,29,72,0.4)]"
              asChild
            >
              <a href="tel:103">
                <Phone />
                {pick(lang, { uz: "103 ga qo'ng'iroq qilish", ru: "Позвонить в 103", en: "Call 103" })}
              </a>
            </Button>
            {view.doctor_contact?.phone && (
              <Button variant="outline" className="liquid-glass w-full rounded-xl" asChild>
                <a href={`tel:${view.doctor_contact.phone}`}>
                  <Stethoscope />
                  {t("sos.call_doctor", lang)}
                </a>
              </Button>
            )}
            <div className="liquid-glass rounded-xl p-3.5 text-xs border border-white/40 dark:border-white/10 space-y-1.5">
              <p className="font-semibold text-foreground">{t("sos.first_aid_title", lang)}</p>
              <ul className="text-muted-foreground list-disc space-y-1 pl-4">
                <li>{t("sos.tip_1", lang)}</li>
                <li>{t("sos.tip_2", lang)}</li>
                <li>{t("sos.tip_3", lang)}</li>
              </ul>
            </div>
          </div>
        </DialogContent>
      </Dialog>
    </>
  );
}

function HeroCard({
  view,
  lang,
  now,
  relationship,
}: {
  view: RelativeView;
  lang: Lang;
  now: number;
  relationship?: string;
}) {
  const direction = view.trend?.direction;
  const TrendIcon = direction === "worsening" ? TrendingUp : direction === "improving" ? TrendingDown : Minus;
  const noData = view.level === "no_data";

  return (
    <div
      className={cn(
        "liquid-glass-card relative overflow-hidden rounded-3xl p-5 sm:p-6 shadow-xl border backdrop-blur-2xl transition-all duration-300",
        HERO_AURA[view.level],
      )}
    >
      {/* Specular sheen effect along the top edge */}
      <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/80 to-transparent dark:via-white/30" />

      <div className="space-y-4">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="min-w-0 space-y-1.5">
            <div className="flex items-center gap-1.5 text-xs text-muted-foreground">
              <span className="size-1.5 rounded-full bg-primary/70 animate-pulse" />
              <span>
                {relationship ? `${relationship} · ` : ""}
                {view.last_reading_at
                  ? `${pick(lang, { uz: "Oxirgi o'lchov", ru: "Последнее измерение", en: "Last reading" })}: ${formatAgo(view.last_reading_at, lang, now)}`
                  : pick(lang, { uz: "O'lchovlar hali kelmagan", ru: "Измерений ещё нет", en: "No readings yet" })}
              </span>
            </div>

            <div className="flex flex-wrap items-center gap-2.5">
              <h2 className="font-display truncate text-2xl sm:text-3xl font-bold tracking-tight text-foreground">
                {view.patient_name}
              </h2>
              {(view.is_self ||
                relationship === "O'zi" ||
                relationship === t("patients.self_badge", lang)) && (
                <Badge
                  variant="secondary"
                  className="liquid-glass-pill bg-sky-500/15 text-sky-700 dark:text-sky-300 border-sky-400/40 text-[11px] font-semibold px-2.5 py-0.5 shadow-xs"
                >
                  {t("patients.self_badge", lang)}
                </Badge>
              )}
            </div>

            <div className="inline-flex items-center gap-2 pt-0.5">
              <span
                className={cn(
                  "liquid-glass-pill inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-semibold tracking-wide uppercase border",
                  HERO_STATUS_PILL[view.level],
                )}
              >
                <span
                  className={cn(
                    "size-2 rounded-full",
                    view.level === "green"
                      ? "bg-emerald-500 animate-pulse"
                      : view.level === "amber"
                        ? "bg-amber-500 animate-pulse"
                        : view.level === "red"
                          ? "bg-rose-500 animate-ping"
                          : "bg-slate-400",
                  )}
                />
                {t(LEVEL_WORD[view.level], lang)}
              </span>
            </div>
          </div>

          <LevelBadge level={view.level} label={t(LEVEL_WORD[view.level], lang)} />
        </div>

        {!noData && (
          <div className="grid grid-cols-2 gap-3 pt-1">
            <div className="liquid-glass rounded-2xl p-3.5 border border-white/60 dark:border-white/10 shadow-xs">
              <p className="text-muted-foreground text-xs font-medium">{t("hero.composite_deviation", lang)}</p>
              <div className="mt-1 flex items-baseline gap-1.5">
                <span className="font-display tabular text-2xl sm:text-3xl font-extrabold tracking-tight text-foreground">
                  {view.composite_score.toFixed(1)}
                </span>
                <span className="text-[11px] text-muted-foreground font-medium">
                  {pick(lang, { uz: "ball", ru: "балл", en: "pts" })}
                </span>
              </div>
            </div>

            {direction && (
              <div className="liquid-glass rounded-2xl p-3.5 border border-white/60 dark:border-white/10 shadow-xs">
                <p className="text-muted-foreground text-xs font-medium">
                  {pick(lang, { uz: "Tendensiya", ru: "Тенденция", en: "Trend" })}
                </p>
                <div className="mt-1 flex items-center gap-2">
                  <span
                    className={cn(
                      "flex size-7 items-center justify-center rounded-xl",
                      direction === "worsening"
                        ? "bg-rose-500/15 text-rose-600 dark:text-rose-400"
                        : direction === "improving"
                          ? "bg-emerald-500/15 text-emerald-600 dark:text-emerald-400"
                          : "bg-slate-500/15 text-slate-600 dark:text-slate-400",
                    )}
                  >
                    <TrendIcon className="size-4" />
                  </span>
                  <span
                    className={cn(
                      "text-sm font-semibold",
                      direction === "worsening"
                        ? "text-rose-600 dark:text-rose-400"
                        : direction === "improving"
                          ? "text-emerald-600 dark:text-emerald-400"
                          : "text-muted-foreground",
                    )}
                  >
                    {t(`trend.${direction}`, lang)}
                  </span>
                </div>
              </div>
            )}
          </div>
        )}

        {!noData && view.prognosis && (view.prognosis.summary || view.prognosis.recommendation) && (
          <div className="liquid-glass space-y-2.5 rounded-2xl p-4 text-sm border border-white/60 dark:border-white/10 shadow-xs">
            <p className="text-muted-foreground text-xs font-medium uppercase tracking-wider">
              {t("hero.prognosis_title", lang)}
            </p>
            {view.prognosis.summary && <p className="text-foreground leading-relaxed">{view.prognosis.summary}</p>}
            {view.prognosis.recommendation && (
              <p className="text-foreground/90">
                <span className="font-semibold text-primary">{t("hero.rec_label", lang)}:</span>{" "}
                {view.prognosis.recommendation}
              </p>
            )}
            <p className="text-muted-foreground flex items-start gap-1.5 text-xs pt-1 border-t border-white/30 dark:border-white/5">
              <Info className="mt-0.5 size-3.5 shrink-0 text-sky-500" />
              <span>
                {view.prognosis.uncertainty_note ||
                  pick(lang, {
                    uz: "Bu xulosa soat o'lchovlari asosida avtomatik tuziladi va tashxis emas. Qarorlarni shifokor bilan birga qiling.",
                    ru: "Сводка составляется автоматически по измерениям часов и не является диагнозом. Решения принимайте вместе с врачом.",
                    en: "This summary is generated from watch readings and is not a diagnosis. Make decisions together with the doctor.",
                  })}
              </span>
            </p>
          </div>
        )}
      </div>
    </div>
  );
}

function NoDataCard({ view, lang, now }: { view: RelativeView; lang: Lang; now: number }) {
  return (
    <div className="liquid-glass rounded-3xl p-5 border border-amber-500/35 liquid-glow-amber bg-gradient-to-br from-amber-500/10 via-amber-500/5 to-white/40 dark:to-slate-900/40 shadow-md space-y-2.5">
      <div className="flex items-center gap-2.5 text-amber-800 dark:text-amber-200">
        <span className="flex size-7 items-center justify-center rounded-xl bg-amber-500/20 text-amber-600 dark:text-amber-400">
          <BatteryWarning className="size-4" />
        </span>
        <h4 className="font-display font-semibold text-base">{t("no_data.title", lang)}</h4>
      </div>
      <p className="text-xs text-muted-foreground leading-relaxed">
        {pick(lang, {
          uz: "Soatdan yangi o'lchovlar kelmayapti. Bu bemorning holati yaxshi degani emas: soat yechilgan, quvvati tugagan yoki aloqa uzilgan bo'lishi mumkin.",
          ru: "С часов не поступают новые измерения. Это не значит, что с пациентом всё хорошо: часы могли снять, разрядить или потерять связь.",
          en: "No new readings are arriving from the watch. That does not mean the patient is fine: the watch may be off, discharged or disconnected.",
        })}
      </p>
      {view.last_reading_at && (
        <p className="text-[11px] text-muted-foreground font-medium pt-1">
          {t("no_data.last_seen", lang, { t: formatAgo(view.last_reading_at, lang, now) })}
        </p>
      )}
      <p className="text-[11px] text-muted-foreground/85">{t("no_data.battery_hint", lang)}</p>
    </div>
  );
}

function VitalsGrid({ view, lang }: { view: RelativeView; lang: Lang }) {
  const v = view.vitals ?? { hr: null, spo2: null, sleep_hours: null };
  const tiles = [
    {
      kind: "hr",
      icon: HeartPulse,
      label: t("vitals.hr", lang),
      value: v.hr,
      unit: "bpm",
      norm: t("vitals.norm_hr", lang),
      tint: "bg-rose-500/15 text-rose-600 dark:text-rose-400",
    },
    {
      kind: "spo2",
      icon: Droplets,
      label: t("vitals.spo2", lang),
      value: v.spo2,
      unit: "%",
      norm: t("vitals.norm_spo2", lang),
      tint: "bg-sky-500/15 text-sky-600 dark:text-sky-400",
    },
    {
      kind: "temp",
      icon: Thermometer,
      label: t("vitals.temp", lang),
      value: v.skin_temp,
      unit: "°C",
      norm: t("vitals.norm_temp", lang),
      tint: "bg-amber-500/15 text-amber-600 dark:text-amber-400",
    },
    {
      kind: "rr",
      icon: Wind,
      label: t("vitals.rr", lang),
      value: v.rr,
      unit: t("vitals.breaths", lang),
      norm: t("vitals.norm_rr", lang),
      tint: "bg-teal-500/15 text-teal-600 dark:text-teal-400",
    },
    {
      kind: "sleep",
      icon: Moon,
      label: t("vitals.sleep", lang),
      value: v.sleep_hours,
      unit: t("vitals.hours", lang),
      norm: t("vitals.norm_sleep", lang),
      tint: "bg-indigo-500/15 text-indigo-600 dark:text-indigo-400",
    },
    {
      kind: "steps",
      icon: Footprints,
      label: t("vitals.steps", lang),
      value: v.steps,
      unit: t("vitals.steps_unit", lang),
      norm: "",
      tint: "bg-emerald-500/15 text-emerald-600 dark:text-emerald-400",
    },
  ].filter((tile) => tile.value !== undefined);

  const stateLabel: Record<VitalState, string> = {
    normal: t("vitals.normal", lang),
    attention: t("vitals.attention", lang),
    risk: t("vitals.risk", lang),
    missing: pick(lang, { uz: "Ma'lumot yo'q", ru: "Нет данных", en: "No data" }),
  };

  const tileAura: Record<VitalState, string> = {
    normal: "hover:border-emerald-500/40 border-white/60 dark:border-white/10",
    attention: "border-amber-500/40 liquid-glow-amber bg-gradient-to-br from-amber-500/10 to-transparent",
    risk: "border-rose-500/45 liquid-glow-rose bg-gradient-to-br from-rose-500/12 to-transparent",
    missing: "border-white/50 dark:border-white/10 opacity-80",
  };

  const badgePill: Record<VitalState, string> = {
    normal: "bg-emerald-500/15 text-emerald-700 dark:text-emerald-300 border-emerald-500/25",
    attention: "bg-amber-500/15 text-amber-800 dark:text-amber-300 border-amber-500/30",
    risk: "bg-rose-500/15 text-rose-800 dark:text-rose-300 border-rose-500/35",
    missing: "bg-slate-500/15 text-muted-foreground border-slate-400/20",
  };

  return (
    <section className="space-y-3">
      <div className="flex items-center justify-between">
        <h3 className="font-display font-semibold text-foreground flex items-center gap-2">
          <HeartPulse className="size-4 text-primary" />
          {t("vitals.title", lang)}
        </h3>
        <span className="liquid-glass-pill px-2.5 py-0.5 rounded-full text-[11px] text-muted-foreground">
          {tiles.length} {pick(lang, { uz: "ta ko'rsatkich", ru: "показателей", en: "metrics" })}
        </span>
      </div>

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-3">
        {tiles.map((tile) => {
          const state = vitalState(tile.kind, tile.value);
          const Icon = tile.icon;
          return (
            <div
              key={tile.kind}
              className={cn(
                "liquid-glass-card rounded-2xl p-4 transition-all duration-300 hover:-translate-y-1 hover:shadow-lg relative overflow-hidden group border",
                tileAura[state],
              )}
            >
              {/* Top sheen reflection */}
              <div className="pointer-events-none absolute inset-x-0 top-0 h-px bg-gradient-to-r from-transparent via-white/80 to-transparent dark:via-white/20" />

              <div className="space-y-2">
                <div className="flex items-center justify-between gap-1.5">
                  <div className="flex items-center gap-2 min-w-0">
                    <span className={cn("flex size-7 items-center justify-center rounded-xl", tile.tint)}>
                      <Icon className="size-4" />
                    </span>
                    <span className="text-muted-foreground truncate text-xs font-medium">{tile.label}</span>
                  </div>
                </div>

                <div>
                  <p className="font-display tabular text-2xl sm:text-3xl font-extrabold tracking-tight text-foreground">
                    {tile.value !== null && tile.value !== undefined
                      ? tile.kind === "steps"
                        ? tile.value.toLocaleString()
                        : tile.value
                      : "—"}
                    {tile.value !== null && tile.value !== undefined && (
                      <span className="text-muted-foreground ml-1 text-sm font-medium">{tile.unit}</span>
                    )}
                  </p>
                </div>

                {tile.kind !== "steps" ? (
                  <div className="pt-0.5">
                    <span
                      className={cn(
                        "liquid-glass-pill text-[10px] font-medium px-2 py-0.5 rounded-full inline-flex items-center gap-1 border",
                        badgePill[state],
                      )}
                    >
                      <span
                        className={cn(
                          "size-1.5 rounded-full",
                          state === "normal"
                            ? "bg-emerald-500"
                            : state === "attention"
                              ? "bg-amber-500 animate-pulse"
                              : state === "risk"
                                ? "bg-rose-500 animate-ping"
                                : "bg-slate-400",
                        )}
                      />
                      <span>{stateLabel[state]}</span>
                      {tile.norm && <span className="text-muted-foreground font-normal opacity-85">· {tile.norm}</span>}
                    </span>
                  </div>
                ) : (
                  <div className="pt-0.5">
                    <span className="liquid-glass-pill text-[10px] font-medium px-2 py-0.5 rounded-full inline-flex items-center gap-1 border bg-emerald-500/10 text-emerald-700 dark:text-emerald-300 border-emerald-500/20">
                      <span className="size-1.5 rounded-full bg-emerald-500" />
                      <span>{pick(lang, { uz: "Kunlik faollik", ru: "Дневная активность", en: "Daily activity" })}</span>
                    </span>
                  </div>
                )}
              </div>
            </div>
          );
        })}
      </div>

      <p className="text-muted-foreground text-xs px-1">
        {pick(lang, {
          uz: "Me'yorlar kattalar uchun umumiy ko'rsatkich. Shifokor bemorning shaxsiy me'yoridan kelib chiqib baholaydi.",
          ru: "Нормы указаны общие для взрослых. Врач оценивает по индивидуальной норме пациента.",
          en: "Ranges are general adult references. The doctor judges against the patient's personal baseline.",
        })}
      </p>
    </section>
  );
}

function ProblemsCard({ problems, lang }: { problems: ProblemItem[]; lang: Lang }) {
  const sevBadge: Record<ProblemItem["severity"], string> = {
    severe:
      "liquid-glass bg-rose-500/15 text-rose-800 dark:text-rose-200 border-rose-400/40 liquid-glow-rose",
    moderate:
      "liquid-glass bg-amber-500/15 text-amber-800 dark:text-amber-200 border-amber-400/40",
    mild: "liquid-glass bg-slate-500/15 text-slate-700 dark:text-slate-300 border-slate-400/30",
  };

  return (
    <div className="liquid-glass-card rounded-3xl p-5 sm:p-6 border border-white/60 dark:border-white/10 shadow-lg space-y-4">
      <div className="flex items-center justify-between">
        <h3 className="font-display font-semibold text-base flex items-center gap-2 text-foreground">
          <AlertTriangle className="size-4 text-amber-500" />
          {t("problems.title", lang)}
        </h3>
        <span className="liquid-glass-pill px-2.5 py-0.5 rounded-full text-[11px] text-muted-foreground">
          {problems.length === 0 ? "0" : problems.length}
        </span>
      </div>

      {problems.length === 0 ? (
        <div className="liquid-glass rounded-2xl p-4 flex items-center gap-3 border border-emerald-500/20 bg-emerald-500/5">
          <div className="flex size-8 items-center justify-center rounded-xl bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
            <CheckCircle2 className="size-5" />
          </div>
          <div>
            <p className="text-sm font-semibold text-foreground">{t("problems.none", lang)}</p>
            <p className="text-xs text-muted-foreground">
              {pick(lang, {
                uz: "Barcha ko'rsatkichlar shaxsiy me'yor chegarasida.",
                ru: "Все показатели в пределах индивидуальной нормы.",
                en: "All vitals are within personal baseline limits.",
              })}
            </p>
          </div>
        </div>
      ) : (
        <div className="space-y-3">
          {problems.map((p) => (
            <div
              key={p.param}
              className="liquid-glass rounded-2xl p-4 border border-white/50 dark:border-white/10 space-y-2.5 shadow-xs"
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="font-semibold text-foreground text-sm">
                  {p.label || paramMeta(p.param).title[lang]}
                </p>
                <span
                  className={cn(
                    "px-2.5 py-0.5 rounded-full text-[11px] font-semibold border",
                    sevBadge[p.severity],
                  )}
                >
                  {t(`problems.severity_${p.severity}`, lang)}
                </span>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-2 text-xs pt-1">
                <div className="liquid-glass-pill rounded-xl px-3 py-1.5 flex items-center justify-between border-white/40 dark:border-white/10">
                  <span className="text-muted-foreground">{t("problems.current", lang)}:</span>
                  <span className="text-foreground tabular font-bold">{p.current_value}</span>
                </div>
                <div className="liquid-glass-pill rounded-xl px-3 py-1.5 flex items-center justify-between border-white/40 dark:border-white/10">
                  <span className="text-muted-foreground">{t("problems.baseline", lang)}:</span>
                  <span className="text-foreground tabular font-bold">{p.baseline_range}</span>
                </div>
                {p.deviation && (
                  <div className="liquid-glass-pill rounded-xl px-3 py-1.5 flex items-center justify-between border-white/40 dark:border-white/10">
                    <span className="text-muted-foreground">{t("problems.deviation", lang)}:</span>
                    <span className="text-rose-600 dark:text-rose-400 tabular font-bold">{p.deviation}</span>
                  </div>
                )}
              </div>

              {p.explanation && <p className="text-xs text-muted-foreground leading-relaxed pt-1">{p.explanation}</p>}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

function MetricsCard({ view, lang }: { view: RelativeView; lang: Lang }) {
  const series = useMemo(
    () => (view.series ?? []).filter((s) => s.points?.some((p) => p.value !== null)),
    [view.series],
  );
  const [active, setActive] = useState<string | null>(null);
  if (series.length === 0) return null;
  const current = series.find((s) => s.param === active) ?? series.find((s) => s.param === "spo2") ?? series[0];

  return (
    <section className="liquid-glass-card rounded-3xl p-5 sm:p-6 border border-white/60 dark:border-white/10 shadow-lg space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="font-display font-semibold text-base text-foreground flex items-center gap-2">
          <TrendingUp className="size-4 text-primary" />
          {t("metrics.title", lang)}
        </h3>
        <span className="liquid-glass-pill px-2.5 py-0.5 rounded-full text-[11px] text-muted-foreground">
          {pick(lang, { uz: "Dinamika", ru: "Динамика", en: "Dynamics" })}
        </span>
      </div>

      <Tabs value={current.param} onValueChange={setActive}>
        <TabsList className="liquid-glass-pill h-auto p-1 rounded-2xl flex-wrap border border-white/50 dark:border-white/10 gap-1 backdrop-blur-xl">
          {series.map((s) => (
            <TabsTrigger
              key={s.param}
              value={s.param}
              className="rounded-xl px-3 py-1.5 text-xs font-medium transition data-[state=active]:liquid-glass data-[state=active]:bg-sky-500/20 data-[state=active]:text-sky-950 dark:data-[state=active]:text-sky-100 data-[state=active]:border-sky-400/50 data-[state=active]:shadow-xs cursor-pointer"
            >
              {paramMeta(s.param).short}
            </TabsTrigger>
          ))}
        </TabsList>
      </Tabs>

      <div className="liquid-glass rounded-2xl p-3 sm:p-4 border border-white/40 dark:border-white/10 shadow-xs overflow-hidden">
        <ParamChart key={current.param} series={current} lang={lang} />
      </div>
    </section>
  );
}

function WeightCard({ patientId, lang }: { patientId: string; lang: Lang }) {
  const [weight, setWeight] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    const value = Number.parseFloat(weight.replace(",", "."));
    if (!Number.isFinite(value) || value < 30 || value > 250) {
      setError(t("actions.weight_invalid", lang));
      return;
    }
    setSaving(true);
    setError(null);
    try {
      await recordPatientMeasurement(patientId, value);
      setWeight("");
      toast.success(t("actions.weight_saved", lang));
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="liquid-glass-card rounded-3xl p-5 sm:p-6 border border-white/60 dark:border-white/10 shadow-lg space-y-4">
      <div className="space-y-1">
        <h4 className="flex items-center gap-2 font-display font-semibold text-base text-foreground">
          <span className="flex size-7 items-center justify-center rounded-xl bg-primary/10 text-primary">
            <Scale className="size-4" />
          </span>
          {t("actions.weight_title", lang)}
        </h4>
        <p className="text-muted-foreground text-xs leading-relaxed">{t("actions.weight_desc", lang)}</p>
      </div>

      <form onSubmit={save} className="flex gap-2">
        <div className="relative flex-1">
          <Input
            type="number"
            inputMode="decimal"
            step="0.1"
            min={30}
            max={250}
            placeholder="72.5"
            value={weight}
            onChange={(e) => {
              setWeight(e.target.value);
              setError(null);
            }}
            className="liquid-glass-input h-11 rounded-xl pr-10 text-base font-medium"
            aria-label={t("actions.weight_title", lang)}
            required
          />
          <span className="text-muted-foreground absolute top-1/2 right-3 -translate-y-1/2 text-xs font-semibold">
            kg
          </span>
        </div>
        <Button
          type="submit"
          disabled={saving}
          className="liquid-glass h-11 rounded-xl px-5 font-semibold text-primary-foreground bg-primary hover:bg-primary/90 transition shadow-sm cursor-pointer"
        >
          {saving && <Loader2 className="animate-spin size-4" />}
          {t("actions.weight_save_btn", lang)}
        </Button>
      </form>
      {error && <p className="text-rose-600 dark:text-rose-400 text-xs font-medium">{error}</p>}
    </div>
  );
}

function SosCard({ patientId, lang }: { patientId: string; lang: Lang }) {
  const [confirming, setConfirming] = useState(false);
  const [sending, setSending] = useState(false);
  const [sentAt, setSentAt] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const send = async () => {
    setSending(true);
    setError(null);
    try {
      await triggerEmergencySos(patientId);
      setSentAt(new Date().toISOString());
      setConfirming(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : t("actions.sos_card_error", lang));
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="liquid-glass-danger rounded-3xl p-5 sm:p-6 border border-rose-500/40 liquid-glow-rose shadow-lg space-y-4">
      <div className="space-y-1">
        <h4 className="flex items-center gap-2 font-display font-semibold text-base text-rose-950 dark:text-rose-100">
          <span className="flex size-7 items-center justify-center rounded-xl bg-rose-500/20 text-rose-600 dark:text-rose-400 shadow-[0_0_12px_rgba(244,63,94,0.4)]">
            <Siren className="size-4 animate-pulse" />
          </span>
          {t("actions.sos_card_title", lang)}
        </h4>
        <p className="text-xs text-rose-900/80 dark:text-rose-200/80 leading-relaxed">
          {t("actions.sos_card_desc", lang)}
        </p>
      </div>

      <div className="space-y-2.5">
        {sentAt ? (
          <div className="liquid-glass rounded-2xl p-3.5 border border-rose-500/30 text-rose-950 dark:text-rose-100 flex items-start gap-2.5 text-xs font-medium">
            <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-emerald-500" />
            <span>
              {pick(lang, {
                uz: `SOS klinika navbatiga yuborildi (${formatDateTime(sentAt, lang)}). Ahvol og'ir bo'lsa, kutmasdan 103 ga qo'ng'iroq qiling.`,
                ru: `SOS отправлен в очередь клиники (${formatDateTime(sentAt, lang)}). Если состояние тяжёлое, не ждите и звоните 103.`,
                en: `SOS sent to the clinic queue (${formatDateTime(sentAt, lang)}). If the condition is serious, call 103 without waiting.`,
              })}
            </span>
          </div>
        ) : (
          <button
            type="button"
            onClick={() => setConfirming(true)}
            className="group relative w-full overflow-hidden rounded-2xl bg-gradient-to-r from-rose-600 via-red-600 to-rose-600 py-3.5 px-4 font-display font-bold text-white shadow-[0_0_24px_rgba(225,29,72,0.45)] border border-rose-400/50 hover:brightness-110 active:scale-[0.99] transition-all cursor-pointer flex items-center justify-center gap-2"
          >
            {/* Liquid specular highlight */}
            <div className="pointer-events-none absolute inset-x-0 top-0 h-1/2 bg-gradient-to-b from-white/30 to-transparent" />
            <Siren className="size-5 shrink-0 animate-bounce" />
            <span className="tracking-wide">
              {pick(lang, {
                uz: "Klinikaga SOS yuborish",
                ru: "Отправить SOS в клинику",
                en: "Send SOS to the clinic",
              })}
            </span>
          </button>
        )}

        <Button
          variant="outline"
          className="liquid-glass h-11 rounded-xl border-rose-500/40 text-rose-700 dark:text-rose-300 hover:bg-rose-500/15 w-full font-semibold transition"
          asChild
        >
          <a href="tel:103">
            <Phone className="size-4" />
            {t("actions.emergency", lang)}
          </a>
        </Button>
      </div>

      <Dialog open={confirming} onOpenChange={(open) => !sending && setConfirming(open)}>
        <DialogContent className="liquid-glass border-white/50 dark:border-white/15 backdrop-blur-2xl rounded-2xl shadow-2xl sm:max-w-md">
          <DialogHeader>
            <DialogTitle className="flex items-center gap-2 text-rose-600 dark:text-rose-400">
              <AlertTriangle className="size-5" />
              {t("actions.sos_confirm_title", lang)}
            </DialogTitle>
            <DialogDescription className="text-muted-foreground text-xs leading-relaxed pt-1">
              {pick(lang, {
                uz: "Signal bemor manzili bilan klinikaning navbatchi xodimiga yuboriladi. U 103 brigadasini chaqirishga qaror qiladi. Bu tez yordam avtomatik chaqirildi degani emas.",
                ru: "Сигнал с адресом пациента уйдёт дежурному сотруднику клиники, который решит, вызывать ли бригаду 103. Это не автоматический вызов скорой.",
                en: "The alert goes to the clinic's on-duty staff with the patient's address; they decide whether to call a 103 crew. It does not call an ambulance automatically.",
              })}
            </DialogDescription>
          </DialogHeader>
          {error && <p className="text-rose-600 dark:text-rose-400 text-xs font-medium">{error}</p>}
          <DialogFooter className="gap-2 sm:gap-0">
            <Button
              variant="outline"
              disabled={sending}
              onClick={() => setConfirming(false)}
              className="liquid-glass rounded-xl"
            >
              {t("actions.sos_cancel", lang)}
            </Button>
            <Button
              variant="destructive"
              disabled={sending}
              onClick={() => void send()}
              className="rounded-xl bg-gradient-to-r from-rose-600 to-red-600 shadow-[0_0_15px_rgba(225,29,72,0.4)]"
            >
              {sending ? <Loader2 className="animate-spin size-4" /> : <Siren className="size-4" />}
              {sending ? t("actions.sos_sending", lang) : t("actions.sos_confirm_btn", lang)}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}

function ContactCard({ view, lang }: { view: RelativeView; lang: Lang }) {
  const doctor = view.doctor_contact;
  const openTask = (view.tasks ?? []).find((task) => task.status !== "done");

  return (
    <div className="liquid-glass-card rounded-3xl p-5 sm:p-6 border border-white/60 dark:border-white/10 shadow-lg space-y-4">
      <div className="flex items-center justify-between">
        <h4 className="flex items-center gap-2 font-display font-semibold text-base text-foreground">
          <span className="flex size-7 items-center justify-center rounded-xl bg-primary/10 text-primary">
            <Stethoscope className="size-4" />
          </span>
          {t("actions.title", lang)}
        </h4>
        <span className="liquid-glass-pill px-2.5 py-0.5 rounded-full text-[11px] text-muted-foreground">
          {pick(lang, { uz: "Aloqa", ru: "Связь", en: "Contact" })}
        </span>
      </div>

      <div className="liquid-glass rounded-2xl p-4 border border-white/40 dark:border-white/10 space-y-2 shadow-xs">
        {doctor ? (
          <div>
            <p className="text-muted-foreground text-xs">{t("actions.doctor_name", lang)}</p>
            <p className="font-display font-semibold text-base text-foreground mt-0.5">{doctor.name}</p>
          </div>
        ) : (
          <p className="text-muted-foreground text-sm">
            {pick(lang, {
              uz: "Mas'ul shifokor hali biriktirilmagan.",
              ru: "Ответственный врач ещё не назначен.",
              en: "No responsible doctor assigned yet.",
            })}
          </p>
        )}
        {view.trend?.recommendation_key && (
          <p className="text-xs text-muted-foreground pt-1 border-t border-white/30 dark:border-white/5">
            {t(view.trend.recommendation_key, lang)}
          </p>
        )}
      </div>

      {openTask && (
        <div className="liquid-glass rounded-2xl p-4 border border-amber-500/35 liquid-glow-amber bg-gradient-to-br from-amber-500/10 to-transparent space-y-1">
          <p className="font-semibold text-xs text-amber-800 dark:text-amber-200">
            {t("actions.active_call_status", lang)}
          </p>
          <p className="text-xs text-muted-foreground">{t("actions.active_call_scheduled", lang)}</p>
        </div>
      )}

      <div className="grid gap-2 sm:grid-cols-2">
        {doctor?.phone && (
          <Button
            asChild
            className="liquid-glass h-11 rounded-xl bg-primary hover:bg-primary/90 text-primary-foreground font-semibold shadow-xs"
          >
            <a href={`tel:${doctor.phone}`}>
              <Phone className="size-4" />
              {t("actions.call_doctor", lang)}
            </a>
          </Button>
        )}
        <Button
          variant="outline"
          asChild
          className="liquid-glass h-11 rounded-xl border-sky-400/30 text-sky-700 dark:text-sky-300 hover:bg-sky-500/10 font-semibold"
        >
          <a href="https://t.me/WMAX_uz_bot" target="_blank" rel="noreferrer">
            <Send className="size-4" />
            {t("actions.telegram", lang)}
          </a>
        </Button>
      </div>
    </div>
  );
}
