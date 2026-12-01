import React, { useState } from "react";
import { Link, NavLink, Outlet, useLocation, useNavigate } from "react-router";
import {
  ArrowRight,
  ClipboardList,
  LogOut,
  Menu,
  Radio,
  Siren,
  User,
  Users,
  Watch,
  WifiOff,
} from "lucide-react";
import { Brand } from "@/components/app/brand";
import { LangSwitcher, ThemeToggle } from "@/components/app/prefs-controls";
import { DemoBanner } from "@/components/app/states";
import { Avatar, AvatarFallback } from "@/components/ui/avatar";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { Sheet, SheetContent, SheetTitle } from "@/components/ui/sheet";
import { pick } from "@/i18n";
import { t } from "@/i18n/clinic";
import { initials } from "@/lib/format";
import { usePrefs } from "@/lib/prefs";
import { cn } from "@/lib/utils";
import { useClinicData, useClinicSession } from "./session";

interface NavItem {
  to: string;
  end?: boolean;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
  count?: number;
  tone?: "risk" | "attention";
}

function useNavItems(): NavItem[] {
  const { lang } = usePrefs();
  const { user } = useClinicSession();
  const { patients, activeSos } = useClinicData();
  const redCount = patients.filter((p) => p.level === "red").length;
  const openTasks = patients.filter((p) => p.open_task && p.open_task.status !== "done").length;
  return [
    { to: "/doctor", end: true, label: pick(lang, { uz: "Bemorlar", ru: "Пациенты", en: "Patients" }), icon: Users, count: redCount, tone: "risk" },
    {
      to: "/doctor/tasks",
      label: user?.role === "nurse"
        ? pick(lang, { uz: "Patronaj", ru: "Патронаж", en: "Patrol" })
        : pick(lang, { uz: "Vazifalar", ru: "Задачи", en: "Tasks" }),
      icon: ClipboardList,
      count: openTasks,
      tone: "attention",
    },
    { to: "/doctor/sos", label: pick(lang, { uz: "SOS dispetcher", ru: "SOS-диспетчер", en: "SOS dispatch" }), icon: Siren, count: activeSos.length, tone: "risk" },
    { to: "/doctor/devices", label: pick(lang, { uz: "Qurilmalar", ru: "Устройства", en: "Devices" }), icon: Watch },
    { to: "/doctor/profile", label: pick(lang, { uz: "Profil", ru: "Профиль", en: "Profile" }), icon: User },
  ];
}

function NavList({ onNavigate }: { onNavigate?: () => void }) {
  const items = useNavItems();
  return (
    <nav className="flex flex-col gap-1">
      {items.map(({ to, end, label, icon: Icon, count, tone }) => (
        <NavLink
          key={to}
          to={to}
          end={end}
          onClick={onNavigate}
          className={({ isActive }) =>
            cn(
              "group relative flex items-center gap-3 rounded-xl px-3.5 py-2.5 text-sm font-medium transition-all duration-200",
              isActive
                ? "bg-primary/15 text-primary border border-primary/30 shadow-xs font-semibold backdrop-blur-md dark:bg-primary/20"
                : "text-muted-foreground hover:bg-white/50 dark:hover:bg-white/5 hover:text-foreground border border-transparent hover:border-white/20",
            )
          }
        >
          <Icon className="size-4 shrink-0 transition-transform group-hover:scale-110" />
          <span className="flex-1 truncate">{label}</span>
          {!!count && (
            <span
              className={cn(
                "tabular min-w-5 rounded-full px-2 py-0.5 text-center text-[11px] leading-4 font-semibold shadow-xs",
                tone === "risk" ? "bg-risk text-white liquid-glow-rose" : "bg-attention-soft text-attention-ink border border-attention/30",
              )}
            >
              {count}
            </span>
          )}
        </NavLink>
      ))}
    </nav>
  );
}

function RealtimeIndicator() {
  const { lang } = usePrefs();
  const { realtime } = useClinicData();
  const label =
    realtime === "live"
      ? pick(lang, { uz: "Real vaqt ulanishi faol", ru: "Онлайн-обновления активны", en: "Live updates on" })
      : realtime === "demo"
        ? pick(lang, { uz: "Demo ma'lumotlar", ru: "Демо-данные", en: "Demo data" })
        : pick(lang, { uz: "Har daqiqada yangilanadi", ru: "Обновление раз в минуту", en: "Refreshing every minute" });
  return (
    <div className="text-muted-foreground flex items-center gap-2 text-xs">
      <span className={cn("size-2 rounded-full", realtime === "live" ? "bg-good animate-pulse liquid-glow-emerald" : realtime === "demo" ? "bg-attention" : "bg-nodata")} />
      {label}
    </div>
  );
}

