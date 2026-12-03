// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {DeployAlarmExecutor} from "../../script/DeployAlarmExecutor.s.sol";
import {TestnetGuard} from "../../script/TestnetGuard.sol";
import {AlarmExecutor} from "../../src/executor/AlarmExecutor.sol";
import {MockEndpoint} from "./DeployDemoOFT.t.sol";

contract DeployAlarmExecutorTest is Test {
    address internal constant ENDPOINT = 0x6EDCE65403992e310A62460808c4b910D972f10f;
    address internal constant PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;
    address internal constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;
    address internal constant REACTIVE = address(0xAEAC);
    uint256 internal constant BASE_SEPOLIA_CHAIN_ID = 84532;
    uint32 internal constant BASE_SEPOLIA_EID = 40245;

    DeployAlarmExecutor internal deployer;

    function setUp() public {
        deployer = new DeployAlarmExecutor();
    }

    function _mockBaseEndpoint() internal {
        vm.chainId(BASE_SEPOLIA_CHAIN_ID);
        vm.etch(ENDPOINT, address(new MockEndpoint(BASE_SEPOLIA_EID)).code);
        vm.store(ENDPOINT, bytes32(uint256(0)), bytes32(uint256(BASE_SEPOLIA_EID)));
    }

    function test_deploy_bindsTheProxyReactiveAndBaseConfig() public {
        _mockBaseEndpoint();
        vm.deal(address(this), 1 ether);
        AlarmExecutor exec = deployer.deploy(REACTIVE, 0);

        assertEq(address(exec._SERVICE_PROVIDER()), PROXY);
        assertEq(exec._CALLBACK_SENDER(), REACTIVE);
        assertEq(address(exec.ENDPOINT()), ENDPOINT);
        assertEq(exec.BASE_EID(), BASE_SEPOLIA_EID);
        assertEq(exec.STABLECOIN(), USDC);
        assertEq(exec.POOL_FEE(), 3000);
    }

    function test_deploy_revertsOutsideBaseSepolia() public {
        vm.chainId(11155111);
        vm.expectRevert(abi.encodeWithSelector(TestnetGuard.UnsupportedChain.selector, uint256(11155111)));
        deployer.deploy(REACTIVE, 0);
    }

    function test_deploy_revertsWithoutAReactiveAddress() public {
        _mockBaseEndpoint();
        vm.expectRevert(DeployAlarmExecutor.ZeroReactive.selector);
        deployer.deploy(address(0), 0);
    }
}
