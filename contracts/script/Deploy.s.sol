// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {Ely500Index} from "../src/Ely500Index.sol";
import {Ely500Zap} from "../src/Ely500Zap.sol";

/**
 * Deploys Ely500Index and Ely500Zap on Elysium mainnet. Default basket per index token: 0.1 wSPYx + 0.1 wQQQx +
 * 0.5 wNVDAx, with 0.1% mint and redeem fees. Override with TOKENS, UNITS, ROUTE_FEES, ROUTE_SPACINGS (comma lists in
 * the same order), MINT_FEE_BPS and REDEEM_FEE_BPS. The script checks every route's pool exists and has liquidity.
 *
 *   forge script script/Deploy.s.sol --rpc-url elysium --broadcast --account deployer
 */
contract Deploy is Script {
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    function run() external returns (Ely500Index index, Ely500Zap zap) {
        if (block.chainid != 99901 && !vm.envOr("ALLOW_OTHER_CHAIN", false)) revert("Not Elysium mainnet (chain 99901)");
        IPoolManager pm = IPoolManager(vm.envOr("POOL_MANAGER", address(0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1)));
        address[] memory dTokens = new address[](3);
        dTokens[0] = 0x437c847644ff22Cbcf0eA56896aA25504Aad93b4; // wSPYx
        dTokens[1] = 0x9039Ebd84eE2a0e198EB265E692390762995872C; // wQQQx
        dTokens[2] = 0x11265018bF2d5a99fb71EFaE73aD670203C1dF44; // wNVDAx
        uint256[] memory dUnits = new uint256[](3);
        dUnits[0] = 0.1 ether;
        dUnits[1] = 0.1 ether;
        dUnits[2] = 0.5 ether;
        uint256[] memory dFees = new uint256[](3);
        dFees[0] = 3000;
        dFees[1] = 3000;
        dFees[2] = 3000;
        uint256[] memory dSpacings = new uint256[](3);
        dSpacings[0] = 60;
        dSpacings[1] = 60;
        dSpacings[2] = 60;

        address[] memory tokens = vm.envOr("TOKENS", ",", dTokens);
        uint256[] memory units = vm.envOr("UNITS", ",", dUnits);
        uint256[] memory fees = vm.envOr("ROUTE_FEES", ",", dFees);
        uint256[] memory spacings = vm.envOr("ROUTE_SPACINGS", ",", dSpacings);
        require(units.length == tokens.length && fees.length == tokens.length && spacings.length == tokens.length, "TOKENS, UNITS, ROUTE_FEES and ROUTE_SPACINGS need the same length");

        Ely500Zap.Route[] memory routes = new Ely500Zap.Route[](tokens.length);
        for (uint256 i; i < tokens.length; ++i) {
            routes[i] = Ely500Zap.Route({fee: uint24(fees[i]), tickSpacing: int24(int256(spacings[i])), hooks: address(0)});
            PoolKey memory k = PoolKey({currency0: Currency.wrap(address(0)), currency1: Currency.wrap(tokens[i]), fee: routes[i].fee, tickSpacing: routes[i].tickSpacing, hooks: IHooks(address(0))});
            (uint160 p,,,) = pm.getSlot0(k.toId());
            require(p != 0, string.concat("No HYPE pool for ", vm.toString(tokens[i]), " with that fee and spacing"));
            require(pm.getLiquidity(k.toId()) != 0, string.concat("The HYPE pool for ", vm.toString(tokens[i]), " has no liquidity at its price"));
        }

        address owner = vm.envAddress("OWNER");
        vm.startBroadcast();
        index = new Ely500Index(
            vm.envOr("NAME", string("Ely500 Index")),
            vm.envOr("SYMBOL", string("iE500")),
            tokens,
            units,
            uint16(vm.envOr("MINT_FEE_BPS", uint256(10))),
            uint16(vm.envOr("REDEEM_FEE_BPS", uint256(10))),
            owner,
            vm.envOr("FEE_RECIPIENT", owner)
        );
        zap = new Ely500Zap(pm, index, owner, tokens, routes);
        vm.stopBroadcast();
        console2.log("Ely500Index:", address(index));
        console2.log("Ely500Zap:  ", address(zap));
        console2.log("Deployed at block (approx):", block.number);
        console2.log("Paste into web/src/config/site.ts: index, zap and deployBlock");
    }
}
