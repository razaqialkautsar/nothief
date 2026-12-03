// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {console} from "forge-std/Script.sol";
import {AlarmReactive} from "../src/reactive/AlarmReactive.sol";
import {DeploymentRecorder} from "./DeploymentRecorder.sol";

/// @title SetAlarmExecutor
/// @notice Step 3 of the core loop deploy: points `AlarmReactive` at `AlarmExecutor` and adds the static subscriptions.
///         One-time: `setExecutor` reverts if an executor is already set.
/// @dev Lasna only. Run by the `AlarmReactive` owner (the deployer).
///
///      Usage (dry run, then add --broadcast):
///        ALARM_REACTIVE=0x... ALARM_EXECUTOR=0x... \
///          forge script script/SetAlarmExecutor.s.sol --rpc-url $LASNA_RPC_URL --private-key $PRIVATE_KEY
contract SetAlarmExecutor is DeploymentRecorder {
    error NotLasna(uint256 chainId);

    /// @notice Script entry point.
    /// @dev Required env: `ALARM_REACTIVE` (on Lasna) and `ALARM_EXECUTOR` (on Base Sepolia, from
    ///      `deployments/base-sepolia.json`).
    function run() external {
        if (block.chainid != LASNA_CHAIN_ID) revert NotLasna(block.chainid);
        AlarmReactive reactive = AlarmReactive(payable(vm.envAddress("ALARM_REACTIVE")));
        address executor = vm.envAddress("ALARM_EXECUTOR");

        console.log("Chain ID:", block.chainid);
        console.log("AlarmReactive:", address(reactive));
        console.log("AlarmExecutor (Base Sepolia):", executor);

        vm.startBroadcast();
        reactive.setExecutor(executor);
        vm.stopBroadcast();
    }
}
