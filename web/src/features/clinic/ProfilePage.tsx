import { useMemo, useState } from "react";
import { toast } from "sonner";
import { LogOut, Pencil, Radio, Save, X } from "lucide-react";
import { LEVEL_DOT } from "@/lib/levels";
import { PageHeader } from "@/components/app/states";
import { Avatar, AvatarFallback } from "@/components/ui/avatar";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { pick } from "@/i18n";
import { t } from "@/i18n/clinic";
import { initials } from "@/lib/format";
import { usePrefs } from "@/lib/prefs";
import type { AlertLevel } from "@/lib/types";
import { cn } from "@/lib/utils";
import { useClinicData, useClinicSession } from "./session";

interface ProfileForm {
  fullName: string;
  specialty: string;
  organization: string;
  department: string;
  phone: string;
  workHours: string;
}

// Local, per-browser contact card. The server account is the source of truth for name and role.
const STORAGE_KEY = "wmax_doctor_profile_data";

function loadProfile(fullName: string): ProfileForm {
  const defaults: ProfileForm = { fullName, specialty: "", organization: "", department: "", phone: "", workHours: "" };
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    return raw ? { ...defaults, ...JSON.parse(raw), fullName: JSON.parse(raw).fullName || fullName } : defaults;
  } catch {
    return defaults;
  }
}

