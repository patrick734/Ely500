import { SITE } from "@/config/site";

/** The Ely500 mark: three stacked layers (one token, a basket of stocks) inside a rounded frame. Drawn on a 64 grid. */
export function LogoMark({ size = 32, glow = false }: { size?: number; glow?: boolean }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      fill="none"
      aria-hidden="true"
      style={glow ? { filter: "drop-shadow(0 0 10px rgba(139,156,255,0.45))" } : undefined}
    >
      <rect x={6} y={6} width={52} height={52} rx={14} stroke="#8B9CFF" strokeWidth={4} />
      <path d="M18 40h28" stroke="#8B9CFF" strokeWidth={4.5} strokeLinecap="round" />
      <path d="M18 31h20" stroke="#5EEAD4" strokeWidth={4.5} strokeLinecap="round" />
      <path d="M18 22h12" stroke="#5EEAD4" strokeWidth={4.5} strokeLinecap="round" />
    </svg>
  );
}

/** The brand name as a logo: "Ely" + "500" in the primary accent. */
export function Wordmark({ className = "" }: { className?: string }) {
  const name = SITE.brand.name;
  const cut = name.search(/\d/) > 0 ? name.search(/\d/) : name.length;
  return (
    <span className={`font-semibold tracking-tight ${className}`}>
      {name.slice(0, cut)}
      <span className="text-gold">{name.slice(cut)}</span>
    </span>
  );
}
