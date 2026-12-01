import { useCallback, useEffect, useMemo, useState } from "react";
import { toast } from "sonner";
import {
  Activity,
  Battery,
  BatteryCharging,
  BatteryWarning,
  KeyRound,
  Link2,
  Loader2,
  Plus,
  Radio,
  RefreshCw,
  RotateCcw,
  Search,
  User,
  Watch,
  Wifi,
  WifiOff,
} from "lucide-react";
import { EmptyState, ErrorState, PageHeader } from "@/components/app/states";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Skeleton } from "@/components/ui/skeleton";
import { Textarea } from "@/components/ui/textarea";
import { useNow } from "@/hooks/use-now";
import { pick, type Lang } from "@/i18n";
import { t } from "@/i18n/clinic";
import { assignDevice, createDeviceEnrollment, fetchDevices, registerDevice, returnDevice } from "@/lib/clinic-api";
import { formatAgo, formatCountdown, formatUzs, msUntil } from "@/lib/format";
import { usePrefs } from "@/lib/prefs";
import type { DeviceEnrollResponse, DeviceItem, DeviceTier } from "@/lib/types";
import { cn } from "@/lib/utils";
import { useClinicData, useClinicSession } from "./session";

const TIERS: { value: DeviceTier; label: string }[] = [
  { value: "tier1_wearos", label: "Tier 1 · Wear OS (Galaxy Watch 5+)" },
  { value: "tier2_wearos_budget", label: "Tier 2 · Wear OS budget" },
  { value: "tier3_ble_band", label: "Tier 3 · BLE band / Sensor" },
];

function statusMeta(
  status: string,
  lang: Lang,
): { label: string; glassClass: string; dotClass: string } {
  switch (status) {
    case "in_stock":
      return {
        label: pick(lang, { uz: "Omborda", ru: "На складе", en: "In stock" }),
        glassClass:
          "border-sky-500/30 bg-sky-500/10 text-sky-800 dark:text-sky-300 liquid-glow-sky",
        dotClass: "bg-sky-500",
      };
    case "assigned":
    case "active":
      return {
        label: pick(lang, { uz: "Bemorda", ru: "У пациента", en: "With patient" }),
        glassClass:
          "border-emerald-500/35 bg-emerald-500/10 text-emerald-800 dark:text-emerald-300 liquid-glow-emerald",
        dotClass: "bg-emerald-500 animate-pulse",
      };
    case "maintenance":
      return {
        label: pick(lang, { uz: "Ko'rikda", ru: "На обслуживании", en: "Maintenance" }),
        glassClass:
          "border-amber-500/35 bg-amber-500/10 text-amber-800 dark:text-amber-300 liquid-glow-amber",
        dotClass: "bg-amber-500",
      };
    case "retired":
      return {
        label: pick(lang, { uz: "Yaroqsiz", ru: "Списано", en: "Retired" }),
        glassClass:
          "border-rose-500/35 bg-rose-500/10 text-rose-800 dark:text-rose-300 liquid-glow-rose",
        dotClass: "bg-rose-500",
      };
    case "lost":
      return {
        label: pick(lang, { uz: "Yo'qolgan", ru: "Утеряно", en: "Lost" }),
        glassClass: "border-slate-500/30 bg-slate-500/10 text-muted-foreground",
        dotClass: "bg-slate-400",
      };
    default:
      return {
        label: status,
        glassClass: "border-white/30 bg-black/5 dark:bg-white/5 text-muted-foreground",
        dotClass: "bg-muted-foreground",
      };
  }
}

function getSyncMeta(lastSyncAt: string | null, lang: Lang, now: number) {
  if (!lastSyncAt) {
    return {
      label: pick(lang, { uz: "Bog'lanmagan", ru: "Не подключен", en: "Not connected" }),
      glassClass: "border-white/30 bg-black/5 text-muted-foreground dark:border-white/10 dark:bg-white/5",
      dotClass: "bg-muted-foreground",
      icon: WifiOff,
      ago: "—",
      isRealtime: false,
    };
  }
  const diffSec = Math.max(0, (now - new Date(lastSyncAt).getTime()) / 1000);
  const diffMin = diffSec / 60;
  const ago = formatAgo(lastSyncAt, lang, now);

  if (diffMin <= 5) {
    return {
      label: pick(lang, { uz: "Realtime", ru: "Реал-тайм", en: "Realtime" }),
      glassClass: "border-emerald-500/35 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300 liquid-glow-emerald",
      dotClass: "bg-emerald-500 animate-ping",
      icon: Wifi,
      ago,
      isRealtime: true,
    };
  }
  if (diffMin <= 60) {
    return {
      label: pick(lang, { uz: "Sinxronlashgan", ru: "Синхронизирован", en: "Syncing" }),
      glassClass: "border-sky-500/35 bg-sky-500/10 text-sky-700 dark:text-sky-300 liquid-glow-sky",
      dotClass: "bg-sky-500",
      icon: Wifi,
      ago,
      isRealtime: false,
    };
  }
  return {
    label: pick(lang, { uz: "Offline", ru: "Офлайн", en: "Offline" }),
    glassClass: "border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-300",
    dotClass: "bg-amber-500",
    icon: WifiOff,
    ago,
    isRealtime: false,
  };
}

