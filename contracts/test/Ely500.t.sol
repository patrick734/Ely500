// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {Ely500Index} from "../src/Ely500Index.sol";
import {Ely500Zap} from "../src/Ely500Zap.sol";

contract StockToken is ERC20 {
    constructor(string memory n, string memory s) ERC20(n, s) {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract Ely500Test is Test {
    PoolManager manager;
    PoolModifyLiquidityTest lp;
    StockToken spy;
    StockToken qqq;
    StockToken nvda;
    Ely500Index index;
    Ely500Zap zap;
    address owner = makeAddr("owner");
    address fees = makeAddr("fees");
    address alice = makeAddr("alice");

    // Basket per index token: 0.1 wSPYx + 0.1 wQQQx + 0.5 wNVDAx.
    uint256 constant U_SPY = 0.1 ether;
    uint256 constant U_QQQ = 0.1 ether;
    uint256 constant U_NVDA = 0.5 ether;

    function setUp() public {
        manager = new PoolManager(address(this));
        lp = new PoolModifyLiquidityTest(manager);
        spy = new StockToken("Wrapped SP500 xStock", "wSPYx");
        qqq = new StockToken("Wrapped Nasdaq xStock", "wQQQx");
        nvda = new StockToken("Wrapped NVIDIA xStock", "wNVDAx");
        vm.deal(address(this), 1e27);
        // Prices in stock per HYPE: wSPYx 0.0934 (≈10.7 HYPE), wQQQx 0.104 (≈9.6 HYPE), wNVDAx 0.444 (≈2.25 HYPE).
        _pool(spy, 24214298587019316473413926912);
        _pool(qqq, 25569272640929058816393347072);
        _pool(nvda, 52818775009509558395695966208);

        address[] memory tokens = new address[](3);
        tokens[0] = address(spy);
        tokens[1] = address(qqq);
        tokens[2] = address(nvda);
        uint256[] memory units = new uint256[](3);
        units[0] = U_SPY;
        units[1] = U_QQQ;
        units[2] = U_NVDA;
        index = new Ely500Index("Ely500 Index", "iE500", tokens, units, 10, 10, owner, fees);
        Ely500Zap.Route[] memory routes = new Ely500Zap.Route[](3);
        for (uint256 i; i < 3; ++i) routes[i] = Ely500Zap.Route({fee: 3000, tickSpacing: 60, hooks: address(0)});
        zap = new Ely500Zap(manager, index, owner, tokens, routes);

        vm.deal(alice, 10_000 ether);
        StockToken[3] memory all = [spy, qqq, nvda];
        for (uint256 i; i < 3; ++i) {
            all[i].mint(alice, 1_000 ether);
            vm.prank(alice);
            all[i].approve(address(index), type(uint256).max);
        }
        vm.prank(alice);
        index.approve(address(zap), type(uint256).max);
    }

    function _pool(StockToken t, uint160 sqrtPrice) internal {
        PoolKey memory k = PoolKey({currency0: Currency.wrap(address(0)), currency1: Currency.wrap(address(t)), fee: 3000, tickSpacing: 60, hooks: IHooks(address(0))});
        manager.initialize(k, sqrtPrice);
        t.mint(address(this), 1e30);
        t.approve(address(lp), type(uint256).max);
        lp.modifyLiquidity{value: 1e25}(k, ModifyLiquidityParams({tickLower: -887_220, tickUpper: 887_220, liquidityDelta: 1e22, salt: 0}), "");
    }

    receive() external payable {}

    // ---------------------------------------------------------------- in kind

    function test_mintInKind_takesTheBasket_feeInIndexTokens() public {
        vm.prank(alice);
        uint256 got = index.mint(10 ether, alice);
        assertEq(got, 9.99 ether);
        assertEq(index.balanceOf(fees), 0.01 ether);
        assertEq(spy.balanceOf(address(index)), 1 ether);
        assertEq(qqq.balanceOf(address(index)), 1 ether);
        assertEq(nvda.balanceOf(address(index)), 5 ether);
    }

    function test_redeemInKind_returnsTheBasket() public {
        vm.startPrank(alice);
        index.mint(10 ether, alice);
        uint256 before = nvda.balanceOf(alice);
        uint256[] memory out = index.redeem(5 ether, alice);
        vm.stopPrank();
        // 0.1% fee: 4.995 index units burned.
        assertEq(out[2], Math.mulDiv(U_NVDA, 4.995 ether, 1e18));
        assertEq(nvda.balanceOf(alice) - before, out[2]);
        assertEq(index.balanceOf(fees), 0.01 ether + 0.005 ether);
    }

    function test_constructorRejectsBadBaskets() public {
        address[] memory t = new address[](2);
        t[0] = address(spy);
        t[1] = address(spy);
        uint256[] memory u = new uint256[](2);
        u[0] = 1;
        u[1] = 1;
        vm.expectRevert(Ely500Index.InvalidConfig.selector);
        new Ely500Index("x", "x", t, u, 10, 10, owner, fees); // duplicate
        t[1] = address(qqq);
        vm.expectRevert(Ely500Index.InvalidConfig.selector);
        new Ely500Index("x", "x", t, u, 101, 10, owner, fees); // fee over 1%
        u[1] = 0;
        vm.expectRevert(Ely500Index.InvalidConfig.selector);
        new Ely500Index("x", "x", t, u, 10, 10, owner, fees); // zero units
    }

    function test_onlyOwnerSetsTheFeeRecipient() public {
        vm.expectRevert();
        index.setFeeRecipient(alice);
        vm.prank(owner);
        index.setFeeRecipient(alice);
        assertEq(index.feeRecipient(), alice);
    }

    // ---------------------------------------------------------------- zap

    function test_zapMint_buysTheBasketWithHype_andRefundsTheRest() public {
        uint256 before = alice.balance;
        vm.prank(alice);
        uint256 spent = zap.mintWithHype{value: 100 ether}(5 ether, alice, block.timestamp);
        assertEq(before - alice.balance, spent);
        // 5 index ≈ 5 × (0.1×10.7 + 0.1×9.6 + 0.5×2.25) ≈ 15.8 HYPE, plus pool fees.
        assertApproxEqRel(spent, 15.8 ether, 0.02e18);
        assertEq(index.balanceOf(alice), 4.995 ether);
        assertEq(address(zap).balance, 0);
        assertEq(nvda.balanceOf(address(zap)), 0);
    }

    function test_zapMint_revertsAboveTheBudget() public {
        vm.prank(alice);
        vm.expectRevert();
        zap.mintWithHype{value: 10 ether}(5 ether, alice, block.timestamp);
    }

    function test_zapRedeem_sellsTheBasketForHype() public {
        vm.startPrank(alice);
        zap.mintWithHype{value: 100 ether}(5 ether, alice, block.timestamp);
        uint256 bal = index.balanceOf(alice);
        uint256 before = alice.balance;
        uint256 out = zap.redeemToHype(bal, 1, alice, block.timestamp);
        vm.stopPrank();
        assertEq(alice.balance - before, out);
        assertApproxEqRel(out, 15.6 ether, 0.02e18);
        assertEq(index.balanceOf(address(zap)), 0);
    }

    function test_zapRedeem_minOut() public {
        vm.startPrank(alice);
        zap.mintWithHype{value: 100 ether}(5 ether, alice, block.timestamp);
        uint256 bal = index.balanceOf(alice);
        vm.expectRevert();
        zap.redeemToHype(bal, 100 ether, alice, block.timestamp);
        vm.stopPrank();
    }

    function test_zap_deadline_routes_andStrayHype() public {
        vm.prank(alice);
        vm.expectRevert(Ely500Zap.Expired.selector);
        zap.mintWithHype{value: 1 ether}(1 ether, alice, block.timestamp - 1);

        vm.expectRevert();
        zap.setRoute(address(spy), Ely500Zap.Route({fee: 500, tickSpacing: 10, hooks: address(0)}));
        vm.prank(owner);
        zap.setRoute(address(spy), Ely500Zap.Route({fee: 500, tickSpacing: 10, hooks: address(0)}));
        // That pool doesn't exist, so a zap through it fails rather than paying a bad price.
        vm.prank(alice);
        vm.expectRevert();
        zap.mintWithHype{value: 100 ether}(1 ether, alice, block.timestamp);

        vm.prank(alice);
        (bool ok,) = address(zap).call{value: 1 ether}("");
        assertFalse(ok);
    }

    // ---------------------------------------------------------------- invariant

    function testFuzz_backingAlwaysCoversSupply(uint96 m1, uint96 r1, uint96 m2) public {
        uint256 a = bound(uint256(m1), 1, 500 ether);
        uint256 b = bound(uint256(m2), 1, 500 ether);
        vm.startPrank(alice);
        index.mint(a, alice);
        uint256 r = bound(uint256(r1), 1, index.balanceOf(alice));
        index.redeem(r, alice);
        index.mint(b, alice);
        vm.stopPrank();
        uint256 supply = index.totalSupply();
        assertGe(spy.balanceOf(address(index)), Math.mulDiv(U_SPY, supply, 1e18));
        assertGe(qqq.balanceOf(address(index)), Math.mulDiv(U_QQQ, supply, 1e18));
        assertGe(nvda.balanceOf(address(index)), Math.mulDiv(U_NVDA, supply, 1e18));
    }
}
