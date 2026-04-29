// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {BlendAgent} from "../src/BlendAgent.sol";

/// @notice Integration test for the Blend Agent Kit
///         Tests the EVM wallet contract. WASM brain is mocked via forge-std.
///         For full end-to-end tests, run `gblend test` after building.
contract BlendAgentTest is Test {
    BlendAgent public agent;

    address public owner = makeAddr("owner");
    address public stranger = makeAddr("stranger");

    // Mock brain address — in real tests, deploy the WASM bytecode
    address public mockBrain;

    function setUp() public {
        // Deploy a minimal mock that simulates the AgentBrain interface
        mockBrain = address(new MockBrain());

        // Deploy the agent
        vm.prank(owner);
        agent = new BlendAgent(
            mockBrain,
            owner,
            "Test Agent",
            100 ether,   // StrategyParamA: threshold
            10 ether     // StrategyParamB: target
        );
    }

    function test_AgentDeployment() public {
        assertEq(agent.owner(), owner);
        assertEq(agent.name(), "Test Agent");
        assertEq(address(agent.brain()), mockBrain);
    }

    function test_AgentStatus_Active() public {
        // Initially the mock brain returns status 1 (active)
        uint256 status = agent.status();
        assertEq(status, 1);
    }

    function test_EvaluateAndAct_OnlyOwner() public {
        uint256 value = 150 ether;
        uint256 inputA = 50 ether;
        uint256 inputB = 25 ether;

        // Stranger should be rejected
        vm.prank(stranger);
        vm.expectRevert("BlendAgent: not owner");
        agent.evaluateAndAct(value, inputA, inputB);

        // Owner should succeed
        vm.prank(owner);
        agent.evaluateAndAct(value, inputA, inputB);
    }

    function test_PauseAndActivate() public {
        vm.prank(owner);
        agent.pause();

        uint256 status = agent.status();
        assertEq(status, 0); // paused

        // Should not be able to act while paused
        vm.prank(owner);
        vm.expectRevert("BlendAgent: agent paused");
        agent.evaluateAndAct(150 ether, 50 ether, 25 ether);

        vm.prank(owner);
        agent.activate();
        assertEq(agent.status(), 1); // active again
    }

    function test_ReceiveNativeTokens() public {
        vm.deal(owner, 10 ether);
        vm.prank(owner);
        payable(address(agent)).transfer(5 ether);

        assertEq(address(agent).balance, 5 ether);
    }

    function test_WithdrawNative() public {
        vm.deal(owner, 10 ether);
        vm.prank(owner);
        payable(address(agent)).transfer(5 ether);

        address payable recipient = payable(makeAddr("recipient"));

        vm.prank(owner);
        agent.withdrawNative(recipient, 2 ether);

        assertEq(address(agent).balance, 3 ether);
        assertEq(recipient.balance, 2 ether);
    }

    function test_OwnershipTransfer() public {
        address newOwner = makeAddr("newOwner");

        vm.prank(owner);
        agent.transferOwnership(newOwner);

        assertEq(agent.owner(), newOwner);
    }

    function test_AgentInfo() public {
        (address _brain, address _owner, string memory _name, uint256 _status,,,) = agent.getAgentInfo();

        assertEq(_brain, mockBrain);
        assertEq(_owner, owner);
        assertEq(_name, "Test Agent");
        assertEq(_status, 1);
    }
}

/// @notice Minimal mock that simulates the AgentBrain WASM interface
contract MockBrain {
    uint256 public status = 1;
    address public owner;
    mapping(uint256 => uint256) public memoryStore;

    function initialize(address _owner, uint256, uint256) external {
        owner = _owner;
        status = 1;
    }

    function evaluate(uint256 value) external view returns (uint256) {
        // Recommend action if value > 100 ether
        if (value > 100 ether) {
            return 1;
        }
        return 0;
    }

    function calculate(uint256, uint256 inputB) external pure returns (uint256[] memory) {
        uint256[] memory result = new uint256[](2);
        result[0] = 1; // action type
        result[1] = inputB; // amount
        return result;
    }

    function recordAction() external {
        // no-op in mock
    }

    function getStatus() external view returns (uint256) {
        return status;
    }

    function pause() external {
        status = 0;
    }

    function activate() external {
        status = 1;
    }

    function getMemory(uint256 key) external view returns (uint256) {
        return memoryStore[key];
    }

    function setMemory(uint256 key, uint256 value) external {
        memoryStore[key] = value;
    }
}
