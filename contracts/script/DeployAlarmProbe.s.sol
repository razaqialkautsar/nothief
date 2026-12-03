// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Script, console} from "forge-std/Script.sol";
import {AlarmProbe} from "../src/gates/AlarmProbe.sol";
import {DeploymentRecorder} from "./DeploymentRecorder.sol";

/// @title DeployAlarmProbe (GATE ONLY)
/// @notice Deploys `AlarmProbe` on Base Sepolia, bound to the callback proxy and a deployed `AlarmReactive`.
/// @dev Base Sepolia only. Then run `SetAlarmExecutor` on Lasna with ALARM_EXECUTOR = this probe. `setExecutor` can
///      run once, so that `AlarmReactive` deployment stays bound to the probe; the real `AlarmExecutor` needs a fresh
///      `AlarmReactive`.
///
///      Usage (dry run, then add --broadcast):
///        ALARM_REACTIVE=0x... PROBE_FUND_WEI=2000000000000000 \
///          forge script script/DeployAlarmProbe.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
contract DeployAlarmProbe is Script, DeploymentRecorder {
    uint256 internal constant BASE_SEPOLIA_CHAIN_ID = 84532;
    /// @dev Reactive callback proxy on Base Sepolia. Source: Reactive docs `/origins-and-destinations` (same constant as
    ///      `DeployG1Receiver`, used by the G1 callbacks in docs/gates.md).
    address internal constant BASE_SEPOLIA_CALLBACK_PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;
    /// @dev LayerZero EndpointV2 on Base Sepolia (TestnetGuard, LayerZero metadata).
    address internal constant LZ_ENDPOINT = 0x6EDCE65403992e310A62460808c4b910D972f10f;

    error UnsupportedChain(uint256 chainId);
    error ProxyMissing(address proxy);

    /// @notice Script entry point. Required env `ALARM_REACTIVE`; optional `PROBE_FUND_WEI` (ETH for callbacks).
    function run() external returns (AlarmProbe probe) {
        if (block.chainid != BASE_SEPOLIA_CHAIN_ID) revert UnsupportedChain(block.chainid);
        if (BASE_SEPOLIA_CALLBACK_PROXY.code.length == 0) revert ProxyMissing(BASE_SEPOLIA_CALLBACK_PROXY);
        address reactive = vm.envAddress("ALARM_REACTIVE");
        uint256 fund = vm.envOr("PROBE_FUND_WEI", uint256(0));

        vm.startBroadcast();
        probe = new AlarmProbe{value: fund}(BASE_SEPOLIA_CALLBACK_PROXY, reactive, LZ_ENDPOINT);
        vm.stopBroadcast();

        console.log("Chain ID:", block.chainid);
        console.log("AlarmProbe (GATE ONLY) deployed at:", address(probe));
        _record("AlarmProbe", address(probe));
        console.log("AlarmReactive:", reactive);
        console.log("Funded (wei):", fund);
    }
}
