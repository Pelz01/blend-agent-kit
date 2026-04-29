#!/usr/bin/env node

/**
 * Blend Agent Runner
 *
 * The off-chain keeper that wakes your agent.
 * Polls data, calls the Rust brain, triggers actions on-chain.
 *
 * Two modes:
 *   npm start       — runs forever, polling every POLL_INTERVAL seconds
 *   npm run one-shot — runs once (good for cron or manual trigger)
 *
 * How it works:
 *   1. Fetch data (price, APY, TVL, etc.) from the configured source
 *   2. Call brain.evaluate(value) to check if action is needed
 *   3. If yes, call brain.calculate(inputA, inputB) to get action details
 *   4. Call wallet.evaluateAndAct(value, inputA, inputB) to execute
 *   5. Log results and sleep (or exit in one-shot mode)
 */

const { ethers } = require("ethers");
require("dotenv").config({ path: require("path").join(__dirname, ".env") });

// ─── Configuration ───────────────────────────────────────────────────

const config = {
  rpcUrl: process.env.FLUENT_RPC_URL || "https://rpc.fluent.xyz",
  brainAddress: process.env.BRAIN_ADDRESS,
  walletAddress: process.env.WALLET_ADDRESS,
  privateKey: process.env.PRIVATE_KEY,
  pollInterval: parseInt(process.env.POLL_INTERVAL || "300") * 1000,
  dataSource: process.env.DATA_SOURCE || "custom",
  priceFeedAddress: process.env.PRICE_FEED_ADDRESS || ethers.ZeroAddress,
  manualPrice: process.env.MANUAL_PRICE || "2000",
  inputA: process.env.INPUT_A || "50",
  inputB: process.env.INPUT_B || "25",
  oneShot: process.argv.includes("--one-shot"),
};

// ─── ABI Definitions ─────────────────────────────────────────────────

const BRAIN_ABI = [
  "function evaluate(uint256 value) view returns (uint256)",
  "function calculate(uint256 inputA, uint256 inputB) view returns (uint256[] memory)",
  "function recordAction()",
  "function getStatus() view returns (uint256)",
  "function getMemory(uint256 key) view returns (uint256)",
  "function setMemory(uint256 key, uint256 value)",
];

const WALLET_ABI = [
  "function evaluateAndAct(uint256 value, uint256 inputA, uint256 inputB)",
  "function getAgentInfo() view returns (address,address,string,uint256,uint256,uint256,uint256)",
  "function status() view returns (uint256)",
  "function name() view returns (string)",
  "function owner() view returns (address)",
];

// Chainlink price feed ABI (minimal)
const PRICE_FEED_ABI = [
  "function latestRoundData() view returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)",
];

// ─── Main Runner ─────────────────────────────────────────────────────

async function main() {
  console.log(`\n🧠 Blend Agent Runner`);
  console.log(`━━━━━━━━━━━━━━━━━━━━━━\n`);

  // Validate config
  if (!config.brainAddress || config.brainAddress === "0xYourBrainAddressHere") {
    console.error("❌ BRAIN_ADDRESS not set. Edit runner/.env with your deployed brain address.");
    process.exit(1);
  }
  if (!config.walletAddress || config.walletAddress === "0xYourWalletAddressHere") {
    console.error("❌ WALLET_ADDRESS not set. Edit runner/.env with your deployed wallet address.");
    process.exit(1);
  }
  if (!config.privateKey || config.privateKey === "YourPrivateKeyHere") {
    console.error("❌ PRIVATE_KEY not set. Edit runner/.env with your private key.");
    process.exit(1);
  }

  // Connect to Fluent
  const provider = new ethers.JsonRpcProvider(config.rpcUrl);
  const signer = new ethers.Wallet(config.privateKey, provider);
  const brain = new ethers.Contract(config.brainAddress, BRAIN_ABI, signer);
  const wallet = new ethers.Contract(config.walletAddress, WALLET_ABI, signer);

  console.log(`🔗 Connected to Fluent`);
  console.log(`👤 Runner address: ${signer.address}`);
  console.log(`🧠 Brain: ${config.brainAddress}`);
  console.log(`💼 Wallet: ${config.walletAddress}`);
  console.log(`📊 Data source: ${config.dataSource}`);
  console.log(`⏱  Poll interval: ${config.pollInterval / 1000}s\n`);

  // Check agent status
  try {
    const status = await wallet.status();
    const agentName = await wallet.name();
    console.log(`📋 Agent: "${agentName}" — Status: ${status === 1n ? "✅ Active" : "⏸️  Paused"}`);
    if (status !== 1n) {
      console.log(`⚠️  Agent is paused. Activate it first by calling wallet.activate().`);
      if (config.oneShot) process.exit(0);
    }
  } catch (e) {
    console.error(`⚠️  Could not check agent status: ${e.message}`);
  }

  // Run the agent loop
  let iteration = 0;
  // eslint-disable-next-line no-constant-condition
  while (true) {
    iteration++;
    console.log(`\n🔄 Iteration ${iteration} — ${new Date().toISOString()}`);

    try {
      await runAgentCycle(provider, brain, wallet, signer);
    } catch (err) {
      console.error(`❌ Error: ${err.message}`);
    }

    if (config.oneShot) {
      console.log(`\n✅ One-shot complete. Exiting.`);
      process.exit(0);
    }

    console.log(`😴 Sleeping for ${config.pollInterval / 1000}s...`);
    await sleep(config.pollInterval);
  }
}

