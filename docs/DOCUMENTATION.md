# Arcflowpays Documentation

Arcflowpays (called **FlowPay** in the code and the smart contract) is a non-custodial USDC payments app on Arc Mainnet. This document covers how to use the app, how the smart contract behaves, how to run and deploy the project, and what to do when something goes wrong.

- Live app: https://arcflowpays.vercel.app
- Source: https://github.com/Kelvincrypt/Arcflowpays
- Contract (Arc Mainnet): [`0x30B2A9e0b1000376A1Fb993ab092eA6D2847eC68`](https://explorer.arc.io/address/0x30B2A9e0b1000376A1Fb993ab092eA6D2847eC68)
- Founder: Kelvin, [@kelvinethh](https://x.com/kelvinethh?s=11) on X
- Project on X: [@arcflowpays](https://x.com/arcflowpays?s=11)

---

## Contents

1. [Overview](#1-overview)
2. [Quick start for users](#2-quick-start-for-users)
3. [Feature guide](#3-feature-guide)
4. [How payments work](#4-how-payments-work)
5. [Smart contract reference](#5-smart-contract-reference)
6. [Security model](#6-security-model)
7. [Architecture](#7-architecture)
8. [Developer setup](#8-developer-setup)
9. [Configuration](#9-configuration)
10. [Testing](#10-testing)
11. [Deployment](#11-deployment)
12. [Troubleshooting](#12-troubleshooting)
13. [Known limitations](#13-known-limitations)
14. [Glossary](#14-glossary)

---

## 1. Overview

### What it does

| Capability | Summary |
|---|---|
| Scheduled transfers | Record a recurring or one-time USDC payment (rent, school fees, subscriptions). It is paid from your wallet to the recipient when it falls due. |
| Cross-border remittances | Send USDC to a recipient with a corridor code (NGN, GHS, KES, PHP, MXN, INR) and a memo, with an estimated local-currency preview. |
| Split payments | Divide a USDC amount across several recipients in one guided flow. |
| QR payments | Generate a scannable code from your wallet address with an optional amount and label. |
| Contacts | Save wallet addresses under nicknames. |
| History | A local record of schedules, remittances and splits. |
| Profile | Wallet address, USDC balance, schedule count, dark mode, contract link, sign out. |

### Why Arc

Arc is Circle's blockchain where **USDC is the native gas token**. You pay fees in the same dollar you are sending, so there is no second token to buy. Arcflowpays runs on **Arc Mainnet (chain ID 5042)**.

### Design principles

- **Non-custodial.** The contract never holds your funds. USDC moves directly from the payer to the recipient.
- **Simple rules.** No fees, no upgrade path, no hidden admin power over your money.
- **Verifiable.** The contract is live on Arc Mainnet and the code is public on GitHub.

---

## 2. Quick start for users

1. **Open the app** at https://arcflowpays.vercel.app and choose **Launch app**.
2. **Connect.** Tap **Connect** and sign in with email or a wallet. (If the button shows **Retry wallet**, see [Troubleshooting](#12-troubleshooting).)
3. **Check the network.** Your wallet must be on **Arc Mainnet (5042)**. The app shows **Switch to Arc Mainnet** when it is not.
4. **Get USDC on Arc Mainnet.** You need USDC for the payment itself and a small amount for gas. USDC is the gas token on Arc.
5. **Make a small test payment first**, for example a 0.01 USDC remittance, before real amounts.

### Adding Arc Mainnet to a wallet manually

| Field | Value |
|---|---|
| Network name | Arc Mainnet |
| RPC URL | `https://rpc.mainnet.arc.io` |
| Chain ID | `5042` |
| Currency symbol | `USDC` |
| Block explorer | `https://explorer.arc.io` |

---

## 3. Feature guide

The app has seven tabs in the bottom bar: **Schedule, Remit, History, Contacts, QR, Split, Profile**.

### 3.1 Schedule

Create and manage payments that are due on a date.

**Create a schedule**

1. Tap **New**.
2. Fill in: **Label** (up to 64 bytes), **Category** (Rent, Education, Subscription, Savings, Utilities, Other), **Recipient address**, **Amount (USDC)**, **Frequency** (One-time, Weekly, Monthly) and **Start date**.
3. Tap **Create schedule** and confirm in your wallet.

Creating a schedule only records your instruction onchain. **No money moves and no approval is needed at this step.**

**Pay a schedule**

Each schedule card shows its next payment date, or **Due now**.

1. If the card says **Approve USDC**, approve once. For repeating schedules this approves up to 12 payments. For one-time schedules it approves exactly the payment amount.
2. When the schedule is due, tap **Pay now** and confirm.

**Important:** payments are **not automatic**. Someone has to trigger each payment once it is due. That can be you, your recipient, or any bot. The money always goes to the recipient you saved, never to the person who triggers it.

**Cancel a schedule.** Tap **Cancel** on a card. Cancelling works even while the contract is paused.

**Frequencies**

| Frequency | Period |
|---|---|
| One-time | Pays once, then the schedule ends. |
| Weekly | 7 days between payments. |
| Monthly | 30 days between payments (a fixed 30-day period, not a calendar month). |

If a payment is triggered late, each call pays **one** period and moves the next due date forward by one period. Missed periods are not skipped, so a late schedule can be caught up with repeated calls.

**Old entries.** Schedules saved in your browser before the contract update have no onchain ID. They show **Not saved onchain** with a **Remove** button. Create them again.

### 3.2 Remit

Send USDC across borders.

1. Choose a corridor: NGN (Nigeria), GHS (Ghana), KES (Kenya), PHP (Philippines), MXN (Mexico) or INR (India).
2. Enter the recipient address, the amount and an optional memo.
3. Review the **estimated** local-currency amount. This preview uses fixed rates built into the app, not live market rates.
4. Confirm. The app asks for a USDC approval and then calls `sendRemittance`.

The recipient receives USDC. The corridor code and memo are written to the public event log, so do not put private information in the memo.

### 3.3 History

Shows your schedules, remittances and splits with status and explorer links. History is stored **in your browser only** (see [Known limitations](#13-known-limitations)).

### 3.4 Contacts

Save addresses with nicknames and copy them quickly. Contacts are stored in your browser only.

### 3.5 QR

Generates a QR code and link from your wallet address, with an optional amount and label. You can copy the link or download the QR image (`flowpay-qr.png`).

### 3.6 Split

Add several recipients with an amount each. The app sends **separate USDC transfers one after another** and shows progress. Each transfer is its own transaction, so you confirm each one in your wallet.

### 3.7 Profile

Shows your address, USDC balance and schedule count, a dark mode switch, a link to the contract on the explorer, and **Sign out**. Dark mode is remembered on your device.

---

## 4. How payments work

### The approval model

USDC is an ERC-20 token. For a contract to move your USDC, you must first grant it an **allowance**.

```
You ──approve(FlowPay, amount)──▶ USDC token
Anyone ──executeSchedule(id)──▶ FlowPay ──transferFrom(you → recipient)──▶ USDC token
```

- The allowance is your cap on how much the contract can pull. Approve only what you intend to pay.
- You can reduce or revoke an allowance at any time from your wallet by approving a lower amount.
- Creating a schedule never needs an allowance. Executing one does.

### Two views of USDC on Arc

On Arc, USDC is both the native gas token and an ERC-20 token. They are the **same pool of money** shown two ways. The app displays a single USDC balance from the ERC-20 view, which uses **6 decimals**. Amounts in the contract are raw 6-decimal units (1 USDC = `1000000`).

### Lifecycle of a scheduled payment

```mermaid
sequenceDiagram
    participant U as Payer
    participant C as FlowPay contract
    participant T as USDC
    participant R as Recipient
    U->>C: createSchedule(recipient, amount, frequency, startDate, label, category)
    C-->>U: scheduleId (ScheduleCreated event)
    U->>T: approve(FlowPay, allowance)
    Note over C: time passes until nextExecution
    U->>C: executeSchedule(scheduleId) (anyone may call)
    C->>T: transferFrom(payer, recipient, amount)
    T-->>R: USDC
    C-->>U: ScheduleExecuted event
```

---

## 5. Smart contract reference

Source: `contracts/FlowPay.sol`. Design notes: `contracts/FlowPay-design.md`.

| Item | Value |
|---|---|
| Name | `FlowPay` |
| Network | Arc Mainnet, chain ID 5042 |
| Address | `0x30B2A9e0b1000376A1Fb993ab092eA6D2847eC68` |
| USDC | `0x3600000000000000000000000000000000000000` (6 decimals) |
| Owner | `0xAAa43A0d49DAf7bF7a98D45b0f4A98deA6Ea861a` |
| Solidity | `^0.8.20` (built and tested with 0.8.28, EVM `paris`, optimizer 200 runs) |
| Libraries | OpenZeppelin Contracts 5.1.0 (`Ownable2Step`, `Pausable`, `ReentrancyGuard`, `SafeERC20`) |
| Upgradeable | No |
| Fees | None |

### Constructor

`constructor(address usdc, address initialOwner)`

Reverts with `InvalidUSDC` if `usdc` is the zero address or has no code.

### Write functions

| Function | Who can call | What it does |
|---|---|---|
| `createSchedule(address recipient, uint256 amount, uint8 frequency, uint256 startDate, string label, string category) returns (uint256 scheduleId)` | Anyone, when not paused | Records a schedule owned by the caller. Moves no funds. |
| `executeSchedule(uint256 scheduleId)` | Anyone, when not paused | Pays one due installment from the schedule owner to the saved recipient. |
| `cancelSchedule(uint256 scheduleId)` | The schedule owner only | Deactivates the schedule. Works while paused. |
| `sendRemittance(address recipient, uint256 amount, string corridorCode, string memo)` | Anyone, when not paused | Transfers USDC from the caller to the recipient and logs the corridor and memo. |
| `pause()` / `unpause()` | Contract owner | Stops or resumes creating, executing and remitting. |
| `transferOwnership(address)` / `acceptOwnership()` | Owner / pending owner | Two-step ownership transfer. |
| `renounceOwnership()` | Owner | Always reverts. Renouncing is disabled. |

### Read functions

| Function | Returns |
|---|---|
| `getSchedule(uint256 scheduleId)` | `(owner, recipient, amount, frequency, startDate, nextExecution, label, category, active)`. An unknown ID returns zero values. |
| `scheduleCount(address owner)` | Number of schedules ever created by that address, including inactive ones. |
| `schedules(uint256)` | The public schedule mapping. |
| `nextScheduleId()` | The next ID to be assigned. IDs start at 1. |
| `USDC()` | The USDC token address. |
| `owner()`, `pendingOwner()`, `paused()` | Standard administration state. |

### Rules and limits

| Rule | Detail |
|---|---|
| Recipient | Must not be the zero address or the contract itself. |
| Amount | Must be greater than 0 and fit in `uint96`. |
| Frequency | `0` once, `1` weekly (7 days), `2` monthly (30 days). Anything else reverts. |
| Start date | A past or zero date is raised to the current block time (due immediately). Must fit in `uint64`. |
| Label | Up to 64 bytes. |
| Category | Up to 32 bytes. |
| Corridor code | 3 to 8 bytes. |
| Memo | Up to 256 bytes. |
| Execution | Reverts if the schedule is unknown, inactive, or not yet due. A failed USDC transfer reverts everything, leaving the schedule due. |

### Events

| Event | Fields |
|---|---|
| `ScheduleCreated` | `scheduleId` (indexed), `owner` (indexed), `recipient`, `amount` |
| `ScheduleExecuted` | `scheduleId` (indexed), `amount` |
| `ScheduleCancelled` | `scheduleId` (indexed) |
| `RemittanceSent` | `sender` (indexed), `recipient` (indexed), `amount`, `corridorCode`, `memo` |

### Custom errors

`InvalidUSDC`, `InvalidRecipient`, `InvalidAmount`, `InvalidFrequency`, `TimestampOutOfRange`, `LabelTooLong`, `CategoryTooLong`, `InvalidCorridorCodeLength`, `MemoTooLong`, `UnknownSchedule`, `InactiveSchedule`, `ScheduleNotDue`, `NotScheduleOwner`, `OwnershipRenunciationDisabled`. Pausing also uses OpenZeppelin's `EnforcedPause`.

### Calling the contract directly

The ABI the app uses is in `src/lib/flowpay.ts`. Example with `viem`:

```ts
import { createPublicClient, http } from 'viem'
import { FLOWPAY_ABI, FLOWPAY_ADDRESS } from './src/lib/flowpay'
import { arcMainnet } from './src/config'

const client = createPublicClient({ chain: arcMainnet, transport: http() })
const schedule = await client.readContract({
  address: FLOWPAY_ADDRESS,
  abi: FLOWPAY_ABI,
  functionName: 'getSchedule',
  args: [1n],
})
```

---

## 6. Security model

### What the design guarantees

- The contract holds no USDC at rest. There is no function to withdraw funds, because there are no funds in the contract.
- A trigger can only send USDC from the schedule owner to the recipient the owner saved, in the amount the owner saved.
- Nobody else's allowance can be spent on your schedule, and nobody can create a schedule that spends another person's USDC.
- The owner cannot touch user funds. The owner's only powers are pause, unpause and transferring ownership.
- Cancelling is never blocked by a pause.
- Reentrancy is guarded and token transfers use `SafeERC20`.

### Trust assumptions and risks

| Risk | Detail |
|---|---|
| Pause power | The owner can stop new activity. This protects users in an emergency but is a centralisation point. Use a multisig for the owner. |
| Token behaviour | If USDC blocklists a recipient or the payer, the payment reverts. The payer keeps their funds and can cancel. |
| Allowance exposure | An allowance stays until you reduce it. Approve only what you need. |
| Public data | Labels, categories, corridor codes and memos are public onchain. |
| Source verification | The deployed contract's source is not verified on the explorer, and its bytecode is 62 bytes larger than the sandbox build, most likely because of different compiler settings. Verify the source with the exact settings you used. |
| Audit status | The contract passed an automated security review, static analysis and 80 tests. This is **not** a substitute for an independent third-party audit. |

### Reporting a problem

Open an issue on GitHub or message [@arcflowpays](https://x.com/arcflowpays?s=11) on X. Do not post private keys or seed phrases anywhere.

---

## 7. Architecture

```
┌────────────────────────────────────────────┐
│  Browser (React + Vite + TypeScript)       │
│  Privy login ─▶ wagmi / viem ─▶ Arc RPC    │
│  localStorage: contacts, schedules, history│
└───────────────────┬────────────────────────┘
                    │ transactions
                    ▼
        FlowPay contract ──transferFrom──▶ USDC (ERC-20)
              Arc Mainnet (5042)
```

There is **no backend server**. The app is a static site. The only external services are Privy (login), the Arc RPC and the Arc explorer.

### Tech stack

React 18, Vite, TypeScript, Tailwind CSS, wagmi v2, viem, Privy (`@privy-io/react-auth`, `@privy-io/wagmi`), framer-motion, lucide-react, sonner, and Solidity with Foundry for the contract.

### Project structure

```
├── contracts/
│   ├── FlowPay.sol            # The smart contract
│   ├── FlowPay-design.md      # Design document
│   ├── test/                  # Foundry tests (unit, fuzz, invariant)
│   └── test-helpers/          # Mock 6-decimal USDC for tests
├── docs/
│   ├── DOCUMENTATION.md       # This file
│   └── FlowPay-source.txt     # Plain-text copy of the contract
├── public/favicon.svg
├── src/
│   ├── App.tsx                # App shell and tab navigation
│   ├── main.tsx               # Providers (Privy, wagmi, react-query)
│   ├── config.ts              # Arc Mainnet chain and wagmi config
│   ├── index.css              # Light and dark theme variables
│   ├── components/            # One component per tab, plus shared UI
│   └── lib/
│       ├── flowpay.ts         # Contract ABI, address, corridors
│       ├── money.ts           # USDC amount and explorer helpers
│       ├── storage.ts         # localStorage for contacts, schedules, history
│       ├── privy.ts           # Privy configuration
│       └── design.ts          # Shared design tokens
└── foundry.toml
```

### Data stored in your browser

| Key | Contents |
|---|---|
| `flowpay:contacts` | Saved contacts |
| `flowpay:schedules` | Your schedule records, including the onchain schedule ID |
| `flowpay:history` | Transaction history |
| `flowpay:theme` | `light` or `dark` |

Clearing site data removes these. Your onchain schedules are not affected, but the app will no longer list them.

---

## 8. Developer setup

### Prerequisites

- [Bun](https://bun.sh) 1.x
- [Foundry](https://getfoundry.sh) (only if you work on the contract)
- A Privy account and App ID

### Install and run

```bash
git clone https://github.com/Kelvincrypt/Arcflowpays
cd Arcflowpays
bun install
echo "VITE_PRIVY_APP_ID=your_privy_app_id" > .env
bun run dev
```

Open http://localhost:5173. Restart the dev server after changing `.env`.

### Scripts

| Command | Purpose |
|---|---|
| `bun run dev` | Start the development server |
| `bun run build` | Production build into `dist/` |
| `bun run lint` | Lint the source |
| `bun run typecheck` | Type-check with TypeScript |
| `bun run contracts:build` | Compile the contract with Foundry |
| `bun run contracts:test` | Run the Foundry tests |

---

## 9. Configuration

### Environment variables

| Variable | Required | Purpose |
|---|---|---|
| `VITE_PRIVY_APP_ID` | Yes | Your Privy App ID from https://dashboard.privy.io |

Never commit `.env` or any secret key.

### Privy dashboard settings

For login to work, set these in your Privy app:

1. **Allowed origins** (Settings, then Basics): add every site that serves the app, with `https://`, for example `https://arcflowpays.vercel.app` and `http://localhost:5173`. Without this, Privy answers `Origin not allowed` and the wallet button never finishes loading.
2. **Login methods:** enable Email and Wallet.
3. **Embedded wallets:** turn on **Create on login** for Ethereum so email users get a wallet automatically.

### Chain configuration

Defined in `src/config.ts` with `defineChain`:

| Field | Value |
|---|---|
| ID | 5042 |
| RPC | `https://rpc.mainnet.arc.io` |
| Explorer | `https://explorer.arc.io` |

If you deploy your own contract, change `FLOWPAY_ADDRESS` in `src/lib/flowpay.ts`.

---

## 10. Testing

### Contract tests

```bash
bun run contracts:build
bun run contracts:test
```

The suite has **80 tests**:

- Happy paths and every revert path for each function
- Event checks
- Fuzz tests on amounts, dates, text lengths and catch-up counts
- Invariants: the contract holds no USDC; only saved recipients receive funds; each execute advances exactly one period; one-time schedules deactivate; cancel is never blocked by a pause; a schedule's recipient and amount never change

Tests use a mock 6-decimal USDC (`contracts/test-helpers/MockERC20.sol`). They do not cover real Arc USDC behaviour such as blocklisting, which needs a fork test.

### App checks

```bash
bun run lint
bun run typecheck
```

### Manual test plan after deploying

1. Connect and confirm the correct network and balance.
2. Create a one-time schedule of 0.01 USDC starting today.
3. Tap **Approve USDC**, then **Pay now**. Confirm the recipient received it.
4. Create a second schedule and **Cancel** it.
5. Send a 0.01 USDC remittance with a memo.
6. Toggle dark mode and reload to confirm it is remembered.

---

## 11. Deployment

### The app (Vercel)

```bash
bun run build
```

Deploy the `dist/` folder to any static host (Vercel, Netlify). After the first deploy, add the site's URL to your Privy **Allowed origins**.

### The contract

The contract is deployed. To deploy your own copy:

1. Compile with Solidity 0.8.28, EVM `paris`, optimizer on with 200 runs.
2. Deploy with constructor arguments `(usdc, initialOwner)`.
   - `usdc`: `0x3600000000000000000000000000000000000000` on Arc Mainnet.
   - `initialOwner`: the wallet or multisig that may pause.
3. With Foundry:

```bash
forge create contracts/FlowPay.sol:FlowPay \
  --rpc-url https://rpc.mainnet.arc.io \
  --private-key $PRIVATE_KEY \
  --broadcast \
  --constructor-args 0x3600000000000000000000000000000000000000 <OWNER_ADDRESS>
```

4. Check the deployed contract: `USDC()`, `owner()` and `paused()` should return the expected values.
5. Update `FLOWPAY_ADDRESS` in `src/lib/flowpay.ts` and redeploy the app.

Mainnet transactions involve real funds and cannot be undone. Test on a small amount first and get an independent audit before relying on any contract with real value.

---

## 12. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Wallet button spins forever, then shows **Retry wallet** | Privy rejects the site's origin | Add the site URL to Privy **Allowed origins** and reload. |
| Login popup appears but no wallet is created | Embedded wallets are off | In Privy, turn on **Create on login** for Ethereum. |
| **Switch to Arc Mainnet** shows | Wallet is on another network | Tap the button, or add the network manually (see section 2). |
| Transactions fail with a gas error | No USDC for gas on Arc Mainnet | Add a small amount of USDC to the wallet on Arc Mainnet. |
| **Pay now** is greyed out | The schedule is not due yet | Wait until the date on the card. |
| **Approve USDC** keeps appearing | Allowance is lower than the payment | Approve again. Repeating schedules approve 12 payments at a time. |
| Payment fails after approving | Not enough USDC, or USDC blocklisted an address | Check the balance. Cancel the schedule if the recipient cannot receive USDC. |
| "Paylith/FlowPay is paused right now" | The owner paused the contract | Wait. You can still cancel schedules. |
| Card says **Not saved onchain** | Created before the contract update, so it has no onchain ID | Remove it and create it again. |
| Schedules or history disappeared | Browser data was cleared or you changed devices | They are stored only in the browser. Onchain schedules still exist. |
| Blank screen | A runtime error | Use **Try again** or **Reload app**. If it persists, report it with a screenshot. |
| Preview or site shows an old version | Browser cache | Hard refresh or open in a private tab. |

---

## 13. Known limitations

- **Payments are not automatic.** Nothing triggers a due payment unless someone calls `executeSchedule`. A keeper bot or reminder is not built in.
- **Exchange rates are fixed estimates.** The corridor preview uses rates stored in `src/lib/flowpay.ts`, not live market data. Remittances always send USDC; no currency conversion happens.
- **History, contacts and schedule records are local.** They live in one browser and do not sync across devices.
- **Approval and send are separate steps.** The Remit and Split screens request an approval and the payment together. If a send fails with an allowance error, approve first and retry.
- **Split is not atomic.** Each recipient is a separate transaction, so a split can be partly completed.
- **Monthly means 30 days.** It does not follow calendar months.
- **No rescue function.** USDC sent directly to the contract address cannot be recovered.
- **Source not verified** on the explorer, and no third-party audit yet.

---

## 14. Glossary

| Term | Meaning |
|---|---|
| **Arc** | Circle's blockchain where USDC is the native gas token. |
| **USDC** | A dollar-backed stablecoin issued by Circle. |
| **Allowance / approval** | Permission you give a contract to move a set amount of your tokens. |
| **Schedule** | A saved instruction to pay a recipient an amount on a date or repeatedly. |
| **Execute** | Trigger a due payment. Anyone may do it; funds only go to the saved recipient. |
| **Corridor** | A payment route labelled by the recipient's currency, such as NGN. |
| **Non-custodial** | You keep control of your funds; the app and contract never hold them. |
| **Embedded wallet** | A wallet Privy creates for you when you sign in with email. |
| **Owner** | The contract admin who can pause and unpause. |
| **Pause** | An emergency switch that blocks new activity. Cancelling still works. |
| **Gas** | The fee for a transaction. On Arc it is paid in USDC. |
| **Basis of 6 decimals** | USDC amounts in the contract are whole numbers where `1000000` equals 1 USDC. |
