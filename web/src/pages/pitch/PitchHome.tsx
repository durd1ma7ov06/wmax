import React, { useEffect, useRef, useState } from 'react';
import {
  Award,
  Bot,
  CalendarRange,
  Check,
  ChevronDown,
  ChevronLeft,
  Code2,
  Globe,
  Lightbulb,
  Map as MapIcon,
  MonitorSmartphone,
  Play,
  Stethoscope,
  TriangleAlert,
  Users,
  Watch,
} from 'lucide-react';
import type { Lang } from '../../i18n';
import { AI_TOOLS, LINKS, PITCH, SECTION_IDS, TEAM, TECH, WATCH_FACES } from './content';
import { PitchChat } from './PitchChat';
import './pitch.css';

interface PitchPageProps {
  lang: Lang;
  onLangChange: (lang: Lang) => void;
  onNavigate: (route: string) => void;
}

const LANGS: Lang[] = ['uz', 'ru', 'en'];
const CONTACT_ID = 'aloqa';
const SECTION_ICONS = [TriangleAlert, Lightbulb, Users, Award, MapIcon, CalendarRange];

/** Fixed VisionOS liquid-glass navbar shared by the home page and /demo. */
export const PitchTopBar: React.FC<PitchPageProps & { page: 'home' | 'demo'; current?: number; onSection?: (id: string) => void }> = ({
  lang,
  onLangChange,
  onNavigate,
  page,
  current,
  onSection,
}) => {
  const p = PITCH[lang];
  const links = [...SECTION_IDS.map((id, i) => ({ id, label: p.sections[i].label })), { id: CONTACT_ID, label: p.contact }];
  const go = (id: string) => (onSection ? onSection(id) : onNavigate(`/aifu#${id}`));

  return (
    <header className="fixed top-0 inset-x-0 z-50 px-3 sm:px-6 pt-3">
      <div className="liquid-glass-dock rounded-2xl max-w-6xl mx-auto px-3 sm:px-4 border border-white/20 shadow-2xl backdrop-blur-2xl">
        <div className="h-14 flex items-center justify-between gap-3">
          <div className="flex items-center gap-2">
            <button
              onClick={() => onNavigate('/')}
              className="text-xs text-white/70 hover:text-white px-2.5 py-1 rounded-lg liquid-glass-pill transition hidden sm:inline-block border border-white/10"
              title={lang === 'ru' ? 'Главная' : lang === 'en' ? 'Home' : 'Bosh sahifa'}
            >
              {lang === 'ru' ? 'Главная' : lang === 'en' ? 'Home' : 'Bosh sahifa'}
            </button>
            <button onClick={() => (onSection ? onSection(SECTION_IDS[0]) : onNavigate('/aifu'))} className="text-xl font-extrabold tracking-tight shrink-0 flex items-center gap-1.5 text-white">
              <span>WMAX</span>
              <span className="text-[10px] font-mono px-2 py-0.5 rounded-full bg-emerald-400/20 text-emerald-300 border border-emerald-400/35 font-bold shadow-sm">
                PITCH
              </span>
            </button>
          </div>
          <nav className="hidden lg:flex items-center gap-1 min-w-0">
            {links.map((l, i) => (
              <button
                key={l.id}
                onClick={() => go(l.id)}
                className={`px-3 py-1.5 rounded-xl text-sm font-semibold transition whitespace-nowrap ${current === i ? 'liquid-glass-pill text-white border-white/25 bg-white/15 shadow-sm' : 'text-white/65 hover:text-white hover:bg-white/10'}`}
              >
                {l.label}
              </button>
            ))}
          </nav>
          <div className="flex items-center gap-2.5 shrink-0">
            <div className="liquid-glass-pill rounded-xl p-0.5 flex border border-white/15">
              {LANGS.map((l) => (
                <button
                  key={l}
                  onClick={() => onLangChange(l)}
                  className={`px-2.5 py-1 rounded-lg text-[11px] font-bold uppercase transition ${lang === l ? 'bg-white/90 text-slate-900 shadow-sm' : 'text-white/70 hover:text-white'}`}
                >
                  {l}
                </button>
              ))}
            </div>
            <button
              onClick={() => onNavigate(page === 'demo' ? '/aifu' : '/demo')}
              className="px-4 py-2 rounded-xl bg-gradient-to-r from-emerald-400 via-teal-400 to-emerald-300 text-slate-950 text-sm font-bold flex items-center gap-1.5 hover:from-emerald-300 hover:to-teal-200 shadow-lg shadow-emerald-500/25 active:scale-95 transition-all"
            >
              {page === 'demo' ? <ChevronLeft className="w-4 h-4" /> : <Play className="w-4 h-4 fill-current" />}
              <span>{page === 'demo' ? 'Pitch Day' : p.demo}</span>
            </button>
          </div>
        </div>
        <nav className="lg:hidden flex gap-1.5 overflow-x-auto pb-2 -mx-1 px-1 no-scrollbar">
          {links.map((l, i) => (
            <button
              key={l.id}
              onClick={() => go(l.id)}
              className={`shrink-0 px-2.5 py-1 rounded-lg text-xs font-semibold transition ${current === i ? 'liquid-glass-pill text-white border-white/25' : 'text-white/65'}`}
            >
              {l.label}
            </button>
          ))}
        </nav>
      </div>
    </header>
  );
};