// ─── Agent Cycle ─────────────────────────────────────────────────────

async function runAgentCycle(provider, brain, wallet, signer) {
  // Step 1: Fetch data
  console.log(`📡 Fetching data...`);
  const value = await fetchData(provider);
  const valueNum = Number(ethers.formatEther(value));
  console.log(`   Value: ${formatBigNumber(value)} (${valueNum.toFixed(4)})`);

  // Step 2: Ask the brain to evaluate
  console.log(`🧠 Brain.evaluate(${formatBigNumber(value)})...`);
  const shouldAct = await brain.evaluate(value);
  if (shouldAct === 0n) {
    console.log(`   ✅ Brain says: No action needed`);
    return;
  }
  console.log(`   ✅ Brain says: Action recommended!`);

  // Step 3: Ask the brain what to do
  const inputA = ethers.parseEther(config.inputA);
  const inputB = ethers.parseEther(config.inputB);
  console.log(`🧠 Brain.calculate(${formatBigNumber(inputA)}, ${formatBigNumber(inputB)})...`);
  const action = await brain.calculate(inputA, inputB);
  console.log(`   Action: type=${action[0]}, amount=${formatBigNumber(action[1])}`);

  // Step 4: Execute on-chain via wallet
  console.log(`💼 Wallet.evaluateAndAct(${formatBigNumber(value)}, ${formatBigNumber(inputA)}, ${formatBigNumber(inputB)})...`);
  const tx = await wallet.evaluateAndAct(value, inputA, inputB, {
    gasLimit: 500000,
  });
  console.log(`   Tx sent: ${tx.hash}`);
  const receipt = await tx.wait();
  console.log(`   ✅ Confirmed in block ${receipt.blockNumber}`);
  console.log(`   Gas used: ${receipt.gasUsed.toString()}`);

  // Step 5: Log the result
  const agentInfo = await wallet.getAgentInfo();
  console.log(`   📊 Total actions: ${agentInfo[4]}`);
  console.log(`   📊 Balance: ${ethers.formatEther(agentInfo[6])} ETH/FLT`);
}

// ─── Data Sources ────────────────────────────────────────────────────

async function fetchData(provider) {
  switch (config.dataSource) {
    case "chainlink":
      return await fetchChainlinkPrice(provider);
    case "coingecko":
      return await fetchCoinGeckoPrice();
    case "custom":
    default:
      // Use manual price from .env
      return ethers.parseEther(config.manualPrice);
  }
}

async function fetchChainlinkPrice(provider) {
  if (config.priceFeedAddress === ethers.ZeroAddress) {
    console.warn("   ⚠️  PRICE_FEED_ADDRESS not set, using manual price");
    return ethers.parseEther(config.manualPrice);
  }
  const feed = new ethers.Contract(config.priceFeedAddress, PRICE_FEED_ABI, provider);
  const [, answer] = await feed.latestRoundData();
  // Chainlink returns 8 decimals for most feeds
  return ethers.parseEther(ethers.formatUnits(answer, 8));
}

async function fetchCoinGeckoPrice() {
  // Example: fetch ETH price from CoinGecko (no API key needed for basic calls)
  const response = await fetch(
    "https://api.coingecko.com/api/v3/simple/price?ids=ethereum&vs_currencies=usd"
  );
  const data = await response.json();
  const price = data.ethereum.usd;
  return ethers.parseEther(price.toString());
}

// ─── Utilities ───────────────────────────────────────────────────────

function formatBigNumber(bn) {
  return bn.toString();
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// ─── Start ───────────────────────────────────────────────────────────

main().catch((err) => {
  console.error(`\n💥 Fatal error: ${err.message}`);
  process.exit(1);
});
