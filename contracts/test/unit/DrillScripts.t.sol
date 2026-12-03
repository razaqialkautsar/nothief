// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {DeployAttackerPeer} from "../../script/DeployAttackerPeer.s.sol";
import {SendFakeMint} from "../../script/SendFakeMint.s.sol";
import {TestnetGuard} from "../../script/TestnetGuard.sol";
import {AttackerPeer} from "../../src/demo/AttackerPeer.sol";
import {MockEndpoint} from "./DeployDemoOFT.t.sol";

/// @notice Checks for the drill scripts. The fee quote and send need a real endpoint, so the happy path is proven by the
///         testnet drill (tx hashes in docs/gates.md), not here.
contract DrillScriptsTest is Test {
    address internal constant ENDPOINT = 0x6EDCE65403992e310A62460808c4b910D972f10f;
    uint256 internal constant ETHEREUM_SEPOLIA_CHAIN_ID = 11155111;
    uint256 internal constant MAINNET_CHAIN_ID = 1;
    uint32 internal constant BASE_SEPOLIA_EID = 40245;
    uint32 internal constant ETHEREUM_SEPOLIA_EID = 40161;
    uint32 internal constant UNKNOWN_EID = 7;
    uint64 internal constant AMOUNT = 500_000;
    uint128 internal constant GAS = 200_000;
    address internal constant VICTIM = address(0xBEEF);

    SendFakeMint internal fireScript;
    AttackerPeer internal attacker;
    address internal signer;

    function setUp() public {
        vm.chainId(ETHEREUM_SEPOLIA_CHAIN_ID);
        vm.etch(ENDPOINT, address(new MockEndpoint(ETHEREUM_SEPOLIA_EID)).code);
        vm.store(ENDPOINT, bytes32(uint256(0)), bytes32(uint256(ETHEREUM_SEPOLIA_EID)));
        (, signer,) = vm.readCallers();
        attacker = new AttackerPeer(ENDPOINT, signer);
        vm.prank(signer);
        attacker.setPeer(BASE_SEPOLIA_EID, bytes32(uint256(uint160(VICTIM))));
        fireScript = new SendFakeMint();
    }

    function test_deploy_ownerIsSignerAndNoticeIsSet() public {
        AttackerPeer deployed = new DeployAttackerPeer().run();

        assertEq(deployed.owner(), signer);
        assertEq(address(deployed.endpoint()), ENDPOINT);
        assertGt(bytes(deployed.DRILL_NOTICE()).length, 0);
    }

    function test_deploy_revertsOnMainnet() public {
        DeployAttackerPeer deployer = new DeployAttackerPeer();
        vm.chainId(MAINNET_CHAIN_ID);

        vm.expectRevert(abi.encodeWithSelector(TestnetGuard.UnsupportedChain.selector, MAINNET_CHAIN_ID));
        deployer.run();
    }

    function test_fire_revertsOnZeroAmount() public {
        vm.expectRevert(SendFakeMint.ZeroAmount.selector);
        fireScript.fire(address(attacker), BASE_SEPOLIA_EID, address(0), 0, GAS);
    }

    function test_fire_revertsWhenAttackerHasNoCode() public {
        vm.expectRevert(abi.encodeWithSelector(SendFakeMint.AttackerMissing.selector, VICTIM));
        fireScript.fire(VICTIM, BASE_SEPOLIA_EID, address(0), AMOUNT, GAS);
    }

    function test_fire_revertsOnSameChain() public {
        vm.expectRevert(abi.encodeWithSelector(SendFakeMint.SameChainRoute.selector, ETHEREUM_SEPOLIA_EID));
        fireScript.fire(address(attacker), ETHEREUM_SEPOLIA_EID, address(0), AMOUNT, GAS);
    }

    function test_fire_revertsOnUnknownEid() public {
        vm.expectRevert(abi.encodeWithSelector(SendFakeMint.DstEidNotAllowed.selector, UNKNOWN_EID));
        fireScript.fire(address(attacker), UNKNOWN_EID, address(0), AMOUNT, GAS);
    }

    function test_fire_revertsWhenPeerNotSet() public {
        vm.prank(signer);
        attacker.setPeer(BASE_SEPOLIA_EID, bytes32(0));

        vm.expectRevert(abi.encodeWithSelector(SendFakeMint.PeerNotSet.selector, BASE_SEPOLIA_EID));
        fireScript.fire(address(attacker), BASE_SEPOLIA_EID, address(0), AMOUNT, GAS);
    }

    function test_fire_revertsWhenSignerIsNotOwner() public {
        address other = makeAddr("other");
        AttackerPeer foreign = new AttackerPeer(ENDPOINT, other);
        vm.prank(other);
        foreign.setPeer(BASE_SEPOLIA_EID, bytes32(uint256(uint160(VICTIM))));

        vm.expectRevert(abi.encodeWithSelector(SendFakeMint.NotOwner.selector, signer, other));
        fireScript.fire(address(foreign), BASE_SEPOLIA_EID, address(0), AMOUNT, GAS);
    }
}
