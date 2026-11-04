/**
 * Privy-powered connect / account button for FlowPay.
 * Replaces ConnectKitButton throughout the app shell.
 */
import { useEffect, useState } from 'react'
import { usePrivy } from '@privy-io/react-auth'
import { useAccount, useDisconnect } from 'wagmi'
import { Loader2, LogOut, RefreshCw, Wallet } from 'lucide-react'
import { formatAddress, glass } from '../lib/design'

interface PrivyConnectButtonProps {
  /** Compact mode: show only address / icon, no label */
  compact?: boolean
}

export default function PrivyConnectButton({ compact = false }: PrivyConnectButtonProps) {
  const { ready, authenticated, login, logout } = usePrivy()
  const { address } = useAccount()
  const { disconnect } = useDisconnect()

  // If Privy never becomes ready (for example its dashboard rejects this site's domain),
  // stop spinning forever and let the user retry.
  const [timedOut, setTimedOut] = useState(false)
  useEffect(() => {
    if (ready) return
    const id = setTimeout(() => setTimedOut(true), 8000)
    return () => clearTimeout(id)
  }, [ready])

  if (!ready && timedOut) {
    return (
      <button
        onClick={() => window.location.reload()}
        title="The wallet service did not start. Check your connection, then retry."
        className="flex min-h-11 items-center gap-2 rounded-2xl px-4 py-2.5 text-sm font-semibold transition-all active:scale-[0.97]"
        style={{ ...glass.card, color: 'var(--ink)' }}
      >
        <RefreshCw className="size-4" />
        {!compact && <span>Retry wallet</span>}
      </button>
    )
  }

  if (!ready) {
    return (
      <button
        disabled
        className="flex items-center gap-2 rounded-2xl px-4 py-2.5 text-sm font-semibold opacity-60"
        style={{ background: 'var(--accent)', color: 'white' }}
      >
        <Loader2 className="size-4 animate-spin" />
        {!compact && <span>Loading…</span>}
      </button>
    )
  }

  if (authenticated && address) {
    return (
      <button
        onClick={() => { void logout(); disconnect() }}
        className="flex items-center gap-2 rounded-2xl px-4 py-2.5 text-sm font-semibold transition-all hover:opacity-80 active:scale-[0.97]"
        style={{
          background: 'var(--card-bg)',
          border: '1px solid var(--card-border)',
          backdropFilter: 'blur(16px)',
          WebkitBackdropFilter: 'blur(16px)',
          color: 'var(--ink)',
        }}
      >
        <span
          className="flex size-5 items-center justify-center rounded-full text-xs font-bold text-white"
          style={{ background: `hsl(${(address.charCodeAt(2) * 37) % 360}deg 50% 45%)` }}
        >
          {address.slice(2, 4).toUpperCase()}
        </span>
        {!compact && (
          <>
            <span className="mono text-xs">{formatAddress(address)}</span>
            <LogOut className="size-3.5 opacity-60" />
          </>
        )}
      </button>
    )
  }

  return (
    <button
      onClick={login}
      className="flex items-center gap-2 rounded-2xl px-4 py-2.5 text-sm font-semibold text-white transition-all hover:opacity-90 active:scale-[0.97]"
      style={{ background: 'var(--accent)' }}
    >
      <Wallet className="size-4" />
      {!compact && <span>Connect</span>}
    </button>
  )
}