const Chip: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <span className="liquid-glass-pill rounded-lg px-2 py-0.5 text-[10px] sm:text-xs font-semibold text-white/90 border border-white/15 shadow-sm">{children}</span>
);

const Stat: React.FC<{ value: string; label: string; tone?: string }> = ({ value, label, tone = 'text-emerald-300' }) => (
  <>
    <div className={`text-xl sm:text-3xl font-extrabold font-mono leading-none drop-shadow-[0_2px_12px_rgba(16,185,129,0.3)] ${tone}`}>{value}</div>
    <div className="text-[11px] sm:text-sm text-white/70 mt-1 leading-tight font-medium">{label}</div>
  </>
);

const Head: React.FC<{ icon?: React.ElementType; title: string; kicker?: string }> = ({ icon: I, title, kicker }) => (
  <div className="flex items-center gap-1.5">
    {I && <I className="w-4 h-4 text-emerald-300 shrink-0" />}
    {kicker && <span className="text-[10px] sm:text-xs font-mono text-emerald-300 font-bold">{kicker}</span>}
    <span className="text-sm sm:text-lg font-bold leading-tight text-white">{title}</span>
  </div>
);

const Note: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div className="text-[11px] sm:text-sm text-white/70 mt-1 leading-snug">{children}</div>
);

/**
 * The pieces of one section, each shown as its own liquid-glass card around the watch.
 * Order: left column top to bottom, then right column top to bottom.
 */
