# FlowPay: Design Doc

## 1. Metadata

| Field | Value |
| --- | --- |
| Status | Draft (awaiting your sign-off) |
| Target chain | Arc Mainnet (chain ID 5042). You deploy from your own wallet |
| Language / toolchain | Solidity 0.8.28, Foundry, OpenZeppelin 5.x |
| Token | Arc USDC, ERC-20 view at `0x3600000000000000000000000000000000000000` (symbol `USDC`, 6 decimals, confirmed onchain) |
| Reviews | [ ] Design (you)  [ ] Security (internal review, not a substitute for a third-party audit)  [ ] Independent audit (recommended before mainnet) |

## 2. Action Items (living)

_None yet._

## 3. Goals / Non-Goals

**Goals**
- Let a wallet schedule recurring or one-time USDC payments that anyone can trigger once due.
- Let a wallet send a cross-border remittance (USDC plus a corridor code and memo) in one call.
- Never custody user funds: money moves directly from payer to recipient.
- Keep the frontend ABI (`src/lib/flowpay.ts`) working, with one deliberate change (see 10, `RemittanceSent`).

**Non-Goals**
- No fees, no treasury, no FX conversion onchain (the FX preview in the app is informational).
- No upgradeability, no token rescue, no signature-based (gasless) flows.
- No calendar-aware months, no automatic execution (a bot, the recipient or the payer calls `executeSchedule`).

## 4. Requirements

**Functional**
- F1. `createSchedule` stores a schedule owned by the caller.
- F2. `executeSchedule` can be called by anyone once `block.timestamp >= nextExecution`; pays the saved recipient from the schedule owner.
- F3. Recurring schedules advance `nextExecution` by exactly one period per call; `ONCE` schedules deactivate.
- F4. `cancelSchedule` lets only the schedule owner deactivate it, at any time, including while paused.
- F5. `sendRemittance` moves USDC from caller to recipient and emits the corridor code and memo.
- F6. The owner can pause and unpause `createSchedule`, `executeSchedule` and `sendRemittance`.

**Security (testable assertions)**
- S1. No path moves USDC from an address other than the schedule owner (execute) or `msg.sender` (remittance).
- S2. No path sends USDC to any address other than the stored recipient / the supplied recipient.
- S3. The contract's USDC balance is always 0 from its own logic; the owner has no function that moves user funds.
- S4. Execution cannot happen before `nextExecution`, nor on an inactive schedule, nor twice for the same period.
- S5. `cancelSchedule` is never blocked by pause.
- S6. A failed transfer reverts the whole call, leaving schedule state unchanged.

## 5. Terminology and Actors

- **Schedule**: a stored instruction to pay `amount` USDC from `owner` to `recipient` on a cadence.
- **Frequency**: `0` ONCE, `1` WEEKLY (7 days), `2` MONTHLY (30 days, fixed, not calendar months).
- **Corridor code**: free-form short tag such as `NGN` (3 to 8 bytes), recorded in the event only.

| Actor | On/off-chain | Trust | Can do |
| --- | --- | --- | --- |
| Schedule owner / remitter | Onchain (EOA or contract) | Untrusted | Create, cancel own schedules; send remittances; must approve USDC allowance |
| Executor (anyone) | Onchain | Untrusted | Trigger a due schedule; cannot change recipient or amount |
| Recipient | Onchain | Untrusted | Receives USDC; may trigger execution |
| Contract owner | Onchain (should be a multisig) | Semi-trusted | Pause, unpause, two-step transfer ownership. Cannot touch funds or schedules |
| USDC token | Onchain | Trusted external | Enforces balances, allowances and its own blocklist |

## 6. Language / Runtime

- Solidity 0.8.28 (checked arithmetic), EVM version as set in `foundry.toml`.
- OpenZeppelin: `Ownable2Step`, `Pausable`, `ReentrancyGuard`, `SafeERC20`, `IERC20`.

## 7. Transaction and Execution Model

