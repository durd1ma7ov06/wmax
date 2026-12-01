import { usePrefs } from "@/lib/prefs";

/** Recharts takes SVG presentation attributes, so chart chrome gets concrete colours per theme. */
export function useChartTheme() {
  const { theme } = usePrefs();
  const dark = theme === "dark";
  return {
    dark,
    grid: dark ? "rgba(255, 255, 255, 0.07)" : "rgba(15, 23, 42, 0.07)",
    axis: dark ? "rgba(255, 255, 255, 0.16)" : "rgba(15, 23, 42, 0.16)",
    tick: dark ? "#94a3b8" : "#64748b",
    tooltipBg: dark ? "rgba(15, 23, 42, 0.88)" : "rgba(255, 255, 255, 0.9)",
    tooltipBorder: dark ? "rgba(255, 255, 255, 0.18)" : "rgba(255, 255, 255, 0.75)",
    tooltipText: dark ? "#f8fafc" : "#0f172a",
    corridor: dark ? "#10b981" : "#059669",
    corridorFillStart: dark ? "rgba(16, 185, 129, 0.25)" : "rgba(5, 150, 105, 0.18)",
    corridorFillMid: dark ? "rgba(16, 185, 129, 0.12)" : "rgba(5, 150, 105, 0.08)",
    corridorFillEnd: dark ? "rgba(16, 185, 129, 0.03)" : "rgba(5, 150, 105, 0.02)",
    deviation: "#f43f5e",
    deviationGlow: "rgba(244, 63, 94, 0.5)",
    deviationFillStart: dark ? "rgba(244, 63, 94, 0.3)" : "rgba(244, 63, 94, 0.22)",
    deviationFillEnd: dark ? "rgba(244, 63, 94, 0.05)" : "rgba(244, 63, 94, 0.02)",
    specularHighlight: dark ? "rgba(255, 255, 255, 0.25)" : "rgba(255, 255, 255, 0.9)",
  };
}
