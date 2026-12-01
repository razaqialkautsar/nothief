// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {DeployAlarmReactive} from "../../script/DeployAlarmReactive.s.sol";
import {SetAlarmExecutor} from "../../script/SetAlarmExecutor.s.sol";
import {AlarmReactive} from "../../src/reactive/AlarmReactive.sol";
import {MockSystem} from "./G1Loop.t.sol";

contract DeployAlarmReactiveTest is Test {
    address internal constant SYSTEM = 0x8888888888888888888888888888888888888888;
    uint256 internal constant LASNA = 5318007;
    uint256 internal constant BASE_SEPOLIA = 84532;
    uint256 internal constant ETHEREUM_SEPOLIA = 11155111;

    address internal reporter = makeAddr("baselineReporter");

    function _deploy() internal returns (AlarmReactive reactive) {
        vm.chainId(LASNA);
        vm.setEnv("ALARM_REPORTER", vm.toString(reporter));
        reactive = new DeployAlarmReactive().run();
    }

    function test_deploy_setsChainsEndpointsAndStablecoin() public {
        AlarmReactive reactive = _deploy();
        assertEq(reactive.BASE_CHAIN_ID(), BASE_SEPOLIA);
        assertEq(reactive.X_CHAIN_ID(), ETHEREUM_SEPOLIA);
        assertEq(reactive.BASE_ENDPOINT(), 0x6EDCE65403992e310A62460808c4b910D972f10f);
        assertEq(reactive.X_ENDPOINT(), 0x6EDCE65403992e310A62460808c4b910D972f10f);
        assertEq(reactive.REPORTER(), reporter);
        assertEq(reactive.STABLECOIN(), 0x036CbD53842c5426634e7929541eC2318f3dCF7e);
        assertEq(reactive.executor(), address(0));
    }

    function test_deploy_revertsOffLasna() public {
        vm.chainId(BASE_SEPOLIA);
        DeployAlarmReactive script = new DeployAlarmReactive();
        vm.expectRevert(abi.encodeWithSelector(DeployAlarmReactive.NotLasna.selector, BASE_SEPOLIA));
        script.run();
    }

    function test_setExecutor_setsOnce() public {
        vm.etch(SYSTEM, address(new MockSystem()).code);
        AlarmReactive reactive = _deploy();
        address executor = makeAddr("alarmExecutor");
        vm.setEnv("ALARM_REACTIVE", vm.toString(address(reactive)));
        vm.setEnv("ALARM_EXECUTOR", vm.toString(executor));

        SetAlarmExecutor script = new SetAlarmExecutor();
        // The script broadcasts as the default sender, which deployed the reactive contract in `_deploy`.
        script.run();
        assertEq(reactive.executor(), executor);
        assertEq(MockSystem(payable(SYSTEM)).subCount(), 5);

        vm.expectRevert(AlarmReactive.AlreadySet.selector);
        script.run();
    }

    function test_setExecutor_revertsOffLasna() public {
        vm.chainId(BASE_SEPOLIA);
        SetAlarmExecutor script = new SetAlarmExecutor();
        vm.expectRevert(abi.encodeWithSelector(SetAlarmExecutor.NotLasna.selector, BASE_SEPOLIA));
        script.run();
    }
}
