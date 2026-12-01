import { useMemo, useState } from "react";
import { AlertTriangle, CheckCircle2, Eye, Pill, RefreshCw, Stethoscope, Watch } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Checkbox } from "@/components/ui/checkbox";
import { Progress } from "@/components/ui/progress";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { pick, type Lang } from "@/i18n";
import { formatDateTime } from "@/lib/format";
import type { NurseChecklistItem, NurseHandoverSBAR } from "@/lib/types";
import { cn } from "@/lib/utils";

const PRIORITY_ORDER = { critical: 0, high: 1, medium: 2, low: 3 } as const;
const PRIORITY_VARIANT = { critical: "risk", high: "risk", medium: "attention", low: "good" } as const;
const CATEGORY_ICON = { vitals: Stethoscope, medication: Pill, device: Watch, observation: Eye } as const;

const URGENCY = {
  critical: { variant: "risk" as const, label: { uz: "Kritik shoshilinch", ru: "Критически срочно", en: "Critical" } },
  urgent: { variant: "attention" as const, label: { uz: "Shoshilinch", ru: "Срочно", en: "Urgent" } },
  routine: { variant: "good" as const, label: { uz: "Odatiy rejali", ru: "Планово", en: "Routine" } },
};

const PRIORITY_LABEL = {
  critical: { uz: "Shoshilinch", ru: "Срочно", en: "Critical" },
  high: { uz: "Yuqori", ru: "Высокий", en: "High" },
  medium: { uz: "O'rta", ru: "Средний", en: "Medium" },
  low: { uz: "Past", ru: "Низкий", en: "Low" },
};

