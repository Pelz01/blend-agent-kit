#![cfg_attr(target_arch = "wasm32", no_std)]
extern crate alloc;

use alloc::string::{String, ToString};
use alloc::vec::Vec;
use fluentbase_sdk::{
    basic_entrypoint,
    derive::{router, Contract, solidity_storage},
    Address, SharedAPI, U256,
};

// ── Solidity-compatible storage ──────────────────────────────────────
// These storage slots are directly readable by the EVM wallet contract.
// Slot layout matches what Solidity would use for the same variables.

solidity_storage! {
    // Slot 0: Owner (who controls this agent)
    Address Owner;
    // Slot 1: Agent status (0=paused, 1=active, 2=stopped)
    U256 Status;
    // Slot 2: Strategy parameter A (e.g., min profit threshold)
    U256 StrategyParamA;
    // Slot 3: Strategy parameter B (e.g., max slippage)
    U256 StrategyParamB;
    // Slot 4: Last action timestamp
    U256 LastActionTime;
    // Slot 5: Total actions performed
    U256 TotalActions;
}

// ── Agent Brain API ──────────────────────────────────────────────────
// These functions are callable from Solidity via the generated interface.

pub trait AgentBrainAPI {
    /// Initialize the agent with owner and strategy params
    fn initialize(&mut self, owner: Address, param_a: U256, param_b: U256);

    /// Evaluate a condition: is the given value above the threshold?
    /// Returns 1 if yes, 0 if no — the Solidity wallet reads this to decide.
    fn evaluate(&self, value: U256) -> U256;

    /// Calculate optimal action based on two inputs.
    /// Returns (action_type, amount) encoded as 2 U256s in a bytes array.
    fn calculate(&self, input_a: U256, input_b: U256) -> Vec<U256>;

    /// Record that an action was executed. Updates internal counters.
    fn record_action(&mut self);

    /// Read a stored value from agent memory.
    fn get_memory(&self, key: U256) -> U256;

    /// Write a value to agent memory.
    fn set_memory(&mut self, key: U256, value: U256);

    /// Get agent status.
    fn get_status(&self) -> U256;

    /// Pause the agent.
    fn pause(&mut self);

    /// Activate the agent.
    fn activate(&mut self);
}

#[derive(Contract, Default)]
struct AgentBrain<SDK> {
    sdk: SDK,
}

#[router(mode = "solidity")]
impl<SDK: SharedAPI> AgentBrainAPI for AgentBrain<SDK> {
    #[function_id("initialize(address,uint256,uint256)")]
    fn initialize(&mut self, owner: Address, param_a: U256, param_b: U256) {
        // Only allow initialization once
        let current_owner = Owner::get(&self.sdk);
        if current_owner != Address::ZERO {
            return; // Already initialized
        }
        Owner::set(&mut self.sdk, owner);
        Status::set(&mut self.sdk, U256::from(1)); // active
        StrategyParamA::set(&mut self.sdk, param_a);
        StrategyParamB::set(&mut self.sdk, param_b);
        LastActionTime::set(&mut self.sdk, U256::ZERO);
        TotalActions::set(&mut self.sdk, U256::ZERO);
    }

    #[function_id("evaluate(uint256)")]
    fn evaluate(&self, value: U256) -> U256 {
        let threshold = StrategyParamA::get(&self.sdk);
        if value >= threshold {
            U256::from(1) // Action recommended
        } else {
            U256::from(0) // No action needed
        }
    }

    #[function_id("calculate(uint256,uint256)")]
    fn calculate(&self, input_a: U256, input_b: U256) -> Vec<U256> {
        let param_b = StrategyParamB::get(&self.sdk);
        // Simple strategy: if input_a > param_b, recommend action with amount = input_b
        if input_a > param_b {
            vec![U256::from(1), input_b] // [action_type=1, amount]
        } else {
            vec![U256::from(0), U256::ZERO] // [no_action, 0]
        }
    }

    #[function_id("recordAction()")]
    fn record_action(&mut self) {
        let actions = TotalActions::get(&self.sdk);
        TotalActions::set(&mut self.sdk, actions + U256::from(1));

        // Use SDK to get current block timestamp
        let now = U256::from(self.sdk.context().block_timestamp());
        LastActionTime::set(&mut self.sdk, now);
    }

    #[function_id("getMemory(uint256)")]
    fn get_memory(&self, key: U256) -> U256 {
        // Dynamic memory: stored at high storage slots to avoid collision
        // Slot = keccak256(key) — would need more SDK integration for full dynamic storage
        // For now, use a simple offset: 1000 + key
        self.sdk.storage_load(U256::from(1000) + key)
    }

    #[function_id("setMemory(uint256,uint256)")]
    fn set_memory(&mut self, key: U256, value: U256) {
        self.sdk.storage_store(U256::from(1000) + key, value);
    }

    #[function_id("getStatus()")]
    fn get_status(&self) -> U256 {
        Status::get(&self.sdk)
    }

    #[function_id("pause()")]
    fn pause(&mut self) {
        let caller = self.sdk.context().contract_caller();
        let owner = Owner::get(&self.sdk);
        if caller == owner {
            Status::set(&mut self.sdk, U256::from(0));
        }
    }

    #[function_id("activate()")]
    fn activate(&mut self) {
        let caller = self.sdk.context().contract_caller();
        let owner = Owner::get(&self.sdk);
        if caller == owner {
            Status::set(&mut self.sdk, U256::from(1));
        }
    }
}

impl<SDK: SharedAPI> AgentBrain<SDK> {
    pub fn deploy(&self) {
        // Deploy logic if needed — currently blank
    }
}

basic_entrypoint!(AgentBrain);
