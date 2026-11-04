import { createContext } from 'react'

/**
 * DOM node (inside the themed app shell, above the tab bar) where bottom sheets render.
 * Sheets must not live inside the animated page content: a transformed ancestor traps
 * `position: fixed` children below the tab bar.
 */
export const OverlayRootContext = createContext<HTMLElement | null>(null)
