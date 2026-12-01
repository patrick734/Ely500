import "server-only";
import { formatUnits, parseAbiItem, type Address, type Hex } from "viem";
import { IS_LIVE, SITE } from "@/config/site";
import { erc20Abi, indexAbi, poolManagerAbi, zapAbi } from "./abis";
import { publicClient } from "./chain";
import { logsInChunks } from "./logs";
import { poolId, price1per0, slot0Slot } from "./pool";
import type { Component, IndexStats } from "./types";

const minted = parseAbiItem("event Minted(address indexed by, address indexed to, uint256 amount, uint256 fee)");
const redeemed = parseAbiItem("event Redeemed(address indexed by, address indexed to, uint256 amount, uint256 fee)");
const ZERO = "0x0000000000000000000000000000000000000000";

type Cache<T> = { at: number; value: T } | null;
let core: Cache<IndexStats> = null;
let act: Cache<IndexStats["activity"]> = null;

function empty(): IndexStats {
  return {
    live: false,
    updatedAt: Date.now(),
    chain: { ok: true, block: null },
    index: { address: null, zap: null, supply: "0", mintFeeBps: 0, redeemFeeBps: 0, feeRecipient: null },
    components: [],
    navHype: null,
    activity: { mints: 0, redeems: 0, minted: "0", redeemed: "0" },
  };
}

/** The index's state: empty before it's deployed, live Elysium reads after (cached 20s; activity 60s). */
export async function getIndexStats(): Promise<IndexStats> {
  if (!IS_LIVE) return empty();
  if (core && Date.now() - core.at < 20_000) return core.value;
  const value = await readLive();
  core = { at: Date.now(), value };
  return value;
}

async function readLive(): Promise<IndexStats> {
  const c = publicClient();
  const index = SITE.addresses.index as Address;
  const zap = SITE.addresses.zap as Address;
  const block = await c.getBlockNumber().catch(() => null);
  const [supply, comps, mintFee, redeemFee, feeRecipient] = await c.multicall({
    allowFailure: false,
    contracts: [
      { address: index, abi: indexAbi, functionName: "totalSupply" },
      { address: index, abi: indexAbi, functionName: "components" },
      { address: index, abi: indexAbi, functionName: "mintFeeBps" },
      { address: index, abi: indexAbi, functionName: "redeemFeeBps" },
      { address: index, abi: indexAbi, functionName: "feeRecipient" },
    ],
  });
  const [tokens, units] = comps as readonly [readonly Address[], readonly bigint[]];
  const meta = await c.multicall({
    allowFailure: false,
    contracts: tokens.flatMap((t) => [
      { address: t, abi: erc20Abi, functionName: "symbol" as const },
      { address: t, abi: erc20Abi, functionName: "decimals" as const },
      { address: t, abi: erc20Abi, functionName: "balanceOf" as const, args: [index] as const },
      { address: zap, abi: zapAbi, functionName: "routes" as const, args: [t] as const },
    ]),
  });
  const components: Component[] = [];
  for (let i = 0; i < tokens.length; i++) {
    const symbol = meta[i * 4] as string;
    const decimals = Number(meta[i * 4 + 1]);
    const held = meta[i * 4 + 2] as bigint;
    const [fee, tickSpacing, hooks] = meta[i * 4 + 3] as readonly [number, number, Address];
    let priceHype: number | null = null;
    if (tickSpacing !== 0) {
      const id = poolId({ currency0: ZERO, currency1: tokens[i], fee, tickSpacing, hooks });
      const raw = await c.readContract({ address: SITE.addresses.poolManager, abi: poolManagerAbi, functionName: "extsload", args: [slot0Slot(id)] }).catch(() => null);
      const p = raw ? price1per0(raw as Hex, 18, decimals) : null; // stock per HYPE
      priceHype = p ? 1 / p : null;
    }
    const perIndex = Number(formatUnits(units[i], decimals));
    components.push({
      address: tokens[i],
      symbol,
      name: SITE.names[tokens[i].toLowerCase()] ?? symbol,
      decimals,
      units: units[i].toString(),
      held: held.toString(),
      priceHype,
      valueHype: priceHype == null ? null : perIndex * priceHype,
    });
  }
  const nav = components.every((x) => x.valueHype != null) ? components.reduce((s, x) => s + (x.valueHype ?? 0), 0) : null;

  return {
    live: true,
    updatedAt: Date.now(),
    chain: { ok: block != null, block: block == null ? null : Number(block) },
    index: { address: index, zap, supply: (supply as bigint).toString(), mintFeeBps: Number(mintFee), redeemFeeBps: Number(redeemFee), feeRecipient: feeRecipient as string },
    components,
    navHype: nav,
    activity: await activity(index),
  };
}

async function activity(index: Address): Promise<IndexStats["activity"]> {
  if (act && Date.now() - act.at < 60_000) return act.value;
  try {
    const c = publicClient();
    const latest = await c.getBlockNumber();
    const from = BigInt(SITE.addresses.deployBlock || 0);
    const [m, r] = await Promise.all([
      logsInChunks(from, latest, (a, b) => c.getLogs({ address: index, event: minted, fromBlock: a, toBlock: b })),
      logsInChunks(from, latest, (a, b) => c.getLogs({ address: index, event: redeemed, fromBlock: a, toBlock: b })),
    ]);
    const value = {
      mints: m.length,
      redeems: r.length,
      minted: m.reduce((s, l) => s + (l.args.amount ?? 0n), 0n).toString(),
      redeemed: r.reduce((s, l) => s + (l.args.amount ?? 0n), 0n).toString(),
    };
    act = { at: Date.now(), value };
    return value;
  } catch {
    return act?.value ?? { mints: 0, redeems: 0, minted: "0", redeemed: "0" };
  }
}
