import { parseAbi } from "viem";

// Minimal ABIs, copied from the Solidity sources in `contracts/src` (and the LayerZero / Uniswap interfaces they use).
// Change them together with the contracts.

/** `AlarmExecutor` (contracts/src/executor/AlarmExecutor.sol). */
export const alarmExecutorAbi = parseAbi([
  "function register(address baseToken, uint32 eidX, uint16 portionBps, uint16 slippageBps, uint8 mode, uint256 floorPrice) payable",
  "function updateSettings(address baseToken, uint16 portionBps, uint16 slippageBps, uint8 mode, uint256 floorPrice)",
  "function unregister(address baseToken)",
  "function positions(address token, address user) view returns (uint16 portionBps, uint16 slippageBps, uint8 mode, uint8 status, uint256 floorPrice)",
  "function tokenConfig(address token) view returns (address pool, uint32 eidX)",
  "event Registered(address indexed user, address indexed baseToken, uint32 eidBase, uint32 eidX, address pool, bytes32 peerBase, address delegateBase)",
  "event Unregistered(address indexed user, address indexed baseToken)",
  "event SettingsUpdated(address indexed user, address indexed baseToken, uint16 portionBps, uint16 slippageBps, uint8 mode, uint256 floorPrice)",
  "event DepositReceived(address indexed user, uint256 amount)",
  "event AlarmReceived(address indexed baseToken, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor)",
  "event ConfirmReceived(address indexed baseToken, uint256 cursor)",
  "event Progress(address indexed baseToken, uint8 phase, uint256 nextCursor)",
  "event ExitCompleted(address indexed baseToken, uint8 phase)",
  "event ExitExecuted(address indexed baseToken, address indexed user, uint8 phase, uint8 step, uint256 amountIn, uint256 amountOut, uint256 minOut)",
  "event ExitFailed(address indexed baseToken, address indexed user, uint8 phase, uint8 step, uint256 amountIn, uint256 minOut)",
  "event ExitSkipped(address indexed baseToken, address indexed user, uint8 phase)",
  "event ExitDeferred(address indexed baseToken, address indexed user, uint8 phase)",
  "event ExitOutOfGas(address indexed baseToken, address indexed user, uint8 phase, uint8 step)",
]);

/** `AlarmReactive` (contracts/src/reactive/AlarmReactive.sol): the reads and events the dashboard shows. */
export const alarmReactiveAbi = parseAbi([
  "function executor() view returns (address)",
  "function X_CHAIN_ID() view returns (uint256)",
  "function BASE_CHAIN_ID() view returns (uint256)",
  "function pairs(address baseToken) view returns (address tokenX, uint32 eidBase, uint32 eidX, address pool, bool tokenIsToken0)",
  "function peerBaseline(uint256 chainId, address token, uint32 eid) view returns (bytes32 peer, bool exists)",
  "function delegateBaseline(uint256 chainId, address token) view returns (address delegate, bool exists)",
  "function exitRun(address baseToken) view returns (uint8 phase, uint8 reason, bool confirmPending)",
  "event TokenTracked(address indexed baseToken, address tokenX, uint32 eidBase, uint32 eidX, address pool)",
  "event Alarm(address indexed baseToken, uint8 indexed reason, uint256 indexed chainId, bool exitStarted)",
  "event S2Armed(address indexed baseToken, uint256 indexed chainId, address token, uint32 srcEid)",
  "event S2Confirmed(address indexed baseToken, uint256 indexed chainId, uint32 srcEid, bool exitStarted)",
  "event ExitRunEnded(address indexed baseToken, uint8 phase)",
  "event RunReset(address indexed baseToken, uint8 phase)",
  "event CallbackRequested(address indexed baseToken, bytes4 indexed selector, uint256 cursor, uint256 originTxHash)",
]);

/** `BaselineReporter` on chain X (contracts/src/reporter/BaselineReporter.sol). */
export const baselineReporterAbi = parseAbi([
  "function report(address token, uint32 remoteEid) returns (bytes32 peer, address delegate)",
]);

/** LayerZero V2 OApp and EndpointV2 getters (`IOAppCore.peers`, `IOAppCore.endpoint`, `EndpointV2.delegates`). */
export const oappAbi = parseAbi([
  "function peers(uint32 eid) view returns (bytes32)",
  "function endpoint() view returns (address)",
]);
export const endpointDelegatesAbi = parseAbi(["function delegates(address oapp) view returns (address)"]);

/** Uniswap v3 pool and SwapRouter02 (`IV3SwapRouter.exactInputSingle`, no deadline field). */
export const uniswapPoolAbi = parseAbi([
  "function slot0() view returns (uint160 sqrtPriceX96, int24 tick, uint16 observationIndex, uint16 observationCardinality, uint16 observationCardinalityNext, uint8 feeProtocol, bool unlocked)",
  "function token0() view returns (address)",
  "function token1() view returns (address)",
]);
export const swapRouter02Abi = [
  {
    type: "function",
    name: "exactInputSingle",
    stateMutability: "payable",
    inputs: [
      {
        name: "params",
        type: "tuple",
        components: [
          { name: "tokenIn", type: "address" },
          { name: "tokenOut", type: "address" },
          { name: "fee", type: "uint24" },
          { name: "recipient", type: "address" },
          { name: "amountIn", type: "uint256" },
          { name: "amountOutMinimum", type: "uint256" },
          { name: "sqrtPriceLimitX96", type: "uint160" },
        ],
      },
    ],
    outputs: [{ name: "amountOut", type: "uint256" }],
  },
] as const;
