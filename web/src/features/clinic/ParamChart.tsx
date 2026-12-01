import { useMemo, useState } from "react";
import { CartesianGrid, Line, LineChart, ReferenceArea, ReferenceLine, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { LOCALE, pick, type Lang } from "@/i18n";
import { t } from "@/i18n/clinic";
import { useChartTheme } from "@/lib/chart-theme";
import { paramMeta } from "@/lib/params";
import type { ParamSeries } from "@/lib/types";
import { cn } from "@/lib/utils";

type Range = "24h" | "3d" | "7d" | "all";

interface TooltipPayloadItem {
  value?: number | null;
  payload?: {
    label: string;
    value: number | null;
    ts: string;
    isDeviated?: boolean;
  };
}

function GlassTooltip({
  active,
  payload,
  label,
  lang,
  meta,
  baselineLow,
  baselineHigh,
  baselineMedian,
}: {
  active?: boolean;
  payload?: TooltipPayloadItem[];
  label?: string;
  lang: Lang;
  meta: ReturnType<typeof paramMeta>;
  baselineLow: number | null;
  baselineHigh: number | null;
  baselineMedian: number | null;
}) {
  if (!active || !payload?.length || payload[0]?.value === null || payload[0]?.value === undefined) {
    return null;
  }

  const item = payload[0];
  const val = Number(item.value);
  let delta: number | null = null;
  if (baselineMedian !== null && Number.isFinite(baselineMedian)) {
    delta = Number((val - baselineMedian).toFixed(1));
  }

  const isBelow = baselineLow !== null && val < baselineLow;
  const isAbove = baselineHigh !== null && val > baselineHigh;
  const isNormal = baselineLow !== null && baselineHigh !== null && !isBelow && !isAbove;

  return (
    <div className="liquid-glass pointer-events-none min-w-[190px] select-none space-y-2 rounded-2xl border border-white/70 p-3 shadow-2xl backdrop-blur-2xl dark:border-white/15">
      {/* Header with time */}
      <div className="flex items-center justify-between border-b border-white/20 pb-1.5 text-[11px] font-medium text-muted-foreground dark:border-white/10">
        <span className="tabular">{label}</span>
        {isNormal && (
          <span className="text-[10px] font-semibold uppercase tracking-wider text-emerald-600 dark:text-emerald-400">
            {pick(lang, { uz: "Me'yorda", ru: "В норме", en: "Normal" })}
          </span>
        )}
        {(isBelow || isAbove) && (
          <span className="animate-pulse text-[10px] font-semibold uppercase tracking-wider text-rose-600 dark:text-rose-400">
            {pick(lang, { uz: "Og'ish", ru: "Отклонение", en: "Deviation" })}
          </span>
        )}
      </div>

      {/* Main value display with luminous dot */}
      <div className="flex items-baseline justify-between gap-3 pt-0.5">
        <div className="flex min-w-0 items-center gap-1.5">
          <span
            className="size-2.5 shrink-0 rounded-full"
            style={{
              backgroundColor: isBelow || isAbove ? "#f43f5e" : meta.color,
              boxShadow: `0 0 10px ${isBelow || isAbove ? "#f43f5e" : meta.color}`,
            }}
          />
          <span className="truncate font-medium text-foreground">{meta.short || meta.title[lang]}</span>
        </div>
        <div className="flex shrink-0 items-baseline gap-1">
          <span className="font-display tabular text-base font-bold tracking-tight text-foreground">
            {val}
          </span>
          <span className="text-[11px] font-medium text-muted-foreground">{meta.unit}</span>
        </div>
      </div>

      {/* Baseline delta & corridor info */}
      <div className="space-y-1 border-t border-white/10 pt-1 text-[11px]">
        {delta !== null && (
          <div className="flex items-center justify-between text-muted-foreground">
            <span>{pick(lang, { uz: "Me'yordan farq", ru: "От нормы", en: "From norm" })}:</span>
            <span
              className={cn(
                "font-mono font-semibold tabular",
                delta === 0
                  ? "text-muted-foreground"
                  : delta > 0
                    ? "text-amber-600 dark:text-amber-400"
                    : "text-sky-600 dark:text-sky-400",
              )}
            >
              {delta > 0 ? `+${delta}` : delta} {meta.unit}
            </span>
          </div>
        )}
        {baselineLow !== null && baselineHigh !== null && (
          <div className="flex items-center justify-between text-[10px] text-muted-foreground/80">
            <span>{pick(lang, { uz: "Koridor", ru: "Коридор", en: "Corridor" })}:</span>
            <span className="font-mono tabular">
              {baselineLow}–{baselineHigh} {meta.unit}
            </span>
          </div>
        )}
      </div>
    </div>
  );
}

export function ParamChart({ series, lang }: { series: ParamSeries; lang: Lang }) {
  const [range, setRange] = useState<Range>("7d");
  const theme = useChartTheme();
  const meta = paramMeta(series.param);
  const points = useMemo(() => series.points ?? [], [series.points]);
  const latest = [...points].reverse().find((p) => p.value !== null) ?? null;
  const hasDeviations = (series.deviated_ranges ?? []).length > 0;

  const data = useMemo(() => {
    let subset = points;
    if (range !== "all" && points.length > 0) {
      const end = new Date(points[points.length - 1].ts).getTime();
      const hours = range === "24h" ? 24 : range === "3d" ? 72 : 168;
      const inRange = points.filter((p) => new Date(p.ts).getTime() >= end - hours * 3600 * 1000);
      subset = inRange.length >= 2 ? inRange : points.slice(-Math.min(points.length, 24));
    }
    return subset.map((p) => {
      const d = new Date(p.ts);
      const time = d.toLocaleTimeString(LOCALE[lang], { hour: "2-digit", minute: "2-digit" });
      const date = d.toLocaleDateString(LOCALE[lang], { day: "numeric", month: "numeric" });
      return {
        label: range === "24h" ? time : `${date} ${time}`,
        value: p.value,
        ts: p.ts,
      };
    });
  }, [points, range, lang]);

  const stats = useMemo(() => {
    const valid = points.filter((p) => p.value !== null && Number.isFinite(p.value));
    if (valid.length === 0) return { min: null, max: null, median: null };
    const sorted = valid.map((p) => p.value as number).sort((a, b) => a - b);
    const min = sorted[0];
    const max = sorted[sorted.length - 1];
    const mid = Math.floor(sorted.length / 2);
    const median = sorted.length % 2 !== 0 ? sorted[mid] : Number(((sorted[mid - 1] + sorted[mid]) / 2).toFixed(1));
    return { min, max, median };
  }, [points]);

  const activeDeviations = useMemo(() => {
    if (!series.deviated_ranges?.length || data.length === 0) return [];
    return series.deviated_ranges
      .map((dr, idx) => {
        const fromTs = new Date(dr.from).getTime();
        const toTs = new Date(dr.to).getTime();
        const inRange = data.filter((d) => {
          const t = new Date(d.ts).getTime();
          return t >= fromTs && t <= toTs;
        });
        if (inRange.length === 0) return null;
        return {
          id: `dev-${idx}`,
          startX: inRange[0].label,
          endX: inRange[inRange.length - 1].label,
        };
      })
      .filter((item): item is { id: string; startX: string; endX: string } => item !== null);
  }, [series.deviated_ranges, data]);

  const lineColor = hasDeviations ? theme.deviation : meta.color;

  return (
    <div className="liquid-glass-card relative overflow-hidden rounded-2xl border border-white/60 p-4 shadow-xl backdrop-blur-2xl transition-all duration-300 sm:p-5 dark:border-white/10">
      {/* Specular ambient light orb reflecting parameter color */}
      <div
        className="pointer-events-none absolute -top-12 -right-12 size-40 rounded-full opacity-15 blur-3xl"
        style={{ backgroundColor: meta.color }}
      />

      {/* Header and Controls */}
      <div className="relative z-10 space-y-3 pb-3">
        <div className="flex flex-wrap items-start justify-between gap-3">
          {/* Parameter title and status badge */}
          <div className="flex flex-wrap items-center gap-2">
            <div className="liquid-glass-pill inline-flex items-center gap-2 rounded-full border border-white/60 px-3 py-1 text-xs font-semibold shadow-xs backdrop-blur-md dark:border-white/10">
              <span
                className="size-2.5 shrink-0 rounded-full"
                style={{ backgroundColor: meta.color, boxShadow: `0 0 10px ${meta.color}` }}
              />
              <span className="font-display font-semibold tracking-tight text-foreground">{meta.title[lang]}</span>
              <span className="font-mono text-[11px] text-muted-foreground">({meta.unit})</span>
            </div>

            {hasDeviations && (
              <div className="liquid-glass-pill liquid-glow-rose inline-flex items-center gap-1.5 rounded-full border border-rose-500/35 bg-rose-500/10 px-2.5 py-1 text-xs font-semibold text-rose-600 dark:text-rose-400">
                <span className="size-1.5 animate-pulse rounded-full bg-rose-500" />
                {pick(lang, { uz: "Og'ish", ru: "Отклонение", en: "Deviation" })}
              </div>
            )}
          </div>

          {/* Time range frosted selector */}
          <div className="liquid-glass flex items-center gap-1 rounded-xl border border-white/60 p-1 shadow-xs backdrop-blur-md dark:border-white/10">
            {(["24h", "3d", "7d", "all"] as Range[]).map((r) => (
              <button
                key={r}
                type="button"
                onClick={() => setRange(r)}
                className={cn(
                  "cursor-pointer rounded-lg px-2.5 py-1 text-[11px] font-semibold transition-all",
                  range === r
                    ? "border border-white/60 bg-white text-foreground shadow-xs dark:border-white/15 dark:bg-white/20"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                {r === "all" ? t("detail.all_points", lang) : t(`detail.range_${r}`, lang)}
              </button>
            ))}
          </div>
        </div>

        {/* Chips row: Latest reading, Baseline corridor, Min / Max */}
        <div className="flex flex-wrap items-center gap-2 text-xs">
          {latest ? (
            <div className="liquid-glass-pill inline-flex items-center gap-1.5 rounded-full border border-white/50 px-2.5 py-0.5 font-medium text-muted-foreground dark:border-white/10">
              <span>{pick(lang, { uz: "Oxirgi", ru: "Посл.", en: "Latest" })}:</span>
              <span className="tabular font-bold text-foreground">
                {latest.value} {meta.unit}
              </span>
            </div>
          ) : (
            <div className="liquid-glass-pill inline-flex items-center rounded-full border border-white/40 px-2.5 py-0.5 text-muted-foreground dark:border-white/10">
              {pick(lang, { uz: "O'lchov yo'q", ru: "Нет измерений", en: "No readings" })}
            </div>
          )}

          {series.baseline_low !== null && series.baseline_high !== null && (
            <div className="liquid-glass-pill inline-flex items-center gap-1.5 rounded-full border border-emerald-500/25 bg-emerald-500/5 px-2.5 py-0.5 font-medium text-emerald-900 dark:text-emerald-300">
              <span className="size-1.5 rounded-full bg-emerald-500" />
              <span>{pick(lang, { uz: "Me'yor", ru: "Норма", en: "Norm" })}:</span>
              <span className="font-mono font-semibold tabular">
                {series.baseline_low}–{series.baseline_high}
              </span>
              {series.baseline_median !== null && (
                <span className="text-[11px] opacity-75">(med: {series.baseline_median})</span>
              )}
            </div>
          )}

          {stats.min !== null && stats.max !== null && (
            <div className="liquid-glass-pill inline-flex items-center gap-2 rounded-full border border-white/50 px-2.5 py-0.5 font-medium text-muted-foreground dark:border-white/10">
              <span>
                Min: <strong className="font-mono tabular text-foreground">{stats.min}</strong>
              </span>
              <span className="opacity-30">|</span>
              <span>
                Max: <strong className="font-mono tabular text-foreground">{stats.max}</strong>
              </span>
            </div>
          )}
        </div>
      </div>

      {/* Chart Canvas */}
      <div className="relative z-10 px-1 pt-2">
        {data.length === 0 ? (
          <div className="flex h-44 items-center justify-center text-sm text-muted-foreground">
            {pick(lang, { uz: "Bu davr uchun ma'lumot yo'q", ru: "Нет данных за период", en: "No data for this period" })}
          </div>
        ) : (
          <div className="h-44 w-full">
            <ResponsiveContainer width="100%" height="100%">
              <LineChart data={data} margin={{ top: 8, right: 12, left: -16, bottom: 0 }}>
                <defs>
                  {/* Translucent baseline corridor gradient fill */}
                  <linearGradient id={`corridor-grad-${series.param}`} x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor={theme.corridor} stopOpacity={0.24} />
                    <stop offset="50%" stopColor={theme.corridor} stopOpacity={0.12} />
                    <stop offset="100%" stopColor={theme.corridor} stopOpacity={0.03} />
                  </linearGradient>

                  {/* Deviated range glowing aura gradient */}
                  <linearGradient id={`dev-grad-${series.param}`} x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor={theme.deviation} stopOpacity={0.28} />
                    <stop offset="50%" stopColor={theme.deviation} stopOpacity={0.14} />
                    <stop offset="100%" stopColor={theme.deviation} stopOpacity={0.04} />
                  </linearGradient>
                </defs>

                <CartesianGrid strokeDasharray="3 3" vertical={false} stroke={theme.grid} />
                <XAxis
                  dataKey="label"
                  tick={{ fontSize: 10, fill: theme.tick }}
                  interval="preserveStartEnd"
                  tickLine={false}
                  axisLine={{ stroke: theme.axis }}
                  minTickGap={28}
                />
                <YAxis
                  domain={["auto", "auto"]}
                  tick={{ fontSize: 10, fill: theme.tick }}
                  tickLine={false}
                  axisLine={false}
                  width={42}
                />

                <Tooltip
                  content={
                    <GlassTooltip
                      lang={lang}
                      meta={meta}
                      baselineLow={series.baseline_low}
                      baselineHigh={series.baseline_high}
                      baselineMedian={series.baseline_median}
                    />
                  }
                  cursor={{ stroke: theme.axis, strokeWidth: 1, strokeDasharray: "3 3" }}
                />

                {/* Translucent corridor fill */}
                {series.baseline_low !== null && series.baseline_high !== null && (
                  <ReferenceArea
                    y1={series.baseline_low}
                    y2={series.baseline_high}
                    fill={`url(#corridor-grad-${series.param})`}
                    strokeOpacity={0}
                  />
                )}

                {/* Translucent corridor specular dashed boundaries */}
                {series.baseline_high !== null && (
                  <ReferenceLine
                    y={series.baseline_high}
                    stroke={theme.corridor}
                    strokeDasharray="4 4"
                    strokeOpacity={0.4}
                  />
                )}
                {series.baseline_low !== null && (
                  <ReferenceLine
                    y={series.baseline_low}
                    stroke={theme.corridor}
                    strokeDasharray="4 4"
                    strokeOpacity={0.4}
                  />
                )}

                {/* Deviated ranges visual light & glowing aura */}
                {activeDeviations.map((dev) => (
                  <ReferenceArea
                    key={dev.id}
                    x1={dev.startX}
                    x2={dev.endX}
                    fill={`url(#dev-grad-${series.param})`}
                    stroke={theme.deviation}
                    strokeOpacity={0.4}
                    strokeDasharray="2 2"
                  />
                ))}

                {/* Luminous curve layer 1: background ambient glow aura */}
                <Line
                  type="monotone"
                  dataKey="value"
                  stroke={lineColor}
                  strokeWidth={6}
                  strokeOpacity={0.24}
                  dot={false}
                  activeDot={false}
                  connectNulls={false}
                  isAnimationActive={false}
                />

                {/* Luminous curve layer 2: foreground crisp specular curve */}
                <Line
                  type="monotone"
                  dataKey="value"
                  stroke={lineColor}
                  strokeWidth={2.4}
                  dot={(props: unknown) => {
                    const p = props as { cx?: number; cy?: number; payload?: { value?: number | null } };
                    if (!p || p.cx === undefined || p.cy === undefined || p.payload?.value === null || p.payload?.value === undefined) {
                      return <svg key="empty-dot" />;
                    }
                    const val = p.payload.value;
                    const isDeviated =
                      (series.baseline_low !== null && val < series.baseline_low) ||
                      (series.baseline_high !== null && val > series.baseline_high);

                    if (isDeviated) {
                      return (
                        <g key={`dev-dot-${p.cx}-${p.cy}`}>
                          <circle cx={p.cx} cy={p.cy} r={6} fill={theme.deviation} opacity={0.35} />
                          <circle cx={p.cx} cy={p.cy} r={3} fill={theme.deviation} stroke="#ffffff" strokeWidth={1.5} />
                        </g>
                      );
                    }
                    return <svg key={`norm-dot-${p.cx}-${p.cy}`} />;
                  }}
                  activeDot={{
                    r: 5,
                    fill: lineColor,
                    stroke: "#ffffff",
                    strokeWidth: 2,
                  }}
                  connectNulls={false}
                  isAnimationActive={false}
                />
              </LineChart>
            </ResponsiveContainer>
          </div>
        )}
      </div>
    </div>
  );
}
