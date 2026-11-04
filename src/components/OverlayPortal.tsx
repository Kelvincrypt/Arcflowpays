import { useContext, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { OverlayRootContext } from '../lib/overlay-context'

/** Renders children into the app-level overlay layer so sheets always sit above the tab bar. */
export default function OverlayPortal({ children }: { children: ReactNode }) {
  const root = useContext(OverlayRootContext)
  if (!root) return null
  return createPortal(children, root)
}
