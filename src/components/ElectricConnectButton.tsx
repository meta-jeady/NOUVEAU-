import React, { useEffect, useState } from 'react';
import { Power, ShieldCheck, ShieldOff } from 'lucide-react';

interface ElectricConnectButtonProps {
  isConnected: boolean;
  isConnecting: boolean;
  isSuspended?: boolean;
  onClick: () => void;
  isBlue: boolean;
  isVortex?: boolean;
  modeLabel?: string;
}

/**
 * Bouton Power Vortex à anneaux concentriques orbitaux :
 * - Vortex Noir & Blanc (#FFFFFF sur #050505) fidèle au style demandé.
 * - Émeraude (#10B981) protégé, Rouge (#EF4444) suspendu, Bleu (#2563EB) en modes Bleu/Clair.
 * - Animations compositor-only (transform & opacity) compatibles prefers-reduced-motion.
 */
export const ElectricConnectButton: React.FC<ElectricConnectButtonProps> = ({
  isConnected,
  isConnecting,
  isSuspended = false,
  onClick,
  isBlue,
  isVortex = false,
  modeLabel = '',
}) => {
  const [burstKey, setBurstKey] = useState(0);
  const [prevConnected, setPrevConnected] = useState(isConnected);

  useEffect(() => {
    if (isConnected && !prevConnected) {
      setBurstKey((k) => k + 1);
    }
    setPrevConnected(isConnected);
  }, [isConnected, prevConnected]);

  const primaryStroke = isSuspended
    ? '#EF4444'
    : isConnected
    ? '#10B981'
    : isVortex
    ? '#FFFFFF'
    : isBlue
    ? '#60A5FA'
    : '#0A0A0A';

  const secondaryStroke = isSuspended
    ? '#FCA5A5'
    : isConnected
    ? isVortex
      ? '#FFFFFF'
      : '#34D399'
    : isVortex
    ? '#D4D4D8'
    : isBlue
    ? '#38BDF8'
    : '#52525B';

  const trackColor = isVortex
    ? 'rgba(255,255,255,0.16)'
    : isBlue
    ? 'rgba(148,163,184,0.20)'
    : 'rgba(10,10,10,0.14)';

  const innerRingColor = isVortex
    ? 'rgba(255,255,255,0.26)'
    : isBlue
    ? 'rgba(96,165,250,0.26)'
    : 'rgba(10,10,10,0.22)';

  return (
    <div className="flex flex-col items-center justify-center w-full py-2">
      <button
        type="button"
        onClick={onClick}
        aria-label={
          isSuspended
            ? 'Accès VPN suspendu'
            : isConnected
            ? 'Déconnecter le VPN'
            : isConnecting
            ? 'Connexion VPN en cours'
            : 'Connecter le VPN'
        }
        className={`group relative flex items-center justify-center w-[224px] h-[224px] sm:w-[244px] sm:h-[244px] rounded-full cursor-pointer select-none focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-4 transition-transform duration-200 active:scale-[0.95] ${
          isVortex
            ? 'focus-visible:ring-white/80 focus-visible:ring-offset-[#050505]'
            : 'focus-visible:ring-blue-500/70 dark:focus-visible:ring-offset-[#0B1120]'
        }`}
      >
        {/* Halo radial subtil */}
        <div
          aria-hidden="true"
          className={`absolute inset-0 rounded-full pointer-events-none transition-all duration-500 ${
            isConnected
              ? 'opacity-100 scale-105 animate-electric-corona'
              : isConnecting
              ? 'opacity-90 scale-105'
              : 'opacity-55 group-hover:opacity-85'
          }`}
          style={{
            background: isSuspended
              ? 'radial-gradient(circle, rgba(239,68,68,0.22) 0%, rgba(239,68,68,0.05) 52%, transparent 74%)'
              : isConnected
              ? 'radial-gradient(circle, rgba(16,185,129,0.28) 0%, rgba(16,185,129,0.06) 50%, transparent 74%)'
              : isVortex
              ? isConnecting
                ? 'radial-gradient(circle, rgba(255,255,255,0.20) 0%, rgba(255,255,255,0.05) 50%, transparent 74%)'
                : 'radial-gradient(circle, rgba(255,255,255,0.12) 0%, rgba(255,255,255,0.02) 52%, transparent 74%)'
              : isBlue
              ? 'radial-gradient(circle, rgba(37,99,235,0.24) 0%, rgba(37,99,235,0.05) 50%, transparent 74%)'
              : 'radial-gradient(circle, rgba(10,10,10,0.09) 0%, rgba(10,10,10,0.02) 52%, transparent 74%)',
          }}
        />

        {/* Ondes d'expansion quand protégé */}
        {isConnected && (
          <>
            <span
              aria-hidden="true"
              className="absolute inset-3 rounded-full border border-emerald-400/50 pointer-events-none animate-electric-wave"
            />
            <span
              aria-hidden="true"
              className="absolute inset-3 rounded-full border border-emerald-400/30 pointer-events-none animate-electric-wave-delay"
            />
          </>
        )}

        {/* Onde instantanée à la connexion */}
        {isConnected && burstKey > 0 && (
          <span
            key={burstKey}
            aria-hidden="true"
            className="absolute inset-0 rounded-full border-2 border-white/75 pointer-events-none animate-transform-burst"
          />
        )}

        {/* 4 Anneaux concentriques fixes (profondeur vortex) */}
        <svg
          viewBox="0 0 240 240"
          className="absolute inset-0 w-full h-full pointer-events-none"
          aria-hidden="true"
        >
          <circle cx="120" cy="120" r="110" fill="none" stroke={trackColor} strokeWidth="2.2" />
          <circle cx="120" cy="120" r="97" fill="none" stroke={trackColor} strokeWidth="2" />
          <circle cx="120" cy="120" r="84" fill="none" stroke={innerRingColor} strokeWidth="1.6" />
          <circle cx="120" cy="120" r="71" fill="none" stroke={trackColor} strokeWidth="1.4" />
        </svg>

        {/* Anneau orbital extérieur (rotation horaire) */}
        <svg
          viewBox="0 0 240 240"
          className={`absolute inset-0 w-full h-full pointer-events-none ${
            isConnecting
              ? 'animate-electric-spin-fast'
              : isConnected
              ? 'animate-electric-spin'
              : isVortex
              ? 'animate-electric-spin-idle'
              : ''
          }`}
          aria-hidden="true"
        >
          <defs>
            <filter id="vortexGlow" x="-25%" y="-25%" width="150%" height="150%">
              <feGaussianBlur stdDeviation="2.4" result="blur" />
              <feMerge>
                <feMergeNode in="blur" />
                <feMergeNode in="SourceGraphic" />
              </feMerge>
            </filter>
          </defs>
          <circle
            cx="120"
            cy="120"
            r="97"
            fill="none"
            stroke={primaryStroke}
            strokeWidth={isConnected || isConnecting ? '5.5' : '4.8'}
            strokeLinecap="round"
            strokeDasharray="165 445"
            transform="rotate(-28 120 120)"
            filter="url(#vortexGlow)"
            opacity={isConnected || isConnecting ? 1 : 0.92}
          />
          <circle
            cx="120"
            cy="120"
            r="97"
            fill="none"
            stroke={secondaryStroke}
            strokeWidth="3"
            strokeLinecap="round"
            strokeDasharray="58 552"
            transform="rotate(142 120 120)"
            opacity={isConnected || isConnecting ? 0.85 : 0.55}
          />
        </svg>

        {/* Anneau orbital intermédiaire (contre-rotation) */}
        <svg
          viewBox="0 0 240 240"
          className={`absolute inset-0 w-full h-full pointer-events-none ${
            isConnecting
              ? 'animate-electric-spin-reverse'
              : isConnected
              ? 'animate-vortex-mid'
              : isVortex
              ? 'animate-vortex-mid'
              : ''
          }`}
          aria-hidden="true"
        >
          <circle
            cx="120"
            cy="120"
            r="84"
            fill="none"
            stroke={secondaryStroke}
            strokeWidth="2.8"
            strokeLinecap="round"
            strokeDasharray="46 482"
            transform="rotate(-140 120 120)"
            opacity={isConnected || isConnecting ? 0.9 : 0.65}
          />
          <circle
            cx="120"
            cy="120"
            r="110"
            fill="none"
            stroke={primaryStroke}
            strokeWidth="2.2"
            strokeLinecap="round"
            strokeDasharray="96 595"
            transform="rotate(62 120 120)"
            opacity={isConnected || isConnecting ? 0.72 : 0.4}
          />
        </svg>

        {/* Disque central Power */}
        <div
          className={`relative z-10 flex flex-col items-center justify-center w-[124px] h-[124px] sm:w-[132px] sm:h-[132px] rounded-full border transition-all duration-300 ${
            isSuspended
              ? 'bg-gradient-to-b from-red-600 to-red-800 border-red-300/60 text-white shadow-[0_14px_30px_rgba(239,68,68,0.35)]'
              : isConnected
              ? isVortex
                ? 'bg-[#09090B] border-emerald-400/90 text-white shadow-[0_0_38px_rgba(16,185,129,0.42),inset_0_1px_1px_rgba(255,255,255,0.22)]'
                : 'bg-gradient-to-b from-emerald-500 to-emerald-700 border-emerald-200/55 text-white shadow-[0_16px_36px_rgba(16,185,129,0.40),inset_0_2px_6px_rgba(255,255,255,0.28)]'
              : isConnecting
              ? isVortex
                ? 'bg-white border-white text-black shadow-[0_0_40px_rgba(255,255,255,0.45)]'
                : 'bg-gradient-to-b from-blue-500 to-blue-700 border-blue-200/55 text-white shadow-[0_14px_32px_rgba(37,99,235,0.38)]'
              : isVortex
              ? 'bg-gradient-to-b from-[#171717] via-[#0B0B0B] to-[#000000] border-white/25 text-white shadow-[0_18px_42px_rgba(0,0,0,0.85),inset_0_1px_1px_rgba(255,255,255,0.18)] group-hover:border-white/55 group-hover:shadow-[0_0_32px_rgba(255,255,255,0.18)]'
              : isBlue
              ? 'bg-gradient-to-b from-[#1A2844] to-[#0F172A] border-blue-400/35 text-white shadow-[0_16px_34px_rgba(2,6,23,0.65),inset_0_1px_1px_rgba(255,255,255,0.12)] group-hover:border-blue-400/65'
              : 'bg-gradient-to-b from-white to-neutral-100 border-neutral-300 text-black shadow-[0_12px_28px_rgba(0,0,0,0.10),inset_0_2px_4px_rgba(255,255,255,0.95)] group-hover:border-black/60'
          }`}
        >
          <div className="relative flex items-center justify-center mb-1.5 transition-transform duration-200 group-hover:scale-105">
            {isSuspended ? (
              <ShieldOff size={40} strokeWidth={2.3} />
            ) : isConnected ? (
              <ShieldCheck
                size={42}
                strokeWidth={2.2}
                className={isVortex ? 'text-emerald-400' : 'text-white'}
              />
            ) : (
              <Power
                size={44}
                strokeWidth={2.5}
                className={
                  isConnecting
                    ? isVortex
                      ? 'text-black'
                      : 'text-white'
                    : isVortex
                    ? 'text-white drop-shadow-[0_0_10px_rgba(255,255,255,0.55)]'
                    : isBlue
                    ? 'text-blue-400'
                    : 'text-black'
                }
              />
            )}
          </div>

          <span
            className={`text-[13px] font-bold tracking-tight ${
              isSuspended
                ? 'text-white'
                : isConnected
                ? 'text-white'
                : isConnecting
                ? isVortex
                  ? 'text-black'
                  : 'text-white'
                : isVortex
                ? 'text-white'
                : isBlue
                ? 'text-slate-100'
                : 'text-black'
            }`}
          >
            {isSuspended
              ? 'Suspendu'
              : isConnected
              ? 'Protégé'
              : isConnecting
              ? 'Connexion'
              : 'Connecter'}
          </span>

          {modeLabel && (
            <span
              className={`mt-0.5 text-[9px] font-mono font-semibold ${
                isConnecting && isVortex
                  ? 'text-neutral-700'
                  : isConnected || isConnecting || isSuspended || isVortex
                  ? 'text-white/70'
                  : isBlue
                  ? 'text-blue-300/80'
                  : 'text-neutral-600'
              }`}
            >
              {modeLabel}
            </span>
          )}
        </div>
      </button>
    </div>
  );
};
