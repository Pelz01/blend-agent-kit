// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import "forge-std/Script.sol";
import "../src/BlendAgent.sol";

/// @title DeployBlendAgent — Deployment script for Blend Agent Kit
/// @notice Deploys the WASM brain first, then the Solidity wallet.
///         Run step-by-step after building with `gblend build`.
contract DeployBlendAgent is Script {
    function run() external {
        // Load private key from environment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Load configuration from environment
        address agentOwner = vm.envOr("AGENT_OWNER", deployer);
        string memory agentName = vm.envOr("AGENT_NAME", string("My Blend Agent"));
        uint256 strategyParamA = vm.envOr("STRATEGY_PARAM_A", uint256(100 ether));
        uint256 strategyParamB = vm.envOr("STRATEGY_PARAM_B", uint256(10 ether));

        vm.startBroadcast(deployerPrivateKey);

        // ── Step 1: Deploy Rust/WASM Brain Contract ───────────────────
        // Note: WASM contracts must be deployed separately using:
        //   gblend create AgentBrain.wasm --wasm --rpc-url <RPC> ...
        // The address is passed as BRAIN_ADDRESS env var or set below.
        address brainAddress = vm.envAddress("BRAIN_ADDRESS");

        // ── Step 2: Deploy Solidity Wallet ────────────────────────────
        BlendAgent agent = new BlendAgent(
            brainAddress,
            agentOwner,
            agentName,
            strategyParamA,
            strategyParamB
        );

        vm.stopBroadcast();

        // ── Output ────────────────────────────────────────────────────
        console.log("BlendAgent deployed at:", address(agent));
        console.log("Brain (WASM):", brainAddress);
        console.log("Owner:", agentOwner);
        console.log("Name:", agentName);
        console.log("Strategy Param A:", strategyParamA);
        console.log("Strategy Param B:", strategyParamB);
    }
}
