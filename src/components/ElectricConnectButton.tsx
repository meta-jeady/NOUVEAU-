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
    : '#00BFFF';

  const secondaryStroke = isSuspended
    ? '#FCA5A5'
    : isConnected
    ? '#34D399'
    : '#38BDF8';

  const trackColor = 'rgba(56,189,248,0.22)';
  const innerRingColor = 'rgba(56,189,248,0.32)';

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
              ? 'radial-gradient(circle, rgba(239,68,68,0.24) 0%, rgba(239,68,68,0.05) 52%, transparent 74%)'
              : isConnected
              ? 'radial-gradient(circle, rgba(16,185,129,0.28) 0%, rgba(16,185,129,0.06) 50%, transparent 74%)'
              : 'radial-gradient(circle, rgba(14,165,233,0.28) 0%, rgba(14,165,233,0.06) 52%, transparent 74%)',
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

        {/* Disque central Power Bleu Ciel */}
        <div
          className={`relative z-10 flex flex-col items-center justify-center w-[124px] h-[124px] sm:w-[132px] sm:h-[132px] rounded-full border-2 transition-all duration-300 ${
            isSuspended
              ? 'bg-gradient-to-b from-red-600 to-red-800 border-red-300/60 text-white shadow-[0_14px_30px_rgba(239,68,68,0.35)]'
              : isConnected
              ? 'bg-gradient-to-b from-[#064E3B] to-[#022C22] border-emerald-400 text-white shadow-[0_0_38px_rgba(16,185,129,0.42)]'
              : isConnecting
              ? 'bg-gradient-to-b from-sky-500 to-sky-700 border-sky-200 text-white shadow-[0_0_38px_rgba(14,165,233,0.45)]'
              : 'bg-gradient-to-b from-[#0B2545] to-[#051326] border-sky-400/55 text-white shadow-[0_16px_38px_rgba(2,26,43,0.8),0_0_24px_rgba(14,165,233,0.22)] group-hover:border-sky-300'
          }`}
        >
          <div className="relative flex items-center justify-center mb-1.5 transition-transform duration-200 group-hover:scale-105">
            {isSuspended ? (
              <ShieldOff size={40} strokeWidth={2.3} />
            ) : isConnected ? (
              <ShieldCheck size={42} strokeWidth={2.2} className="text-emerald-400" />
            ) : (
              <Power
                size={44}
                strokeWidth={2.5}
                className={
                  isConnecting
                    ? 'text-white'
                    : 'text-sky-400 drop-shadow-[0_0_12px_rgba(56,189,248,0.65)]'
                }
              />
            )}
          </div>

          <span className="text-[13px] font-bold tracking-tight text-white">
            {isSuspended
              ? 'Suspendu'
              : isConnected
              ? 'Protégé'
              : isConnecting
              ? 'Connexion'
              : 'Connecter'}
          </span>

          {modeLabel && (
            <span className="mt-0.5 text-[9px] font-mono font-semibold text-sky-200/80">
              {modeLabel}
            </span>
          )}
        </div>
      </button>
    </div>
  );
};
