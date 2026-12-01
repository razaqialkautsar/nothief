// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @title IAlarmExecutor
/// @notice The boundary between `AlarmReactive` (Reactive Lasna) and `AlarmExecutor` (Base Sepolia): the events the
///         executor emits that `AlarmReactive` subscribes to, and the callbacks `AlarmReactive` requests.
///         PRD.md sections 7.4, 7.5 and 8.2.
/// @dev PROPOSAL by Aga, 1 Dec 2026, for Razaqi's review. `AlarmReactive` decodes these events by their exact layout
///      (topic0 from the signature, indexed fields as topics, the rest as static ABI words), so any change here must be
///      made in both contracts. The executor should implement this interface so the compiler keeps them in sync.
interface IAlarmExecutor {
    /// @notice A user registered `baseToken`. Emitted once per registration (F1 step 5).
    /// @param user The registered holder.
    /// @param baseToken The token on Base Sepolia.
    /// @param eidBase LayerZero EID of Base Sepolia (the chain-X token's peer is read for this EID).
    /// @param eidX LayerZero EID of chain X.
    /// @param pool The Uniswap v3 baseToken/stablecoin pool the executor swaps in. Source of the reference price.
    /// @param peerBase `baseToken.peers(eidX)` read on-chain at registration. Its low 160 bits are the chain-X token,
    ///        so `AlarmReactive` derives the chain-X token from it instead of trusting user input.
    /// @param delegateBase `endpoint.delegates(baseToken)` read on-chain at registration.
    event Registered(
        address indexed user,
        address indexed baseToken,
        uint32 eidBase,
        uint32 eidX,
        address pool,
        bytes32 peerBase,
        address delegateBase
    );

    /// @notice A batch finished and users remain. `AlarmReactive` requests the next batch from `nextCursor` (F3 step 7).
    /// @param phase 1 = alarm exit (`onAlarm` batches), 2 = confirmation exit (`onConfirm` batches, S2). Same values in
    ///        `ExitCompleted`.
    event Progress(address indexed baseToken, uint8 phase, uint256 nextCursor);

    /// @notice Every registered user of `baseToken` was processed for `phase`.
    event ExitCompleted(address indexed baseToken, uint8 phase);

    /// @notice Alarm callback: exit registered users of `token`, starting at `cursor` (F2 step 3, F3).
    /// @param rvm Filled by Reactive with the reactive contract address (sent as `address(0)`).
    /// @param token The token on Base Sepolia.
    /// @param reason Why the alarm fired (`AlarmReactive.REASON_*`).
    /// @param refPrice Reference price in `ExitMath` units, or 0 when none is known.
    /// @param refTs Lasna timestamp of `refPrice`, or 0 when none is known.
    /// @param cursor Index of the first user to process.
    function onAlarm(address rvm, address token, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor) external;

    /// @notice Confirmation callback (S2): sell the remainder for users with a portion under 100% (F4).
    /// @param rvm Filled by Reactive with the reactive contract address (sent as `address(0)`).
    /// @param token The token on Base Sepolia.
    /// @param cursor Index of the first user to process.
    function onConfirm(address rvm, address token, uint256 cursor) external;
}