Every call is atomic. The only external call is `USDC.safeTransferFrom`, made last (checks, effects, then interaction) and guarded by `nonReentrant`. USDC has no transfer hooks, so reentrancy is defence in depth.

## 8. Chain Standards and Interfaces

- USDC through its ERC-20 interface only. On Arc, USDC is also the native gas token, but this contract never uses `msg.value` and never reads the native view.
- Decimals are 6 for the ERC-20 view. The contract stores raw amounts and does no scaling.

## 9. Architecture Overview

```mermaid
sequenceDiagram
    participant P as Payer
    participant F as FlowPay
    participant U as USDC
    participant R as Recipient
    P->>U: approve(FlowPay, allowance)
    P->>F: createSchedule(...)
    Note over F: stores schedule, no funds move
    R-->>F: executeSchedule(id) once due (anyone may call)
    F->>U: transferFrom(payer, recipient, amount)
    U-->>R: amount
```

**Flow of funds**

| Step | Who moves what | Invariant |
| --- | --- | --- |
| approve | Payer grants FlowPay an allowance | Allowance is the payer's cap on total pulls |
| createSchedule | Nothing moves | Contract USDC balance unchanged |
| executeSchedule | USDC: payer to recipient, via `transferFrom` | Amount equals stored amount; recipient equals stored recipient; once per due period |
| sendRemittance | USDC: caller to recipient | From is always `msg.sender` |
| Resting state | Contract holds 0 USDC | Anything sent directly to the contract is not recoverable (see 19) |

Dependencies: the Arc USDC contract; the chain's `block.timestamp`.

## 10. Contract Design

**Roles**

| Role | Holder | Permissions | Why |
| --- | --- | --- | --- |
| `owner` | You at deploy; move to a multisig | `pause`, `unpause`, two-step ownership transfer. `renounceOwnership` is disabled | Emergency stop only |

**Storage**

| Variable | Type | Notes |
| --- | --- | --- |
| `USDC` | `IERC20 immutable` | Set in constructor |
| `nextScheduleId` | `uint256` | Starts at 1; ids are global |
| `schedules` | `mapping(uint256 => Schedule)` | See struct |
| `_scheduleCount` | `mapping(address => uint256)` | Schedules ever created per owner (backs `scheduleCount`) |

```solidity
struct Schedule {
    address owner;
    address recipient;
    uint96  amount;        // USDC raw units (6 decimals)
    uint8   frequency;     // 0 ONCE, 1 WEEKLY, 2 MONTHLY
    bool    active;
    uint64  startDate;
    uint64  nextExecution;
    string  label;         // max 64 bytes
    string  category;      // max 32 bytes
}
```

**Modifiers**: `whenNotPaused` (create, execute, remittance), `nonReentrant` (execute, remittance), `onlyOwner` (pause, unpause).

**Write functions**

| Function | Caller | State / effect | Events | Reverts |
| --- | --- | --- | --- | --- |
| `constructor(address usdc, address initialOwner)` | Deployer | Sets `USDC`, owner, `nextScheduleId = 1` | `OwnershipTransferred` | usdc or owner is zero; usdc has no code |
| `createSchedule(recipient, amount, frequency, startDate, label, category) returns (id)` | Anyone | New active schedule. `startDate` in the past or `0` is raised to `block.timestamp`. `nextExecution = startDate` | `ScheduleCreated(id, owner, recipient, amount)` | paused; recipient zero or this contract; amount zero or above `uint96` max; frequency above 2; label or category too long |
| `executeSchedule(id)` | Anyone | If `ONCE`: `active = false`. Else `nextExecution += period`. Then `transferFrom(owner, recipient, amount)` | `ScheduleExecuted(id, amount)` | paused; unknown or inactive; not yet due; transfer fails (allowance, balance, USDC blocklist) |
| `cancelSchedule(id)` | Schedule owner | `active = false` | `ScheduleCancelled(id)` | not the owner; already inactive. Never blocked by pause |
| `sendRemittance(recipient, amount, corridorCode, memo)` | Anyone | `transferFrom(msg.sender, recipient, amount)` | `RemittanceSent(sender, recipient, amount, corridorCode, memo)` | paused; recipient zero or this contract; amount zero; corridor code not 3 to 8 bytes; memo above 256 bytes; transfer fails |
| `pause()` / `unpause()` | Owner | Toggles pause | `Paused` / `Unpaused` | not owner |
| `transferOwnership` / `acceptOwnership` | Owner / pending owner | Two-step handover | OZ events | OZ rules |

