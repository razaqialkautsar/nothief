// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {AbstractCallback} from "@reactive/src/base/AbstractCallback.sol";
import {IPayable} from "@reactive/src/interfaces/IPayable.sol";
import {IOAppCore} from "@layerzerolabs/oapp-evm/contracts/oapp/interfaces/IOAppCore.sol";
import {IAlarmExecutor} from "../interfaces/IAlarmExecutor.sol";
import {ILayerZeroEndpointDelegates} from "../interfaces/ILayerZeroEndpointDelegates.sol";

/// @title AlarmProbe (GATE ONLY)
/// @notice Stand-in for `AlarmExecutor` on Base Sepolia, used to run the deployed `AlarmReactive` on testnet before the
///         real executor exists: it emits the `IAlarmExecutor` events and receives the callbacks, but holds no user
///         funds and swaps nothing. Measures `react()` gas and the alarm loop latency (gates G4 and G5).
/// @dev `register` reads the peer and delegate on-chain (CLAUDE.md section 5), like the real executor must. Each
///      callback records what it received and ends the run with `ExitCompleted`, so `AlarmReactive` returns to idle.
contract AlarmProbe is AbstractCallback, IAlarmExecutor {
    string public constant GATE_NOTICE =
        "GATE ONLY: nothief AlarmReactive probe. Holds no user funds and performs no swaps.";

    uint8 internal constant PHASE_ALARM = 1;
    uint8 internal constant PHASE_CONFIRM = 2;

    address public immutable OWNER;
    address public immutable ENDPOINT;

    event AlarmReceived(address indexed token, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor);
    event ConfirmReceived(address indexed token, uint256 cursor);
    event Withdrawn(address indexed to, uint256 amount);

    error NotOwner(address caller);
    error ZeroAddress();
    error WithdrawFailed();

    /// @param callbackProxy_ Reactive callback proxy on this chain.
    /// @param reactive_ The `AlarmReactive` deployment allowed to send callbacks here.
    /// @param endpoint_ LayerZero EndpointV2 on this chain, for the delegate read.
    constructor(address callbackProxy_, address reactive_, address endpoint_)
        payable
        AbstractCallback(IPayable(payable(callbackProxy_)), reactive_)
    {
        if (callbackProxy_ == address(0) || reactive_ == address(0) || endpoint_ == address(0)) {
            revert ZeroAddress();
        }
        OWNER = msg.sender;
        ENDPOINT = endpoint_;
    }

    modifier onlyOwner() {
        if (msg.sender != OWNER) revert NotOwner(msg.sender);
        _;
    }

    /// @notice Emits `Registered` for `baseToken` with its peer for `eidX` and its delegate, both read on-chain.
    /// @param baseToken OFT on this chain.
    /// @param eidBase LayerZero EID of this chain.
    /// @param eidX LayerZero EID of chain X.
    /// @param pool Uniswap v3 pool of `baseToken` against the stablecoin.
    function register(address baseToken, uint32 eidBase, uint32 eidX, address pool) external onlyOwner {
        if (baseToken == address(0) || pool == address(0)) revert ZeroAddress();
        bytes32 peerBase = IOAppCore(baseToken).peers(eidX);
        address delegateBase = ILayerZeroEndpointDelegates(ENDPOINT).delegates(baseToken);
        emit Registered(msg.sender, baseToken, eidBase, eidX, pool, peerBase, delegateBase);
    }

    /// @inheritdoc IAlarmExecutor
    function onAlarm(address rvm, address token, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor)
        external
        onlyServiceProvider
        onlyCallbackSender(rvm)
    {
        emit AlarmReceived(token, reason, refPrice, refTs, cursor);
        emit ExitCompleted(token, PHASE_ALARM);
    }

    /// @inheritdoc IAlarmExecutor
    function onConfirm(address rvm, address token, uint256 cursor)
        external
        onlyServiceProvider
        onlyCallbackSender(rvm)
    {
        emit ConfirmReceived(token, cursor);
        emit ExitCompleted(token, PHASE_CONFIRM);
    }

    /// @notice Returns unused ETH to the owner.
    /// @param amount Amount in wei.
    function withdraw(uint256 amount) external onlyOwner {
        (bool ok,) = payable(OWNER).call{value: amount}("");
        if (!ok) revert WithdrawFailed();
        emit Withdrawn(OWNER, amount);
    }

    /// @notice Pays any callback debt to the proxy from this contract's balance.
    function coverDebt() external {
        _coverDebt();
    }
}
