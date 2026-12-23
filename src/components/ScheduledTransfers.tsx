import { useCallback, useEffect, useMemo, useState } from 'react'
import { motion, AnimatePresence } from 'framer-motion'
import OverlayPortal from './OverlayPortal'
import { useAccount, useConfig, useReadContract, useSwitchChain } from 'wagmi'
import type { Config } from 'wagmi'
import { waitForTransactionReceipt, writeContract } from 'wagmi/actions'
import { erc20Abi, isAddress, parseEventLogs } from 'viem'
import type { Hash } from 'viem'
import { toast } from 'sonner'
import { Plus, Calendar, Loader2, X, Clock, ExternalLink } from 'lucide-react'
import { glass, spectral, springs, fadeUp, formatAddress, formatDate } from '../lib/design'
import { FLOWPAY_ADDRESS, FLOWPAY_ABI, FREQUENCY, FREQUENCY_LABELS, USDC_ADDRESS } from '../lib/flowpay'
import {
  saveSchedule,
  loadSchedules,
  updateScheduleStatus,
  saveHistory,
  type ScheduleRecord,
} from '../lib/storage'
import { parseAmount, Amount, buildTxExplorerUrl } from '../lib/money'
import { arcMainnet } from '../config'

const ARC_CHAIN_ID = arcMainnet.id
const USDC_DECIMALS = 6
const APPROVAL_PERIODS = 12n

const CATEGORIES = ['Rent', 'Education', 'Subscription', 'Savings', 'Utilities', 'Other']
const FREQUENCIES = [
  { label: 'One-time', value: FREQUENCY.ONCE },
  { label: 'Weekly', value: FREQUENCY.WEEKLY },
  { label: 'Monthly', value: FREQUENCY.MONTHLY },
]

function todayLocal(): string {
  const d = new Date()
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
}

function parseOnchainError(e: unknown): string {
  const err = e as { shortMessage?: string; message?: string } | undefined
  const msg = (err?.shortMessage ?? err?.message ?? '').toLowerCase()
  if (msg.includes('user rejected') || msg.includes('user denied') || msg.includes('rejected the request')) {
    return 'Transaction cancelled.'
  }
  if (msg.includes('enforcedpause') || msg.includes('paused')) return 'FlowPay is paused right now.'
  if (msg.includes('schedulenotdue')) return 'This payment is not due yet.'
  if (msg.includes('allowance')) return 'Approve USDC first, then try again.'
  if (msg.includes('insufficient')) return 'Not enough USDC (or gas) in your wallet.'
  if (msg.includes('reverted')) return 'The contract rejected the transaction. Check your inputs.'
  return 'Something went wrong. Please try again.'
}

/** Current unix time in seconds, refreshed every 30s so "Due now" appears without a reload. */
function useNowSeconds(): number {
  const [now, setNow] = useState(() => Math.floor(Date.now() / 1000))
  useEffect(() => {
    const id = setInterval(() => setNow(Math.floor(Date.now() / 1000)), 30_000)
    return () => clearInterval(id)
  }, [])
  return now
}

type Phase = 'idle' | 'wallet' | 'confirming'

/** Sends a transaction and waits for the real receipt; phases mirror the wallet and the chain. */
function useTx() {
  const config = useConfig()
  const [phase, setPhase] = useState<Phase>('idle')
  const run = useCallback(
    async (send: (config: Config) => Promise<Hash>) => {
      setPhase('wallet')
      try {
        const hash = await send(config)
        setPhase('confirming')
        const receipt = await waitForTransactionReceipt(config, { hash })
        if (receipt.status !== 'success') throw new Error('Transaction reverted')
        return { hash, receipt }
      } finally {
        setPhase('idle')
      }
    },
    [config],
  )
  return { phase, run }
}

function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div>
      <label className="mb-1.5 block text-xs font-semibold uppercase tracking-wider" style={{ color: 'var(--muted)' }}>
        {label}
      </label>
      {children}
    </div>
  )
}

interface CardProps {
  s: ScheduleRecord
  address: `0x${string}` | undefined
  wrongChain: boolean
  onChanged: () => void
}

