import React, { useState } from "react";
import { Activity, CheckCircle2, Loader2, Plus } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { pick, type Lang } from "@/i18n";
import { t } from "@/i18n/clinic";

interface Props {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onConfirm: (note: string) => Promise<void>;
  lang: Lang;
  /** Ask for visit vitals (patrol report) or only a free-text note. */
  withVitals?: boolean;
  title?: string;
}

export function ConfirmTaskDialog({ open, onOpenChange, onConfirm, lang, withVitals = true, title }: Props) {
  const [note, setNote] = useState("");
  const [bp, setBp] = useState("");
  const [hr, setHr] = useState("");
  const [spo2, setSpo2] = useState("");
  const [submitting, setSubmitting] = useState(false);

  const tags = [
    t("confirm_modal.tag_vitals_normal", lang),
    t("confirm_modal.tag_home_visited", lang),
    t("confirm_modal.tag_med_adjusted", lang),
    t("confirm_modal.tag_hospital_no", lang),
    t("confirm_modal.tag_monitoring_cont", lang),
  ];

  const reset = () => {
    setNote("");
    setBp("");
    setHr("");
    setSpo2("");
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    try {
      // Only measured values go into the record; empty fields are not invented.
      const vitals = [
        bp.trim() && `AQB: ${bp.trim()} mm sim. ust.`,
        hr.trim() && `HR: ${hr.trim()} bpm`,
        spo2.trim() && `SpO2: ${spo2.trim()}%`,
      ].filter(Boolean);
      const full = [vitals.join(", "), note.trim()].filter(Boolean).join(". ");
      await onConfirm(full);
      reset();
      onOpenChange(false);
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <Dialog open={open} onOpenChange={(v) => !submitting && onOpenChange(v)}>
      <DialogContent className="sm:max-w-xl liquid-glass-card border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-2xl rounded-3xl p-6 sm:p-8">
        <DialogHeader className="gap-2 sm:text-left">
          <div className="flex items-center gap-3">
            <div className="liquid-glass-pill p-2 rounded-2xl border border-primary/30 text-primary shadow-xs">
              <CheckCircle2 className="size-5 text-primary" />
            </div>
            <div>
              <DialogTitle className="text-lg font-bold">
                {title ?? t("confirm_modal.title", lang)}
              </DialogTitle>
              <DialogDescription className="text-xs text-muted-foreground mt-0.5">
                {pick(lang, {
                  uz: "Ko'rik natijasini kiriting. Faqat haqiqatda o'lchangan qiymatlarni yozing.",
                  ru: "Внесите итог осмотра. Указывайте только реально измеренные значения.",
                  en: "Record the visit outcome. Enter only values you actually measured.",
                })}
              </DialogDescription>
            </div>
          </div>
        </DialogHeader>
        <form onSubmit={submit} className="space-y-5 mt-2">
          {withVitals && (
            <div className="liquid-glass rounded-2xl p-4 border border-white/60 dark:border-white/10 space-y-3 backdrop-blur-xl shadow-xs">
              <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-muted-foreground">
                <Activity className="size-3.5 text-primary" />
                <span>{pick(lang, { uz: "Hayotiy ko'rsatkichlar", ru: "Жизненные показатели", en: "Vital signs" })}</span>
              </div>
              <div className="grid gap-3 sm:grid-cols-3">
                <div className="space-y-1.5">
                  <Label htmlFor="ct-bp" className="text-xs font-medium">{t("confirm_modal.bp_label", lang).replace(/:$/, "")}</Label>
                  <Input id="ct-bp" className="liquid-glass-input rounded-xl font-mono text-sm" placeholder="120/80" value={bp} onChange={(e) => setBp(e.target.value)} />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="ct-hr" className="text-xs font-medium">{t("confirm_modal.hr_label", lang).replace(/:$/, "")}</Label>
                  <Input id="ct-hr" className="liquid-glass-input rounded-xl font-mono text-sm" type="number" inputMode="numeric" placeholder="72" value={hr} onChange={(e) => setHr(e.target.value)} />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="ct-spo2" className="text-xs font-medium">{t("confirm_modal.spo2_label", lang).replace(/:$/, "")}</Label>
                  <Input id="ct-spo2" className="liquid-glass-input rounded-xl font-mono text-sm" type="number" inputMode="numeric" placeholder="97" value={spo2} onChange={(e) => setSpo2(e.target.value)} />
                </div>
              </div>
            </div>
          )}
          <div className="space-y-2">
            <span className="text-muted-foreground text-xs font-medium">{t("confirm_modal.quick_tags_label", lang)}</span>
            <div className="flex flex-wrap gap-1.5">
              {tags.map((tag) => (
                <button
                  key={tag}
                  type="button"
                  className="liquid-glass-pill hover:bg-white/90 dark:hover:bg-slate-800/90 text-slate-700 dark:text-slate-200 border border-white/60 dark:border-white/15 rounded-full px-3 py-1 text-xs font-medium transition-all shadow-xs cursor-pointer flex items-center gap-1 active:scale-95"
                  onClick={() => setNote((prev) => (prev ? `${prev}. ${tag}` : tag))}
                >
                  <Plus className="size-3 text-primary" />
                  {tag}
                </button>
              ))}
            </div>
          </div>
          <div className="space-y-1.5">
            <Label htmlFor="ct-note" className="text-xs font-medium">{t("confirm_modal.note_label", lang).replace(/:$/, "")}</Label>
            <Textarea
              id="ct-note"
              rows={4}
              required
              className="liquid-glass-input rounded-2xl p-3.5 text-sm resize-none focus:border-primary/80"
              placeholder={t("confirm_modal.placeholder", lang)}
              value={note}
              onChange={(e) => setNote(e.target.value)}
            />
          </div>
          <DialogFooter className="gap-2 sm:gap-2">
            <Button
              type="button"
              variant="outline"
              className="liquid-glass-pill border-white/60 dark:border-white/15 rounded-xl hover:bg-white/80 dark:hover:bg-slate-800/80 cursor-pointer"
              onClick={() => onOpenChange(false)}
              disabled={submitting}
            >
              {t("confirm_modal.cancel", lang)}
            </Button>
            <Button
              type="submit"
              className="rounded-xl shadow-md bg-primary text-primary-foreground hover:bg-primary/90 transition-all font-semibold cursor-pointer"
              disabled={submitting}
            >
              {submitting && <Loader2 className="animate-spin size-4" />}
              {t("confirm_modal.submit", lang)}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
