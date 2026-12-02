// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Script, console} from "forge-std/Script.sol";
import {AttackerPeer} from "../src/demo/AttackerPeer.sol";
import {TestnetGuard} from "./TestnetGuard.sol";
import {DeploymentRecorder} from "./DeploymentRecorder.sol";

/// @title DeployAttackerPeer (DRILL ONLY)
/// @notice Deploys the drill-only `AttackerPeer` on the chain the script runs against. Testnet only.
/// @dev Scenario (b): deploy on chain X (victim on Base). Scenario (a): deploy on Base (victim on chain X). PRD.md
///      section 7.6. The deployer becomes owner (the only account that can fire drills) and LayerZero delegate.
///      Next steps: point the attacker at the victim with `WireDemoOFT` (LOCAL_OFT = this contract), then hijack the
///      victim's peer with `WireDemoOFT` on the victim's chain, then fire `SendFakeMint`.
///
///      Usage (dry run, then add --broadcast; on Ethereum Sepolia also --skip-simulation):
///        forge script script/DeployAttackerPeer.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
contract DeployAttackerPeer is Script, TestnetGuard, DeploymentRecorder {
    /// @notice Script entry point. Checks the chain, deploys, and logs the result.
    function run() external returns (AttackerPeer attacker) {
        uint32 eid = _expectedEid(block.chainid);
        _checkEndpoint(eid);

        console.log("Chain ID:", block.chainid);
        console.log("LayerZero EID:", eid);

        vm.startBroadcast();
        (, address owner,) = vm.readCallers();
        attacker = new AttackerPeer(_endpoint(block.chainid), owner);
        vm.stopBroadcast();

        console.log("AttackerPeer (DRILL ONLY) deployed at:", address(attacker));
        _record("AttackerPeer", address(attacker));
        console.log("Owner:", owner);
    }
}