export function ProfilePage() {
  const { lang } = usePrefs();
  const { user, isDemo, logout } = useClinicSession();
  const { patients, realtime } = useClinicData();
  const [form, setForm] = useState<ProfileForm>(() => loadProfile(user?.full_name ?? ""));
  const [draft, setDraft] = useState<ProfileForm | null>(null);

  const levels = useMemo(() => {
    const c: Record<AlertLevel, number> = { red: 0, amber: 0, green: 0, no_data: 0 };
    for (const p of patients) c[p.level] += 1;
    return c;
  }, [patients]);

  const fields: { key: keyof ProfileForm; label: string }[] = [
    { key: "fullName", label: pick(lang, { uz: "F.I.Sh", ru: "ФИО", en: "Full name" }) },
    { key: "specialty", label: pick(lang, { uz: "Mutaxassislik", ru: "Специальность", en: "Specialty" }) },
    { key: "organization", label: pick(lang, { uz: "Tibbiy muassasa", ru: "Медучреждение", en: "Facility" }) },
    { key: "department", label: pick(lang, { uz: "Bo'lim", ru: "Отделение", en: "Department" }) },
    { key: "phone", label: pick(lang, { uz: "Telefon", ru: "Телефон", en: "Phone" }) },
    { key: "workHours", label: pick(lang, { uz: "Ish tartibi", ru: "График работы", en: "Working hours" }) },
  ];

  const save = () => {
    if (!draft) return;
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(draft));
    } catch {
      // storage may be unavailable (private mode); keep the in-memory copy
    }
    setForm(draft);
    setDraft(null);
    toast.success(pick(lang, { uz: "Saqlandi", ru: "Сохранено", en: "Saved" }));
  };

  const roleLabel = user?.role === "nurse" ? t("role.nurse", lang) : user?.role === "doctor" ? t("role.doctor", lang) : (user?.role ?? "—");
  const realtimeLabel =
    realtime === "live"
      ? pick(lang, { uz: "Jonli ulanish", ru: "Живое соединение", en: "Live connection" })
      : realtime === "demo"
        ? t("demo.badge", lang)
        : pick(lang, { uz: "Har daqiqada yangilanadi", ru: "Обновление раз в минуту", en: "Refreshing every minute" });

  return (
    <div className="space-y-6">
      <PageHeader title={pick(lang, { uz: "Profil", ru: "Профиль", en: "Profile" })} />

      <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_320px]">
        <Card className="liquid-glass-card rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl overflow-hidden">
          <CardHeader className="flex flex-row items-center gap-4">
            <div className="relative">
              <Avatar className="size-16 ring-2 ring-primary/40 shadow-lg">
                <AvatarFallback className="bg-primary text-primary-foreground text-xl font-bold font-display">{initials(form.fullName || "W")}</AvatarFallback>
              </Avatar>
            </div>
            <div className="min-w-0 flex-1">
              <CardTitle className="truncate text-xl font-bold font-display">{form.fullName || "—"}</CardTitle>
              <CardDescription className="flex flex-wrap items-center gap-2 mt-1">
                <Badge variant="secondary" className="liquid-glass-pill border-white/50 dark:border-white/10 font-semibold">{roleLabel}</Badge>
                {isDemo && <Badge variant="attention">{t("demo.badge", lang)}</Badge>}
              </CardDescription>
            </div>
            {!draft ? (
              <Button variant="outline" size="sm" className="liquid-glass-pill border-white/60 dark:border-white/15 rounded-xl hover:bg-white/80 dark:hover:bg-slate-800/80 cursor-pointer" onClick={() => setDraft(form)}>
                <Pencil className="size-3.5" />
                {pick(lang, { uz: "Tahrirlash", ru: "Изменить", en: "Edit" })}
              </Button>
            ) : (
              <div className="flex gap-2">
                <Button variant="ghost" size="icon-sm" className="liquid-glass-pill rounded-full border-white/50 dark:border-white/10 cursor-pointer" onClick={() => setDraft(null)} aria-label={t("confirm_modal.cancel", lang)}>
                  <X />
                </Button>
                <Button size="sm" className="rounded-xl shadow-md bg-primary text-primary-foreground hover:bg-primary/90 font-semibold cursor-pointer" onClick={save}>
                  <Save />
                  {pick(lang, { uz: "Saqlash", ru: "Сохранить", en: "Save" })}
                </Button>
              </div>
            )}
          </CardHeader>
          <CardContent className="space-y-5">
            <div className="grid gap-3.5 sm:grid-cols-2">
              {fields.map((f) => (
                <div key={f.key} className="liquid-glass rounded-2xl p-3.5 border border-white/50 dark:border-white/10 space-y-1.5 backdrop-blur-md shadow-2xs transition-all hover:border-white/70">
                  <Label htmlFor={`prof-${f.key}`} className="text-muted-foreground text-[11px] font-semibold uppercase tracking-wider">
                    {f.label}
                  </Label>
                  {draft ? (
                    <Input id={`prof-${f.key}`} className="liquid-glass-input rounded-xl text-sm font-medium" value={draft[f.key]} onChange={(e) => setDraft({ ...draft, [f.key]: e.target.value })} />
                  ) : (
                    <p id={`prof-${f.key}`} className={cn("text-sm font-semibold truncate", !form[f.key] && "text-muted-foreground/80 font-normal italic")}>
                      {form[f.key] || pick(lang, { uz: "Kiritilmagan", ru: "Не указано", en: "Not set" })}
                    </p>
                  )}
                </div>
              ))}
            </div>
            <p className="text-muted-foreground text-xs leading-relaxed">
              {pick(lang, {
                uz: "Bu ma'lumotlar faqat shu brauzerda saqlanadi. Ism va rol serverdagi hisobingizdan olinadi.",
                ru: "Эти данные хранятся только в этом браузере. Имя и роль берутся из учётной записи на сервере.",
                en: "These details are stored in this browser only. Name and role come from your server account.",
              })}
            </p>
          </CardContent>
        </Card>

        <div className="space-y-6">
          <Card className="liquid-glass-card rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl overflow-hidden">
            <CardHeader className="pb-3">
              <CardTitle className="text-base font-bold">{pick(lang, { uz: "Kuzatuvdagi bemorlar", ru: "Пациенты под наблюдением", en: "Monitored patients" })}</CardTitle>
              <CardDescription className="font-display tabular text-foreground text-3xl font-extrabold tracking-tight mt-1">{patients.length}</CardDescription>
            </CardHeader>
            <CardContent className="space-y-2">
              {(
                [
                  ["red", t("triage.red_title", lang)],
                  ["amber", t("triage.amber_title", lang)],
                  ["green", t("triage.green_title", lang)],
                  ["no_data", t("triage.nodata_title", lang)],
                ] as const
              ).map(([level, label]) => (
                <div key={level} className="liquid-glass rounded-xl px-3.5 py-2 border border-white/40 dark:border-white/10 flex items-center justify-between text-sm shadow-2xs hover:border-white/70 transition-all">
                  <span className="flex items-center gap-2 font-medium">
                    <span className={cn("size-2.5 rounded-full ring-2 ring-white/50 dark:ring-white/20 shadow-xs", LEVEL_DOT[level])} />
                    {label}
                  </span>
                  <span className="tabular font-bold">{levels[level]}</span>
                </div>
              ))}
            </CardContent>
          </Card>

          <Card className="liquid-glass-card rounded-3xl border border-white/70 dark:border-white/15 backdrop-blur-2xl shadow-xl p-5">
            <div className="space-y-4">
              <div className="liquid-glass-pill rounded-xl px-3.5 py-2.5 border border-white/50 dark:border-white/10 flex items-center gap-2.5 text-sm font-medium">
                <Radio className={cn("size-4", realtime === "live" ? "text-good animate-pulse" : "text-muted-foreground")} />
                <span>{realtimeLabel}</span>
              </div>
              <Button
                variant="outline"
                className="liquid-glass-pill border-rose-500/30 text-rose-600 dark:text-rose-300 hover:bg-rose-500/15 hover:border-rose-500/50 w-full rounded-xl gap-2 font-semibold transition-all shadow-xs cursor-pointer"
                onClick={logout}
              >
                <LogOut className="size-4" />
                {t("logout", lang)}
              </Button>
            </div>
          </Card>
        </div>
      </div>
    </div>
  );
}
