// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {console} from "forge-std/Script.sol";
import {AlarmReactive} from "../src/reactive/AlarmReactive.sol";
import {DeploymentRecorder} from "./DeploymentRecorder.sol";

/// @title DeployAlarmReactive
/// @notice Step 1 of the core loop deploy: `AlarmReactive` on Reactive Lasna, watching Base Sepolia and Ethereum Sepolia
///         (chain X, team decision 25 Nov 2026, PRD.md section 7.1). Optionally funded with lREACT at deployment.
/// @dev Lasna only. `setExecutor` runs later with `SetAlarmExecutor`, after `AlarmExecutor` exists on Base Sepolia
///      (Reactive deploy order: reactive, callback contract, then the setter).
///
///      Usage (dry run, then add --broadcast):
///        ALARM_REPORTER=0x... ALARM_FUND_WEI=100000000000000000 \
///          forge script script/DeployAlarmReactive.s.sol --rpc-url $LASNA_RPC_URL --private-key $PRIVATE_KEY
contract DeployAlarmReactive is DeploymentRecorder {
    /// @dev LayerZero EndpointV2, same address on Base Sepolia and Ethereum Sepolia. Source: LayerZero
    ///      `/v1/metadata/deployments`, checked 25 Nov 2026; `eid()` read on both chains (PRD.md section 7.1).
    address internal constant LZ_ENDPOINT = 0x6EDCE65403992e310A62460808c4b910D972f10f;

    /// @dev USDC on Base Sepolia (PRD.md section 8.5: address from developers.circle.com, `symbol()` = "USDC"). Same
    ///      constant as `CreateDemoPool` and `SwapDemoPool`.
    address internal constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;

    error NotLasna(uint256 chainId);

    /// @notice Script entry point. Checks the chain, deploys, and logs the result.
    /// @dev Required env: `ALARM_REPORTER` (`BaselineReporter` on Ethereum Sepolia, from
    ///      `deployments/ethereum-sepolia.json`). Optional: `ALARM_FUND_WEI`, lREACT sent with the deployment (default 0).
    function run() external returns (AlarmReactive reactive) {
        if (block.chainid != LASNA_CHAIN_ID) revert NotLasna(block.chainid);
        address reporter = vm.envAddress("ALARM_REPORTER");
        uint256 fund = vm.envOr("ALARM_FUND_WEI", uint256(0));

        console.log("Chain ID:", block.chainid);
        console.log("Watching Base Sepolia:", BASE_SEPOLIA_ID);
        console.log("Watching chain X (Ethereum Sepolia):", ETHEREUM_SEPOLIA_ID);
        console.log("BaselineReporter on chain X:", reporter);
        console.log("Stablecoin (USDC, Base Sepolia):", USDC);
        console.log("Funding (wei):", fund);

        vm.startBroadcast();
        reactive = new AlarmReactive{value: fund}(
            BASE_SEPOLIA_ID, ETHEREUM_SEPOLIA_ID, LZ_ENDPOINT, LZ_ENDPOINT, reporter, USDC
        );
        vm.stopBroadcast();

        console.log("AlarmReactive deployed at:", address(reactive));
        _record("AlarmReactive", address(reactive));
    }
}
