/**
 * Shared design tokens and helpers for FlowPay.
 * Surfaces read CSS variables from src/index.css so they follow the light/dark theme.
 */
import type React from 'react'

export const glass = {
  card: {
    background: 'var(--card-bg)',
    backdropFilter: 'blur(24px) saturate(180%)',
    WebkitBackdropFilter: 'blur(24px) saturate(180%)',
    border: '1px solid var(--card-border)',
    boxShadow: 'var(--card-shadow)',
  } as React.CSSProperties,
  inner: {
    background: 'var(--inner-bg)',
    border: '1px solid var(--inner-border)',
  } as React.CSSProperties,
  pill: {
    background: 'var(--pill-bg)',
    backdropFilter: 'blur(12px)',
    WebkitBackdropFilter: 'blur(12px)',
    border: '1px solid var(--pill-border)',
  } as React.CSSProperties,
  sheet: {
    background: 'var(--sheet-bg)',
    backdropFilter: 'blur(40px) saturate(200%)',
    WebkitBackdropFilter: 'blur(40px) saturate(200%)',
  } as React.CSSProperties,
}

export const spectral = 'linear-gradient(90deg, #5fbeff, #af8ff4, #f05c6b, #ffcd83, #7ef1b3)'

export const springs = {
  snappy: { type: 'spring', stiffness: 420, damping: 32 } as const,
  gentle: { type: 'spring', stiffness: 300, damping: 26 } as const,
  sheet: { type: 'spring', stiffness: 400, damping: 36 } as const,
}

export const fadeUp = {
  initial: { opacity: 0, y: 8 },
  animate: { opacity: 1, y: 0 },
  transition: { duration: 0.24, ease: [0.25, 0.1, 0.25, 1.0] as [number, number, number, number] },
}

export function formatAddress(addr: string): string {
  if (!addr) return ''
  return `${addr.slice(0, 6)}...${addr.slice(-4)}`
}

export function formatDate(ts: number): string {
  return new Date(ts).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })
}

export function formatTime(ts: number): string {
  return new Date(ts).toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit' })
}
