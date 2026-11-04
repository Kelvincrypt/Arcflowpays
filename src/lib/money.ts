/**
 * USDC amount and explorer-link helpers (ERC-20 view, 6 decimals).
 * Self-contained so the app does not depend on generated helper modules.
 */
import { formatUnits, parseUnits } from 'viem'
import { arcMainnet } from '../config'

export const USDC_DECIMALS = 6

export class Amount {
  private constructor(readonly raw: bigint, readonly decimals: number) {}

  static fromRaw(raw: bigint, decimals: number = USDC_DECIMALS): Amount {
    return new Amount(raw, decimals)
  }

  toFixed(places: number = 2): string {
    const n = Number(formatUnits(this.raw, this.decimals))
    return n.toFixed(places)
  }
}

/** Parse a decimal string such as "12.5" into a USDC Amount (throws on invalid input). */
export function parseAmount(_chainId: number, value: string): Amount {
  const trimmed = value.trim()
  const [whole = '0', frac = ''] = trimmed.split('.')
  const clipped = `${whole === '' ? '0' : whole}.${frac.slice(0, USDC_DECIMALS)}`
  return Amount.fromRaw(parseUnits(clipped, USDC_DECIMALS), USDC_DECIMALS)
}

const explorerBase = arcMainnet.blockExplorers.default.url

export function buildTxExplorerUrl(_chainId: number, hash: string): string {
  return `${explorerBase}/tx/${hash}`
}

export function buildAddressExplorerUrl(_chainId: number, address: string): string {
  return `${explorerBase}/address/${address}`
}
