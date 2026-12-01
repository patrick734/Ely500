// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/**
 * @title Ely500Index
 * @notice One token backed by a fixed basket of tokenized stocks on Elysium (for example wSPYx, wQQQx and wNVDAx).
 *         Each whole index token is always backed by the same number of units of each stock, set at deployment and
 *         never changed. Anyone can mint by depositing the basket and redeem for it at any time: no price feed, no
 *         rebalancing, no manager.
 *
 *         A small mint and redeem fee, fixed at deployment (at most 1%), is paid in index tokens to `feeRecipient`.
 *         The owner can only change who receives it. Nobody can take the stocks backing the index.
 */
contract Ely500Index is ERC20, Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant MAX_FEE_BPS = 100;
    uint256 public constant MAX_COMPONENTS = 10;

    /// @notice Stock tokens in the basket, and how many of their smallest units back 1e18 index units (one token).
    address[] private _tokens;
    uint256[] private _units;
    uint16 public immutable mintFeeBps;
    uint16 public immutable redeemFeeBps;
    address public feeRecipient;

    event Minted(address indexed by, address indexed to, uint256 amount, uint256 fee);
    event Redeemed(address indexed by, address indexed to, uint256 amount, uint256 fee);
    event FeeRecipientSet(address recipient);

    error InvalidConfig();
    error ZeroAmount();
    error ShortTransfer();

    constructor(
        string memory name_,
        string memory symbol_,
        address[] memory tokens_,
        uint256[] memory units_,
        uint16 mintFeeBps_,
        uint16 redeemFeeBps_,
        address owner_,
        address feeRecipient_
    ) ERC20(name_, symbol_) Ownable(owner_) {
        uint256 n = tokens_.length;
        if (n == 0 || n > MAX_COMPONENTS || units_.length != n || mintFeeBps_ > MAX_FEE_BPS || redeemFeeBps_ > MAX_FEE_BPS || feeRecipient_ == address(0)) {
            revert InvalidConfig();
        }
        for (uint256 i; i < n; ++i) {
            if (tokens_[i] == address(0) || units_[i] == 0) revert InvalidConfig();
            for (uint256 j; j < i; ++j) {
                if (tokens_[j] == tokens_[i]) revert InvalidConfig();
            }
        }
        _tokens = tokens_;
        _units = units_;
        mintFeeBps = mintFeeBps_;
        redeemFeeBps = redeemFeeBps_;
        feeRecipient = feeRecipient_;
        emit FeeRecipientSet(feeRecipient_);
    }

    /// @notice Deposits the basket for `amount` index units (approve each stock first; see `required`). The mint fee
    ///         comes out of `amount`, so `to` receives `amount` less the fee.
    function mint(uint256 amount, address to) external nonReentrant returns (uint256 received) {
        if (amount == 0) revert ZeroAmount();
        uint256[] memory need = required(amount);
        for (uint256 i; i < need.length; ++i) {
            IERC20 t = IERC20(_tokens[i]);
            uint256 before = t.balanceOf(address(this));
            t.safeTransferFrom(msg.sender, address(this), need[i]);
            if (t.balanceOf(address(this)) - before != need[i]) revert ShortTransfer();
        }
        uint256 fee = Math.mulDiv(amount, mintFeeBps, 10_000);
        received = amount - fee;
        if (fee != 0) _mint(feeRecipient, fee);
        _mint(to, received);
        emit Minted(msg.sender, to, amount, fee);
    }

    /// @notice Burns `amount` index units (less the redeem fee, which goes to the fee recipient) and sends the
    ///         stocks backing them to `to`.
    function redeem(uint256 amount, address to) external nonReentrant returns (uint256[] memory out) {
        if (amount == 0) revert ZeroAmount();
        uint256 fee = Math.mulDiv(amount, redeemFeeBps, 10_000);
        if (fee != 0) _transfer(msg.sender, feeRecipient, fee);
        uint256 burned = amount - fee;
        _burn(msg.sender, burned);
        out = redeemable(burned);
        for (uint256 i; i < out.length; ++i) {
            if (out[i] != 0) IERC20(_tokens[i]).safeTransfer(to, out[i]);
        }
        emit Redeemed(msg.sender, to, amount, fee);
    }

    function setFeeRecipient(address r) external onlyOwner {
        if (r == address(0)) revert InvalidConfig();
        feeRecipient = r;
        emit FeeRecipientSet(r);
    }

    /// @notice The basket's stocks and their units per whole index token.
    function components() external view returns (address[] memory tokens, uint256[] memory units) {
        return (_tokens, _units);
    }

    /// @notice Stock amounts a mint of `amount` index units takes (rounded up).
    function required(uint256 amount) public view returns (uint256[] memory need) {
        need = new uint256[](_tokens.length);
        for (uint256 i; i < need.length; ++i) {
            need[i] = Math.mulDiv(_units[i], amount, 1e18, Math.Rounding.Ceil);
        }
    }

    /// @notice Stock amounts that burning `amount` index units returns (rounded down).
    function redeemable(uint256 amount) public view returns (uint256[] memory out) {
        out = new uint256[](_tokens.length);
        for (uint256 i; i < out.length; ++i) {
            out[i] = Math.mulDiv(_units[i], amount, 1e18);
        }
    }
}