**Read functions**: `getSchedule(id)` (same return tuple as today), `scheduleCount(owner)`, `USDC()`, `paused()`, `owner()`.

**Deliberate ABI change**: `RemittanceSent` gains a `memo` field, otherwise the memo parameter would be discarded. The frontend ABI is updated after deploy. Other signatures match `src/lib/flowpay.ts`.

**Pseudocode, `executeSchedule`**

```text
s = schedules[id]
require(s.active)
require(block.timestamp >= s.nextExecution)
if s.frequency == ONCE: s.active = false
else:                   s.nextExecution += (WEEK or 30 days)
emit ScheduleExecuted(id, s.amount)
USDC.safeTransferFrom(s.owner, s.recipient, s.amount)   // last
```

## 11. Specification tables per feature area

N/A: the contract does not implement a baseline token spec.

## 12. Deployment and Initialization

- Plain constructor, no initializer. Arguments: `usdc = 0x3600000000000000000000000000000000000000`, `initialOwner = <your multisig or wallet>`.
- You deploy from your own wallet and pay gas in USDC. Arc Studio does not deploy to mainnet.
- Runbook: deploy, read `owner()` and `USDC()` to confirm, then give me the address so I update the app, README and AGENTS.md.

## 13. Upgradeability

None (immutable). Migration story: contract switch. A v2 is a new address; the frontend re-points; old schedules keep working on v1 (users cancel them there). If v1 is paused for good, users can still cancel and revoke their USDC allowance.

## 14. Key Management and Signing

One privileged key (`owner`). Use a hardware wallet or a multisig. No signatures are used, so there is no replay surface.

## 15. Security Considerations

| Vulnerability | Applicable? | Mitigation |
| --- | --- | --- |
| Reentrancy | Yes (one external call) | CEI plus `nonReentrant` |
| Access control | Yes | Owner-only pause; cancel restricted to schedule owner; execute is intentionally open and cannot redirect funds |
| Integer overflow | Checked 0.8; amount packed into `uint96` | Explicit bound check before cast; no `unchecked` blocks |
| Unchecked external call | Yes | `SafeERC20` |
| Fee-on-transfer / rebasing | No for USDC | Token is fixed to Arc USDC in an immutable |
| Signature replay | N/A | No signatures |
| Front-running / MEV | Low | Executing early is impossible; executing first only pays the saved recipient on time |
| Oracle / flash loan | N/A | No prices onchain |
| Denial of service | Yes | No loops; text lengths capped; one period per call. A recipient blocked by USDC makes that one schedule revert until cancelled |
| Delegatecall / proxy | N/A | Immutable |
| Timestamp dependence | Yes | Used only for due dates; seconds-level miner or sequencer drift is acceptable |
| Approval persistence | Yes | Allowance is set by the payer; UI should suggest an exact or bounded allowance and offer revoke |
| Centralization | Yes | Owner can only pause; no fund access |
| Griefing via third-party execution | Yes | Executor cannot change recipient, amount or timing; payer always agreed by creating the schedule |

## 16. Trust Model and Threat Analysis

| Actor | Worst case if compromised | Mitigation | Detection |
| --- | --- | --- | --- |
| Owner key | Pause the app indefinitely (users can still cancel and revoke allowances). Cannot move funds | Multisig, two-step transfer, no renounce | `Paused` / `OwnershipTransferStarted` events |
| Payer key | Attacker creates schedules paying out of the payer's allowance | Keep allowance bounded; revoke on USDC | `ScheduleCreated` events |
| USDC contract | Blocklist or pause on USDC halts transfers | Out of our control; surfaced as reverts | Failed `executeSchedule` calls |

