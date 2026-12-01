// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {StockToken} from "../../test/Ely500.t.sol";
import {Ely500Index} from "../../src/Ely500Index.sol";
import {Ely500Zap} from "../../src/Ely500Zap.sol";

/**
 * Ely500 on a local chain (anvil --chain-id 99901): three stocks with native HYPE pools, the index and the zap.
 *
 *   FEES=0x… forge script script/local/LocalScenario.s.sol --rpc-url http://127.0.0.1:8613 --broadcast --private-key <anvil key 0>
 */
contract LocalScenario is Script {
    PoolManager manager;
    PoolModifyLiquidityTest lp;
    address[] tokens;
    Ely500Index index;
    Ely500Zap zap;

    function run() external {
        address fees = vm.envAddress("FEES");
        vm.startBroadcast();
        manager = new PoolManager(msg.sender);
        lp = new PoolModifyLiquidityTest(manager);
        tokens.push(_stock("Wrapped SP500 xStock", "wSPYx", 24205467894279439405513965568));
        tokens.push(_stock("Wrapped Nasdaq xStock", "wQQQx", 25568733753170548350938775552));
        tokens.push(_stock("Wrapped NVIDIA xStock", "wNVDAx", 52818510914974271443493191680));
        uint256[] memory units = new uint256[](3);
        units[0] = 0.1 ether;
        units[1] = 0.1 ether;
        units[2] = 0.5 ether;
        index = new Ely500Index("Ely500 Index", "iE500", tokens, units, 10, 10, msg.sender, fees);
        Ely500Zap.Route[] memory routes = new Ely500Zap.Route[](3);
        for (uint256 i; i < 3; ++i) routes[i] = Ely500Zap.Route({fee: 3000, tickSpacing: 60, hooks: address(0)});
        zap = new Ely500Zap(manager, index, msg.sender, tokens, routes);
        vm.stopBroadcast();
        string memory j = string.concat('{"index":"', vm.toString(address(index)), '","zap":"', vm.toString(address(zap)), '","poolManager":"', vm.toString(address(manager)));
        j = string.concat(j, '","spy":"', vm.toString(tokens[0]), '","qqq":"', vm.toString(tokens[1]), '","nvda":"', vm.toString(tokens[2]), '"}');
        console2.log(j);
    }

    function _stock(string memory n, string memory s, uint160 sqrtPrice) internal returns (address) {
        StockToken t = new StockToken(n, s);
        PoolKey memory k = PoolKey({currency0: Currency.wrap(address(0)), currency1: Currency.wrap(address(t)), fee: 3000, tickSpacing: 60, hooks: IHooks(address(0))});
        manager.initialize(k, sqrtPrice);
        t.mint(msg.sender, 1e24);
        t.approve(address(lp), type(uint256).max);
        lp.modifyLiquidity{value: 1500 ether}(k, ModifyLiquidityParams({tickLower: -887_220, tickUpper: 887_220, liquidityDelta: 300 ether, salt: 0}), "");
        return address(t);
    }
}
