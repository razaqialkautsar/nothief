// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Script, console} from "forge-std/Script.sol";
import {AlarmExecutor} from "../src/executor/AlarmExecutor.sol";
import {TestnetGuard} from "./TestnetGuard.sol";
import {DeploymentRecorder} from "./DeploymentRecorder.sol";

/// @title DeployAlarmExecutor
/// @notice Deploys `AlarmExecutor` on Base Sepolia, bound to one `AlarmReactive` on Reactive Lasna.
/// @dev Base Sepolia only. Deploy order (CLAUDE.md section 4): `AlarmReactive` on Lasna first, then this, then
///      `AlarmReactive.setExecutor(<this address>)` on Lasna, then fund both. The reactive address and the callback
///      proxy are immutable here: a wrong value means a redeploy. `setExecutor` can be called only once, so an
///      `AlarmReactive` already pointed at another executor (for example `AlarmProbe`) cannot be reused.
///      Required env: ALARM_REACTIVE. Optional env: ALARM_EXECUTOR_FUND_WEI (ETH sent at deploy for callback fees).
///
///      Usage (dry run, then add --broadcast):
///        ALARM_REACTIVE=0x.. ALARM_EXECUTOR_FUND_WEI=10000000000000000 \
///        forge script script/DeployAlarmExecutor.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
contract DeployAlarmExecutor is Script, TestnetGuard, DeploymentRecorder {
    /// @dev Reactive callback proxy on Base Sepolia. Source: PRD.md section 7.1 (Reactive docs, checked 19–20 Nov).
    address internal constant CALLBACK_PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;
    /// @dev Uniswap v3 on Base Sepolia, verified on-chain 25 Nov 2026 (same constants as `CreateDemoPool`).
    address internal constant UNISWAP_V3_FACTORY = 0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24;
    address internal constant SWAP_ROUTER_02 = 0x94cC0AaC535CCDB3C01d6787D6413C739ae12bc4;
    /// @dev USDC on Base Sepolia. Source: Circle docs (PRD.md section 8.5), checked on-chain 25 Nov 2026.
    address internal constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;
    /// @dev Fee tier of the G6 DemoOFT/USDC pool (`deployments/base-sepolia.json`).
    uint24 internal constant POOL_FEE = 3000;

    error ZeroReactive();

    /// @notice Script entry point. Reads env, then deploys.
    function run() external returns (AlarmExecutor executor) {
        return deploy(vm.envAddress("ALARM_REACTIVE"), vm.envOr("ALARM_EXECUTOR_FUND_WEI", uint256(0)));
    }

    /// @notice Checks the chain and endpoint, deploys, funds, and records the address.
    /// @param alarmReactive `AlarmReactive` on Reactive Lasna.
    /// @param fundWei ETH sent with the deploy for callback fees.
    function deploy(address alarmReactive, uint256 fundWei) public returns (AlarmExecutor executor) {
        if (block.chainid != BASE_SEPOLIA_CHAIN_ID) revert UnsupportedChain(block.chainid);
        if (alarmReactive == address(0)) revert ZeroReactive();
        _checkEndpoint(BASE_SEPOLIA_EID);
        address endpoint = _endpoint(block.chainid);

        console.log("Chain ID:", block.chainid);
        console.log("AlarmReactive (Lasna):", alarmReactive);
        console.log("Callback proxy:", CALLBACK_PROXY);

        vm.startBroadcast();
        executor = new AlarmExecutor{value: fundWei}(
            CALLBACK_PROXY,
            alarmReactive,
            endpoint,
            BASE_SEPOLIA_EID,
            UNISWAP_V3_FACTORY,
            SWAP_ROUTER_02,
            USDC,
            POOL_FEE
        );
        vm.stopBroadcast();

        console.log("AlarmExecutor deployed at:", address(executor));
        console.log("Next: AlarmReactive.setExecutor on Lasna with this address.");
        _record("AlarmExecutor", address(executor));
    }
}