## 17. Emergency Response and Circuit Breakers

- `pause()` stops new schedules, executions and remittances. `cancelSchedule` still works.
- Playbook: pause, announce, tell users to cancel schedules and revoke allowances, deploy a fixed version, re-point the app.
- No rate limits (not needed: the contract holds no funds).

## 18. Failure Scenarios

- **Payer has insufficient balance or allowance at execution**: `transferFrom` reverts, so the schedule date does not advance and it stays due. Anyone can retry after the payer tops up.
- **Recipient is blocked by USDC**: every execution reverts; the payer cancels.
- **Paused mid-cycle**: due dates keep their values; after unpause, each due schedule is executed one period per call (catching up if several periods were missed).
- **Executor bot calls twice in the same block**: the second call fails the due-date check for non-late schedules; late schedules can legitimately be caught up one period at a time.

## 19. Priorities and Tradeoffs

| Decision | Tradeoff | Alternatives rejected |
| --- | --- | --- |
| Anyone can execute | Third parties can trigger payments the payer already authorised; no keeper trust needed | Owner-only (needs the payer online); recipient-only |
| One period per call | A very late schedule needs several calls | Skip missed periods (silently loses payments); pay all missed in one call (unbounded loop, big surprise pull) |
| Fixed 30-day "monthly" | Drifts against calendar months | Calendar-month math (more code and bug surface) |
| Pull via allowance, no escrow | Payment fails if funds or allowance are missing | Prefund escrow (contract custody, bigger attack surface) |
| Single owner pauses | Fewer roles to manage | Separate pauser role (more keys; add later if needed) |
| No rescue function | Tokens sent directly to the contract are lost | Owner rescue (adds a privileged path near funds) |
| Immutable | A bug needs a redeploy | UUPS proxy (more risk and complexity) |

## 20. Testing Strategy

- Foundry unit tests: every function, every revert, every event; pause behaviour; cancel while paused; ONCE, WEEKLY, MONTHLY progression; late-catch-up across several periods.
- Fuzz: amounts, frequencies, timestamps; `uint96` boundary; recipient and owner balances conserved.
- Invariants: contract USDC balance is always 0; a schedule never executes before `nextExecution`; total paid equals the number of executions times the amount.
- Static analysis with Slither; a thorough internal security review.
- Fork rehearsal against Arc state before you broadcast.
- Command: `forge test`.

## 21. Third-party Libraries

| Library | Version | Already a dependency? | Why |
| --- | --- | --- | --- |
| `@openzeppelin/contracts` | As pinned in `package.json` | Yes | Audited `Ownable2Step`, `Pausable`, `ReentrancyGuard`, `SafeERC20` |

## 22. Monitoring and Alerting

| Event | Alert when | Severity |
| --- | --- | --- |
| `Paused` / `Unpaused` | Any | High |
| `OwnershipTransferStarted` / `OwnershipTransferred` | Any | High |
| `ScheduleExecuted` | Gap between due date and execution is unusually large | Low |
| Failed `executeSchedule` transactions | Repeated failures for one id | Low |

## 23. Cross-Functional Stakeholders

You (product and operations owner). An independent auditor before mainnet is strongly recommended.

## 24. Message Encoding

N/A: no cross-chain messages.

## 25. Types and Enums

`Frequency`: `ONCE = 0`, `WEEKLY = 1`, `MONTHLY = 2` (matches `FREQUENCY` in `src/lib/flowpay.ts`).

## 26. Worked Example

You create a 50 USDC weekly rent schedule starting tomorrow:

1. `USDC.approve(FlowPay, 200e6)`: allowance for four payments.
2. `createSchedule(landlord, 50e6, 1, tomorrow, "Rent", "Housing")`: emits `ScheduleCreated`; no funds move.
3. A week later someone calls `executeSchedule(id)`: 50 USDC goes from you to the landlord; `nextExecution` advances 7 days; `ScheduleExecuted` is emitted.
4. You call `cancelSchedule(id)` when you want to stop.
