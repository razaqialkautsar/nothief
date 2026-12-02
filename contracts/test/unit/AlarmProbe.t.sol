// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {AlarmProbe} from "../../src/gates/AlarmProbe.sol";
import {IAlarmExecutor} from "../../src/interfaces/IAlarmExecutor.sol";

contract MockOApp {
    mapping(uint32 => bytes32) public peers;

    function setPeer(uint32 eid, bytes32 peer) external {
        peers[eid] = peer;
    }
}

contract MockDelegates {
    mapping(address => address) public delegates;

    function setDelegate(address oapp, address d) external {
        delegates[oapp] = d;
    }
}

contract AlarmProbeTest is Test {
    uint32 internal constant EID_BASE = 40245;
    uint32 internal constant EID_X = 40161;
    address internal constant PROXY = address(0x476F);
    address internal constant REACTIVE = address(0xAAAA);
    address internal constant POOL = address(0x9001);
    address internal constant DELEGATE = address(0xDE1E);
    bytes32 internal constant PEER = bytes32(uint256(0x8001));

    AlarmProbe internal probe;
    MockOApp internal token;
    MockDelegates internal endpoint;

    event AlarmReceived(address indexed token, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor);

    function setUp() public {
        endpoint = new MockDelegates();
        token = new MockOApp();
        token.setPeer(EID_X, PEER);
        endpoint.setDelegate(address(token), DELEGATE);
        probe = new AlarmProbe(PROXY, REACTIVE, address(endpoint));
    }

    function test_register_emitsOnChainPeerAndDelegate() public {
        vm.expectEmit(address(probe));
        emit IAlarmExecutor.Registered(address(this), address(token), EID_BASE, EID_X, POOL, PEER, DELEGATE);
        probe.register(address(token), EID_BASE, EID_X, POOL);
    }

    function test_register_onlyOwner() public {
        vm.prank(address(0xBAD));
        vm.expectRevert(abi.encodeWithSelector(AlarmProbe.NotOwner.selector, address(0xBAD)));
        probe.register(address(token), EID_BASE, EID_X, POOL);
    }

    function test_onAlarm_fromProxyWithReactiveSender_endsRun() public {
        vm.expectEmit(address(probe));
        emit AlarmReceived(address(token), 1, 2, 3, 0);
        vm.expectEmit(address(probe));
        emit IAlarmExecutor.ExitCompleted(address(token), 1);
        vm.prank(PROXY);
        probe.onAlarm(REACTIVE, address(token), 1, 2, 3, 0);
    }

    function test_onAlarm_rejectsOtherCaller() public {
        vm.expectRevert();
        probe.onAlarm(REACTIVE, address(token), 1, 2, 3, 0);
    }

    function test_onAlarm_rejectsWrongReactiveSender() public {
        vm.prank(PROXY);
        vm.expectRevert();
        probe.onAlarm(address(0xBEEF), address(token), 1, 2, 3, 0);
    }

    function test_onConfirm_endsConfirmPhase() public {
        vm.expectEmit(address(probe));
        emit IAlarmExecutor.ExitCompleted(address(token), 2);
        vm.prank(PROXY);
        probe.onConfirm(REACTIVE, address(token), 0);
    }
}
