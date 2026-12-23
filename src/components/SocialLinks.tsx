export const GITHUB_URL = 'https://github.com/Kelvincrypt/Arcflowpays'
export const X_URL = 'https://x.com/arcflowpays?s=11'
export const FOUNDER_X_URL = 'https://x.com/kelvinethh?s=11'

/** X mark icon, reused by the founder card. */
export const XIcon = () => (
  <svg viewBox="0 0 24 24" className="size-[18px]" fill="currentColor" aria-hidden="true">
    <path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z" />
  </svg>
)

const GitHubMark = () => (
  <svg viewBox="0 0 24 24" className="size-[18px]" fill="currentColor" aria-hidden="true">
    <path d="M12 .5C5.65.5.5 5.65.5 12c0 5.08 3.29 9.39 7.86 10.91.58.1.79-.25.79-.56v-2c-3.2.7-3.87-1.37-3.87-1.37-.52-1.33-1.28-1.69-1.28-1.69-1.04-.71.08-.7.08-.7 1.15.08 1.76 1.18 1.76 1.18 1.03 1.76 2.69 1.25 3.35.96.1-.74.4-1.25.73-1.54-2.55-.29-5.24-1.28-5.24-5.69 0-1.26.45-2.28 1.18-3.09-.12-.29-.51-1.46.11-3.05 0 0 .97-.31 3.17 1.18a11 11 0 0 1 5.77 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.18 1.83 1.18 3.09 0 4.42-2.69 5.39-5.25 5.68.41.36.78 1.06.78 2.14v3.17c0 .31.21.67.8.56A11.5 11.5 0 0 0 23.5 12C23.5 5.65 18.35.5 12 .5z" />
  </svg>
)

const linkClass =
  'inline-flex size-11 items-center justify-center rounded-full transition-all hover:scale-105 active:scale-95'

/** GitHub and X links for the FlowPay project. */
export default function SocialLinks() {
  const style = {
    color: 'var(--ink)',
    background: 'var(--pill-bg)',
    border: '1px solid var(--pill-border)',
    backdropFilter: 'blur(12px)',
    WebkitBackdropFilter: 'blur(12px)',
  } as const
  return (
    <div className="flex items-center gap-2.5">
      <a href={GITHUB_URL} target="_blank" rel="noopener noreferrer" aria-label="FlowPay on GitHub" title="GitHub" className={linkClass} style={style}>
        <GitHubMark />
      </a>
      <a href={X_URL} target="_blank" rel="noopener noreferrer" aria-label="FlowPay on X" title="X" className={linkClass} style={style}>
        <XIcon />
      </a>
    </div>
  )
}
