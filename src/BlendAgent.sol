// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

// Solidity interface automatically generated with `gblend build`
import {IAgentBrain} from "../out/AgentBrain.wasm/interface.sol";

/// @title BlendAgent — A cross-VM agent wallet on Fluent
/// @notice The EVM half of a blended agent. Holds tokens, executes actions,
///         and delegates decision-making to a Rust/WASM brain contract.
/// @dev The brain (Rust/WASM) handles strategy logic.
///      The wallet (this contract) handles token operations and DeFi interactions.
contract BlendAgent {

    // ── Agent Components ──────────────────────────────────────────────

    /// @notice The Rust/WASM brain contract that evaluates conditions and calculates actions
    IAgentBrain public immutable brain;

    /// @notice Owner who controls this agent
    address public owner;

    // ── Agent State ───────────────────────────────────────────────────

    /// @notice Agent name tag
    string public name;

    /// @notice Last action timestamp
    uint256 public lastActionAt;

    /// @notice Total actions executed
    uint256 public actionCount;

    // ── Events ────────────────────────────────────────────────────────

    event ActionExecuted(uint256 indexed actionType, uint256 amount, bytes data);
    event OwnerUpdated(address indexed previousOwner, address indexed newOwner);
    event FundsReceived(address indexed sender, uint256 amount);
    event FundsWithdrawn(address indexed token, address indexed to, uint256 amount);

    // ── Modifiers ─────────────────────────────────────────────────────

    modifier onlyOwner() {
        require(msg.sender == owner, "BlendAgent: not owner");
        _;
    }

    modifier agentActive() {
        require(brain.getStatus() == 1, "BlendAgent: agent paused");
        _;
    }

    // ── Constructor ───────────────────────────────────────────────────

    /// @param _brain Address of the deployed Rust/WASM brain contract
    /// @param _owner Address of the agent owner
    /// @param _name Name tag for this agent
    /// @param _strategyParamA Strategy parameter A sent to the brain
    /// @param _strategyParamB Strategy parameter B sent to the brain
    constructor(
        address _brain,
        address _owner,
        string memory _name,
        uint256 _strategyParamA,
        uint256 _strategyParamB
    ) {
        require(_brain != address(0), "BlendAgent: invalid brain");
        require(_owner != address(0), "BlendAgent: invalid owner");

        brain = IAgentBrain(_brain);
        owner = _owner;
        name = _name;

        // Initialize the brain with strategy parameters
        brain.initialize(_owner, _strategyParamA, _strategyParamB);
    }

    // ── Core Agent Logic ──────────────────────────────────────────────

    /// @notice Evaluate a value using the Rust brain and execute if recommended
    /// @param value The current value to evaluate (e.g., pool TVL, token price)
    /// @param inputA Input A for the calculation (e.g., current position size)
    /// @param inputB Input B for the calculation (e.g., target allocation)
    function evaluateAndAct(
        uint256 value,
        uint256 inputA,
        uint256 inputB
    ) external onlyOwner agentActive {
        // Step 1: Ask the Rust brain if action is needed
        uint256 shouldAct = brain.evaluate(value);
        require(shouldAct == 1, "BlendAgent: no action recommended");

        // Step 2: Ask the Rust brain what to do
        uint256[] memory action = brain.calculate(inputA, inputB);
        uint256 actionType = action[0];
        uint256 amount = action[1];

        // Step 3: Tell the brain this action was recorded
        brain.recordAction();

        // Step 4: Update local state
        lastActionAt = block.timestamp;
        actionCount++;

        emit ActionExecuted(actionType, amount, "");
    }

    // ── Memory ────────────────────────────────────────────────────────

    /// @notice Store a value in the brain's persistent memory
    function setMemory(uint256 key, uint256 value) external onlyOwner {
        brain.setMemory(key, value);
    }

    /// @notice Read a value from the brain's persistent memory
    function getMemory(uint256 key) external view returns (uint256) {
        return brain.getMemory(key);
    }

    // ── Brain Status Management ───────────────────────────────────────

    /// @notice Pause the agent (stops evaluation and actions)
    function pause() external onlyOwner {
        brain.pause();
    }

    /// @notice Activate the agent
    function activate() external onlyOwner {
        brain.activate();
    }

    /// @notice Get current agent status from the brain
    function status() external view returns (uint256) {
        return brain.getStatus();
    }

    // ── Brain Configuration ───────────────────────────────────────────

    /// @notice Update strategy parameters in the brain
    /// @dev This is a placeholder — extend the brain's API for full reconfiguration
    function updateStrategyParams(uint256 paramA, uint256 paramB) external onlyOwner {
        // For full reconfig, add a setter in the Rust brain and call it here
        // For now, we reinitialize (only works if owner matches)
        brain.initialize(owner, paramA, paramB);
    }

    // ── Token Management ──────────────────────────────────────────────

    /// @notice Receive native ETH/FLT
    receive() external payable {
        emit FundsReceived(msg.sender, msg.value);
    }

    /// @notice Withdraw native ETH/FLT from the agent wallet
    function withdrawNative(address payable to, uint256 amount) external onlyOwner {
        require(to != address(0), "BlendAgent: invalid address");
        require(amount <= address(this).balance, "BlendAgent: insufficient balance");
        to.transfer(amount);
        emit FundsWithdrawn(address(0), to, amount);
    }

    /// @notice Withdraw ERC-20 tokens from the agent wallet
    function withdrawToken(address token, address to, uint256 amount) external onlyOwner {
        require(token != address(0), "BlendAgent: invalid token");
        require(to != address(0), "BlendAgent: invalid address");
        (bool success, ) = token.call(abi.encodeWithSignature("transfer(address,uint256)", to, amount));
        require(success, "BlendAgent: token transfer failed");
        emit FundsWithdrawn(token, to, amount);
    }

    // ── Ownership ─────────────────────────────────────────────────────

    /// @notice Transfer agent ownership
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "BlendAgent: invalid owner");
        emit OwnerUpdated(owner, newOwner);
        owner = newOwner;
    }

    // ── Agent Info ────────────────────────────────────────────────────

    /// @notice Get a summary of the agent's state
    function getAgentInfo() external view returns (
        address _brain,
        address _owner,
        string memory _name,
        uint256 _status,
        uint256 _actionCount,
        uint256 _lastActionAt,
        uint256 _balance
    ) {
        return (
            address(brain),
            owner,
            name,
            brain.getStatus(),
            actionCount,
            lastActionAt,
            address(this).balance
        );
    }
}