function sectionPieces(index: number, lang: Lang): { key: string; node: React.ReactNode; hot?: boolean }[] {
  const p = PITCH[lang];
  const stepIcons = [Watch, Stethoscope, Users];
  switch (index) {
    case 0:
      return [
        { key: 'days', node: <Stat value="30" label={p.problemDays} tone="text-rose-300 drop-shadow-[0_2px_12px_rgba(244,63,94,0.35)]" /> },
        ...p.problemStats.map((s) => ({ key: s.value, node: <Stat value={s.value} label={s.label} tone="text-rose-300 drop-shadow-[0_2px_12px_rgba(244,63,94,0.35)]" /> })),
      ];
    case 1:
      return [
        ...p.solutionSteps.map((s, i) => ({ key: s.title, node: (<><Head icon={stepIcons[i]} title={s.title} /><Note>{s.note}</Note></>) })),
        { key: 'ai', node: (<><Head icon={Bot} title="AI" /><Note>{p.solutionAi}</Note></>) },
      ];
    case 2:
      return [
        ...TEAM.map((m) => ({
          key: m.name,
          node: (
            <>
              <div className="flex items-center gap-2">
                <div className="w-8 h-8 shrink-0 rounded-xl bg-gradient-to-br from-emerald-400 via-teal-400 to-sky-400 text-slate-950 text-xs font-extrabold flex items-center justify-center shadow-md">
                  {m.name.split(' ').map((w) => w[0]).join('')}
                </div>
                <div className="min-w-0">
                  <div className="text-sm font-bold leading-tight text-white">{m.name}</div>
                  <div className="text-[11px] text-emerald-300 leading-tight font-medium">{m.role[lang]}</div>
                </div>
              </div>
              <Note>{m.skills.join(' · ')}</Note>
            </>
          ),
        })),
        {
          key: 'tech',
          node: (
            <>
              <Head title={p.techLabel} />
              <div className="flex flex-wrap gap-1 mt-1.5">
                {TECH.map((t) => (
                  <Chip key={t}>{t}</Chip>
                ))}
              </div>
            </>
          ),
        },
        {
          key: 'links',
          node: (
            <div className="flex flex-col gap-1">
              <a href={LINKS.github} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1.5 text-xs font-semibold hover:text-emerald-300 transition-colors">
                <Code2 className="w-3.5 h-3.5 text-emerald-400" /> GitHub
              </a>
              <a href={LINKS.telegramBot} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1.5 text-xs font-semibold hover:text-emerald-300 transition-colors">
                <Bot className="w-3.5 h-3.5 text-emerald-400" /> Telegram bot
              </a>
              <a href={LINKS.doctorDemo} className="inline-flex items-center gap-1.5 text-xs font-semibold hover:text-emerald-300 transition-colors">
                <MonitorSmartphone className="w-3.5 h-3.5 text-emerald-400" /> {p.prototype}
              </a>
            </div>
          ),
        },
      ];
    case 3:
      return p.why.map((w) => ({ key: w.value, node: <Stat value={w.value} label={w.label} /> }));
    case 4:
      return p.roadmap.map((r, i) => ({
        key: r.title,
        hot: r.state === 'now',
        node: (
          <>
            <div className="flex items-center justify-between gap-1">
              <Head kicker={`0${i + 1}`} title={r.title} />
              {r.state === 'done' && <Check className="w-4 h-4 text-emerald-300 shrink-0" />}
              {r.state === 'now' && <span className="text-[9px] font-bold uppercase bg-gradient-to-r from-emerald-400 to-teal-300 text-slate-950 rounded-full px-2 py-0.5 shrink-0 shadow-sm">{p.nowLabel}</span>}
            </div>
            <Note>{r.note}</Note>
          </>
        ),
      }));
    default:
      return [
        ...p.plan.map((s, i) => ({ key: s.title, node: (<><Head kicker={`0${i + 1}`} title={s.title} /><Note>{s.note}</Note></>) })),
        {
          key: 'ai-tools',
          node: (
            <>
              <Head icon={Bot} title={p.aiLabel} />
              <div className="flex flex-wrap gap-1 mt-1.5">
                {AI_TOOLS.map((t) => (
                  <Chip key={t}>{t}</Chip>
                ))}
              </div>
            </>
          ),
        },
      ];
  }
}

/* Slot angles (degrees, screen coordinates: negative is up) for n cards around the watch. */
const SLOTS: Record<number, number[]> = {
  2: [180, 0],
  3: [-150, 150, 0],
  4: [-150, 150, -30, 30],
  5: [-145, 180, 145, -30, 30],
  6: [-142, 180, 142, -38, 0, 38],
};

/**
 * Scroll-driven presentation: the page is one tall track with a sticky stage.
 * Each section's pieces sit around the watch; scrolling swings them round the
 * watch and out while the next section's pieces swing in from the other side.
 */
