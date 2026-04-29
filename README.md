# 🧠 Blend Agent Kit

**A cross-VM agent framework for [Fluent](https://fluent.xyz) — the first blended execution L2.**

Deploy agents where the **brain (logic/strategy)** runs in Rust/WASM and the **wallet (tokens/DeFi)** runs in Solidity/EVM — on the same chain, calling each other atomically.

## Why Blend Agent Kit?

On a normal chain, your agent has to pick one VM:

| VM | Good at | Bad at |
|---|---|---|
| **EVM** (Solidity) | DeFi, tokens, liquidity | Complex logic, heavy computation |
| **WASM** (Rust) | Speed, complex logic, flexibility | DeFi composability, existing tooling |

Fluent lets you have **both**. Blend Agent Kit makes it trivial:

```
┌─────────────────┐          ┌─────────────────┐
│   Rust Brain    │ ◄──────► │  EVM Wallet     │
│                 │  atomic  │                 │
│ • Decision      │   call   │ • Hold tokens   │
│ • Calculations  │          │ • Swap on DEXes │
│ • Memory/State  │          │ • Lend/Borrow   │
│ • Strategy      │          │ • Withdraw      │
└─────────────────┘          └─────────────────┘
       │                             │
       └───────── Same Chain ────────┘
```

Both contracts share the same state. The Rust brain can read Solidity storage. Solidity can call Rust functions directly. No bridges. No oracles. Just one chain.

## Project Structure

```
blend-agent-kit/
├── src/
│   ├── BlendAgent.sol              # EVM wallet contract (you interact with this)
│   └── agent-brain/                # Rust/WASM brain contract
│       ├── Cargo.toml
│       └── src/
│           └── lib.rs              # Agent logic & strategy
├── test/
│   └── BlendAgentTest.t.sol        # Forge tests
├── script/
│   └── DeployBlendAgent.s.sol      # Deployment script
├── foundry.toml                    # Config (mainnet + testnet RPCs)
└── .example.env                    # Env vars template
```

## What's in the Box

### Rust Brain (`src/agent-brain/src/lib.rs`)

The agent's decision engine. Written in Rust, compiled to WASM, deployed on Fluent.

**Built-in capabilities:**
- **Storage-backed memory** — Solidity-compatible storage slots. Readable/writable from both Rust and EVM.
- **Strategy evaluation** — `evaluate(value)` returns whether an action is recommended based on thresholds
- **Action calculation** — `calculate(inputA, inputB)` returns what action to take and how much
- **Pause/Resume** — owner can pause the agent at the contract level
- **Action tracking** — records total actions and timestamps
- **Dynamic memory** — key-value store for agent state (slot-offset based)

### EVM Wallet (`src/BlendAgent.sol`)

The agent's wallet. Written in Solidity, deployed on Fluent.

**Built-in capabilities:**
- **Orchestration** — `evaluateAndAct(value, inputA, inputB)` queries the Rust brain, gets a decision, and executes
- **Native ETH/FLT** — receive and withdraw
- **ERC-20 tokens** — withdraw any token
- **Ownership** — transfer control
- **Agent info** — query full agent state in one call
- **Pause/Resume** — via brain control

## Quick Start

### Prerequisites

- [Docker](https://docs.docker.com/get-docker/) (for WASM builds)
- [gblend](https://docs.fluentlabs.xyz/gblend/installation) (Fluent's Foundry fork)

```bash
# Install gblend
curl -sSL https://raw.githubusercontent.com/fluentlabs-xyz/gblend/refs/tags/latest/gblendup/install | bash
source ~/.bashrc  # or ~/.zshrc
gblendup
```

### 1. Build

```bash
gblend build
```

This compiles both the Rust WASM contract (inside a Docker container) and the Solidity contract. The first build takes a few minutes.

### 2. Test

```bash
gblend test
```

### 3. Deploy to Fluent Mainnet

```bash
# Set up environment
cp .example.env .env
# Edit .env with your private key and preferences
source .env

# Step 1: Deploy the Rust brain
gblend create AgentBrain.wasm \
    --rpc-url https://rpc.fluent.xyz \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify \
    --wasm \
    --verifier blockscout \
    --verifier-url https://fluentscan.xyz/api/

# Save the deployed brain address from the output

# Step 2: Deploy the EVM wallet with the brain address
gblend create src/BlendAgent.sol:BlendAgent \
    --constructor-args <BRAIN_ADDRESS> <OWNER> "<AGENT_NAME>" <STRATEGY_PARAM_A> <STRATEGY_PARAM_B> \
    --rpc-url https://rpc.fluent.xyz \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify \
    --verifier blockscout \
    --verifier-url https://fluentscan.xyz/api/
```

Or use the deploy script:

```bash
BRAIN_ADDRESS=<deployed-brain-address> \
AGENT_OWNER=<your-address> \
AGENT_NAME="My Agent" \
STRATEGY_PARAM_A=100000000000000000000 \
STRATEGY_PARAM_B=10000000000000000000 \
gblend script script/DeployBlendAgent.s.sol:DeployBlendAgent \
    --rpc-url https://rpc.fluent.xyz \
    --private-key $PRIVATE_KEY \
    --broadcast
```

### 4. Interact

```bash
# Check agent status
cast call <AGENT_ADDRESS> "status()(uint256)" --rpc-url https://rpc.fluent.xyz

# Get agent info
cast call <AGENT_ADDRESS> "getAgentInfo()(address,address,string,uint256,uint256,uint256,uint256)" --rpc-url https://rpc.fluent.xyz

# Send native tokens to the agent
cast send <AGENT_ADDRESS> --value 1ether --private-key $PRIVATE_KEY --rpc-url https://rpc.fluent.xyz

# Trigger evaluation and action
cast send <AGENT_ADDRESS> "evaluateAndAct(uint256,uint256,uint256)" 150000000000000000000 50000000000000000000 25000000000000000000 \
    --private-key $PRIVATE_KEY --rpc-url https://rpc.fluent.xyz
```

## Customizing Your Agent

### Change the Strategy Logic

Edit `src/agent-brain/src/lib.rs`:

- **`evaluate(value)`** — Change the threshold logic (currently: `value >= StrategyParamA`)
- **`calculate(inputA, inputB)`** — Change the action calculation (currently: if `inputA > StrategyParamB`, recommend action)
- **`record_action()`** — Add side effects, emit events, or track additional metrics

### Add Token Operations

Extend `src/BlendAgent.sol` with:

- Swap functions (Uniswap V2/V3 via router)
- LP deposit/withdraw
- Lending protocol integration
- Custom DeFi strategies

### Add New Storage

In the Rust brain, use the `solidity_storage!` macro:

```rust
solidity_storage! {
    U256 MyNewParam;  // Slot 6
    Address TargetContract;  // Slot 7
}
```

These slots are directly readable by your Solidity contract too.

## Architecture

### How Cross-VM Calls Work

1. **User calls** `BlendAgent.evaluateAndAct()`
2. **EVM contract calls** `AgentBrain.evaluate()` — jumps to WASM execution
3. **Rust brain** reads its storage, evaluates the condition, returns result
4. **EVM contract** reads the result, calls `AgentBrain.calculate()` for action details
5. **EVM contract** executes the action on-chain (swap, transfer, etc.)
6. **EVM contract** calls `AgentBrain.recordAction()` to update state

All in one atomic transaction. No MEV risk, no oracle delay.

### Storage Sharing

Both contracts read/write the **same storage slots**. The `solidity_storage!` macro in Rust uses Solidity's slot layout, so:

- Slot 0 = Owner (shared)
- Slot 1 = Status (shared)
- Slots 2-5 = strategy params and counters (shared)
- Slots 1000+ = dynamic memory (shared)

## Network Info

| Network | Chain ID | RPC | Explorer |
|---|---|---|---|
| **Fluent Mainnet** | 25363 | `https://rpc.fluent.xyz` | [fluentscan.xyz](https://fluentscan.xyz) |
| Fluent Testnet | 20994 | `https://rpc.testnet.fluent.xyz` | [testnet.fluentscan.xyz](https://testnet.fluentscan.xyz) |

## Want to Build Something Specific?

This kit is a starting point. Common extensions:

- **Yield aggregator** — Rust brain monitors APY across pools, EVM wallet compounds
- **DCA bot** — Rust brain tracks price thresholds, EVM wallet executes swaps
- **Rebalancer** — Rust brain calculates optimal LP allocations, EVM wallet rebalances
- **Liquidation watcher** — Rust brain checks health factors, EVM wallet liquidates

Fork it, customize the brain logic, and deploy.

## License

MIT