function getConnectionMeta(tier: DeviceTier | null, modelName: string) {
  const isBand = tier === "tier3_ble_band" || modelName.toLowerCase().includes("band");
  if (tier === "tier1_wearos") {
    return {
      protocol: "Wear OS · Health Connect",
      sub: "Samsung Health / WMAX Layer",
      glassClass: "border-indigo-500/30 bg-indigo-500/10 text-indigo-700 dark:text-indigo-300 liquid-glow-indigo",
      icon: Watch,
    };
  }
  if (tier === "tier2_wearos_budget") {
    return {
      protocol: "Wear OS · Direct Bridge",
      sub: "SensorHub Telemetriya",
      glassClass: "border-sky-500/30 bg-sky-500/10 text-sky-700 dark:text-sky-300",
      icon: Radio,
    };
  }
  return {
    protocol: isBand ? "Bluetooth BLE · GATT" : "BLE Direct Bridge",
    sub: "UZ BLE Sensor telemetry",
    glassClass: "border-teal-500/30 bg-teal-500/10 text-teal-700 dark:text-teal-300",
    icon: Activity,
  };
}

function getBatteryMeta(battery: number | null) {
  if (battery === null) {
    return {
      pct: null,
      label: "—",
      glassClass: "border-white/30 bg-black/5 text-muted-foreground dark:border-white/10 dark:bg-white/5",
      barClass: "bg-muted-foreground/30",
      icon: Battery,
    };
  }
  if (battery >= 80) {
    return {
      pct: battery,
      label: `${battery}%`,
      glassClass: "border-emerald-500/35 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300",
      barClass: "bg-emerald-500",
      icon: BatteryCharging,
    };
  }
  if (battery >= 30) {
    return {
      pct: battery,
      label: `${battery}%`,
      glassClass: "border-amber-500/35 bg-amber-500/10 text-amber-700 dark:text-amber-300",
      barClass: "bg-amber-500",
      icon: Battery,
    };
  }
  return {
    pct: battery,
    label: `${battery}%`,
    glassClass: "border-rose-500/40 bg-rose-500/15 text-rose-700 dark:text-rose-300 liquid-glow-rose",
    barClass: "bg-rose-500 animate-pulse",
    icon: BatteryWarning,
  };
}

type Dialogs =
  | { kind: "register" }
  | { kind: "assign"; device: DeviceItem }
  | { kind: "return"; device: DeviceItem }
  | { kind: "enroll"; device: DeviceItem; result: DeviceEnrollResponse | null }
  | null;

