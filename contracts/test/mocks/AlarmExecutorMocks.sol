// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ISwapRouter02} from "../../src/interfaces/IUniswapV3.sol";

/// @dev Test-only stablecoin with 6 decimals.
contract MockStable is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// @dev Test-only LayerZero endpoint: only `delegates`.
contract MockDelegatesEndpoint {
    mapping(address oapp => address) public delegates;

    function setDelegate(address oapp, address delegate) external {
        delegates[oapp] = delegate;
    }
}

/// @dev Test-only OFT-like token: ERC20 plus `peers` and `endpoint`. It watches its own transfers and counts any move
///      of a holder's tokens that does not go holder -> executor -> router (or back to the same holder).
contract MockOFT is ERC20 {
    address public endpoint;
    mapping(uint32 eid => bytes32) public peers;

    address public executor;
    address public router;
    /// @notice The holder whose tokens the executor pulled last.
    address public lastPulledFrom;
    mapping(address user => uint256) public pulledTotal;
    uint256 public violations;
    bool public breakViews;

    constructor(address endpoint_) ERC20("Mock OFT", "mOFT") {
        endpoint = endpoint_;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function burn(address from, uint256 amount) external {
        _burn(from, amount);
    }

    function setPeer(uint32 eid, bytes32 peer) external {
        peers[eid] = peer;
    }

    function watch(address executor_, address router_) external {
        executor = executor_;
        router = router_;
    }

    function setBreakViews(bool on) external {
        breakViews = on;
    }

    function balanceOf(address account) public view override returns (uint256) {
        require(!breakViews, "views broken");
        return super.balanceOf(account);
    }

    function allowance(address owner, address spender) public view override returns (uint256) {
        require(!breakViews, "views broken");
        return super.allowance(owner, spender);
    }

    function _update(address from, address to, uint256 value) internal override {
        if (executor != address(0) && from != address(0) && to != address(0)) {
            if (to == executor && from != router) {
                lastPulledFrom = from;
                pulledTotal[from] += value;
            } else if (from == executor) {
                if (to != router && to != lastPulledFrom) ++violations;
            }
        }
        super._update(from, to, value);
    }
}

/// @dev Test-only SwapRouter02. Pays `amountIn * rate / 1e36` stablecoin (the `ExitMath` price unit) to `recipient`.
///      Counts a violation when the recipient is not the holder whose tokens were just pulled.
contract MockRouter is ISwapRouter02 {
    MockStable public immutable STABLE;
    uint256 public rate;
    /// @notice Largest `amountIn` accepted (0 = no limit). Lets tests make the first ladder steps fail.
    uint256 public maxIn;
    /// @notice Share of `amountIn` the swap actually takes, in bps (10,000 = all). Tests the leftover refund.
    uint256 public takeBps = 10_000;
    mapping(address user => bool) public failFor;
    uint256 public violations;
    uint256 public swaps;

    constructor(MockStable stable) {
        STABLE = stable;
    }

    function setRate(uint256 rate_) external {
        rate = rate_;
    }

    function setMaxIn(uint256 maxIn_) external {
        maxIn = maxIn_;
    }

    function setTakeBps(uint256 takeBps_) external {
        takeBps = takeBps_;
    }

    function setFailFor(address user, bool on) external {
        failFor[user] = on;
    }

    function exactInputSingle(ExactInputSingleParams calldata p) external payable returns (uint256 amountOut) {
        require(!failFor[p.recipient], "router: forced failure");
        require(maxIn == 0 || p.amountIn <= maxIn, "router: too large");
        if (p.recipient != MockOFT(p.tokenIn).lastPulledFrom()) ++violations;
        uint256 taken = p.amountIn * takeBps / 10_000;
        IERC20(p.tokenIn).transferFrom(msg.sender, address(this), taken);
        amountOut = taken * rate / 1e36;
        require(amountOut >= p.amountOutMinimum, "router: too little received");
        STABLE.mint(p.recipient, amountOut);
        ++swaps;
    }
}

/// @dev Test-only Uniswap v3 factory: one pool address per pair.
contract MockFactory {
    mapping(address => mapping(address => address)) internal _pools;

    function setPool(address a, address b, address pool) external {
        _pools[a][b] = pool;
        _pools[b][a] = pool;
    }

    function getPool(address a, address b, uint24) external view returns (address) {
        return _pools[a][b];
    }
}
