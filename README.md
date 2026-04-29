# 🧠 Blend Agent Kit

**A cross-VM agent framework for [Fluent](https://fluent.xyz) — the first blended execution L2.**

Deploy agents where the **brain (logic/strategy)** runs in Rust/WASM and the **wallet (tokens/DeFi)** runs in Solidity/EVM — on the same chain, calling each other atomically. The included **runner script** wakes your agent, fetches data, and triggers decisions on-chain.

## Why Blend Agent Kit?

On a normal chain, your agent has to pick one VM:

| VM | Good at | Bad at |
|---|---|---|
| **EVM** (Solidity) | DeFi, tokens, liquidity | Complex logic, heavy computation |
| **WASM** (Rust) | Speed, complex logic, flexibility | DeFi composability, existing tooling |

Fluent lets you have **both**. This kit gives you a three-layer agent:

```
┌──────────────────────────────────────┐
│        Layer 1: Runner               │
│  Off-chain keeper (Node.js)          │
│                                      │
│  Fetch data → Call brain → Trigger   │
└──────────────┬───────────────────────┘
               │ calls
┌──────────────▼───────────────────────┐
│        Layer 2: Rust Brain           │
│  On-chain (Fluent WASM)             │
│                                      │
│  evaluate() — should I act?         │
│  calculate() — what should I do?    │
│  Storage-backed memory               │
└──────────────┬───────────────────────┘
               │ atomic call
┌──────────────▼───────────────────────┐
│        Layer 3: EVM Wallet           │
│  On-chain (Fluent EVM)              │
│                                      │
│  Holds tokens, executes actions,     │
│  orchestrates cross-VM decisions     │
└──────────────────────────────────────┘
```

## How the Agent Actually Works

```
Runner (every N mins)
  │
  ├── 1. Fetch data (Chainlink price, CoinGecko, or manual)
  │
  ├── 2. Call brain.evaluate(value)
  │       └── Rust checks: value >= threshold?
  │           ├── NO → sleep, try again later
  │           └── YES →
  │
  ├── 3. Call brain.calculate(inputA, inputB)
  │       └── Rust returns: what action + how much
  │
  └── 4. Call wallet.evaluateAndAct(value, inputA, inputB)
          └── EVM wallet executes on-chain (atomic with brain)
```

You deploy once. The runner keeps it alive.

## Project Structure

```
blend-agent-kit/
├── src/
│   ├── BlendAgent.sol              # Layer 3: EVM wallet contract
│   └── agent-brain/                # Layer 2: Rust/WASM brain contract
│       ├── Cargo.toml
│       └── src/
│           └── lib.rs              # Agent decision logic
├── runner/                         # Layer 1: Off-chain keeper
│   ├── run.js                      # The agent runner script
│   ├── package.json
│   └── .env.example                # Runner configuration
├── test/
│   └── BlendAgentTest.t.sol        # Forge tests
├── script/
│   └── DeployBlendAgent.s.sol      # Deployment script
├── foundry.toml                    # Config (mainnet + testnet RPCs)
└── .example.env                    # Env vars template
```

## Quick Start

### Prerequisites

- [Node.js](https://nodejs.org/) v18+ (for the runner)
- [Docker](https://docs.docker.com/get-docker/) (for WASM builds)
- [gblend](https://docs.fluentlabs.xyz/gblend/installation) (for contract deployment)

```bash
# Install gblend
curl -sSL https://raw.githubusercontent.com/fluentlabs-xyz/gblend/refs/tags/latest/gblendup/install | bash
source ~/.bashrc  # or ~/.zshrc
gblendup
```

### 1. Deploy the Contracts

```bash
# Build contracts
gblend build

# Set up environment
cp .example.env .env
# Edit .env with your private key

# Deploy the Rust brain
gblend create AgentBrain.wasm \
    --rpc-url https://rpc.fluent.xyz \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify \
    --wasm \
    --verifier blockscout \
    --verifier-url https://fluentscan.xyz/api/

# Save the brain address, then deploy the wallet
gblend create src/BlendAgent.sol:BlendAgent \
    --constructor-args <BRAIN_ADDRESS> <OWNER> "<AGENT_NAME>" <STRATEGY_PARAM_A> <STRATEGY_PARAM_B> \
    --rpc-url https://rpc.fluent.xyz \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify \
    --verifier blockscout \
    --verifier-url https://fluentscan.xyz/api/
```

### 2. Run the Agent

```bash
# Set up the runner
cd runner
cp .env.example .env
# Edit .env with your deployed contract addresses and private key
npm install

# Run the agent non-stop
npm start

# Or run once (for testing or cron)
npm run one-shot
```

The runner will:
1. Fetch data from your configured source (Chainlink, CoinGecko, or manual)
2. Call the Rust brain to evaluate conditions
3. If action is needed, call the wallet to execute
4. Log everything, sleep, repeat

## Customizing Your Agent

### Change the Decision Logic

Edit `src/agent-brain/src/lib.rs`:

- **`evaluate(value)`** — Change when the agent decides to act (currently: `value >= threshold`)
- **`calculate(inputA, inputB)`** — Change what action to take and how much (currently: if `inputA > paramB`, recommend action)
- **`record_action()`** — Add side effects, track extra state

### Change the Data Source

Edit `runner/.env`:

```env
# Fetch from Chainlink price feed
DATA_SOURCE=chainlink
PRICE_FEED_ADDRESS=0x...

# Fetch from CoinGecko API
DATA_SOURCE=coingecko

# Use a fixed value
DATA_SOURCE=custom
MANUAL_PRICE=2000
```

### Add Your Own Data Fetching

Edit `runner/run.js` — add a new data source function:

```javascript
async function fetchMyCustomData() {
  const response = await fetch("https://my-api.com/tvl");
  const data = await response.json();
  return ethers.parseEther(data.tvl.toString());
}
```

## What You Can Build

This kit is a template. You customize the brain logic and the data source:

- **Yield optimizer** — brain checks APY, wallet compounds LP tokens
- **DCA bot** — brain tracks time/price, wallet executes swaps
- **Rebalancer** — brain calculates allocations, wallet moves liquidity
- **Liquidation protector** — brain checks health factor, wallet adds collateral
- **TWAP order bot** — brain splits orders, wallet executes chunks

## Network Info

| Network | Chain ID | RPC | Explorer |
|---|---|---|---|
| **Fluent Mainnet** | 25363 | `https://rpc.fluent.xyz` | [fluentscan.xyz](https://fluentscan.xyz) |
| Fluent Testnet | 20994 | `https://rpc.testnet.fluent.xyz` | [testnet.fluentscan.xyz](https://testnet.fluentscan.xyz) |

## License

MIT