export function DevicesPage() {
  const { lang } = usePrefs();
  const { isDemo } = useClinicSession();
  const { patients } = useClinicData();
  const now = useNow(5000);

  const [devices, setDevices] = useState<DeviceItem[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [tier, setTier] = useState<string>("all");
  const [status, setStatus] = useState<string>("all");
  const [query, setQuery] = useState("");
  const [dialog, setDialog] = useState<Dialogs>(null);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      setDevices(await fetchDevices(isDemo));
      setError(null);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoaded(true);
    }
  }, [isDemo]);

  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect -- inventory hydrates from the API
    void load();
  }, [load]);

  const kpis = useMemo(
    () => ({
      total: devices.length,
      stock: devices.filter((d) => d.status === "in_stock").length,
      assigned: devices.filter((d) => d.status === "assigned" || d.status === "active").length,
      maintenance: devices.filter((d) => d.status === "maintenance").length,
    }),
    [devices],
  );

  const visible = useMemo(() => {
    const q = query.trim().toLowerCase();
    return devices.filter((d) => {
      if (tier !== "all" && d.tier !== tier) return false;
      if (status !== "all") {
        if (status === "assigned" ? !(d.status === "assigned" || d.status === "active") : d.status !== status) return false;
      }
      if (q && !`${d.serial_number} ${d.model_name} ${d.patient_name ?? ""}`.toLowerCase().includes(q)) return false;
      return true;
    });
  }, [devices, tier, status, query]);

  const act = async (fn: () => Promise<void>, success: string) => {
    setBusy(true);
    try {
      await fn();
      toast.success(success);
      setDialog(null);
      await load();
    } catch (err) {
      toast.error(err instanceof Error ? err.message : String(err));
    } finally {
      setBusy(false);
    }
  };

  const enroll = async (device: DeviceItem) => {
    setDialog({ kind: "enroll", device, result: null });
    try {
      const result = await createDeviceEnrollment(device.id, isDemo);
      setDialog({ kind: "enroll", device, result });
    } catch (err) {
      setDialog(null);
      toast.error(err instanceof Error ? err.message : String(err));
    }
  };

  return (
    <div className="space-y-6">
      <PageHeader
        title={pick(lang, { uz: "Qurilmalar va Sensorlar", ru: "Устройства и датчики", en: "Devices & Sensors" })}
        description={pick(lang, {
          uz: "Soat va sensorlar inventari: ro'yxatga olish, telemetriya monitoringi, bemorga biriktirish va VisionOS juftlash kodi.",
          ru: "Склад часов и датчиков: регистрация, телеметрия, выдача пациенту и код подключения.",
          en: "Watch and sensor inventory: register, live telemetry, assign to patient and pairing.",
        })}
        actions={
          <div className="flex items-center gap-2">
            <Button
              variant="outline"
              size="sm"
              className="liquid-glass cursor-pointer rounded-xl border border-white/60 shadow-xs backdrop-blur-md transition-all hover:bg-white/80 dark:border-white/10 dark:hover:bg-white/10"
              onClick={() => void load()}
            >
              <RefreshCw className="size-3.5" />
              {t("sos.refresh", lang)}
            </Button>
            <Button
              size="sm"
              className="liquid-glass-pill cursor-pointer rounded-xl border border-primary/50 bg-primary/90 text-primary-foreground shadow-sm backdrop-blur-md transition-all hover:bg-primary"
              onClick={() => setDialog({ kind: "register" })}
            >
              <Plus className="size-3.5" />
              {pick(lang, { uz: "Qurilma qo'shish", ru: "Добавить устройство", en: "Add device" })}
            </Button>
          </div>
        }
      />

      {/* KPI stats in Liquid Glass cards */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        {(
          [
            ["all", pick(lang, { uz: "Jami qurilmalar", ru: "Всего устройств", en: "Total devices" }), kpis.total, "text-foreground", "liquid-glow-indigo"],
            ["in_stock", statusMeta("in_stock", lang).label, kpis.stock, "text-sky-600 dark:text-sky-400", "liquid-glow-sky"],
            ["assigned", statusMeta("assigned", lang).label, kpis.assigned, "text-emerald-600 dark:text-emerald-400", "liquid-glow-emerald"],
            ["maintenance", statusMeta("maintenance", lang).label, kpis.maintenance, "text-amber-600 dark:text-amber-400", "liquid-glow-amber"],
          ] as const
        ).map(([key, label, value, tone, glow]) => (
          <button
            key={key}
            type="button"
            onClick={() => setStatus(key)}
            className={cn(
              "liquid-glass-card relative cursor-pointer overflow-hidden rounded-2xl border border-white/60 p-4 text-left shadow-sm backdrop-blur-xl transition-all duration-300 dark:border-white/10",
              status === key
                ? cn("border-primary/60 ring-2 ring-primary/50 shadow-md", glow)
                : "hover:scale-[1.01] hover:border-white/90 dark:hover:border-white/20",
            )}
          >
            <p className="text-xs font-semibold uppercase tracking-wider text-muted-foreground">{label}</p>
            <p className={cn("font-display tabular mt-1.5 text-2xl font-bold sm:text-3xl", tone)}>
              {loaded ? value : "–"}
            </p>
          </button>
        ))}
      </div>

      {/* Search & Filter Bar */}
      <div className="liquid-glass-card rounded-2xl border border-white/60 p-3 shadow-sm backdrop-blur-2xl sm:p-4 dark:border-white/10">
        <div className="flex flex-col gap-3 sm:flex-row">
          <div className="relative flex-1">
            <Search className="absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-muted-foreground" />
            <Input
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder={pick(lang, { uz: "Seriya raqami yoki model", ru: "Серийный номер или модель", en: "Serial number or model" })}
              className="liquid-glass-input h-10 rounded-xl pl-10 text-sm"
            />
          </div>
          <Select value={tier} onValueChange={setTier}>
            <SelectTrigger className="liquid-glass h-10 rounded-xl border border-white/60 sm:w-60 dark:border-white/10">
              <SelectValue />
            </SelectTrigger>
            <SelectContent className="liquid-glass rounded-2xl border border-white/60 shadow-xl backdrop-blur-2xl dark:border-white/15">
              <SelectItem value="all">{pick(lang, { uz: "Barcha toifalar", ru: "Все классы", en: "All tiers" })}</SelectItem>
              {TIERS.map((o) => (
                <SelectItem key={o.value} value={o.value}>
                  {o.label}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
          <Select value={status} onValueChange={setStatus}>
            <SelectTrigger className="liquid-glass h-10 rounded-xl border border-white/60 sm:w-52 dark:border-white/10">
              <SelectValue />
            </SelectTrigger>
            <SelectContent className="liquid-glass rounded-2xl border border-white/60 shadow-xl backdrop-blur-2xl dark:border-white/15">
              <SelectItem value="all">{pick(lang, { uz: "Barcha holatlar", ru: "Все статусы", en: "All statuses" })}</SelectItem>
              {["in_stock", "assigned", "maintenance", "retired", "lost"].map((s) => (
                <SelectItem key={s} value={s}>
                  {statusMeta(s, lang).label}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
      </div>

      {error && !devices.length ? (
        <ErrorState title={t("error.server_connection", lang)} description={error} onRetry={() => void load()} retryLabel={t("error.retry", lang)} />
      ) : !loaded ? (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} className="h-56 rounded-2xl" />
          ))}
        </div>
      ) : visible.length === 0 ? (
        <EmptyState icon={Watch} title={pick(lang, { uz: "Qurilmalar topilmadi", ru: "Устройства не найдены", en: "No devices found" })} />
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {visible.map((device) => {
            const meta = statusMeta(device.status, lang);
            const sync = getSyncMeta(device.last_sync_at, lang, now);
            const conn = getConnectionMeta(device.tier, device.model_name);
            const battery = getBatteryMeta(device.battery_health_pct);
            const assigned = device.status === "assigned" || device.status === "active";
            const SyncIcon = sync.icon;
            const BatteryIcon = battery.icon;
            const ConnIcon = conn.icon;

            return (
              <div
                key={device.id}
                className={cn(
                  "liquid-glass-card group relative flex flex-col justify-between overflow-hidden rounded-2xl border border-white/60 p-5 shadow-lg backdrop-blur-2xl transition-all duration-300 dark:border-white/10",
                  assigned && "hover:border-emerald-500/40",
                  device.status === "maintenance" && "hover:border-amber-500/40",
                  device.status === "retired" && "opacity-80",
                )}
              >
                {/* Specular ambient backdrop blur based on status */}
                <div
                  className={cn(
                    "pointer-events-none absolute -top-12 -right-12 size-36 rounded-full opacity-15 blur-3xl transition-opacity group-hover:opacity-25",
                    assigned ? "bg-emerald-500" : device.status === "in_stock" ? "bg-sky-500" : "bg-amber-500",
                  )}
                />

                <div className="relative z-10 space-y-4">
                  {/* Top row: Device Icon, Model, Serial & Status Badge */}
                  <div className="flex items-start justify-between gap-3">
                    <div className="flex min-w-0 items-center gap-3">
                      <div className="liquid-glass flex size-12 shrink-0 items-center justify-center rounded-2xl border border-white/70 shadow-xs transition-transform duration-300 group-hover:scale-105 dark:border-white/15">
                        <Watch className="size-6 text-primary" />
                      </div>
                      <div className="min-w-0">
                        <p className="font-display truncate font-bold text-foreground tracking-tight">{device.model_name}</p>
                        <p className="font-mono tabular truncate text-xs text-muted-foreground">{device.serial_number}</p>
                      </div>
                    </div>
                    <div className={cn("liquid-glass-pill inline-flex shrink-0 items-center gap-1.5 rounded-full border px-2.5 py-1 text-xs font-semibold shadow-xs", meta.glassClass)}>
                      <span className={cn("size-2 rounded-full", meta.dotClass)} />
                      <span>{meta.label}</span>
                    </div>
                  </div>

                  {/* Luminous Glass Telemetry Badges */}
                  <div className="flex flex-wrap items-center gap-1.5">
                    {/* Sync Status Badge */}
                    <div className={cn("liquid-glass-pill inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-semibold backdrop-blur-md shadow-xs", sync.glassClass)}>
                      <SyncIcon className="size-3" />
                      <span>{sync.label}</span>
                      <span className="font-normal opacity-75">({sync.ago})</span>
                    </div>

                    {/* Bluetooth / Health Connect Protocol Badge */}
                    <div className={cn("liquid-glass-pill inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-semibold backdrop-blur-md shadow-xs", conn.glassClass)}>
                      <ConnIcon className="size-3" />
                      <span>{conn.protocol}</span>
                    </div>

                    {/* Battery Level Badge */}
                    <div className={cn("liquid-glass-pill inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-semibold backdrop-blur-md shadow-xs", battery.glassClass)}>
                      <BatteryIcon className="size-3.5" />
                      <span>{battery.label}</span>
                    </div>
                  </div>

                  {/* Battery mini progress gauge if known */}
                  {battery.pct !== null && (
                    <div className="space-y-1">
                      <div className="flex items-center justify-between text-[10px] text-muted-foreground">
                        <span>{pick(lang, { uz: "Batareya holati", ru: "Здоровье батареи", en: "Battery health" })}</span>
                        <span className="font-mono font-medium tabular">{battery.pct}%</span>
                      </div>
                      <div className="h-1.5 w-full overflow-hidden rounded-full bg-black/10 dark:bg-white/10">
                        <div
                          className={cn("h-full rounded-full transition-all duration-500", battery.barClass)}
                          style={{ width: `${Math.min(100, Math.max(5, battery.pct))}%` }}
                        />
                      </div>
                    </div>
                  )}

                  {/* Assigned Patient Box if assigned */}
                  {device.patient_name && (
                    <div className="liquid-glass flex items-center justify-between rounded-xl border border-emerald-500/25 bg-emerald-500/5 p-2.5 text-xs shadow-xs">
                      <div className="flex min-w-0 items-center gap-2">
                        <div className="flex size-7 shrink-0 items-center justify-center rounded-lg bg-emerald-500/15 text-emerald-700 dark:text-emerald-300">
                          <User className="size-4" />
                        </div>
                        <div className="min-w-0">
                          <p className="text-[10px] font-semibold uppercase text-muted-foreground">
                            {pick(lang, { uz: "Biriktirilgan bemor", ru: "Прикреплен к", en: "Assigned patient" })}
                          </p>
                          <p className="truncate font-bold text-foreground">{device.patient_name}</p>
                        </div>
                      </div>
                    </div>
                  )}

                  {/* Device Specification Row */}
                  <div className="grid grid-cols-2 gap-2 border-t border-white/20 pt-2 text-xs dark:border-white/10">
                    <div>
                      <dt className="text-[11px] text-muted-foreground">{pick(lang, { uz: "Toifa", ru: "Класс", en: "Tier" })}</dt>
                      <dd className="font-medium text-foreground">{TIERS.find((o) => o.value === device.tier)?.label ?? "—"}</dd>
                    </div>
                    <div>
                      <dt className="text-[11px] text-muted-foreground">{pick(lang, { uz: "Egalik", ru: "Владение", en: "Ownership" })}</dt>
                      <dd className="font-medium text-foreground">
                        {device.ownership === "leased"
                          ? pick(lang, { uz: "Ijara", ru: "Аренда", en: "Leased" })
                          : pick(lang, { uz: "Klinika mulki", ru: "Собственность", en: "Clinic-owned" })}
                      </dd>
                    </div>
                  </div>
                </div>

                {/* Actions: Liquid Glass Buttons */}
                <div className="relative z-10 mt-4 flex flex-wrap gap-2 border-t border-white/20 pt-3 dark:border-white/10">
                  {device.status === "in_stock" && (
                    <Button
                      size="sm"
                      className="liquid-glass cursor-pointer rounded-xl border border-emerald-500/40 bg-emerald-500/15 text-emerald-950 font-semibold shadow-xs backdrop-blur-md transition-all hover:bg-emerald-500/25 dark:text-emerald-200"
                      onClick={() => setDialog({ kind: "assign", device })}
                    >
                      <Link2 className="size-3.5" />
                      {pick(lang, { uz: "Biriktirish", ru: "Выдать", en: "Assign" })}
                    </Button>
                  )}
                  {assigned && (
                    <Button
                      size="sm"
                      variant="outline"
                      className="liquid-glass cursor-pointer rounded-xl border border-amber-500/40 bg-amber-500/10 text-amber-950 font-semibold shadow-xs backdrop-blur-md transition-all hover:bg-amber-500/20 dark:text-amber-200"
                      onClick={() => setDialog({ kind: "return", device })}
                    >
                      <RotateCcw className="size-3.5" />
                      {pick(lang, { uz: "Qaytarish", ru: "Возврат", en: "Return" })}
                    </Button>
                  )}
                  {(assigned || device.status === "in_stock") && (
                    <Button
                      size="sm"
                      variant="ghost"
                      className="liquid-glass cursor-pointer rounded-xl border border-white/60 font-semibold text-foreground shadow-xs backdrop-blur-md transition-all hover:bg-white/80 dark:border-white/10 dark:hover:bg-white/10"
                      onClick={() => void enroll(device)}
                    >
                      <KeyRound className="size-3.5 text-primary" />
                      {pick(lang, { uz: "Ulanish kodi", ru: "Код подключения", en: "Pairing code" })}
                    </Button>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* Dialogs with full Liquid Glass treatment */}
      {dialog?.kind === "register" && (
        <RegisterDialog
          lang={lang}
          busy={busy}
          onClose={() => setDialog(null)}
          onSubmit={(payload) =>
            void act(() => registerDevice(payload, isDemo), pick(lang, { uz: "Qurilma qo'shildi", ru: "Устройство добавлено", en: "Device added" }))
          }
        />
      )}
      {dialog?.kind === "assign" && (
        <AssignDialog
          lang={lang}
          busy={busy}
          device={dialog.device}
          patients={patients.map((p) => ({ id: p.id, name: p.full_name }))}
          onClose={() => setDialog(null)}
          onSubmit={(payload) =>
            void act(() => assignDevice(dialog.device.id, payload, isDemo), pick(lang, { uz: "Qurilma biriktirildi", ru: "Устройство выдано", en: "Device assigned" }))
          }
        />
      )}
      {dialog?.kind === "return" && (
        <ReturnDialog
          lang={lang}
          busy={busy}
          device={dialog.device}
          onClose={() => setDialog(null)}
          onSubmit={(payload) =>
            void act(() => returnDevice(dialog.device.id, payload, isDemo), pick(lang, { uz: "Qurilma qaytarildi", ru: "Устройство возвращено", en: "Device returned" }))
          }
        />
      )}
      {dialog?.kind === "enroll" && (
        <Dialog open onOpenChange={(open) => !open && setDialog(null)}>
          <DialogContent className="liquid-glass rounded-3xl border border-white/70 p-6 shadow-2xl backdrop-blur-2xl sm:max-w-md dark:border-white/15">
            <DialogHeader>
              <DialogTitle className="font-display text-xl font-bold tracking-tight">
                {pick(lang, { uz: "WMAX Ulanish Kodi", ru: "Код подключения WMAX", en: "WMAX Pairing Code" })}
              </DialogTitle>
              <DialogDescription className="text-muted-foreground text-xs">
                {pick(lang, {
                  uz: "Kodni soatdagi WMAX Wear OS ilovasiga kiriting. Kod bir marta ishlatiladi va xavfsiz kanalda juftlanadi.",
                  ru: "Введите код в приложении WMAX на часах. Код одноразовый.",
                  en: "Enter this code in the WMAX app on the watch. It pairs over a secure channel once.",
                })}
              </DialogDescription>
            </DialogHeader>
            {dialog.result ? (
              <div className="space-y-4 py-3 text-center">
                <div className="liquid-glass liquid-glow-indigo relative overflow-hidden rounded-2xl border border-indigo-500/30 bg-indigo-500/10 p-6 backdrop-blur-xl">
                  <p className="font-display font-mono tabular text-4xl font-extrabold tracking-[0.35em] text-foreground sm:text-5xl">
                    {dialog.result.code}
                  </p>
                </div>
                <div className="liquid-glass-pill inline-flex items-center gap-1.5 rounded-full border border-white/50 px-3 py-1 text-xs text-muted-foreground dark:border-white/10">
                  {(() => {
                    const left = msUntil(dialog.result.expires_at, now);
                    return left !== null && left > 0 ? (
                      <>
                        <span className="size-2 animate-ping rounded-full bg-emerald-500" />
                        <span>
                          {pick(lang, { uz: "Amal qiladi", ru: "Действует", en: "Valid for" })}:{" "}
                          <strong className="font-mono tabular text-foreground">{formatCountdown(left, lang)}</strong>
                        </span>
                      </>
                    ) : (
                      <span className="text-rose-600 dark:text-rose-400">
                        {pick(lang, { uz: "Kod muddati tugadi", ru: "Срок кода истёк", en: "Code expired" })}
                      </span>
                    );
                  })()}
                </div>
              </div>
            ) : (
              <div className="flex justify-center py-8">
                <Loader2 className="size-8 animate-spin text-primary" />
              </div>
            )}
          </DialogContent>
        </Dialog>
      )}
    </div>
  );
}

function RegisterDialog({
  lang,
  busy,
  onClose,
  onSubmit,
}: {
  lang: Lang;
  busy: boolean;
  onClose: () => void;
  onSubmit: (payload: { serial_number: string; model_name: string; tier: DeviceTier; ownership: string; battery_health_pct: number }) => void;
}) {
  const [serial, setSerial] = useState("");
  const [model, setModel] = useState("");
  const [tier, setTier] = useState<DeviceTier>("tier1_wearos");
  const [ownership, setOwnership] = useState("owned");
  const [battery, setBattery] = useState("100");
  const batteryNum = Math.round(Number(battery));
  const valid = serial.trim() && model.trim() && Number.isFinite(batteryNum) && batteryNum >= 0 && batteryNum <= 100;

  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="liquid-glass rounded-3xl border border-white/70 shadow-2xl backdrop-blur-2xl dark:border-white/15">
        <DialogHeader>
          <DialogTitle className="font-display text-lg font-bold">
            {pick(lang, { uz: "Yangi qurilma qo'shish", ru: "Новое устройство", en: "New device" })}
          </DialogTitle>
        </DialogHeader>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-1.5">
            <Label htmlFor="dev-serial">{pick(lang, { uz: "Seriya raqami", ru: "Серийный номер", en: "Serial number" })}</Label>
            <Input id="dev-serial" className="liquid-glass-input rounded-xl" value={serial} onChange={(e) => setSerial(e.target.value)} />
          </div>
          <div className="space-y-1.5">
            <Label htmlFor="dev-model">{pick(lang, { uz: "Model", ru: "Модель", en: "Model" })}</Label>
            <Input id="dev-model" className="liquid-glass-input rounded-xl" value={model} onChange={(e) => setModel(e.target.value)} placeholder="Galaxy Watch 5" />
          </div>
          <div className="space-y-1.5">
            <Label>{pick(lang, { uz: "Toifa", ru: "Класс", en: "Tier" })}</Label>
            <Select value={tier} onValueChange={(v) => setTier(v as DeviceTier)}>
              <SelectTrigger className="liquid-glass w-full rounded-xl border border-white/60 dark:border-white/10">
                <SelectValue />
              </SelectTrigger>
              <SelectContent className="liquid-glass rounded-2xl border border-white/60 backdrop-blur-2xl dark:border-white/15">
                {TIERS.map((o) => (
                  <SelectItem key={o.value} value={o.value}>
                    {o.label}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="space-y-1.5">
            <Label>{pick(lang, { uz: "Egalik", ru: "Владение", en: "Ownership" })}</Label>
            <Select value={ownership} onValueChange={setOwnership}>
              <SelectTrigger className="liquid-glass w-full rounded-xl border border-white/60 dark:border-white/10">
                <SelectValue />
              </SelectTrigger>
              <SelectContent className="liquid-glass rounded-2xl border border-white/60 backdrop-blur-2xl dark:border-white/15">
                <SelectItem value="owned">{pick(lang, { uz: "Klinika mulki", ru: "Собственность клиники", en: "Clinic-owned" })}</SelectItem>
                <SelectItem value="leased">{pick(lang, { uz: "Ijara", ru: "Аренда", en: "Leased" })}</SelectItem>
              </SelectContent>
            </Select>
          </div>
          <div className="space-y-1.5 sm:col-span-2">
            <Label htmlFor="dev-battery">{pick(lang, { uz: "Batareya holati, %", ru: "Здоровье батареи, %", en: "Battery health, %" })}</Label>
            <Input id="dev-battery" className="liquid-glass-input rounded-xl" type="number" min={0} max={100} value={battery} onChange={(e) => setBattery(e.target.value)} />
          </div>
        </div>
        <DialogFooter className="gap-2 pt-2">
          <Button variant="outline" className="liquid-glass cursor-pointer rounded-xl" onClick={onClose}>
            {t("confirm_modal.cancel", lang)}
          </Button>
          <Button
            disabled={!valid || busy}
            className="liquid-glass-pill cursor-pointer rounded-xl bg-primary text-primary-foreground hover:bg-primary/90"
            onClick={() => onSubmit({ serial_number: serial.trim(), model_name: model.trim(), tier, ownership, battery_health_pct: batteryNum })}
          >
            {busy && <Loader2 className="size-4 animate-spin" />}
            {pick(lang, { uz: "Saqlash", ru: "Сохранить", en: "Save" })}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function AssignDialog({
  lang,
  busy,
  device,
  patients,
  onClose,
  onSubmit,
}: {
  lang: Lang;
  busy: boolean;
  device: DeviceItem;
  patients: { id: string; name: string }[];
  onClose: () => void;
  onSubmit: (payload: { patient_id: string; deposit_uzs: number; rental_uzs_month: number; patient_name?: string }) => void;
}) {
  const [patientId, setPatientId] = useState("");
  const [deposit, setDeposit] = useState("500000");
  const [rental, setRental] = useState("180000");
  const depositNum = Math.round(Number(deposit));
  const rentalNum = Math.round(Number(rental));
  const valid = patientId && Number.isFinite(depositNum) && depositNum >= 0 && Number.isFinite(rentalNum) && rentalNum >= 0;

  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="liquid-glass rounded-3xl border border-white/70 shadow-2xl backdrop-blur-2xl dark:border-white/15">
        <DialogHeader>
          <DialogTitle className="font-display text-lg font-bold">
            {pick(lang, { uz: "Bemorga biriktirish", ru: "Выдать пациенту", en: "Assign to patient" })}
          </DialogTitle>
          <DialogDescription>
            {device.model_name} · {device.serial_number}
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-4">
          <div className="space-y-1.5">
            <Label>{pick(lang, { uz: "Bemor", ru: "Пациент", en: "Patient" })}</Label>
            <Select value={patientId} onValueChange={setPatientId}>
              <SelectTrigger className="liquid-glass w-full rounded-xl border border-white/60 dark:border-white/10">
                <SelectValue placeholder={pick(lang, { uz: "Bemorni tanlang", ru: "Выберите пациента", en: "Choose a patient" })} />
              </SelectTrigger>
              <SelectContent className="liquid-glass rounded-2xl border border-white/60 backdrop-blur-2xl dark:border-white/15">
                {patients.map((p) => (
                  <SelectItem key={p.id} value={p.id}>
                    {p.name}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-1.5">
              <Label htmlFor="dev-deposit">{pick(lang, { uz: "Garov, so'm", ru: "Залог, сум", en: "Deposit, UZS" })}</Label>
              <Input id="dev-deposit" className="liquid-glass-input rounded-xl" type="number" min={0} value={deposit} onChange={(e) => setDeposit(e.target.value)} />
            </div>
            <div className="space-y-1.5">
              <Label htmlFor="dev-rental">{pick(lang, { uz: "Oylik ijara, so'm", ru: "Аренда в месяц, сум", en: "Monthly rental, UZS" })}</Label>
              <Input id="dev-rental" className="liquid-glass-input rounded-xl" type="number" min={0} value={rental} onChange={(e) => setRental(e.target.value)} />
            </div>
          </div>
          {valid && (
            <p className="font-mono text-xs text-muted-foreground">
              {formatUzs(depositNum)} + {formatUzs(rentalNum)} / {pick(lang, { uz: "oy", ru: "мес", en: "mo" })}
            </p>
          )}
        </div>
        <DialogFooter className="gap-2 pt-2">
          <Button variant="outline" className="liquid-glass cursor-pointer rounded-xl" onClick={onClose}>
            {t("confirm_modal.cancel", lang)}
          </Button>
          <Button
            disabled={!valid || busy}
            className="liquid-glass-pill cursor-pointer rounded-xl bg-primary text-primary-foreground hover:bg-primary/90"
            onClick={() =>
              onSubmit({
                patient_id: patientId,
                deposit_uzs: depositNum,
                rental_uzs_month: rentalNum,
                patient_name: patients.find((p) => p.id === patientId)?.name,
              })
            }
          >
            {busy && <Loader2 className="size-4 animate-spin" />}
            {pick(lang, { uz: "Biriktirish", ru: "Выдать", en: "Assign" })}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

function ReturnDialog({
  lang,
  busy,
  device,
  onClose,
  onSubmit,
}: {
  lang: Lang;
  busy: boolean;
  device: DeviceItem;
  onClose: () => void;
  onSubmit: (payload: { battery_health_pct: number | null; return_notes: string | null; refund_deposit: boolean }) => void;
}) {
  const [battery, setBattery] = useState(device.battery_health_pct !== null ? String(device.battery_health_pct) : "");
  const [notes, setNotes] = useState("");
  const [refund, setRefund] = useState(false);
  const batteryNum = battery.trim() === "" ? null : Math.round(Number(battery));
  const valid = batteryNum === null || (Number.isFinite(batteryNum) && batteryNum >= 0 && batteryNum <= 100);

  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="liquid-glass rounded-3xl border border-white/70 shadow-2xl backdrop-blur-2xl dark:border-white/15">
        <DialogHeader>
          <DialogTitle className="font-display text-lg font-bold">
            {pick(lang, { uz: "Qurilmani qaytarish", ru: "Возврат устройства", en: "Return device" })}
          </DialogTitle>
          <DialogDescription>
            {device.model_name} · {device.serial_number}
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-4">
          <div className="space-y-1.5">
            <Label htmlFor="ret-battery">{pick(lang, { uz: "Batareya holati, %", ru: "Здоровье батареи, %", en: "Battery health, %" })}</Label>
            <Input id="ret-battery" className="liquid-glass-input rounded-xl" type="number" min={0} max={100} value={battery} onChange={(e) => setBattery(e.target.value)} />
          </div>
          {batteryNum !== null && batteryNum < 80 && (
            <Alert variant="attention" className="liquid-glass rounded-2xl border-amber-500/40 bg-amber-500/10">
              <AlertDescription>
                {pick(lang, {
                  uz: "Batareya 80% dan past: qurilma yaroqsiz deb belgilanishi mumkin.",
                  ru: "Батарея ниже 80%: устройство может быть списано.",
                  en: "Battery below 80%: the device may be retired.",
                })}
              </AlertDescription>
            </Alert>
          )}
          <div className="space-y-1.5">
            <Label htmlFor="ret-notes">{pick(lang, { uz: "Izoh", ru: "Комментарий", en: "Notes" })}</Label>
            <Textarea id="ret-notes" className="liquid-glass-input rounded-xl" value={notes} onChange={(e) => setNotes(e.target.value)} rows={3} />
          </div>
          <label className="flex cursor-pointer items-center gap-2 text-sm">
            <Checkbox checked={refund} onCheckedChange={(v) => setRefund(v === true)} />
            {pick(lang, { uz: "Garovni qaytarish", ru: "Вернуть залог", en: "Refund deposit" })}
          </label>
        </div>
        <DialogFooter className="gap-2 pt-2">
          <Button variant="outline" className="liquid-glass cursor-pointer rounded-xl" onClick={onClose}>
            {t("confirm_modal.cancel", lang)}
          </Button>
          <Button
            disabled={!valid || busy}
            className="liquid-glass-pill cursor-pointer rounded-xl bg-primary text-primary-foreground hover:bg-primary/90"
            onClick={() => onSubmit({ battery_health_pct: batteryNum, return_notes: notes.trim() || null, refund_deposit: refund })}
          >
            {busy && <Loader2 className="size-4 animate-spin" />}
            {pick(lang, { uz: "Qaytarish", ru: "Возврат", en: "Return" })}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
