import { useState } from 'react'
import { motion, AnimatePresence } from 'framer-motion'
import { Calendar, Globe, Clock, Users, QrCode, BookUser, UserCircle, Zap } from 'lucide-react'
import { useAccount } from 'wagmi'
import PrivyConnectButton from './components/PrivyConnectButton'

import LandingPage from './components/LandingPage'
import ScheduledTransfers from './components/ScheduledTransfers'
import Remittances from './components/Remittances'
import TxHistory from './components/TxHistory'
import Contacts from './components/Contacts'
import QRPayment from './components/QRPayment'
import SplitPayment from './components/SplitPayment'
import Profile from './components/Profile'
import StudioBadge from './components/StudioBadge'
import ErrorBoundary from './components/ErrorBoundary'
import { OverlayRootContext } from './lib/overlay-context'
import { springs } from './lib/design'

const THEME_KEY = 'flowpay:theme'

const TABS = [
  { id: 'schedule', label: 'Schedule', Icon: Calendar },
  { id: 'remit', label: 'Remit', Icon: Globe },
  { id: 'history', label: 'History', Icon: Clock },
  { id: 'contacts', label: 'Contacts', Icon: BookUser },
  { id: 'qr', label: 'QR', Icon: QrCode },
  { id: 'split', label: 'Split', Icon: Users },
  { id: 'profile', label: 'Profile', Icon: UserCircle },
] as const

type TabId = typeof TABS[number]['id']

const spectral = 'linear-gradient(90deg, #5fbeff, #af8ff4, #f05c6b, #ffcd83, #7ef1b3)'

export default function App() {
  const { isConnected } = useAccount()
  const [landed, setLanded] = useState(false)
  const [activeTab, setActiveTab] = useState<TabId>('schedule')
  const [darkMode, setDarkMode] = useState(() => {
    try { return localStorage.getItem(THEME_KEY) === 'dark' } catch { return false }
  })

  // Layer for bottom sheets: outside the animated page so they always sit above the tab bar.
  const [overlayRoot, setOverlayRoot] = useState<HTMLElement | null>(null)

  const toggleDark = () => {
    setDarkMode((d) => {
      const next = !d
      try { localStorage.setItem(THEME_KEY, next ? 'dark' : 'light') } catch { /* storage unavailable */ }
      return next
    })
  }

  // If user hasn't gone past the landing page, show it
  if (!landed) {
    return <LandingPage onEnter={() => setLanded(true)} />
  }

  return (
    <OverlayRootContext.Provider value={overlayRoot}>
    <div
      data-theme={darkMode ? 'dark' : 'light'}
      className="relative min-h-dvh overflow-hidden"
      style={{ background: 'var(--page-gradient)', color: 'var(--ink)' }}
    >
      {/* Ambient blobs */}
      <div className="pointer-events-none fixed inset-0 overflow-hidden">
        <div
          style={{
            position: 'absolute', top: '5%', left: '-5%', width: 340, height: 340,
            borderRadius: '50%',
            background: 'radial-gradient(circle, var(--blob-a) 0%, transparent 70%)',
            filter: 'blur(70px)',
          }}
        />
        <div
          style={{
            position: 'absolute', bottom: '10%', right: '-5%', width: 320, height: 320,
            borderRadius: '50%',
            background: 'radial-gradient(circle, var(--blob-b) 0%, transparent 70%)',
            filter: 'blur(65px)',
          }}
        />
      </div>

      {/* Top nav */}
      <header
        className="relative z-20 mx-auto flex max-w-md items-center justify-between px-4 py-4"
        style={{
          backdropFilter: 'blur(20px)',
          WebkitBackdropFilter: 'blur(20px)',
          borderBottom: '1px solid var(--nav-border)',
        }}
      >
        <div className="flex items-center gap-2">
          <div
            className="flex size-8 items-center justify-center rounded-lg"
            style={{ background: 'var(--accent)' }}
          >
            <Zap className="size-4 text-white" />
          </div>
          <span
            className="display text-lg font-bold"
            style={{ color: 'var(--ink)' }}
          >
            FlowPay
          </span>
        </div>
        <PrivyConnectButton />
      </header>

      {/* Page content */}
      <main className="relative z-10 mx-auto max-w-md px-4 pb-28 pt-5">
        <AnimatePresence mode="wait">
          <motion.div
            key={activeTab}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -6 }}
            transition={springs.gentle}
          >
            <ErrorBoundary resetKey={activeTab}>
              {activeTab === 'schedule' && <ScheduledTransfers />}
              {activeTab === 'remit' && <Remittances />}
              {activeTab === 'history' && <TxHistory />}
              {activeTab === 'contacts' && <Contacts />}
              {activeTab === 'qr' && <QRPayment />}
              {activeTab === 'split' && <SplitPayment />}
              {activeTab === 'profile' && (
                <Profile darkMode={darkMode} onToggleDark={toggleDark} />
              )}
            </ErrorBoundary>
          </motion.div>
        </AnimatePresence>
        <StudioBadge />
      </main>

      {/* Bottom tab bar */}
      <nav
        className="fixed bottom-0 left-0 right-0 z-30 flex justify-center px-2 pb-safe"
        style={{ paddingBottom: 'env(safe-area-inset-bottom, 0px)' }}
      >
        <div
          className="mx-auto mb-3 flex w-full max-w-md items-center justify-around rounded-2xl px-1 py-2"
          style={{
            background: 'var(--nav-bg)',
            backdropFilter: 'blur(30px) saturate(200%)',
            WebkitBackdropFilter: 'blur(30px) saturate(200%)',
            border: '1px solid var(--nav-border)',
            boxShadow: '0 -4px 24px rgba(18,45,69,0.1)',
          }}
        >
          {TABS.map(({ id, label, Icon }) => {
            const active = activeTab === id
            return (
              <button
                key={id}
                onClick={() => setActiveTab(id)}
                className="relative flex min-w-0 flex-1 flex-col items-center gap-0.5 rounded-xl py-2 transition-all"
                style={{ minHeight: 52 }}
              >
                {active && (
                  <motion.div
                    layoutId="tab-bg"
                    className="absolute inset-0 rounded-xl"
                    style={{ background: 'var(--chip-bg)' }}
                    transition={springs.snappy}
                  />
                )}
                {/* Spectral dot for active */}
                {active && (
                  <div
                    className="absolute -top-0.5 h-0.5 w-6 rounded-full"
                    style={{ backgroundImage: spectral }}
                  />
                )}
                <Icon
                  className="relative size-5"
                  style={{ color: active ? 'var(--tab-active)' : 'var(--tab-inactive)' }}
                />
                <span
                  className="relative text-[10px] font-semibold leading-none"
                  style={{ color: active ? 'var(--tab-active)' : 'var(--tab-inactive)' }}
                >
                  {label}
                </span>
              </button>
            )
          })}
        </div>
      </nav>

      {/* Connection nudge if not connected */}
      {!isConnected && activeTab !== 'profile' && (
        <div
          className="fixed bottom-24 left-1/2 z-40 -translate-x-1/2 rounded-2xl px-5 py-3 text-center text-sm font-medium shadow-lg"
          style={{
            background: 'var(--nav-bg)',
            backdropFilter: 'blur(20px)',
            WebkitBackdropFilter: 'blur(20px)',
            border: '1px solid var(--nav-border)',
            color: 'var(--muted)',
          }}
        >
          Connect your wallet to transact
        </div>
      )}

      {/* Bottom sheets render here, above the tab bar */}
      <div ref={setOverlayRoot} className="relative z-50" />
    </div>
    </OverlayRootContext.Provider>
  )
}