function ScheduleCard({ s, address, wrongChain, onChanged }: CardProps) {
  const { switchChain } = useSwitchChain()
  const tx = useTx()
  const [action, setAction] = useState<'approve' | 'pay' | 'cancel' | null>(null)

  const scheduleId = s.scheduleId ? BigInt(s.scheduleId) : undefined
  const amountRaw = useMemo(() => {
    try {
      return parseAmount(ARC_CHAIN_ID, s.amount).raw
    } catch {
      return 0n
    }
  }, [s.amount])

  const { data: onchain, refetch: refetchSchedule } = useReadContract({
    address: FLOWPAY_ADDRESS,
    abi: FLOWPAY_ABI,
    functionName: 'getSchedule',
    args: scheduleId !== undefined ? [scheduleId] : undefined,
    chainId: ARC_CHAIN_ID,
    query: { enabled: scheduleId !== undefined },
  })
  const { data: allowance, refetch: refetchAllowance } = useReadContract({
    address: USDC_ADDRESS,
    abi: erc20Abi,
    functionName: 'allowance',
    args: address ? [address, FLOWPAY_ADDRESS] : undefined,
    chainId: ARC_CHAIN_ID,
    query: { enabled: !!address },
  })

  const nextExec = onchain ? Number(onchain[5]) : undefined
  const isActiveOnchain = onchain ? onchain[8] : undefined
  const nowSec = useNowSeconds()
  const due = nextExec !== undefined && nowSec >= nextExec
  const needsApproval = allowance !== undefined && allowance < amountRaw
  const busy = tx.phase !== 'idle'

  const approveAmount = s.frequency === FREQUENCY.ONCE ? amountRaw : amountRaw * APPROVAL_PERIODS

  const handle = async (kind: 'approve' | 'pay' | 'cancel') => {
    if (wrongChain) {
      switchChain({ chainId: ARC_CHAIN_ID })
      return
    }
    setAction(kind)
    try {
      if (kind === 'approve') {
        await tx.run((config) =>
          writeContract(config, {
            address: USDC_ADDRESS,
            abi: erc20Abi,
            functionName: 'approve',
            args: [FLOWPAY_ADDRESS, approveAmount],
            chainId: ARC_CHAIN_ID,
          }),
        )
        await refetchAllowance()
        toast.success('USDC approved.')
      } else if (kind === 'pay' && scheduleId !== undefined) {
        const { hash } = await tx.run((config) =>
          writeContract(config, {
            address: FLOWPAY_ADDRESS,
            abi: FLOWPAY_ABI,
            functionName: 'executeSchedule',
            args: [scheduleId],
            chainId: ARC_CHAIN_ID,
          }),
        )
        saveHistory({ type: 'schedule', label: s.label, recipient: s.recipient, amount: s.amount, txHash: hash, status: 'confirmed' })
        if (s.frequency === FREQUENCY.ONCE) updateScheduleStatus(s.id, 'executed')
        toast.success('Payment sent.')
        await Promise.all([refetchSchedule(), refetchAllowance()])
        onChanged()
      } else if (kind === 'cancel' && scheduleId !== undefined) {
        await tx.run((config) =>
          writeContract(config, {
            address: FLOWPAY_ADDRESS,
            abi: FLOWPAY_ABI,
            functionName: 'cancelSchedule',
            args: [scheduleId],
            chainId: ARC_CHAIN_ID,
          }),
        )
        updateScheduleStatus(s.id, 'cancelled')
        toast.success('Schedule cancelled.')
        onChanged()
      }
    } catch (e) {
      toast.error(parseOnchainError(e))
    } finally {
      setAction(null)
    }
  }

  const remove = () => {
    updateScheduleStatus(s.id, 'cancelled')
    onChanged()
  }

  const stale = scheduleId === undefined || isActiveOnchain === false

  let statusText = 'Checking status...'
  let statusColor = 'var(--muted)'
  if (scheduleId === undefined) statusText = 'Not saved onchain. Remove it and create it again.'
  else if (isActiveOnchain === false) statusText = 'Finished or cancelled onchain.'
  else if (nextExec !== undefined && due) { statusText = 'Due now'; statusColor = 'var(--success)' }
  else if (nextExec !== undefined) statusText = `Next payment ${formatDate(nextExec * 1000)}`

  const label = (kind: 'approve' | 'pay' | 'cancel', idle: string, wallet: string, confirming: string) =>
    action === kind && tx.phase === 'wallet' ? wallet : action === kind && tx.phase === 'confirming' ? confirming : idle

  return (
    <motion.div {...fadeUp} className="rounded-2xl p-4" style={glass.card}>
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2">
            <span className="truncate text-sm font-semibold" style={{ color: 'var(--ink)' }}>{s.label}</span>
            <span className="shrink-0 rounded-full px-2 py-0.5 text-xs font-medium" style={{ background: 'var(--chip-bg)', color: 'var(--muted)' }}>
              {s.category}
            </span>
          </div>
          <p className="mono mt-1 text-xs" style={{ color: 'var(--muted)' }}>To {formatAddress(s.recipient)}</p>
        </div>
        <div className="shrink-0 text-right">
          <div className="display text-lg font-bold tabular-nums" style={{ color: 'var(--ink)' }}>{s.amount}</div>
          <div className="text-xs" style={{ color: 'var(--subtle)' }}>USDC · {FREQUENCY_LABELS[s.frequency] ?? 'One-time'}</div>
        </div>
      </div>

      <div className="mt-3 flex items-center justify-between gap-2 text-xs">
        <span className="flex items-center gap-1.5 font-medium" style={{ color: statusColor }}>
          <Clock className="size-3.5" /> {statusText}
        </span>
        {s.txHash && (
          <a href={buildTxExplorerUrl(ARC_CHAIN_ID, s.txHash)} target="_blank" rel="noopener noreferrer"
            className="flex items-center gap-1 hover:underline" style={{ color: 'var(--accent-hover)' }}>
            Receipt <ExternalLink className="size-3" />
          </a>
        )}
      </div>

      <div className="mt-3 flex items-center gap-2">
        {stale ? (
          <button onClick={remove} className="min-h-11 flex-1 rounded-xl text-sm font-semibold" style={{ ...glass.pill, color: 'var(--muted)' }}>
            Remove
          </button>
        ) : (
          <>
            <button
              disabled={busy || (!wrongChain && !needsApproval && !due)}
              onClick={() => void handle(needsApproval ? 'approve' : 'pay')}
              className="flex min-h-11 flex-1 items-center justify-center gap-2 rounded-xl text-sm font-semibold text-white transition-all active:scale-[0.99] disabled:cursor-not-allowed disabled:opacity-40"
              style={{ background: 'var(--accent)' }}
            >
              {busy && action !== 'cancel' && <Loader2 className="size-4 animate-spin" />}
              {wrongChain ? 'Switch to Arc Mainnet'
                : needsApproval ? label('approve', 'Approve USDC', 'Confirm in wallet...', 'Approving...')
                : !due ? 'Not due yet'
                : label('pay', 'Pay now', 'Confirm in wallet...', 'Paying...')}
            </button>
            <button
              disabled={busy}
              onClick={() => void handle('cancel')}
              className="flex min-h-11 items-center justify-center gap-1.5 rounded-xl px-4 text-sm font-semibold disabled:opacity-40"
              style={{ ...glass.pill, color: 'var(--muted)' }}
            >
              {action === 'cancel' && busy ? <Loader2 className="size-4 animate-spin" /> : null}
              Cancel
            </button>
          </>
        )}
      </div>
      {!stale && needsApproval && (
        <p className="mt-2 text-xs" style={{ color: 'var(--subtle)' }}>
          {s.frequency === FREQUENCY.ONCE
            ? 'Approve this payment once so FlowPay can send it when you tap Pay.'
            : `Approves up to ${APPROVAL_PERIODS.toString()} payments so you do not have to approve every time.`}
        </p>
      )}
    </motion.div>
  )
}