function SosAlertBar() {
  const { lang } = usePrefs();
  const { activeSos, sosStale } = useClinicData();
  const location = useLocation();
  if (location.pathname.startsWith("/doctor/sos")) return null;

  if (sosStale && activeSos.length === 0) {
    return (
      <div className="liquid-glass-warning text-attention-ink relative z-20 flex items-center gap-3 border-b px-4 py-2 text-sm shadow-xs backdrop-blur-xl">
        <WifiOff className="size-4 shrink-0" />
        {pick(lang, {
          uz: "SOS serveri bilan aloqa yo'q — yangi favqulodda chaqiruvlar ko'rinmasligi mumkin.",
          ru: "Нет связи с SOS-сервером — новые экстренные вызовы могут быть не видны.",
          en: "SOS server unreachable — new emergency calls may not be visible.",
        })}
      </div>
    );
  }
  if (activeSos.length === 0) return null;
  const raised = activeSos.filter((e) => e.status === "raised").length;
  return (
    <div role="alert" className="liquid-glass-danger liquid-glow-rose relative z-20 flex flex-wrap items-center gap-3 border-b border-rose-500/40 px-4 py-2.5 text-sm text-rose-950 dark:text-rose-100 backdrop-blur-2xl">
      <span className="relative flex size-2.5">
        <span className="absolute inline-flex size-full animate-ping rounded-full bg-rose-500 opacity-75" />
        <span className="relative inline-flex size-2.5 rounded-full bg-rose-600" />
      </span>
      <Siren className="text-rose-600 dark:text-rose-400 size-4 shrink-0 animate-bounce" />
      <span className="flex-1 font-semibold">
        {pick(lang, {
          uz: `Faol SOS: ${activeSos.length} ta favqulodda holat`,
          ru: `Активные SOS: ${activeSos.length}`,
          en: `Active SOS: ${activeSos.length} emergencies`,
        })}
        {raised > 0 && (
          <Badge className="ml-2 bg-rose-600 text-white border-0 shadow-xs">{pick(lang, { uz: `${raised} ta yangi`, ru: `${raised} новых`, en: `${raised} new` })}</Badge>
        )}
      </span>
      <Button size="sm" variant="destructive" className="h-7 liquid-glow-rose border border-rose-300/40 font-medium" asChild>
        <Link to="/doctor/sos">
          {pick(lang, { uz: "Dispetcherni ochish", ru: "Открыть диспетчер", en: "Open dispatcher" })}
          <ArrowRight />
        </Link>
      </Button>
    </div>
  );
}

function UserMenu() {
  const { lang } = usePrefs();
  const { user, logout } = useClinicSession();
  const navigate = useNavigate();
  const name = user?.full_name || "—";
  const roleLabel = user?.role === "nurse" ? t("role.nurse", lang) : user?.role === "doctor" ? t("role.doctor", lang) : user?.role ?? "";
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button variant="ghost" className="liquid-glass-pill h-9 gap-2 px-1.5 hover:bg-white/70 dark:hover:bg-white/10 sm:px-2.5">
          <Avatar className="size-7 ring-1 ring-white/60 dark:ring-white/20">
            <AvatarFallback className="bg-primary/10 text-primary font-semibold">{initials(name)}</AvatarFallback>
          </Avatar>
          <span className="hidden max-w-36 truncate text-sm font-medium md:inline">{name}</span>
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="liquid-glass w-56 border-white/30 dark:border-white/15 backdrop-blur-2xl">
        <DropdownMenuLabel className="flex flex-col">
          <span className="truncate">{name}</span>
          <span className="text-muted-foreground text-xs font-normal">{roleLabel}</span>
        </DropdownMenuLabel>
        <DropdownMenuSeparator className="bg-white/20 dark:bg-white/10" />
        <DropdownMenuItem onSelect={() => navigate("/doctor/profile")}>
          <User />
          {pick(lang, { uz: "Profil", ru: "Профиль", en: "Profile" })}
        </DropdownMenuItem>
        <DropdownMenuItem variant="destructive" onSelect={() => logout()}>
          <LogOut />
          {pick(lang, { uz: "Tizimdan chiqish", ru: "Выйти", en: "Sign out" })}
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}

