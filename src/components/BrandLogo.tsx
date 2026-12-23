/**
 * Arcflowpays brand mark: rounded green tile with a flowing arc, plus the wordmark.
 * Wordmark colors follow the theme (Arc / pays use the ink color, "flow" uses the brand green).
 */
export function BrandMark({ className = 'size-9' }: { className?: string }) {
  return (
    <svg viewBox="0 0 100 100" className={className} role="img" aria-label="Arcflowpays logo" xmlns="http://www.w3.org/2000/svg">
      <rect width="100" height="100" rx="26" fill="#336F59" />
      <path
        d="M25 63 C 28 38, 66 30, 77 57"
        fill="none"
        stroke="#FFFFFF"
        strokeWidth="11"
        strokeLinecap="round"
      />
      <circle cx="25" cy="64" r="8.5" fill="#A9DCC4" />
      <path
        d="M66 56 L77 67 L88 56"
        fill="none"
        stroke="#A9DCC4"
        strokeWidth="9"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  )
}

interface BrandLogoProps {
  /** Mark size classes, e.g. "size-9" */
  markClass?: string
  /** Wordmark text size classes */
  textClass?: string
  /** Show the "Payments that flow" tagline under the wordmark */
  tagline?: boolean
}

export default function BrandLogo({ markClass = 'size-9', textClass = 'text-xl', tagline = false }: BrandLogoProps) {
  return (
    <div className="flex items-center gap-2.5">
      <BrandMark className={`${markClass} shrink-0`} />
      <div className="leading-none">
        <div className={`display font-bold ${textClass}`} style={{ color: 'var(--ink)' }}>
          Arc<span style={{ color: 'var(--brand-green)' }}>flow</span>pays
        </div>
        {tagline && (
          <div className="mt-1 text-[11px] font-medium tracking-wide" style={{ color: 'var(--muted)' }}>
            Payments that flow
          </div>
        )}
      </div>
    </div>
  )
}
