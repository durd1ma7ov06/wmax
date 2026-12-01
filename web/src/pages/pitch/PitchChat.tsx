import React, { useEffect, useRef, useState } from 'react';
import { Bot, MessageCircle, Send, Sparkles, Stethoscope, X } from 'lucide-react';
import type { Lang } from '../../i18n';
import { LINKS } from './content';
import { CHAT_UI, SAMPLE_QUESTIONS, answer } from './chatbot';

const CHAT_URL = '/api/v1/public/pitch-chat';

type Msg = { from: 'bot' | 'user'; text: string; fallback?: boolean; model?: string };

/* Floating VisionOS Liquid Glass Q&A chat for Pitch Day pages. */
export const PitchChat: React.FC<{ lang: Lang }> = ({ lang }) => {
  const ui = CHAT_UI[lang];
  const [open, setOpen] = useState(false);
  const [messages, setMessages] = useState<Msg[]>([]);
  const [input, setInput] = useState('');
  const [thinking, setThinking] = useState(false);
  const box = useRef<HTMLDivElement>(null);
  const field = useRef<HTMLInputElement>(null);

  useEffect(() => {
    const el = box.current;
    if (el) el.scrollTop = el.scrollHeight;
  }, [messages, open, thinking]);

  useEffect(() => {
    if (open) field.current?.focus();
  }, [open]);

  // Questions route to backend API (DeepSeek-V3 Copilot) with offline keyword fallback
  const ask = async (raw: string) => {
    const q = raw.trim();
    if (!q || thinking) return;
    setInput('');
    const history = messages
      .filter((m) => !m.fallback)
      .slice(-8)
      .map((m) => ({ role: m.from === 'user' ? 'user' : 'assistant', content: m.text }));
    setMessages((prev) => [...prev, { from: 'user', text: q }]);

    setThinking(true);
    let reply: Msg;
    try {
      const res = await fetch(CHAT_URL, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: q.slice(0, 500), lang, history }),
      });
      if (!res.ok) throw new Error(String(res.status));
      const data = (await res.json()) as { answer?: string; model?: string };
      if (!data.answer) throw new Error('empty');
      reply = { from: 'bot', text: data.answer, model: data.model || 'DeepSeek-V3' };
    } catch {
      const local = answer(lang, q);
      reply = local ? { from: 'bot', text: local, fallback: true } : { from: 'bot', text: ui.fallback, fallback: true };
    } finally {
      setThinking(false);
    }
    setMessages((prev) => [...prev, reply]);
  };

  const clinicianRoleLabel = lang === 'ru' ? 'Врач-клиницист' : lang === 'en' ? 'Clinician' : 'Shifokor-klinisist';
  const aiCopilotLabel = lang === 'ru' ? 'AI Клиницист (DeepSeek-V3)' : lang === 'en' ? 'AI Clinician Copilot' : 'AI Klinisist (DeepSeek-V3)';

  return (
    <div className="fixed bottom-4 right-4 sm:bottom-6 sm:right-6 z-[60] flex flex-col items-end gap-3 pointer-events-auto">
      {open && (
        <div
          className="liquid-glass-card pitch-chat-panel rounded-3xl w-[min(92vw,410px)] h-[min(74svh,560px)] flex flex-col overflow-hidden text-slate-100 shadow-[0_24px_64px_-12px_rgba(0,0,0,0.7)] border border-white/20 bg-slate-950/80 backdrop-blur-2xl relative"
          role="dialog"
          aria-label={ui.title}
        >
          {/* Ambient inner soft glow orbs for liquid glass refraction */}
          <div className="absolute -top-16 -right-16 w-44 h-44 rounded-full bg-emerald-500/15 blur-3xl pointer-events-none" />
          <div className="absolute -bottom-16 -left-16 w-44 h-44 rounded-full bg-sky-500/15 blur-3xl pointer-events-none" />

          {/* Liquid Glass Header */}
          <div className="flex items-center justify-between px-4 py-3 border-b border-white/10 bg-white/[0.04] backdrop-blur-md relative z-10">
            <div className="flex items-center gap-2.5">
              <span className="w-8 h-8 rounded-xl bg-gradient-to-tr from-emerald-400 to-teal-300 text-slate-950 flex items-center justify-center font-bold shadow-md shadow-emerald-500/25 border border-emerald-300/40">
                <Bot className="w-4 h-4" />
              </span>
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-extrabold text-sm tracking-tight text-white">{ui.title}</span>
                  <span className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-full bg-emerald-500/20 text-emerald-300 text-[10px] font-mono font-bold border border-emerald-400/30">
                    <span className="w-1.5 h-1.5 rounded-full bg-emerald-400 animate-pulse shadow-[0_0_6px_#34d399]" />
                    AI Copilot
                  </span>
                </div>
                <div className="text-[11px] text-white/50 -mt-0.5">
                  DeepSeek-V3 · Jonli klinisist yordamchisi
                </div>
              </div>
            </div>
            <button
              onClick={() => setOpen(false)}
              aria-label={ui.close}
              className="liquid-glass-pill w-8 h-8 rounded-xl flex items-center justify-center text-white/70 hover:text-white hover:bg-white/15 transition border border-white/15 active:scale-95"
            >
              <X className="w-4 h-4" />
            </button>
          </div>

          {/* Messages Area with Liquid Glass Bubbles */}
          <div ref={box} className="flex-1 overflow-y-auto px-4 py-3 space-y-3 relative z-10 scroll-smooth">
            {[{ from: 'bot' as const, text: ui.hello, model: 'DeepSeek-V3' }, ...messages].map((m, i) => (
              <div key={i} className={`flex ${m.from === 'user' ? 'justify-end' : 'justify-start'}`}>
                <div
                  className={`max-w-[86%] px-3.5 py-2.5 rounded-2xl text-sm leading-relaxed liquid-glass-card backdrop-blur-xl ${
                    m.from === 'user'
                      ? 'liquid-glow-sky border-sky-400/45 bg-sky-500/15 text-sky-50 rounded-br-sm font-medium shadow-[0_8px_24px_-6px_rgba(14,165,233,0.3)]'
                      : 'liquid-glow-emerald border-emerald-400/45 bg-emerald-500/10 text-slate-100 rounded-bl-sm shadow-[0_8px_24px_-6px_rgba(16,185,129,0.25)]'
                  }`}
                >
                  {/* Sender identity pill */}
                  <div className="text-[10px] font-mono mb-1 flex items-center gap-1 opacity-75">
                    {m.from === 'user' ? (
                      <>
                        <Stethoscope className="w-3 h-3 text-sky-400" />
                        <span className="text-sky-300 font-bold">{clinicianRoleLabel}</span>
                      </>
                    ) : (
                      <>
                        <Sparkles className="w-3 h-3 text-emerald-400" />
                        <span className="text-emerald-300 font-bold">{aiCopilotLabel}</span>
                      </>
                    )}
                  </div>

                  <div className="text-slate-100 whitespace-pre-line">{m.text}</div>

                  {m.from === 'bot' && !('fallback' in m && m.fallback) && i > 0 && (
                    <div className="mt-2 pt-1.5 border-t border-emerald-400/20 flex items-center justify-between text-[10px] text-emerald-300/80 font-mono">
                      <span className="flex items-center gap-1">
                        <Sparkles className="w-3 h-3 text-emerald-400" />
                        DeepSeek AI Copilot
                      </span>
                      <span className="text-[9px] uppercase px-1 rounded bg-emerald-400/15 border border-emerald-400/30">
                        {m.model || 'V3'}
                      </span>
                    </div>
                  )}

                  {'fallback' in m && m.fallback && (
                    <a
                      href={LINKS.telegramBot}
                      target="_blank"
                      rel="noreferrer"
                      className="liquid-glass-pill inline-flex items-center gap-1.5 mt-2 px-2.5 py-1 rounded-lg text-xs text-emerald-300 font-bold border border-emerald-400/30 hover:bg-emerald-400/15 transition"
                    >
                      <span>{ui.telegram}</span>
                      <span>→</span>
                    </a>
                  )}
                </div>
              </div>
            ))}

            {thinking && (
              <div className="flex justify-start" aria-label={ui.thinking}>
                <div className="liquid-glass-card border-emerald-400/30 bg-emerald-500/10 rounded-2xl rounded-bl-sm px-4 py-2.5 flex items-center gap-2 shadow-md backdrop-blur-xl">
                  <div className="flex gap-1.5 items-center">
                    {[0, 1, 2].map((d) => (
                      <span
                        key={d}
                        className="w-1.5 h-1.5 rounded-full bg-emerald-400 shadow-[0_0_6px_#34d399] animate-bounce"
                        style={{ animationDelay: `${d * 0.16}s` }}
                      />
                    ))}
                  </div>
                  <span className="text-[11px] font-mono text-emerald-300/80">{ui.thinking}</span>
                </div>
              </div>
            )}
          </div>

          {/* Quick prompt chips: floating glass pills */}
          <div className="px-3 pb-2 flex gap-1.5 overflow-x-auto no-scrollbar relative z-10">
            {SAMPLE_QUESTIONS(lang).map((q) => (
              <button
                key={q}
                onClick={() => void ask(q)}
                disabled={thinking}
                className="liquid-glass-pill shrink-0 rounded-full px-3 py-1 text-xs text-white/80 hover:text-white border border-white/20 hover:border-emerald-400/50 hover:bg-emerald-500/15 active:scale-95 transition-all shadow-sm"
              >
                {q}
              </button>
            ))}
          </div>

          {/* Floating VisionOS Glass Dock for Message Input */}
          <div className="p-3 pt-1 relative z-10">
            <form
              onSubmit={(e) => {
                e.preventDefault();
                void ask(input);
              }}
              className="liquid-glass-dock rounded-2xl p-1.5 pl-3.5 flex items-center gap-2 border border-white/20 shadow-xl backdrop-blur-2xl bg-white/[0.08]"
            >
              <input
                ref={field}
                value={input}
                onChange={(e) => setInput(e.target.value)}
                placeholder={ui.placeholder}
                className="flex-1 min-w-0 bg-transparent text-sm text-white placeholder:text-white/45 outline-none border-none py-1.5"
              />
              <button
                type="submit"
                aria-label={ui.send}
                disabled={thinking || !input.trim()}
                className="disabled:opacity-40 w-9 h-9 shrink-0 rounded-xl bg-gradient-to-tr from-emerald-400 via-teal-400 to-emerald-300 text-slate-950 flex items-center justify-center hover:from-emerald-300 hover:to-teal-200 active:scale-95 shadow-md shadow-emerald-500/25 transition-all font-bold"
              >
                <Send className="w-4 h-4" />
              </button>
            </form>
          </div>
        </div>
      )}

      {/* Floating Action Button (FAB) in VisionOS Liquid Glass */}
      <button
        onClick={() => setOpen((v) => !v)}
        aria-label={open ? ui.close : ui.open}
        className="liquid-glass-dock liquid-glow-emerald w-14 h-14 rounded-full flex items-center justify-center text-emerald-400 hover:text-emerald-300 hover:scale-105 active:scale-95 transition-all shadow-[0_12px_36px_-6px_rgba(16,185,129,0.5)] border border-emerald-400/40 bg-slate-950/80 backdrop-blur-xl relative group"
      >
        <span className="absolute inset-0 rounded-full bg-emerald-400/20 blur-md pointer-events-none group-hover:bg-emerald-400/30 transition-all" />
        {open ? <X className="w-6 h-6 relative z-10 text-white" /> : <MessageCircle className="w-6 h-6 relative z-10 text-emerald-300" />}
      </button>
    </div>
  );
};