export const PitchHome: React.FC<PitchPageProps> = ({ lang, onLangChange, onNavigate }) => {
  const p = PITCH[lang];
  const count = SECTION_IDS.length;
  const [active, setActive] = useState(0);
  const [atContact, setAtContact] = useState(false);
  const [started, setStarted] = useState(false);
  const trackRef = useRef<HTMLDivElement>(null);
  const stageRef = useRef<HTMLDivElement>(null);
  const watchRef = useRef<HTMLDivElement>(null);
  const headRef = useRef<HTMLDivElement>(null);

  const scrollToId = (id: string, smooth = true) => {
    const el = document.getElementById(id);
    if (!el) return;
    window.scrollTo({ top: el.getBoundingClientRect().top + window.scrollY, behavior: smooth ? 'smooth' : 'auto' });
    window.history.replaceState(null, '', `/aifu#${id}`);
  };

  // Let the page settle on a section instead of stopping between two.
  useEffect(() => {
    const root = document.documentElement;
    root.style.scrollSnapType = 'y proximity';
    return () => {
      root.style.scrollSnapType = '';
    };
  }, []);

  // Arriving from /demo with "/#section": jump straight there.
  useEffect(() => {
    const id = window.location.hash.slice(1);
    if (!id) return;
    const t = window.setTimeout(() => scrollToId(id, false), 50);
    return () => window.clearTimeout(t);
  }, []);

  useEffect(() => {
    const track = trackRef.current;
    const stage = stageRef.current;
    if (!track || !stage) return;
    let raf = 0;
    let shown = -1;
    let lastActive = -1;
    let lastContact: boolean | null = null;
    let lastStarted: boolean | null = null;

    const tick = () => {
      const vh = window.innerHeight;
      const top = track.getBoundingClientRect().top;
      const target = Math.min(count - 1, Math.max(0, -top / vh));
      shown = shown < 0 ? target : shown + (target - shown) * 0.2;
      if (Math.abs(target - shown) < 0.001) shown = target;

      const idx = Math.round(shown);
      if (idx !== lastActive) {
        lastActive = idx;
        setActive(idx);
      }
      const contact = top + track.offsetHeight < vh * 0.6;
      if (contact !== lastContact) {
        lastContact = contact;
        setAtContact(contact);
      }
      const isStarted = target > 0.15;
      if (isStarted !== lastStarted) {
        lastStarted = isStarted;
        setStarted(isStarted);
      }

      // -0.5..0.5 inside the current section; 0 when it is centred.
      const delta = shown - idx;
      // Fully visible around the centre of a section, gone at the hand-over point.
      const fade = Math.min(1, Math.max(0, (0.5 - Math.abs(delta)) / 0.3));
      const w = stage.clientWidth;
      const h = stage.clientHeight;
      const mobile = w < 640;
      const watchW = watchRef.current?.offsetWidth ?? 120;
      const cardW = mobile ? Math.max(118, Math.min(180, (w - watchW) / 2 - 4)) : Math.min(250, w * 0.24);
      const rx = Math.min(w / 2 - cardW / 2 - 2, watchW / 2 + cardW / 2 + 150);
      const ry = h * (mobile ? 0.36 : 0.4);

      stage.querySelectorAll<HTMLElement>('[data-slot]').forEach((el) => {
        const slot = (Number(el.dataset.slot) * Math.PI) / 180;
        // Swing along the orbit: pieces leave clockwise and arrive from the other side.
        const a = slot - delta * 1.6;
        let x = Math.cos(a) * rx;
        if (mobile) x = Math.sign(Math.cos(slot)) * rx * (0.7 + 0.3 * Math.abs(Math.cos(a)));
        const y = Math.sin(a) * ry;
        el.style.width = `${cardW}px`;
        el.style.transform = `translate(-50%, -50%) translate(${x}px, ${y}px) scale(${0.85 + 0.15 * fade})`;
        el.style.opacity = String(fade);
        el.style.pointerEvents = fade > 0.5 ? 'auto' : 'none';
      });
      if (headRef.current) {
        headRef.current.style.opacity = String(fade);
        headRef.current.style.transform = `translateY(${delta * -24}px)`;
      }
      if (watchRef.current) {
        watchRef.current.style.transform = `perspective(900px) rotateY(${Math.sin(shown * Math.PI) * 16}deg) rotateZ(${Math.sin(shown * 1.3) * 3}deg)`;
      }
      raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [count]);

  const faces = Array.from(new Set(WATCH_FACES));
  const Icon = SECTION_ICONS[active];
  const pieces = sectionPieces(active, lang);
  const slots = SLOTS[pieces.length] ?? SLOTS[4];

  return (
    <div className="pitch-root dark">
      {/* Ambient multi-color liquid glow orbs rotating in background */}
      <div className="pitch-blob b1" />
      <div className="pitch-blob b2" />
      <div className="pitch-blob b3" />
      <div className="pitch-blob b4" />

      <PitchTopBar lang={lang} onLangChange={onLangChange} onNavigate={onNavigate} page="home" current={atContact ? count : active} onSection={scrollToId} />

      <div ref={trackRef} className="relative" style={{ height: `${count * 100}svh` }}>
        {SECTION_IDS.map((id, i) => (
          <div key={id} id={id} aria-hidden className="absolute left-0 w-px h-px snap-start" style={{ top: `${i * 100}svh` }} />
        ))}

        <div className="sticky top-0 h-[100svh] flex flex-col max-w-6xl mx-auto px-2 sm:px-8 pt-[7.25rem] lg:pt-[5.75rem] pb-3 sm:pb-6">
          {/* Section name and its one sentence */}
          <div ref={headRef} className="text-center px-2" aria-live="polite">
            <div className="inline-flex items-center gap-2 liquid-glass-pill rounded-full px-4 py-1.5 text-emerald-300 text-xs font-bold uppercase tracking-wider border border-emerald-400/30 shadow-md backdrop-blur-xl">
              <Icon className="w-3.5 h-3.5" />
              <span className="font-mono">0{active + 1}</span>
              <span>{p.sections[active].label}</span>
            </div>
            <h1 className="text-lg sm:text-3xl font-extrabold tracking-tight leading-snug mt-2 max-w-3xl mx-auto text-white drop-shadow-sm">{p.sections[active].line}</h1>
          </div>

          {/* Watch in the middle, the section's pieces around it */}
          <div ref={stageRef} className="relative flex-1 min-h-[280px] mt-2">
            <div className="pitch-ring absolute left-1/2 top-1/2 -translate-x-1/2 -translate-y-1/2" style={{ width: 'min(86%, 900px)', height: '78%' }} />
            <div className="pitch-watch absolute left-1/2 top-1/2 h-[50%] sm:h-[92%] max-h-[500px] aspect-[512/1105] z-10 pointer-events-none select-none" style={{ translate: '-50% -50%' }}>
              <div ref={watchRef} className="relative w-full h-full">
                {faces.map((src) => (
                  <img
                    key={src}
                    src={src}
                    alt=""
                    className="absolute inset-0 w-full h-full object-contain transition-opacity duration-700"
                    style={{ opacity: WATCH_FACES[active] === src ? 1 : 0 }}
                  />
                ))}
              </div>
            </div>
            {pieces.map((piece, i) => (
              <div
                key={`${active}-${piece.key}`}
                data-slot={slots[i]}
                className={`pitch-piece liquid-glass-card absolute left-1/2 top-1/2 z-20 rounded-2xl p-3 sm:p-4 border backdrop-blur-2xl transition-all duration-300 ${
                  piece.hot
                    ? 'active border-emerald-400/80 liquid-glow-emerald bg-emerald-500/20 text-white shadow-[0_0_35px_rgba(16,185,129,0.35)]'
                    : 'border-white/20 bg-slate-900/70 text-slate-100 shadow-[0_16px_40px_-10px_rgba(0,0,0,0.5)] hover:border-white/35'
                }`}
                style={{ opacity: 0 }}
              >
                {piece.node}
              </div>
            ))}
            {!started && (
              <div className="absolute -bottom-1 left-1/2 -translate-x-1/2 z-30 flex flex-col items-center text-[11px] text-white/60 animate-bounce pointer-events-none">
                {p.scrollHint}
                <ChevronDown className="w-4 h-4" />
              </div>
            )}
          </div>

          {/* Progress indicators in liquid glass style */}
          <div className="flex justify-center gap-2 pt-2">
            {SECTION_IDS.map((id, i) => (
              <button
                key={id}
                aria-label={p.sections[i].label}
                onClick={() => scrollToId(id)}
                className={`h-2 rounded-full transition-all duration-300 ${i === active ? 'w-8 bg-gradient-to-r from-emerald-400 to-teal-400 shadow-[0_0_12px_#34d399]' : 'w-2 bg-white/25 hover:bg-white/60'}`}
              />
            ))}
          </div>
        </div>
      </div>

      {/* Contact Section */}
      <footer id={CONTACT_ID} className="snap-end relative z-10 max-w-6xl mx-auto px-3 sm:px-8 pt-10 pb-28">
        <div className="liquid-glass-card rounded-3xl p-6 sm:p-8 flex flex-col md:flex-row md:items-center justify-between gap-5 border border-white/20 shadow-2xl backdrop-blur-2xl relative overflow-hidden">
          <div className="absolute -right-20 -bottom-20 w-64 h-64 bg-emerald-500/15 rounded-full blur-3xl pointer-events-none" />
          <div className="relative z-10">
            <h2 className="text-2xl font-extrabold tracking-tight text-white">{p.contact}</h2>
            <p className="text-white/70 text-sm mt-1">{p.contactLine}</p>
          </div>
          <div className="flex flex-wrap gap-2.5 relative z-10">
            <a href={LINKS.telegramBot} target="_blank" rel="noreferrer" className="px-5 py-2.5 rounded-xl bg-gradient-to-r from-emerald-400 via-teal-400 to-emerald-300 text-slate-950 font-bold inline-flex items-center gap-2 shadow-lg shadow-emerald-500/25 hover:shadow-emerald-400/40 hover:scale-[1.02] active:scale-95 transition-all">
              <Bot className="w-4 h-4" /> @WMAX_uz_bot
            </a>
            <a href={LINKS.github} target="_blank" rel="noreferrer" className="liquid-glass-pill px-4 py-2.5 rounded-xl font-bold inline-flex items-center gap-2 text-white/90 hover:text-white border border-white/20 hover:border-emerald-400/40 transition">
              <Code2 className="w-4 h-4 text-emerald-400" /> GitHub
            </a>
            <a href={LINKS.site} className="liquid-glass-pill px-4 py-2.5 rounded-xl font-bold inline-flex items-center gap-2 text-white/90 hover:text-white border border-white/20 hover:border-emerald-400/40 transition">
              <Globe className="w-4 h-4 text-emerald-400" /> wmax.boos.uz
            </a>
            <button onClick={() => onNavigate('/demo')} className="liquid-glass-pill px-4 py-2.5 rounded-xl font-bold inline-flex items-center gap-2 text-white/90 hover:text-white border border-white/20 hover:border-emerald-400/40 transition">
              <Play className="w-4 h-4 fill-current text-emerald-400" /> {p.demo}
            </button>
          </div>
        </div>
        <p className="text-center text-[11px] text-white/45 mt-6 font-mono">WMAX · Pitch Day 3.0</p>
      </footer>

      <PitchChat lang={lang} />
    </div>
  );
};
