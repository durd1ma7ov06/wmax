import { useMemo, useState } from "react";
import { useNavigate, useSearchParams } from "react-router";
import {
  ArrowDownUp,
  ChevronRight,
  ClipboardList,
  Clock,
  FlaskConical,
  RefreshCw,
  RotateCcw,
  Search,
  TrendingDown,
  TrendingUp,
  Minus,
  Users,
  UserPlus,
  Loader2,
  X,
} from "lucide-react";
import { LevelBadge, LevelDot } from "@/components/app/level-badge";
import { LEVEL_PRIORITY } from "@/lib/levels";
import { EmptyState, ErrorState, PageHeader } from "@/components/app/states";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Skeleton } from "@/components/ui/skeleton";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { useNow } from "@/hooks/use-now";
import { pick } from "@/i18n";
import { t } from "@/i18n/clinic";
import { formatAgo, formatCountdown, msUntil } from "@/lib/format";
import { paramMeta } from "@/lib/params";
import { usePrefs } from "@/lib/prefs";
import type { AlertLevel, PatientSummary } from "@/lib/types";
import { cn } from "@/lib/utils";
import { createPatient } from "@/lib/clinic-api";
import { useClinicData, useClinicSession } from "./session";

type SortField = "priority" | "name" | "age" | "score" | "due";

const KPI: { key: string; level?: AlertLevel; task?: boolean; label: string; tone: string }[] = [
  { key: "all", label: "triage.all_count", tone: "text-foreground" },
  { key: "red", level: "red", label: "triage.red_title", tone: "text-risk" },
  { key: "task", task: true, label: "triage.active_call_title", tone: "text-attention" },
  { key: "amber", level: "amber", label: "triage.amber_title", tone: "text-attention" },
  { key: "green", level: "green", label: "triage.green_title", tone: "text-good" },
  { key: "no_data", level: "no_data", label: "triage.nodata_title", tone: "text-nodata" },
];

function hasOpenTask(p: PatientSummary) {
  return !!p.open_task && p.open_task.status !== "done";
}

function TrendIcon({ direction }: { direction: string }) {
  if (direction === "worsening") return <TrendingUp className="text-risk size-4" />;
  if (direction === "improving") return <TrendingDown className="text-good size-4" />;
  return <Minus className="text-muted-foreground size-4" />;
}

