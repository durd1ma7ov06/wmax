import React, { useRef, useState } from 'react';
import { Copy, ExternalLink, KeyRound } from 'lucide-react';
import type { Lang } from '../i18n';
import { DEMO_VIDEO, LINKS } from './pitch/content';
import { DEMO } from './pitch/demoContent';
import { PitchChat } from './pitch/PitchChat';
import { PitchTopBar } from './pitch/PitchHome';
import './pitch/pitch.css';

interface DemoPageProps {
  lang: Lang;
  onLangChange: (lang: Lang) => void;
  onNavigate: (route: string) => void;
}

export const DemoPage: React.FC<DemoPageProps> = ({ lang, onLangChange, onNavigate }) => {
  const d = DEMO[lang];
  const [copied, setCopied] = useState(false);
  const videoRef = useRef<HTMLVideoElement>(null);

  const seek = (t: string) => {
    const v = videoRef.current;
    if (!v) return;
    const [m, s] = t.split(':').map(Number);
    v.currentTime = m * 60 + s;
    void v.play().catch(() => undefined);
  };

  const origin = window.location.origin;
  const curl = `curl ${origin}/api/v1/health`;
  const isExternal = (href: string) => href.startsWith('http');

  return (
    <div className="pitch-root dark">
      {/* Ambient multi-color liquid glow rotating orbs */}
      <div className="pitch-blob b1" />
      <div className="pitch-blob b2" />
      <div className="pitch-blob b3" />
      <div className="pitch-blob b4" />

      <PitchTopBar lang={lang} onLangChange={onLangChange} onNavigate={onNavigate} page="demo" />

      <main className="relative z-10 max-w-6xl mx-auto px-4 sm:px-8 pt-[7.5rem] lg:pt-24 pb-28 space-y-6">
        {/* 6.1 Video Player Frame + 6.2 Description in Liquid Glass */}
        <section className="liquid-glass-card rounded-3xl p-3.5 sm:p-5 border border-white/20 shadow-[0_25px_65px_-15px_rgba(0,0,0,0.7)] backdrop-blur-2xl relative overflow-hidden group">
          {/* Ambient inner soft glow orbs */}
          <div className="absolute -top-32 -left-32 w-72 h-72 bg-emerald-500/15 rounded-full blur-3xl pointer-events-none" />
          <div className="absolute -bottom-32 -right-32 w-72 h-72 bg-sky-500/15 rounded-full blur-3xl pointer-events-none" />

          <div className="aspect-video w-full rounded-2xl overflow-hidden bg-black/95 border border-white/15 shadow-2xl relative">
            {DEMO_VIDEO.embedUrl ? (
              <iframe
                src={DEMO_VIDEO.embedUrl}
                title={d.videoTitle}
                className="w-full h-full"
                allow="autoplay; encrypted-media; picture-in-picture"
                allowFullScreen
              />
            ) : (
              <video
                ref={videoRef}
                src={DEMO_VIDEO.fileUrl}
                poster={DEMO_VIDEO.poster}
                controls
                preload="metadata"
                className="w-full h-full object-cover"
              />
            )}
          </div>

          <div className="px-1 sm:px-2 pt-5 pb-1 flex flex-col lg:flex-row lg:items-center gap-4 justify-between relative z-10">
            <div>
              <h1 className="text-xl sm:text-2xl font-extrabold tracking-tight text-white flex items-center gap-2">
                <span>{d.videoTitle}</span>
                <span className="text-[10px] font-mono px-2 py-0.5 rounded-full liquid-glass-pill text-emerald-300 border border-emerald-400/30">
                  Full HD
                </span>
              </h1>
              <p className="text-sm text-white/70 mt-1">{d.descLead}</p>
            </div>
            <div className="flex flex-wrap gap-2">
              {d.chapters.map((c) => (
                <button
                  key={c.t}
                  onClick={() => seek(c.t)}
                  className="liquid-glass-pill rounded-xl px-3 py-1.5 text-xs text-white/80 hover:text-white border border-white/15 hover:border-emerald-400/50 hover:bg-emerald-500/10 active:scale-95 transition-all shadow-sm flex items-center gap-1.5"
                >
                  <span className="font-mono text-emerald-400 font-bold">{c.t}</span>
                  <span>{c.text}</span>
                </button>
              ))}
            </div>
          </div>
        </section>

        {/* 6.3 Working Prototype Vitrina Cards */}
        <section>
          <div className="flex items-center gap-2 mb-3 px-1">
            <span className="w-2 h-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#34d399]" />
            <h2 className="text-xs uppercase tracking-widest text-emerald-300 font-extrabold">{d.protoTitle}</h2>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3.5">
            {d.protos.map((pr) => (
              <a
                key={pr.href}
                href={pr.href}
                target={isExternal(pr.href) ? '_blank' : undefined}
                rel={isExternal(pr.href) ? 'noreferrer' : undefined}
                className="liquid-glass-card rounded-2xl p-4 sm:p-5 flex items-center justify-between gap-3.5 border border-white/15 hover:border-emerald-400/60 bg-slate-900/60 hover:bg-emerald-500/10 hover:liquid-glow-emerald transition-all duration-300 group hover:-translate-y-1 shadow-lg"
              >
                <div>
                  <div className="font-bold text-base text-white group-hover:text-emerald-300 transition-colors">{pr.title}</div>
                  <div className="text-xs text-white/65 mt-1 leading-snug">{pr.desc}</div>
                </div>
                <div className="w-9 h-9 rounded-xl liquid-glass-pill flex items-center justify-center shrink-0 border border-white/15 group-hover:border-emerald-400/40 group-hover:bg-emerald-400/20 transition-all shadow-sm">
                  <ExternalLink className="w-4 h-4 text-emerald-400 group-hover:scale-110 transition-transform" />
                </div>
              </a>
            ))}
          </div>
        </section>

        {/* Optional: API access in Liquid Glass */}
        <div>
          <section className="liquid-glass-card rounded-3xl p-5 sm:p-6 border border-white/15 shadow-2xl backdrop-blur-2xl relative overflow-hidden">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-xl liquid-glass-pill flex items-center justify-center text-amber-300 border border-amber-400/30 bg-amber-500/10 shadow-sm">
                  <KeyRound className="w-4 h-4" />
                </div>
                <div>
                  <h2 className="font-extrabold text-base text-white">{d.apiTitle}</h2>
                  <p className="text-xs text-white/65 mt-0.5">{d.apiSub}</p>
                </div>
              </div>
              <div className="flex flex-wrap gap-2">
                {[
                  { label: 'Swagger', href: LINKS.apiDocs },
                  { label: 'ReDoc', href: LINKS.apiRedoc },
                  { label: 'OpenAPI', href: LINKS.openapi },
                ].map((l) => (
                  <a
                    key={l.href}
                    href={l.href}
                    target="_blank"
                    rel="noreferrer"
                    className="liquid-glass-pill rounded-xl px-3 py-1.5 text-xs font-semibold inline-flex items-center gap-1.5 text-white/85 hover:text-white hover:border-emerald-400/50 hover:bg-white/10 active:scale-95 transition-all border border-white/20 shadow-sm"
                  >
                    <span>{l.label}</span>
                    <ExternalLink className="w-3 h-3 text-emerald-400" />
                  </a>
                ))}
              </div>
            </div>

            <div className="mt-4 rounded-xl liquid-glass-input p-3.5 font-mono text-xs text-emerald-200 flex items-center justify-between gap-2 border border-white/15 bg-black/40 shadow-inner">
              <code className="break-all select-all">{curl}</code>
              <button
                onClick={() => {
                  navigator.clipboard
                    .writeText(curl)
                    .then(() => {
                      setCopied(true);
                      setTimeout(() => setCopied(false), 1500);
                    })
                    .catch(() => undefined);
                }}
                aria-label={d.copy}
                className="liquid-glass-pill px-3 py-1.5 rounded-lg shrink-0 text-white/80 hover:text-white border border-white/20 hover:border-emerald-400/40 active:scale-95 transition-all flex items-center gap-1.5"
              >
                {copied ? <span className="font-sans text-[11px] text-emerald-300 font-bold">{d.copied}</span> : <Copy className="w-3.5 h-3.5" />}
              </button>
            </div>
            <p className="text-[11px] text-white/50 mt-3 font-mono">{d.apiNote}</p>
          </section>
        </div>
      </main>

      <PitchChat lang={lang} />
    </div>
  );
};
