// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {Ely500Index} from "./Ely500Index.sol";

/**
 * @title Ely500Zap
 * @notice Mint and redeem Ely500 with HYPE in one transaction: it buys each stock in the basket through its native
 *         HYPE Uniswap v4 pool and mints, or redeems and sells each stock for HYPE. You set the most HYPE you'll pay
 *         (the value you send) or the least you'll accept, so a bad price can only make the transaction fail.
 *
 *         The owner can point a stock at a different HYPE pool (liquidity moves between pools over time). Routes only
 *         affect zaps, which always carry the caller's own limits; the zap holds nothing between transactions.
 */
contract Ely500Zap is IUnlockCallback, Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;
    using SafeCast for uint256;

    struct Route {
        uint24 fee;
        int24 tickSpacing;
        address hooks;
    }

    IPoolManager public immutable poolManager;
    Ely500Index public immutable index;
    mapping(address token => Route) public routes;

    event RouteSet(address indexed token, uint24 fee, int24 tickSpacing, address hooks);
    event ZapMinted(address indexed by, address indexed to, uint256 amount, uint256 hypeSpent);
    event ZapRedeemed(address indexed by, address indexed to, uint256 amount, uint256 hypeOut);

    error InvalidConfig();
    error NotPoolManager();
    error Expired();
    error Slippage(uint256 got, uint256 limit);
    error NoRoute(address token);
    error PartialFill(address token);
    error TransferFailed();

    constructor(IPoolManager poolManager_, Ely500Index index_, address owner_, address[] memory tokens, Route[] memory routes_) Ownable(owner_) {
        if (address(poolManager_) == address(0) || address(index_) == address(0) || tokens.length != routes_.length) revert InvalidConfig();
        poolManager = poolManager_;
        index = index_;
        for (uint256 i; i < tokens.length; ++i) {
            _setRoute(tokens[i], routes_[i]);
        }
    }

    /// @dev HYPE comes back from the PoolManager (sales) and from wrapped refunds. Anything else is refused.
    receive() external payable {
        if (msg.sender != address(poolManager)) revert NotPoolManager();
    }

    /// @notice Buys the basket for `amount` index units with HYPE and mints them to `to`. Send the most HYPE you'll
    ///         pay; the rest comes back. Returns the HYPE actually spent.
    function mintWithHype(uint256 amount, address to, uint256 deadline) external payable nonReentrant returns (uint256 spent) {
        if (block.timestamp > deadline) revert Expired();
        (address[] memory tokens,) = index.components();
        uint256[] memory need = index.required(amount);
        spent = abi.decode(poolManager.unlock(abi.encode(true, tokens, need, msg.value)), (uint256));
        for (uint256 i; i < tokens.length; ++i) {
            IERC20(tokens[i]).forceApprove(address(index), need[i]);
        }
        index.mint(amount, to);
        _sendHype(msg.sender, msg.value - spent);
        emit ZapMinted(msg.sender, to, amount, spent);
    }

    /// @notice Redeems `amount` index units (approve them to the zap first) and sells every stock for HYPE, sent to
    ///         `to`; reverts below `minHypeOut`.
    function redeemToHype(uint256 amount, uint256 minHypeOut, address to, uint256 deadline) external nonReentrant returns (uint256 hypeOut) {
        if (block.timestamp > deadline) revert Expired();
        IERC20(address(index)).safeTransferFrom(msg.sender, address(this), amount);
        (address[] memory tokens,) = index.components();
        uint256[] memory got = index.redeem(amount, address(this));
        hypeOut = abi.decode(poolManager.unlock(abi.encode(false, tokens, got, uint256(0))), (uint256));
        if (hypeOut < minHypeOut) revert Slippage(hypeOut, minHypeOut);
        _sendHype(to, hypeOut);
        emit ZapRedeemed(msg.sender, to, amount, hypeOut);
    }

    function setRoute(address token, Route calldata r) external onlyOwner {
        _setRoute(token, r);
    }

    function poolKey(address token) public view returns (PoolKey memory) {
        Route memory r = routes[token];
        if (r.tickSpacing == 0) revert NoRoute(token);
        return PoolKey({currency0: Currency.wrap(address(0)), currency1: Currency.wrap(token), fee: r.fee, tickSpacing: r.tickSpacing, hooks: IHooks(r.hooks)});
    }

    /// @dev Buying: one exact-output swap per stock, all paid in one HYPE settlement (capped by `budget`).
    ///      Selling: one exact-input swap per stock, all HYPE taken at once.
    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        if (msg.sender != address(poolManager)) revert NotPoolManager();
        (bool buying, address[] memory tokens, uint256[] memory amounts, uint256 budget) = abi.decode(data, (bool, address[], uint256[], uint256));
        uint256 hype;
        for (uint256 i; i < tokens.length; ++i) {
            if (amounts[i] == 0) continue;
            PoolKey memory key = poolKey(tokens[i]);
            BalanceDelta d = poolManager.swap(
                key,
                SwapParams({
                    zeroForOne: buying,
                    // Exact output when buying (positive), exact input when selling (negative).
                    amountSpecified: buying ? amounts[i].toInt256() : -amounts[i].toInt256(),
                    sqrtPriceLimitX96: buying ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1
                }),
                ""
            );
            int128 a0 = d.amount0();
            int128 a1 = d.amount1();
            if (buying) {
                // forge-lint: disable-next-line(unsafe-typecast)
                if (a1 < 0 || uint256(uint128(a1)) != amounts[i]) revert PartialFill(tokens[i]);
                // forge-lint: disable-next-line(unsafe-typecast)
                hype += uint256(uint128(-a0));
                poolManager.take(Currency.wrap(tokens[i]), address(this), amounts[i]);
            } else {
                // forge-lint: disable-next-line(unsafe-typecast)
                if (a1 > 0 || uint256(uint128(-a1)) != amounts[i]) revert PartialFill(tokens[i]);
                poolManager.sync(Currency.wrap(tokens[i]));
                IERC20(tokens[i]).safeTransfer(address(poolManager), amounts[i]);
                poolManager.settle();
                // forge-lint: disable-next-line(unsafe-typecast)
                hype += uint256(uint128(a0));
            }
        }
        if (buying) {
            if (hype > budget) revert Slippage(hype, budget);
            poolManager.settle{value: hype}();
        } else if (hype != 0) {
            poolManager.take(Currency.wrap(address(0)), address(this), hype);
        }
        return abi.encode(hype);
    }

    function _setRoute(address token, Route memory r) private {
        if (token == address(0) || r.tickSpacing <= 0) revert InvalidConfig();
        routes[token] = r;
        emit RouteSet(token, r.fee, r.tickSpacing, r.hooks);
    }

    function _sendHype(address to, uint256 amount) private {
        if (amount == 0) return;
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}