export function ClinicLayout() {
  const { lang } = usePrefs();
  const { isDemo, logout } = useClinicSession();
  const { activeSos } = useClinicData();
  const [menuOpen, setMenuOpen] = useState(false);
  const subtitle = pick(lang, { uz: "Klinik ish stansiyasi", ru: "Клиническая станция", en: "Clinical workstation" });

  return (
    <div className="relative flex min-h-dvh bg-background text-foreground overflow-x-hidden">
      {/* VisionOS ambient glow effects for Liquid Glass depth */}
      <div className="pointer-events-none fixed inset-0 z-0 overflow-hidden">
        <div className="animate-orb absolute -top-32 -left-32 h-96 w-96 rounded-full bg-cyan-500/10 blur-[110px] dark:bg-cyan-500/15" />
        <div className="animate-orb-reverse absolute top-1/3 -right-32 h-[30rem] w-[30rem] rounded-full bg-teal-500/10 blur-[130px] dark:bg-teal-500/12" />
        <div className="animate-orb-diagonal absolute -bottom-36 left-1/3 h-[28rem] w-[28rem] rounded-full bg-indigo-500/10 blur-[120px] dark:bg-indigo-500/12" />
        {activeSos.length > 0 && (
          <div className="absolute top-10 right-1/4 h-80 w-80 rounded-full bg-rose-500/20 blur-[100px] animate-pulse" />
        )}
      </div>

      {/* Desktop sidebar */}
      <aside className="liquid-glass sticky top-0 hidden h-dvh w-64 shrink-0 flex-col border-r border-white/30 dark:border-white/10 lg:flex z-20 backdrop-blur-2xl">
        <div className="flex h-16 items-center px-5 border-b border-white/20 dark:border-white/10">
          <Link to="/doctor" className="transition-transform hover:scale-[1.02]">
            <Brand subtitle={subtitle} />
          </Link>
        </div>
        <div className="flex-1 overflow-y-auto px-3 py-3">
          <NavList />
        </div>
        <div className="border-t border-white/20 dark:border-white/10 p-4 bg-white/10 dark:bg-black/10 backdrop-blur-sm">
          <RealtimeIndicator />
        </div>
      </aside>

      {/* Mobile navigation */}
      <Sheet open={menuOpen} onOpenChange={setMenuOpen}>
        <SheetContent side="left" className="liquid-glass w-72 p-0 border-r border-white/30 dark:border-white/10 backdrop-blur-2xl z-50">
          <SheetTitle className="sr-only">Menu</SheetTitle>
          <div className="flex h-16 items-center px-5 border-b border-white/20 dark:border-white/10">
            <Brand subtitle={subtitle} />
          </div>
          <div className="px-3 py-3">
            <NavList onNavigate={() => setMenuOpen(false)} />
          </div>
          <div className="mt-auto border-t border-white/20 dark:border-white/10 p-4 bg-white/10 dark:bg-black/10 backdrop-blur-sm">
            <RealtimeIndicator />
          </div>
        </SheetContent>
      </Sheet>

      <div className="relative z-10 flex min-w-0 flex-1 flex-col">
        {isDemo && (
          <DemoBanner
            title={t("demo.banner_title", lang)}
            text={t("demo.banner_text", lang)}
            actionLabel={pick(lang, { uz: "Demodan chiqish", ru: "Выйти из демо", en: "Exit demo" })}
            onExit={logout}
          />
        )}
        <header className="liquid-glass sticky top-0 z-30 flex h-14 items-center gap-2 border-b border-white/30 dark:border-white/10 px-3 backdrop-blur-2xl sm:px-5">
          <Button variant="ghost" size="icon" className="liquid-glass-pill lg:hidden" onClick={() => setMenuOpen(true)} aria-label={t("nav.menu_open", lang)}>
            <Menu />
          </Button>
          <Link to="/doctor" className="lg:hidden">
            <Brand />
          </Link>
          <div className="ml-auto flex items-center gap-1.5">
            {activeSos.length > 0 && (
              <Button size="sm" variant="destructive" className="mr-1 hidden sm:inline-flex liquid-glow-rose liquid-shimmer border border-rose-300/40" asChild>
                <Link to="/doctor/sos">
                  <Radio className="animate-pulse" />
                  SOS · {activeSos.length}
                </Link>
              </Button>
            )}
            <LangSwitcher />
            <ThemeToggle />
            <UserMenu />
          </div>
        </header>
        <SosAlertBar />
        <main className="mx-auto w-full max-w-7xl flex-1 px-4 py-6 sm:px-6 lg:px-8">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