export function PatientsPage() {
  const { lang } = usePrefs();
  const { launchDemo } = useClinicSession();
  const { patients, patientsLoaded, patientsError, reloadPatients } = useClinicData();
  const navigate = useNavigate();
  const now = useNow();
  const [params, setParams] = useSearchParams();

  const [showAddModal, setShowAddModal] = useState(false);
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);
  const [formData, setFormData] = useState({
    full_name: "",
    birth_date: "",
    sex: "m" as "m" | "f",
    phone: "",
    diagnosis: "",
    district: "Urganch",
    mahalla: "Navbahor",
  });

  const handleCreatePatient = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!formData.full_name.trim()) return;
    setCreating(true);
    setCreateError(null);
    try {
      const res = await createPatient({
        full_name: formData.full_name.trim(),
        birth_date: formData.birth_date || undefined,
        sex: formData.sex,
        phone: formData.phone.trim() || undefined,
        diagnosis: formData.diagnosis.trim() || undefined,
        district: formData.district,
        mahalla: formData.mahalla,
      });
      setShowAddModal(false);
      setFormData({
        full_name: "",
        birth_date: "",
        sex: "m",
        phone: "",
        diagnosis: "",
        district: "Urganch",
        mahalla: "Navbahor",
      });
      await reloadPatients();
      if (res?.id) {
        navigate(`/doctor/patients/${res.id}`);
      }
    } catch (err: unknown) {
      const message = err instanceof Error ? err.message : "Xatolik yuz berdi";
      setCreateError(message);
    } finally {
      setCreating(false);
    }
  };

  const district = params.get("district") ?? "all";
  const status = params.get("status") ?? "all";
  const tasksOnly = params.get("tasks") === "1";
  const query = params.get("q") ?? "";
  const sortBy = (params.get("sort") as SortField) ?? "priority";
  const sortAsc = params.get("dir") !== "desc";

  const update = (patch: Record<string, string | null>) => {
    const next = new URLSearchParams(params);
    for (const [k, v] of Object.entries(patch)) {
      if (v === null || v === "" || v === "all") next.delete(k);
      else next.set(k, v);
    }
    setParams(next, { replace: true });
  };

  const districts = useMemo(() => Array.from(new Set(patients.map((p) => p.district))).sort(), [patients]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return patients
      .filter((p) => {
        if (district !== "all" && p.district !== district) return false;
        if (status !== "all" && p.level !== status) return false;
        if (tasksOnly && !hasOpenTask(p)) return false;
        if (q && !p.full_name.toLowerCase().includes(q) && !p.diagnosis.toLowerCase().includes(q)) return false;
        return true;
      })
      .sort((a, b) => {
        let cmp = 0;
        if (sortBy === "priority") cmp = (LEVEL_PRIORITY[a.level] ?? 9) - (LEVEL_PRIORITY[b.level] ?? 9) || b.composite_score - a.composite_score;
        else if (sortBy === "name") cmp = a.full_name.localeCompare(b.full_name);
        else if (sortBy === "age") cmp = a.age - b.age;
        else if (sortBy === "score") cmp = a.composite_score - b.composite_score;
        else if (sortBy === "due") {
          const da = a.open_task?.due_at ? new Date(a.open_task.due_at).getTime() : Infinity;
          const db = b.open_task?.due_at ? new Date(b.open_task.due_at).getTime() : Infinity;
          cmp = da - db;
        }
        return sortAsc ? cmp : -cmp;
      });
  }, [patients, district, status, tasksOnly, query, sortBy, sortAsc]);

  const counts: Record<string, number> = {
    all: patients.length,
    red: patients.filter((p) => p.level === "red").length,
    task: patients.filter(hasOpenTask).length,
    amber: patients.filter((p) => p.level === "amber").length,
    green: patients.filter((p) => p.level === "green").length,
    no_data: patients.filter((p) => p.level === "no_data").length,
  };

  const isFiltering = district !== "all" || status !== "all" || tasksOnly || query.trim().length > 0;
  const resetFilters = () => update({ district: null, status: null, tasks: null, q: null });
  const open = (id: string) => navigate(`/doctor/patients/${encodeURIComponent(id)}`);

  const kpiActive = (k: (typeof KPI)[number]) =>
    k.key === "all" ? status === "all" && !tasksOnly : k.task ? tasksOnly : status === k.level && !tasksOnly;

  const onKpi = (k: (typeof KPI)[number]) => {
    if (k.key === "all") update({ status: null, tasks: null });
    else if (k.task) update({ tasks: tasksOnly ? null : "1", status: null });
    else update({ status: status === k.level && !tasksOnly ? null : k.level!, tasks: null });
  };

  const taskCell = (p: PatientSummary) => {
    if (!hasOpenTask(p)) return <span className="text-muted-foreground">—</span>;
    const ms = msUntil(p.open_task!.due_at, now);
    const overdue = p.open_task!.status === "overdue" || (ms !== null && ms <= 0);
    return (
      <Badge variant={overdue ? "risk" : "attention"} className="gap-1">
        {overdue ? <Clock /> : <ClipboardList />}
        {overdue ? t("patients.overdue", lang) : ms !== null ? formatCountdown(ms, lang) : t("patients.task_active_call", lang)}
      </Badge>
    );
  };

  const kpiGlow = (k: (typeof KPI)[number], active: boolean) => {
    if (k.level === "red") {
      return active ? "liquid-glow-rose border-rose-500/70 ring-2 ring-rose-500/40" : "hover:liquid-glow-rose hover:border-rose-500/40";
    }
    if (k.task || k.level === "amber") {
      return active ? "liquid-glow-amber border-amber-500/70 ring-2 ring-amber-500/40" : "hover:liquid-glow-amber hover:border-amber-500/40";
    }
    if (k.level === "green") {
      return active ? "liquid-glow-emerald border-emerald-500/70 ring-2 ring-emerald-500/40" : "hover:liquid-glow-emerald hover:border-emerald-500/40";
    }
    if (k.level === "no_data") {
      return active ? "liquid-glow-nodata border-slate-500/60 ring-2 ring-slate-500/40" : "hover:liquid-glow-nodata hover:border-slate-500/40";
    }
    return active ? "liquid-glow-sky border-primary/70 ring-2 ring-primary/40" : "hover:liquid-glow-sky hover:border-primary/40";
  };

  const deviations = (p: PatientSummary) => {
    const entries = Object.entries(p.triggered_params || {});
    if (entries.length === 0) return <span className="text-muted-foreground">—</span>;
    return (
      <div className="flex flex-wrap gap-1">
        {entries.slice(0, 3).map(([param, value]) => {
          const meta = paramMeta(param);
          return (
            <Badge key={param} variant="outline" className="liquid-glass-pill tabular font-normal border-white/30 dark:border-white/10 shadow-xs">
              {meta.short} <span className="font-semibold">{value}</span>
              {meta.unit && <span className="text-muted-foreground">{meta.unit}</span>}
            </Badge>
          );
        })}
      </div>
    );
  };

  if (patientsError && patients.length === 0) {
    return (
      <ErrorState
        title={t("error.server_connection", lang)}
        description={patientsError}
        onRetry={() => void reloadPatients()}
        retryLabel={t("error.retry", lang)}
        extra={
          <Button variant="outline" className="liquid-glass-pill" onClick={() => launchDemo("doctor")}>
            <FlaskConical />
            {t("demo.enter_demo", lang)}
          </Button>
        }
      />
    );
  }

  return (
    <div className="space-y-6">
      <PageHeader
        title={pick(lang, { uz: "Bemorlar ish ro'yxati", ru: "Рабочий список пациентов", en: "Patient worklist" })}
        description={pick(lang, {
          uz: "Xavf darajasi bo'yicha saralangan. Ma'lumot kelmayotgan bemorlar alohida ko'rsatiladi.",
          ru: "Отсортировано по уровню риска. Пациенты без данных выделены отдельно.",
          en: "Sorted by risk. Patients without data are flagged separately.",
        })}
        actions={
          <div className="flex items-center gap-2">
            <Button
              size="sm"
              className="liquid-glass-pill bg-primary text-primary-foreground hover:bg-primary/90 shadow-sm"
              onClick={() => setShowAddModal(true)}
            >
              <UserPlus className="size-4" />
              {pick(lang, { uz: "Bemor qo'shish", ru: "Добавить пациента", en: "Add patient" })}
            </Button>
            <Button variant="outline" size="sm" className="liquid-glass-pill hover:bg-white/70 dark:hover:bg-white/10" onClick={() => void reloadPatients()}>
              <RefreshCw className="size-4" />
              {pick(lang, { uz: "Yangilash", ru: "Обновить", en: "Refresh" })}
            </Button>
          </div>
        }
      />

      {/* Triage counters double as quick filters */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-6">
        {KPI.map((k) => (
          <button
            key={k.key}
            type="button"
            onClick={() => onKpi(k)}
            aria-pressed={kpiActive(k)}
            className={cn(
              "liquid-glass-card relative flex flex-col items-start gap-1.5 p-4 text-left transition-all duration-200 cursor-pointer hover:scale-[1.02]",
              kpiGlow(k, kpiActive(k)),
              k.key === "red" && kpiActive(k) && "liquid-glass-danger",
            )}
          >
            <span className="text-muted-foreground flex items-center gap-1.5 text-xs font-medium">
              {k.level && <LevelDot level={k.level} className={k.level === "red" ? "liquid-glow-rose" : k.level === "amber" ? "liquid-glow-amber" : k.level === "green" ? "liquid-glow-emerald" : "liquid-glow-nodata"} />}
              {k.task && <ClipboardList className="text-attention size-3.5" />}
              {t(k.label, lang)}
            </span>
            <span className={cn("tabular font-display text-2xl font-bold tracking-tight", k.tone)}>
              {patientsLoaded ? counts[k.key] : <Skeleton className="h-7 w-10" />}
            </span>
          </button>
        ))}
      </div>

      {/* Filters */}
      <div className="liquid-glass-card p-3 sm:p-4">
        <div className="flex flex-col gap-3 lg:flex-row lg:items-center">
          <div className="relative flex-1">
            <Search className="text-muted-foreground pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2" />
            <Input
              value={query}
              onChange={(e) => update({ q: e.target.value })}
              placeholder={t("patients.search_placeholder", lang)}
              className="liquid-glass-input pl-9 text-sm"
            />
            {query && (
              <button
                type="button"
                onClick={() => update({ q: null })}
                className="text-muted-foreground hover:text-foreground absolute top-1/2 right-2 -translate-y-1/2 rounded-md p-1 cursor-pointer transition-colors"
                aria-label={t("nav.search_clear", lang)}
              >
                <X className="size-3.5" />
              </button>
            )}
          </div>
          <div className="flex flex-wrap gap-2">
            <Select value={district} onValueChange={(v) => update({ district: v })}>
              <SelectTrigger className="liquid-glass-input min-w-40 text-sm">
                <SelectValue />
              </SelectTrigger>
              <SelectContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl">
                <SelectItem value="all">{t("patients.all_districts", lang)}</SelectItem>
                {districts.map((d) => (
                  <SelectItem key={d} value={d}>
                    {d}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            <Select value={status} onValueChange={(v) => update({ status: v })}>
              <SelectTrigger className="liquid-glass-input min-w-44 text-sm">
                <SelectValue />
              </SelectTrigger>
              <SelectContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl">
                <SelectItem value="all">{t("patients.all_statuses", lang)}</SelectItem>
                {(["red", "no_data", "amber", "green"] as const).map((lvl) => (
                  <SelectItem key={lvl} value={lvl}>
                    {t(`state.${lvl}`, lang)}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            <Select value={sortBy} onValueChange={(v) => update({ sort: v === "priority" ? null : v })}>
              <SelectTrigger className="liquid-glass-input min-w-44 text-sm">
                <SelectValue />
              </SelectTrigger>
              <SelectContent className="liquid-glass border-white/30 dark:border-white/15 backdrop-blur-2xl">
                {(["priority", "name", "age", "score", "due"] as const).map((f) => (
                  <SelectItem key={f} value={f}>
                    {t(`sort.${f}`, lang)}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            <Button
              variant="outline"
              size="icon"
              className="liquid-glass-pill hover:bg-white/70 dark:hover:bg-white/10"
              onClick={() => update({ dir: sortAsc ? "desc" : null })}
              title={sortAsc ? t("patients.order_asc", lang) : t("patients.order_desc", lang)}
              aria-label={sortAsc ? t("patients.order_asc", lang) : t("patients.order_desc", lang)}
            >
              <ArrowDownUp className={cn(!sortAsc && "rotate-180")} />
            </Button>
            {isFiltering && (
              <Button variant="ghost" className="liquid-glass-pill hover:bg-white/70 dark:hover:bg-white/10" onClick={resetFilters}>
                <RotateCcw />
                {t("patients.reset_filters", lang)} ({filtered.length})
              </Button>
            )}
          </div>
        </div>
      </div>

      {!patientsLoaded ? (
        <div className="space-y-2">
          {Array.from({ length: 5 }).map((_, i) => (
            <Skeleton key={i} className="h-16 w-full rounded-2xl" />
          ))}
        </div>
      ) : filtered.length === 0 ? (
        <EmptyState
          icon={Users}
          title={patients.length === 0 ? t("error.no_patients", lang) : t("patients.no_matches", lang)}
          description={
            patients.length === 0
              ? pick(lang, {
                  uz: "Hozircha tizimda bemorlar ro'yxatga olinmagan. Yangi bemor qo'shish tugmasi orqali karta yaratishingiz mumkin.",
                  ru: "В системе пока нет пациентов. Вы можете создать карточку через кнопку добавления.",
                  en: "No patients registered yet. You can create a card using the add patient button.",
                })
              : undefined
          }
          action={
            patients.length === 0 ? (
              <Button className="liquid-glass-pill bg-primary text-primary-foreground hover:bg-primary/90" onClick={() => setShowAddModal(true)}>
                <UserPlus className="size-4" />
                {pick(lang, { uz: "Yangi bemor kartasini yaratish", ru: "Создать карту пациента", en: "Create patient card" })}
              </Button>
            ) : isFiltering ? (
              <Button variant="outline" className="liquid-glass-pill" onClick={resetFilters}>
                <RotateCcw />
                {t("patients.clear_filters", lang)}
              </Button>
            ) : undefined
          }
        />
      ) : (
        <>
          {/* Desktop table */}
          <div className="liquid-glass-card hidden overflow-hidden py-0 md:block">
            <Table>
              <TableHeader>
                <TableRow className="border-b border-white/20 bg-white/30 hover:bg-white/30 dark:border-white/10 dark:bg-white/5 dark:hover:bg-white/5 backdrop-blur-md">
                  <TableHead className="pl-5">{pick(lang, { uz: "Bemor", ru: "Пациент", en: "Patient" })}</TableHead>
                  <TableHead>{t("patients.th_status", lang)}</TableHead>
                  <TableHead>{pick(lang, { uz: "Og'ishlar", ru: "Отклонения", en: "Deviations" })}</TableHead>
                  <TableHead>{pick(lang, { uz: "Trend", ru: "Тренд", en: "Trend" })}</TableHead>
                  <TableHead>{pick(lang, { uz: "Oxirgi o'lchov", ru: "Последнее измерение", en: "Last reading" })}</TableHead>
                  <TableHead>{pick(lang, { uz: "Vazifa", ru: "Задача", en: "Task" })}</TableHead>
                  <TableHead className="w-8" />
                </TableRow>
              </TableHeader>
              <TableBody>
                {filtered.map((p) => (
                  <TableRow
                    key={p.id}
                    className={cn(
                      "border-b border-white/15 dark:border-white/5 transition-colors cursor-pointer group",
                      p.level === "red"
                        ? "hover:bg-rose-500/10 dark:hover:bg-rose-500/15"
                        : p.level === "amber"
                          ? "hover:bg-amber-500/10 dark:hover:bg-amber-500/15"
                          : p.level === "green"
                            ? "hover:bg-emerald-500/10 dark:hover:bg-emerald-500/15"
                            : "hover:bg-white/50 dark:hover:bg-white/5",
                    )}
                    onClick={() => open(p.id)}
                    onKeyDown={(e) => e.key === "Enter" && open(p.id)}
                    tabIndex={0}
                    aria-label={t("patients.card_view", lang, { name: p.full_name })}
                  >
                    <TableCell className="pl-5">
                      <div className="flex items-center gap-3">
                        <LevelDot
                          level={p.level}
                          pulse={p.level === "red"}
                          className={cn(
                            p.level === "red"
                              ? "liquid-glow-rose"
                              : p.level === "amber"
                                ? "liquid-glow-amber"
                                : p.level === "green"
                                  ? "liquid-glow-emerald"
                                  : "liquid-glow-nodata",
                          )}
                        />
                        <div className="min-w-0">
                          <p className="truncate font-medium">{p.full_name}</p>
                          <p className="text-muted-foreground truncate text-xs">
                            {t("patients.age_years", lang, { age: p.age })} · {p.sex === "m" ? t("patients.sex_male", lang) : t("patients.sex_female", lang)} · {p.district}
                          </p>
                        </div>
                      </div>
                    </TableCell>
                    <TableCell>
                      <LevelBadge level={p.level} label={t(`state.${p.level}`, lang)} />
                    </TableCell>
                    <TableCell>{deviations(p)}</TableCell>
                    <TableCell>
                      <span className="flex items-center gap-1.5 text-xs" title={t(`trend.${p.trend.direction}`, lang)}>
                        <TrendIcon direction={p.trend.direction} />
                        <span className="text-muted-foreground hidden xl:inline">{t(`trend.${p.trend.direction}`, lang)}</span>
                      </span>
                    </TableCell>
                    <TableCell className={cn("text-xs", p.level === "no_data" ? "text-nodata-ink font-medium" : "text-muted-foreground")}>
                      {formatAgo(p.last_reading_at, lang, now)}
                    </TableCell>
                    <TableCell>{taskCell(p)}</TableCell>
                    <TableCell>
                      <ChevronRight className="text-muted-foreground size-4 transition-transform group-hover:translate-x-1" />
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </div>

          {/* Mobile cards */}
          <ul className="space-y-3 md:hidden">
            {filtered.map((p) => (
              <li key={p.id}>
                <button
                  type="button"
                  onClick={() => open(p.id)}
                  className={cn(
                    "liquid-glass-card flex w-full items-start gap-3 p-4 text-left transition-all duration-200 cursor-pointer hover:scale-[1.01]",
                    p.level === "red" && "liquid-glass-danger border-rose-500/50 liquid-glow-rose",
                    p.level === "amber" && "border-amber-500/40 liquid-glow-amber",
                    p.level === "green" && "border-emerald-500/30",
                  )}
                >
                  <LevelDot
                    level={p.level}
                    pulse={p.level === "red"}
                    className={cn(
                      "mt-1.5",
                      p.level === "red" ? "liquid-glow-rose" : p.level === "amber" ? "liquid-glow-amber" : p.level === "green" ? "liquid-glow-emerald" : "liquid-glow-nodata",
                    )}
                  />
                  <div className="min-w-0 flex-1 space-y-2">
                    <div>
                      <p className="font-medium">{p.full_name}</p>
                      <p className="text-muted-foreground text-xs">
                        {t("patients.age_years", lang, { age: p.age })} · {p.district} · {formatAgo(p.last_reading_at, lang, now)}
                      </p>
                    </div>
                    <div className="flex flex-wrap gap-1.5">
                      <LevelBadge level={p.level} label={t(`state.${p.level}`, lang)} />
                      {hasOpenTask(p) && taskCell(p)}
                    </div>
                  </div>
                  <ChevronRight className="text-muted-foreground mt-1 size-4" />
                </button>
              </li>
            ))}
          </ul>
        </>
      )}

      {/* New Patient Dialog */}
      <Dialog open={showAddModal} onOpenChange={setShowAddModal}>
        <DialogContent className="liquid-glass-card max-w-lg p-6">
          <DialogHeader>
            <DialogTitle className="text-xl font-bold font-display">
              {pick(lang, { uz: "Yangi bemor kartasini yaratish", ru: "Создание карты нового пациента", en: "Create new patient case" })}
            </DialogTitle>
            <DialogDescription className="text-xs text-muted-foreground">
              {pick(lang, {
                uz: "Klinik stansiyada masofaviy monitoring uchun yangi bemor profilini ro'yxatdan o'tkazing.",
                ru: "Зарегистрируйте профиль нового пациента для удаленного мониторинга.",
                en: "Register a new patient profile for remote monitoring.",
              })}
            </DialogDescription>
          </DialogHeader>

          <form onSubmit={handleCreatePatient} className="space-y-4 pt-2">
            {createError && (
              <div className="p-3 text-xs rounded-xl bg-destructive/10 text-destructive border border-destructive/20 font-medium">
                {createError}
              </div>
            )}

            <div className="space-y-1.5">
              <Label className="text-xs font-semibold">{pick(lang, { uz: "F.I.Sh (To'liq ism-familiya) *", ru: "Ф.И.О. *", en: "Full Name *" })}</Label>
              <Input
                required
                value={formData.full_name}
                onChange={(e) => setFormData((f) => ({ ...f, full_name: e.target.value }))}
                placeholder={pick(lang, { uz: "Masalan: Rustam Karimov", ru: "Например: Рустам Каримов", en: "E.g. Rustam Karimov" })}
                className="liquid-glass-input"
              />
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">{pick(lang, { uz: "Tug'ilgan sana", ru: "Дата рождения", en: "Birth date" })}</Label>
                <Input
                  type="date"
                  value={formData.birth_date}
                  onChange={(e) => setFormData((f) => ({ ...f, birth_date: e.target.value }))}
                  className="liquid-glass-input"
                />
              </div>
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">{pick(lang, { uz: "Jinsi", ru: "Пол", en: "Sex" })}</Label>
                <Select
                  value={formData.sex}
                  onValueChange={(val: "m" | "f") => setFormData((f) => ({ ...f, sex: val }))}
                >
                  <SelectTrigger className="liquid-glass-input">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent className="liquid-glass-card">
                    <SelectItem value="m">{pick(lang, { uz: "Erkak", ru: "Мужской", en: "Male" })}</SelectItem>
                    <SelectItem value="f">{pick(lang, { uz: "Ayol", ru: "Женский", en: "Female" })}</SelectItem>
                  </SelectContent>
                </Select>
              </div>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">{pick(lang, { uz: "Telefon raqami", ru: "Номер телефона", en: "Phone number" })}</Label>
                <Input
                  value={formData.phone}
                  onChange={(e) => setFormData((f) => ({ ...f, phone: e.target.value }))}
                  placeholder="+998 90 123 45 67"
                  className="liquid-glass-input"
                />
              </div>
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">{pick(lang, { uz: "Tuman", ru: "Район", en: "District" })}</Label>
                <Select
                  value={formData.district}
                  onValueChange={(val) => setFormData((f) => ({ ...f, district: val }))}
                >
                  <SelectTrigger className="liquid-glass-input">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent className="liquid-glass-card">
                    <SelectItem value="Urganch">Urganch</SelectItem>
                    <SelectItem value="Xiva">Xiva</SelectItem>
                    <SelectItem value="Xonqa">Xonqa</SelectItem>
                    <SelectItem value="Yunusobod">Yunusobod</SelectItem>
                    <SelectItem value="Chilonzor">Chilonzor</SelectItem>
                  </SelectContent>
                </Select>
              </div>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">{pick(lang, { uz: "Mahalla (Territoriya)", ru: "Махалля", en: "Mahalla" })}</Label>
                <Select
                  value={formData.mahalla}
                  onValueChange={(val) => setFormData((f) => ({ ...f, mahalla: val }))}
                >
                  <SelectTrigger className="liquid-glass-input">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent className="liquid-glass-card">
                    <SelectItem value="Navbahor">Navbahor</SelectItem>
                    <SelectItem value="Gulshan">Gulshan</SelectItem>
                    <SelectItem value="Bog'ishamol">Bog'ishamol</SelectItem>
                    <SelectItem value="Yunusobod">Yunusobod</SelectItem>
                  </SelectContent>
                </Select>
              </div>
              <div className="space-y-1.5">
                <Label className="text-xs font-semibold">{pick(lang, { uz: "Klinik tashxis", ru: "Диагноз", en: "Diagnosis" })}</Label>
                <Input
                  value={formData.diagnosis}
                  onChange={(e) => setFormData((f) => ({ ...f, diagnosis: e.target.value }))}
                  placeholder={pick(lang, { uz: "Masalan: Gipertoniya II", ru: "Например: Гипертония II", en: "E.g. Hypertension II" })}
                  className="liquid-glass-input"
                />
              </div>
            </div>

            <DialogFooter className="pt-3 gap-2">
              <Button type="button" variant="outline" className="liquid-glass-pill" onClick={() => setShowAddModal(false)}>
                {pick(lang, { uz: "Bekor qilish", ru: "Отмена", en: "Cancel" })}
              </Button>
              <Button type="submit" disabled={creating} className="liquid-glass-pill bg-primary text-primary-foreground hover:bg-primary/90">
                {creating ? <Loader2 className="size-4 animate-spin" /> : <UserPlus className="size-4" />}
                {pick(lang, { uz: "Kartani yaratish", ru: "Создать карту", en: "Create card" })}
              </Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>
    </div>
  );
}