export default function ScheduledTransfers() {
  const { address, chainId } = useAccount()
  const { switchChain } = useSwitchChain()
  const wrongChain = chainId !== ARC_CHAIN_ID
  const createTx = useTx()

  const [showForm, setShowForm] = useState(false)
  const [label, setLabel] = useState('')
  const [category, setCategory] = useState('Rent')
  const [recipient, setRecipient] = useState('')
  const [amount, setAmount] = useState('')
  const [frequency, setFrequency] = useState<number>(FREQUENCY.MONTHLY)
  const [startDate, setStartDate] = useState(todayLocal)
  const [records, setRecords] = useState<ScheduleRecord[]>(loadSchedules)

  const refresh = useCallback(() => setRecords(loadSchedules()), [])

  const schedules = records.filter(
    (s) => s.status === 'active' && (!s.owner || !address || s.owner.toLowerCase() === address.toLowerCase()),
  )

  const { data: usdcBalance } = useReadContract({
    address: USDC_ADDRESS,
    abi: erc20Abi,
    functionName: 'balanceOf',
    args: address ? [address] : undefined,
    chainId: ARC_CHAIN_ID,
    query: { enabled: !!address },
  })
  const formattedBalance = usdcBalance != null ? Amount.fromRaw(usdcBalance, USDC_DECIMALS).toFixed(2) : null

  const creating = createTx.phase !== 'idle'

  const handleCreate = async () => {
    if (!address) return
    if (wrongChain) {
      switchChain({ chainId: ARC_CHAIN_ID })
      return
    }
    const cleanLabel = label.trim()
    if (!cleanLabel) { toast.error('Add a label, for example "Monthly rent".'); return }
    if (!isAddress(recipient)) { toast.error('Enter a valid recipient address (0x...).'); return }
    let raw: bigint
    try { raw = parseAmount(ARC_CHAIN_ID, amount).raw } catch { raw = 0n }
    if (raw <= 0n) { toast.error('Enter an amount greater than zero.'); return }
    if (!startDate) { toast.error('Pick a start date.'); return }

    const startTs = BigInt(Math.floor(new Date(`${startDate}T00:00:00`).getTime() / 1000))
    try {
      const { hash, receipt } = await createTx.run((config) =>
        writeContract(config, {
          address: FLOWPAY_ADDRESS,
          abi: FLOWPAY_ABI,
          functionName: 'createSchedule',
          args: [recipient, raw, frequency, startTs, cleanLabel, category],
          chainId: ARC_CHAIN_ID,
        }),
      )
      const created = parseEventLogs({ abi: FLOWPAY_ABI, eventName: 'ScheduleCreated', logs: receipt.logs })
        .find((l) => l.address.toLowerCase() === FLOWPAY_ADDRESS.toLowerCase())
      saveSchedule({
        label: cleanLabel, category, recipient, amount, frequency, startDate,
        txHash: hash, scheduleId: created?.args.scheduleId.toString(), owner: address, status: 'active',
      })
      saveHistory({ type: 'schedule', label: cleanLabel, recipient, amount, txHash: hash, status: 'confirmed' })
      toast.success('Schedule created. Approve USDC when you are ready to pay.')
      refresh()
      setShowForm(false)
      setLabel(''); setRecipient(''); setAmount(''); setStartDate(todayLocal())
    } catch (e) {
      toast.error(parseOnchainError(e))
    }
  }

  const ctaLabel = !address ? 'Connect wallet'
    : wrongChain ? 'Switch to Arc Mainnet'
    : createTx.phase === 'wallet' ? 'Confirm in wallet...'
    : createTx.phase === 'confirming' ? 'Creating on Arc...'
    : 'Create schedule'

  const inputClass = 'w-full rounded-xl px-4 py-3 text-sm outline-none focus:ring-2 focus:ring-emerald-200'

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="display text-xl font-bold" style={{ color: 'var(--ink)' }}>Scheduled Transfers</h2>
          <p className="mt-0.5 text-xs" style={{ color: 'var(--muted)' }}>
            {schedules.length} active schedule{schedules.length !== 1 ? 's' : ''}
          </p>
        </div>
        <button
          onClick={() => setShowForm(true)}
          className="flex min-h-11 items-center gap-1.5 rounded-xl px-4 text-sm font-semibold text-white transition-all active:scale-[0.98]"
          style={{ background: 'var(--accent)' }}
        >
          <Plus className="size-4" /> New
        </button>
      </div>

      {address && formattedBalance != null && (
        <div className="rounded-2xl p-4" style={glass.inner}>
          <div className="flex items-center justify-between">
            <span className="text-xs font-medium" style={{ color: 'var(--muted)' }}>USDC Balance</span>
            <span className="display text-xl font-bold tabular-nums" style={{ color: 'var(--ink)' }}>{formattedBalance} USDC</span>
          </div>
        </div>
      )}

      {schedules.length === 0 ? (
        <motion.div {...fadeUp} className="rounded-3xl p-8 text-center" style={glass.card}>
          <Calendar className="mx-auto mb-3 size-10 opacity-30" style={{ color: 'var(--ink)' }} />
          <p className="text-sm font-medium" style={{ color: 'var(--muted)' }}>No active schedules</p>
          <p className="mt-1 text-xs" style={{ color: 'var(--subtle)' }}>Tap New to set up rent, fees or a subscription.</p>
        </motion.div>
      ) : (
        <div className="space-y-2">
          {schedules.map((s) => (
            <ScheduleCard key={s.id} s={s} address={address} wrongChain={!!address && wrongChain} onChanged={refresh} />
          ))}
        </div>
      )}

      <OverlayPortal>
      <AnimatePresence>
        {showForm && (
          <motion.div
            className="fixed inset-0 z-50 flex items-end justify-center"
            initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}
            onClick={() => !creating && setShowForm(false)}
          >
            <div className="absolute inset-0 bg-black/25 backdrop-blur-sm" />
            <motion.section
              className="relative flex w-full max-w-md flex-col overflow-hidden rounded-t-3xl"
              style={{ ...glass.sheet, maxHeight: '92dvh' }}
              initial={{ y: '100%' }} animate={{ y: 0 }} exit={{ y: '100%' }}
              transition={springs.sheet}
              onClick={(e) => e.stopPropagation()}
            >
              <div className="h-1 w-full shrink-0" style={{ backgroundImage: spectral }} />
              <div className="flex shrink-0 items-center justify-between px-5 pb-3 pt-4">
                <h3 className="display text-lg font-bold" style={{ color: 'var(--ink)' }}>New Schedule</h3>
                <button onClick={() => setShowForm(false)} disabled={creating} aria-label="Close"
                  className="flex size-11 items-center justify-center rounded-full disabled:opacity-40">
                  <X className="size-5" style={{ color: 'var(--muted)' }} />
                </button>
              </div>

              <div className="flex-1 space-y-4 overflow-y-auto overscroll-contain px-5 pb-4">
                <Field label="Label">
                  <input className={inputClass} style={glass.inner} placeholder="e.g. Monthly rent" maxLength={40}
                    value={label} onChange={(e) => setLabel(e.target.value)} />
                </Field>

                <Field label="Category">
                  <div className="flex flex-wrap gap-2">
                    {CATEGORIES.map((c) => (
                      <button key={c} onClick={() => setCategory(c)}
                        className="min-h-9 rounded-full px-3.5 text-xs font-medium transition-all"
                        style={category === c ? { background: 'var(--accent)', color: 'white' } : { ...glass.pill, color: 'var(--muted)' }}>
                        {c}
                      </button>
                    ))}
                  </div>
                </Field>

                <Field label="Recipient address">
                  <input className={`mono ${inputClass}`} style={glass.inner} placeholder="0x..."
                    autoCapitalize="none" autoCorrect="off" spellCheck={false}
                    value={recipient} onChange={(e) => setRecipient(e.target.value.trim())} />
                </Field>

                <Field label="Amount per payment">
                  <div className="rounded-2xl p-4" style={glass.inner}>
                    <input
                      inputMode="decimal"
                      className="display w-full bg-transparent text-3xl font-bold tabular-nums outline-none placeholder:text-[var(--subtle)]"
                      style={{ color: 'var(--ink)' }}
                      placeholder="0.00"
                      value={amount}
                      onChange={(e) => {
                        const v = e.target.value.replace(/[^0-9.]/g, '')
                        if (v === '' || /^\d*\.?\d*$/.test(v)) setAmount(v)
                      }}
                    />
                    <div className="mt-2 flex items-center justify-between">
                      <span className="text-xs" style={{ color: 'var(--subtle)' }}>USDC</span>
                      <button disabled={!formattedBalance} onClick={() => formattedBalance && setAmount(formattedBalance)}
                        className="text-xs font-semibold disabled:opacity-40" style={{ color: 'var(--accent-hover)' }}>
                        {formattedBalance ? `Balance: ${formattedBalance} · Max` : 'Balance unavailable'}
                      </button>
                    </div>
                  </div>
                </Field>

                <Field label="Frequency">
                  <div className="flex gap-2">
                    {FREQUENCIES.map((f) => (
                      <button key={f.value} onClick={() => setFrequency(f.value)}
                        className="min-h-11 flex-1 rounded-xl text-xs font-semibold transition-all"
                        style={frequency === f.value ? { background: 'var(--accent)', color: 'white' } : { ...glass.pill, color: 'var(--muted)' }}>
                        {f.label}
                      </button>
                    ))}
                  </div>
                </Field>

                <Field label="First payment date">
                  <input type="date" min={todayLocal()} className={inputClass} style={glass.inner}
                    value={startDate} onChange={(e) => setStartDate(e.target.value)} />
                </Field>
              </div>

              <div className="shrink-0 border-t px-5 pt-3 pb-[max(1rem,env(safe-area-inset-bottom))]"
                style={{ borderColor: 'var(--border)' }}>
                <button
                  disabled={creating || !address}
                  onClick={() => void handleCreate()}
                  className="flex min-h-12 w-full items-center justify-center gap-2 rounded-2xl text-sm font-semibold text-white transition-all active:scale-[0.99] disabled:cursor-not-allowed disabled:opacity-40"
                  style={{ background: 'var(--accent)' }}
                >
                  {creating && <Loader2 className="size-4 animate-spin" />}
                  {ctaLabel}
                </button>
                <p className="mt-2 text-center text-xs" style={{ color: 'var(--subtle)' }}>
                  No money moves now. You approve USDC when a payment is due.
                </p>
              </div>
            </motion.section>
          </motion.div>
        )}
      </AnimatePresence>
      </OverlayPortal>
    </div>
  )
}
