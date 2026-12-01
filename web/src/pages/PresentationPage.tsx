import React, { useEffect, useRef, useState } from 'react';
import {
  ArrowLeft,
  ChevronLeft,
  ChevronRight,
  Download,
  ExternalLink,
  Maximize2,
  Presentation,
  Sparkles,
} from 'lucide-react';
import './pitch/pitch.css';

interface PresentationPageProps {
  onNavigate: (route: string) => void;
  lang?: 'uz' | 'ru' | 'en';
}

export const PresentationPage: React.FC<PresentationPageProps> = ({ onNavigate, lang = 'uz' }) => {
  const iframeRef = useRef<HTMLIFrameElement>(null);
  const [isFullscreen, setIsFullscreen] = useState(false);
  const [version, setVersion] = useState<'v2' | 'v1'>('v2');

  const t = {
    uz: {
      back: 'Bosh sahifaga qaytish',
      title: 'WMAX Telehealth Taqdimoti',
      badgeV2: '3D Interaktiv Pitch (v2)',
      badgeV1: 'Slaydlar (v1)',
      fullscreen: "To'liq ekran",
      openTab: 'Alohida oynada ochish',
      downloadPdf: 'PDF yuklab olish',
      hint:
        version === 'v2'
          ? 'Sichqoncha yoki skroll orqali 3D soatni aylantiring'
          : 'Slaydlarni quyidagi dok yoki klaviaturadagi (← / →) orqali almashtiring',
    },
    ru: {
      back: 'На главную',
      title: 'Презентация WMAX Telehealth',
      badgeV2: '3D Интерактивный Питч (v2)',
      badgeV1: 'Слайды (v1)',
      fullscreen: 'Полный экран',
      openTab: 'В новой вкладке',
      downloadPdf: 'Скачать PDF',
      hint:
        version === 'v2'
          ? 'Вращайте 3D-часы колесиком мыши или свайпом'
          : 'Переключайте слайды через док или клавишами (← / →)',
    },
    en: {
      back: 'Back to Home',
      title: 'WMAX Telehealth Presentation',
      badgeV2: '3D Interactive Pitch (v2)',
      badgeV1: 'Slides (v1)',
      fullscreen: 'Full Screen',
      openTab: 'Open in New Tab',
      downloadPdf: 'Download PDF',
      hint:
        version === 'v2'
          ? 'Scroll or drag to rotate the 3D watch and explore scenes'
          : 'Navigate slides using the floating dock or keyboard arrows (← / →)',
    },
  }[lang];

  const handleFullscreen = () => {
    if (iframeRef.current) {
      if (!document.fullscreenElement) {
        iframeRef.current.requestFullscreen().catch((err) => {
          console.error('Fullscreen error:', err);
        });
        setIsFullscreen(true);
      } else {
        document.exitFullscreen();
        setIsFullscreen(false);
      }
    }
  };

  const handlePrevSlide = () => {
    if (!iframeRef.current?.contentWindow) return;
    try {
      const doc = iframeRef.current.contentDocument || iframeRef.current.contentWindow.document;
      const prevBtn = doc.getElementById('prev');
      if (prevBtn) {
        prevBtn.click();
        return;
      }
    } catch {
      // Cross-origin fallback
    }
    iframeRef.current.contentWindow.postMessage({ type: 'PREV_SLIDE' }, '*');
    iframeRef.current.contentWindow.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft', bubbles: true }));
  };

  const handleNextSlide = () => {
    if (!iframeRef.current?.contentWindow) return;
    try {
      const doc = iframeRef.current.contentDocument || iframeRef.current.contentWindow.document;
      const nextBtn = doc.getElementById('next');
      if (nextBtn) {
        nextBtn.click();
        return;
      }
    } catch {
      // Cross-origin fallback
    }
    iframeRef.current.contentWindow.postMessage({ type: 'NEXT_SLIDE' }, '*');
    iframeRef.current.contentWindow.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight', bubbles: true }));
  };

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      // Don't capture when typing in an input
      if (['INPUT', 'TEXTAREA'].includes((e.target as HTMLElement)?.tagName)) return;
      if (e.key === 'ArrowLeft' || e.key === 'PageUp') {
        e.preventDefault();
        handlePrevSlide();
      } else if (e.key === 'ArrowRight' || e.key === 'PageDown' || e.key === ' ') {
        e.preventDefault();
        handleNextSlide();
      } else if (e.key === 'f' || e.key === 'F') {
        handleFullscreen();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  const activeSrc = version === 'v2' ? '/pptx/v2.html' : '/pptx/v1.html';

  return (
    <div className="pitch-root dark min-h-screen text-slate-100 flex flex-col relative overflow-hidden bg-slate-950">
      {/* Ambient multi-color liquid glow fields */}
      <div className="pitch-blob b1" />
      <div className="pitch-blob b2" />
      <div className="pitch-blob b3" />
      <div className="pitch-blob b4" />

      {/* Top VisionOS Liquid Glass Bar */}
      <header className="h-16 px-4 sm:px-6 flex items-center justify-between sticky top-0 z-30 liquid-glass-dock border-b border-white/15 backdrop-blur-2xl">
        <div className="flex items-center gap-3">
          <button
            onClick={() => onNavigate('/')}
            className="liquid-glass-pill inline-flex items-center gap-2 px-3 py-1.5 rounded-xl text-xs sm:text-sm font-semibold text-white/80 hover:text-white border border-white/15 hover:border-emerald-400/40 active:scale-95 transition-all shadow-sm"
          >
            <ArrowLeft className="w-4 h-4" />
            <span className="hidden sm:inline">{t.back}</span>
          </button>
          <div className="h-4 w-px bg-white/20 hidden sm:block" />
          <div className="flex items-center gap-2.5">
            <div className="p-1.5 rounded-xl bg-gradient-to-tr from-emerald-400 to-teal-400 text-slate-950 font-bold shadow-md shadow-emerald-500/25">
              <Presentation className="w-4 h-4" />
            </div>
            <h1 className="text-sm sm:text-base font-extrabold tracking-tight text-white flex items-center gap-2">
              <span>{t.title}</span>
              <span className="hidden md:inline-flex text-[10px] font-mono px-2 py-0.5 rounded-full liquid-glass-pill text-emerald-300 border border-emerald-400/30">
                VisionOS Glass
              </span>
            </h1>
          </div>
        </div>

        <div className="flex items-center gap-2.5">
          <span className="hidden xl:inline text-xs text-white/50 font-mono pr-2">{t.hint}</span>
          <a
            href="/wmax-3d-pitch-v2.pdf"
            download="wmax-3d-pitch-v2.pdf"
            target="_blank"
            rel="noopener noreferrer"
            className="liquid-glass-pill inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs sm:text-sm font-semibold text-white/85 hover:text-white border border-white/15 hover:border-emerald-400/40 active:scale-95 transition-all shadow-sm"
            title={t.downloadPdf}
          >
            <Download className="w-3.5 h-3.5 text-emerald-400" />
            <span className="hidden sm:inline">PDF</span>
          </a>
          <a
            href={activeSrc}
            target="_blank"
            rel="noopener noreferrer"
            className="liquid-glass-pill inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs sm:text-sm font-semibold text-emerald-300 hover:text-white border border-emerald-400/30 hover:bg-emerald-500/15 active:scale-95 transition-all shadow-sm"
            title={t.openTab}
          >
            <ExternalLink className="w-3.5 h-3.5" />
            <span className="hidden sm:inline">{t.openTab}</span>
          </a>
          <button
            onClick={handleFullscreen}
            className="liquid-glass-pill inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs sm:text-sm font-semibold text-white/85 hover:text-white border border-white/15 hover:border-emerald-400/40 active:scale-95 transition-all shadow-sm"
            title={t.fullscreen}
          >
            <Maximize2 className="w-3.5 h-3.5" />
            <span className="hidden sm:inline">
              {isFullscreen
                ? lang === 'ru'
                  ? 'Выйти из полноэкранного'
                  : lang === 'en'
                    ? 'Exit Fullscreen'
                    : 'Kichraytirish'
                : t.fullscreen}
            </span>
          </button>
        </div>
      </header>

      {/* Main Presentation Viewport in Liquid Glass Frame */}
      <main className="flex-1 p-2 sm:p-4 md:p-6 flex flex-col items-center justify-center relative z-10 pb-24">
        <div className="w-full max-w-7xl h-[calc(100vh-8.5rem)] rounded-3xl overflow-hidden border border-white/20 liquid-glass-card shadow-[0_25px_65px_-15px_rgba(0,0,0,0.7)] backdrop-blur-2xl relative bg-slate-950/80">
          <iframe
            key={activeSrc}
            ref={iframeRef}
            src={activeSrc}
            title={version === 'v2' ? 'WMAX 3D Pitch v2' : 'WMAX Slaydlar v1'}
            className="w-full h-full border-0"
            allow="fullscreen; accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
          />
        </div>
      </main>

      {/* Floating VisionOS Glass Dock for Slide Controls */}
      <div className="fixed bottom-6 left-1/2 -translate-x-1/2 z-40">
        <nav
          className="liquid-glass-dock rounded-full p-2 px-3 sm:px-4 flex items-center gap-2 sm:gap-3 border border-white/25 shadow-[0_20px_50px_rgba(0,0,0,0.65)] backdrop-blur-2xl"
          aria-label="Presentation controls dock"
        >
          {/* Previous Slide Button */}
          <button
            onClick={handlePrevSlide}
            title={lang === 'ru' ? 'Предыдущий слайд (←)' : lang === 'en' ? 'Previous slide (←)' : 'Oldingi slayd (←)'}
            className="w-9 h-9 rounded-full liquid-glass-pill flex items-center justify-center text-white/85 hover:text-white hover:border-emerald-400/50 hover:bg-emerald-500/15 active:scale-90 transition-all border border-white/15 shadow-sm"
          >
            <ChevronLeft className="w-5 h-5" />
          </button>

          {/* Version Switcher Pills */}
          <div className="liquid-glass-pill rounded-full p-1 flex items-center gap-1 border border-white/20">
            <button
              onClick={() => setVersion('v2')}
              className={`px-3 py-1 rounded-full text-xs font-extrabold transition-all flex items-center gap-1.5 ${
                version === 'v2'
                  ? 'bg-gradient-to-r from-emerald-400 via-teal-400 to-emerald-300 text-slate-950 shadow-md scale-100'
                  : 'text-white/70 hover:text-white hover:bg-white/10'
              }`}
            >
              <Sparkles className="w-3.5 h-3.5 text-amber-950 fill-amber-950" />
              <span>3D Pitch v2</span>
            </button>
            <button
              onClick={() => setVersion('v1')}
              className={`px-3 py-1 rounded-full text-xs font-extrabold transition-all flex items-center gap-1.5 ${
                version === 'v1'
                  ? 'bg-gradient-to-r from-emerald-400 via-teal-400 to-emerald-300 text-slate-950 shadow-md scale-100'
                  : 'text-white/70 hover:text-white hover:bg-white/10'
              }`}
            >
              <Presentation className="w-3.5 h-3.5" />
              <span>Slaydlar v1</span>
            </button>
          </div>

          {/* Next Slide Button */}
          <button
            onClick={handleNextSlide}
            title={lang === 'ru' ? 'Следующий слайд (→)' : lang === 'en' ? 'Next slide (→)' : 'Keyingi slayd (→)'}
            className="w-9 h-9 rounded-full liquid-glass-pill flex items-center justify-center text-white/85 hover:text-white hover:border-emerald-400/50 hover:bg-emerald-500/15 active:scale-90 transition-all border border-white/15 shadow-sm"
          >
            <ChevronRight className="w-5 h-5" />
          </button>

          {/* Fullscreen Quick Toggle */}
          <div className="w-px h-5 bg-white/20 hidden sm:block" />
          <button
            onClick={handleFullscreen}
            className="w-9 h-9 rounded-full liquid-glass-pill hidden sm:flex items-center justify-center text-white/80 hover:text-white hover:border-emerald-400/50 active:scale-90 transition-all border border-white/15 shadow-sm"
            title={t.fullscreen}
          >
            <Maximize2 className="w-4 h-4" />
          </button>
        </nav>
      </div>
    </div>
  );
};