export function NurseHandoverPanel({
  handover,
  onRefresh,
  refreshing,
  lang,
}: {
  handover: NurseHandoverSBAR;
  onRefresh: () => void;
  refreshing: boolean;
  lang: Lang;
}) {
  // Checklist ticks are a local shift aid; the backend has no endpoint to persist them.
  const [checklist, setChecklist] = useState<NurseChecklistItem[]>(handover.shift_checklist);
  const sorted = useMemo(() => [...checklist].sort((a, b) => PRIORITY_ORDER[a.priority] - PRIORITY_ORDER[b.priority]), [checklist]);
  const done = checklist.filter((c) => c.completed).length;
  const pct = checklist.length ? Math.round((done / checklist.length) * 100) : 0;
  const urgency = URGENCY[handover.clinical_urgency];

  const sbar = [
    { letter: "S", title: pick(lang, { uz: "Vaziyat", ru: "Ситуация", en: "Situation" }), text: handover.situation },
    { letter: "B", title: pick(lang, { uz: "Anamnez", ru: "Анамнез", en: "Background" }), text: handover.background },
    { letter: "A", title: pick(lang, { uz: "Baholash", ru: "Оценка", en: "Assessment" }), text: handover.assessment },
    { letter: "R", title: pick(lang, { uz: "Tavsiya", ru: "Рекомендация", en: "Recommendation" }), text: handover.recommendation },
  ];

  return (
    <div className="space-y-4">
      <Card className="liquid-glass-card rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl p-5 gap-4">
        <CardHeader className="p-0 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex flex-wrap items-center gap-2">
              <Badge variant={urgency.variant} className="liquid-glass-pill font-semibold">{pick(lang, urgency.label)}</Badge>
              {handover.vital_flags.map((flag) => (
                <Badge key={flag} variant="outline" className="liquid-glass-pill border-attention/40 gap-1.5 font-medium">
                  <AlertTriangle className="text-attention size-3.5" />
                  {flag}
                </Badge>
              ))}
            </div>
            <Button variant="outline" size="sm" className="liquid-glass-pill border-white/60 dark:border-white/15 rounded-xl hover:bg-white/80 dark:hover:bg-slate-800/80 cursor-pointer" onClick={onRefresh} disabled={refreshing}>
              <RefreshCw className={cn("size-3.5", refreshing && "animate-spin")} />
              {pick(lang, { uz: "Yangilash", ru: "Обновить", en: "Refresh" })}
            </Button>
          </div>
          <div className="liquid-glass rounded-2xl p-3 border border-white/40 dark:border-white/10 backdrop-blur-md flex items-center gap-3">
            <span className="text-muted-foreground text-xs whitespace-nowrap">
              {pick(lang, { uz: "Smena vazifalari", ru: "Задачи смены", en: "Shift tasks" })}: <strong className="text-foreground">{done}/{checklist.length}</strong>
            </span>
            <Progress value={pct} className="h-2 flex-1" indicatorClassName={pct === 100 ? "bg-good" : undefined} />
            <span className="tabular text-xs font-bold text-foreground">{pct}%</span>
          </div>
        </CardHeader>
      </Card>

      <Tabs defaultValue="sbar" className="space-y-3">
        <TabsList className="liquid-glass p-1.5 rounded-2xl border border-white/60 dark:border-white/10 backdrop-blur-2xl shadow-md h-auto gap-1">
          <TabsTrigger value="sbar" className="rounded-xl px-4 py-2 text-sm font-semibold data-[state=active]:liquid-glass-pill data-[state=active]:border-white/60 dark:data-[state=active]:border-white/20 data-[state=active]:shadow-xs transition-all cursor-pointer">
            SBAR
          </TabsTrigger>
          <TabsTrigger value="checklist" className="rounded-xl px-4 py-2 text-sm font-semibold data-[state=active]:liquid-glass-pill data-[state=active]:border-white/60 dark:data-[state=active]:border-white/20 data-[state=active]:shadow-xs transition-all cursor-pointer">
            {pick(lang, { uz: "Vazifalar", ru: "Задачи", en: "Checklist" })} ({done}/{checklist.length})
          </TabsTrigger>
        </TabsList>
        <TabsContent value="sbar" className="space-y-3">
          <div className="grid gap-3.5 md:grid-cols-2">
            {sbar.map((block) => (
              <Card key={block.letter} className="liquid-glass-card rounded-2xl border border-white/60 dark:border-white/12 backdrop-blur-xl shadow-md hover:shadow-lg transition-all p-4 gap-2">
                <CardHeader className="p-0 pb-2">
                  <CardTitle className="flex items-center gap-2.5 text-sm font-bold">
                    <span className="bg-primary text-primary-foreground flex size-6.5 items-center justify-center rounded-xl text-xs font-extrabold font-display shadow-xs ring-1 ring-white/40">{block.letter}</span>
                    <span>{block.title}</span>
                  </CardTitle>
                </CardHeader>
                <CardContent className="p-0 text-sm leading-relaxed text-foreground/90">{block.text}</CardContent>
              </Card>
            ))}
          </div>
          <div className="text-muted-foreground flex flex-wrap items-center gap-2 text-xs pt-1">
            {handover.evidence_citations.map((c) => (
              <Badge key={c} variant="secondary" className="liquid-glass-pill border-white/40 dark:border-white/10 font-normal">
                {c}
              </Badge>
            ))}
            <span className="ml-auto">
              {pick(lang, { uz: "Model ishonchi", ru: "Уверенность модели", en: "Model confidence" })}:{" "}
              <strong className="text-foreground">{handover.confidence_score == null ? "—" : `${Math.round(handover.confidence_score * 100)}%`}</strong>
              {handover.generated_at && <> · {formatDateTime(handover.generated_at, lang)}</>}
            </span>
          </div>
          <p className="text-muted-foreground text-xs">
            {pick(lang, {
              uz: "AI yordamchi matni — klinik qaror uchun shifokor tekshiruvi talab etiladi.",
              ru: "Текст AI-помощника — для клинического решения требуется проверка врача.",
              en: "AI assistant draft — clinician review is required before any clinical decision.",
            })}
          </p>
        </TabsContent>
        <TabsContent value="checklist" className="space-y-2.5">
          {sorted.map((item) => {
            const Icon = CATEGORY_ICON[item.category] ?? Eye;
            return (
              <label
                key={item.id}
                className={cn(
                  "liquid-glass flex cursor-pointer items-center gap-3.5 rounded-2xl border border-white/50 dark:border-white/10 p-3.5 backdrop-blur-md shadow-2xs hover:border-white/80 transition-all",
                  item.completed && "bg-good-soft/30 dark:bg-good-soft/20 border-good/40",
                )}
              >
                <Checkbox
                  checked={item.completed}
                  onCheckedChange={() => setChecklist((prev) => prev.map((c) => (c.id === item.id ? { ...c, completed: !c.completed } : c)))}
                />
                <Icon className="text-muted-foreground size-4 shrink-0" />
                <span className={cn("flex-1 text-sm font-medium", item.completed && "text-muted-foreground line-through font-normal")}>{item.task}</span>
                <Badge variant={PRIORITY_VARIANT[item.priority]} className="liquid-glass-pill font-semibold">{pick(lang, PRIORITY_LABEL[item.priority])}</Badge>
              </label>
            );
          })}
          {checklist.length > 0 && done === checklist.length && (
            <div className="liquid-glass-card border-good/40 text-good-ink p-3.5 rounded-2xl flex items-center justify-center gap-2 text-sm font-semibold shadow-md">
              <CheckCircle2 className="size-4" />
              {pick(lang, { uz: "Barcha vazifalar bajarildi", ru: "Все задачи выполнены", en: "All tasks complete" })}
            </div>
          )}
        </TabsContent>
      </Tabs>
    </div>
  );
}
