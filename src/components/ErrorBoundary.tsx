import { Component, type ErrorInfo, type ReactNode } from 'react'

interface Props {
  children: ReactNode
  /** Change this value to clear a previous error (for example the active tab id). */
  resetKey?: string
  /** Full-screen fallback for the root boundary; compact card for per-tab boundaries. */
  fullScreen?: boolean
}

interface State {
  error: Error | null
  resetKey?: string
}

export default class ErrorBoundary extends Component<Props, State> {
  state: State = { error: null, resetKey: this.props.resetKey }

  static getDerivedStateFromError(error: Error): Partial<State> {
    return { error }
  }

  static getDerivedStateFromProps(props: Props, state: State): Partial<State> | null {
    if (props.resetKey !== state.resetKey) return { error: null, resetKey: props.resetKey }
    return null
  }

  componentDidCatch(error: Error, info: ErrorInfo): void {
    console.error('FlowPay UI error:', error, info.componentStack)
  }

  render(): ReactNode {
    if (!this.state.error) return this.props.children

    const card = (
      <div
        role="alert"
        className="rounded-3xl p-6 text-center"
        style={{
          background: 'var(--card-bg, rgba(255,255,255,0.7))',
          border: '1px solid var(--card-border, rgba(255,255,255,0.7))',
          color: 'var(--ink, #122d45)',
        }}
      >
        <h2 className="display text-lg font-bold">Something went wrong</h2>
        <p className="mx-auto mt-1 max-w-xs text-sm" style={{ color: 'var(--muted, #6b6580)' }}>
          This screen hit an unexpected problem. Your funds and saved data are safe.
        </p>
        <div className="mt-4 flex justify-center gap-2">
          <button
            type="button"
            onClick={() => this.setState({ error: null })}
            className="min-h-11 rounded-xl px-4 text-sm font-semibold"
            style={{ border: '1px solid var(--border, rgba(18,45,69,0.12))' }}
          >
            Try again
          </button>
          <button
            type="button"
            onClick={() => window.location.reload()}
            className="min-h-11 rounded-xl px-4 text-sm font-semibold text-white"
            style={{ background: 'var(--accent, #122d45)' }}
          >
            Reload app
          </button>
        </div>
      </div>
    )

    if (!this.props.fullScreen) return card
    return <div className="mx-auto flex min-h-dvh max-w-md items-center px-4">{card}</div>
  }
}
