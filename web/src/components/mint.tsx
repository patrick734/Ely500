"use client";

import { useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { maxUint256, parseUnits, type Address } from "viem";
import { usePublicClient, useReadContract, useWriteContract } from "wagmi";
import { ELYSIUM, IS_LIVE, SITE } from "@/config/site";
import { erc20Abi, indexAbi, zapAbi } from "@/lib/abis";
import { explorerTx } from "@/lib/chain";
import { amount } from "@/lib/format";
import { explain, useIndex, useReadyWallet } from "@/lib/hooks";
import { Section, Stat } from "./ui";

const SLIP = BigInt(SITE.slippageBps);
const more = (x: bigint) => (x * (10_000n + SLIP)) / 10_000n;
const less = (x: bigint) => (x * (10_000n - SLIP)) / 10_000n;
const deadline = () => BigInt(Math.floor(Date.now() / 1000) + 600);

/** Mint and redeem, with HYPE (through the zap) or with the stocks themselves. Every action is simulated first. */
export function MintPanel() {
  const { data: s } = useIndex();
  const qc = useQueryClient();
  const pc = usePublicClient({ chainId: ELYSIUM.id });
  const { address, ensure } = useReadyWallet();
  const { writeContractAsync } = useWriteContract();
  const [tab, setTab] = useState<"mint" | "redeem">("mint");
  const [withHype, setWithHype] = useState(true);
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState<string | null>(null);
  const [msg, setMsg] = useState<{ text: string; tx?: string } | null>(null);

  const index = SITE.addresses.index as Address;
  const zap = SITE.addresses.zap as Address;
  const sym = SITE.brand.indexSymbol;
  const comps = s?.live ? s.components : [];
  const bal = useReadContract({ address: index, abi: indexAbi, functionName: "balanceOf", args: address ? [address] : undefined, chainId: ELYSIUM.id, query: { enabled: IS_LIVE && !!address, refetchInterval: 20_000 } });
  const mine = bal.data ?? 0n;

  let value = 0n;
  try {
    value = input ? parseUnits(input, 18) : 0n;
  } catch {
    value = 0n;
  }
  const nav = s?.navHype ?? null;
  // In kind: the stocks a mint of `value` index units takes (rounded up, as the contract does).
  const need = comps.map((c) => (BigInt(c.units) * value + 10n ** 18n - 1n) / 10n ** 18n);
  const estimate =
    tab === "mint" && withHype && nav
      ? `≈ ${amount((Number(input || 0) / nav) * (1 - (s?.index.mintFeeBps ?? 0) / 10_000))} ${sym}, before pool fees`
      : tab === "redeem" && withHype && nav
        ? `≈ ${amount(Number(input || 0) * nav)} HYPE, before pool fees`
        : null;

  const done = async (hash: `0x${string}`, text: string) => {
    setBusy("Confirming…");
    await pc!.waitForTransactionReceipt({ hash });
    setMsg({ text, tx: hash });
    setInput("");
    await Promise.all([qc.invalidateQueries({ queryKey: ["index"] }), bal.refetch()]);
  };
  const run = async (fn: () => Promise<void>) => {
    setMsg(null);
    try {
      setBusy("Preparing…");
      await ensure();
      if (value === 0n) throw new Error("Enter an amount.");
      await fn();
    } catch (e) {
      setMsg({ text: explain(e) });
    } finally {
      setBusy(null);
    }
  };
  const approve = async (token: Address, spender: Address, amt: bigint, label: string) => {
    const allowance = await pc!.readContract({ address: token, abi: erc20Abi, functionName: "allowance", args: [address!, spender] });
    if (allowance >= amt) return;
    setBusy(`Approve ${label} in wallet…`);
    const h = await writeContractAsync({ address: token, abi: erc20Abi, functionName: "approve", args: [spender, maxUint256], chainId: ELYSIUM.id });
    await pc!.waitForTransactionReceipt({ hash: h });
  };

  const mintHype = () =>
    run(async () => {
      if (!nav) throw new Error("No pool price right now. Try again shortly.");
      setBusy("Quoting…");
      // First guess from the pool prices, then size it so the cost fits the HYPE entered.
      const guess = parseUnits(((Number(input) / nav) * 0.97).toFixed(12), 18);
      const q1 = await pc!.simulateContract({ address: zap, abi: zapAbi, functionName: "mintWithHype", args: [guess, address!, deadline()], value, account: address });
      const amt = less((guess * value) / more(q1.result));
      const q2 = await pc!.simulateContract({ address: zap, abi: zapAbi, functionName: "mintWithHype", args: [amt, address!, deadline()], value, account: address });
      const pay = more(q2.result) < value ? more(q2.result) : value;
      setBusy("Confirm in wallet…");
      const hash = await writeContractAsync({ address: zap, abi: zapAbi, functionName: "mintWithHype", args: [amt, address!, deadline()], value: pay, chainId: ELYSIUM.id });
      await done(hash, `Minted about ${amount(amt)} ${sym} for about ${amount(q2.result)} HYPE (unused HYPE comes back).`);
    });

  const mintKind = () =>
    run(async () => {
      for (let i = 0; i < comps.length; i++) await approve(comps[i].address as Address, index, need[i], comps[i].symbol);
      setBusy("Quoting…");
      await pc!.simulateContract({ address: index, abi: indexAbi, functionName: "mint", args: [value, address!], account: address });
      setBusy("Confirm in wallet…");
      const hash = await writeContractAsync({ address: index, abi: indexAbi, functionName: "mint", args: [value, address!], chainId: ELYSIUM.id });
      await done(hash, `Minted ${amount(value)} ${sym} (less the mint fee).`);
    });

  const redeemHype = () =>
    run(async () => {
      await approve(index, zap, value, sym);
      setBusy("Quoting…");
      const q = await pc!.simulateContract({ address: zap, abi: zapAbi, functionName: "redeemToHype", args: [value, 1n, address!, deadline()], account: address });
      setBusy("Confirm in wallet…");
      const hash = await writeContractAsync({ address: zap, abi: zapAbi, functionName: "redeemToHype", args: [value, less(q.result), address!, deadline()], chainId: ELYSIUM.id });
      await done(hash, `Redeemed for about ${amount(q.result)} HYPE.`);
    });

  const redeemKind = () =>
    run(async () => {
      setBusy("Confirm in wallet…");
      const hash = await writeContractAsync({ address: index, abi: indexAbi, functionName: "redeem", args: [value, address!], chainId: ELYSIUM.id });
      await done(hash, `Redeemed ${amount(value)} ${sym} for the stocks behind it.`);
    });

  const action = tab === "mint" ? (withHype ? mintHype : mintKind) : withHype ? redeemHype : redeemKind;
  const unit = tab === "mint" && withHype ? "HYPE" : sym;

  return (
    <Section id="mint" index="02" title="Mint & redeem" right={<span className="num text-[11px] text-muted">{IS_LIVE ? "open any time" : "opens at launch"}</span>}>
      <div className="grid gap-5 lg:grid-cols-[1fr_1.1fr]">
        <div className="grid grid-cols-2 gap-2.5 self-start">
          <Stat label={`Your ${sym}`} value={IS_LIVE && address ? amount(mine) : "—"} sub={nav && mine > 0n ? `≈ ${amount((Number(mine) / 1e18) * nav)} HYPE at pool prices` : " "} />
          <Stat
            label="Behind your tokens"
            accent="gold"
            value={comps.length && mine > 0n ? `${comps.length} stocks` : "—"}
            sub={comps.length && mine > 0n ? comps.map((c) => `${amount((BigInt(c.units) * mine) / 10n ** 18n, c.decimals)} ${c.symbol}`).join(" · ") : " "}
          />
          <p className="col-span-2 text-[12.5px] leading-relaxed text-muted">
            With HYPE, the zap buys or sells every stock in the basket through its HYPE pool in the same transaction, within a {Number(SLIP) / 100}% limit. With stocks,
            nothing is swapped: you hand over or receive the basket itself.
          </p>
        </div>

        <div className="border border-line bg-panel-2 p-4">
          <div className="grid grid-cols-2 border border-line">
            {(["mint", "redeem"] as const).map((t) => (
              <button key={t} onClick={() => (setTab(t), setInput(""))} className={`num h-10 text-[12px] font-semibold uppercase tracking-[0.08em] ${tab === t ? "bg-gold text-[#0b0f2a]" : "text-muted hover:text-text"}`}>
                {t}
              </button>
            ))}
          </div>
          <div className="mt-4 flex gap-2">
            <button onClick={() => setWithHype(true)} className={`chip ${withHype ? "border-gold/60 text-gold" : ""}`}>With HYPE</button>
            <button onClick={() => setWithHype(false)} className={`chip ${!withHype ? "border-gold/60 text-gold" : ""}`}>With the stocks</button>
          </div>
          <label className="mt-3 block">
            <span className="label">{unit}</span>
            <input
              value={input}
              onChange={(e) => setInput(e.target.value.replace(/[^0-9.]/g, ""))}
              inputMode="decimal"
              placeholder="0.0"
              className="num mt-1.5 h-12 w-full border border-line bg-panel px-3 text-[18px] outline-none focus:border-gold/60"
            />
          </label>
          <p className="num mt-2 min-h-[18px] text-[11.5px] leading-relaxed text-muted">
            {estimate ??
              (tab === "mint" && !withHype && comps.length
                ? `Takes ${comps.map((c, i) => `${amount(need[i], c.decimals)} ${c.symbol}`).join(" + ")}`
                : tab === "redeem" && !withHype && comps.length
                  ? `Returns about ${comps.map((c) => `${amount((BigInt(c.units) * value) / 10n ** 18n, c.decimals)} ${c.symbol}`).join(" + ")}`
                  : "")}
          </p>
          <button onClick={() => void action()} disabled={!IS_LIVE || !!busy} className="btn btn-gold mt-3 h-12 w-full">
            {busy ?? (!IS_LIVE ? "Opens at launch" : tab === "mint" ? `Mint ${sym}` : `Redeem ${sym}`)}
          </button>
          {msg && (
            <p className="num mt-3 text-[12px] text-amber">
              {msg.text}{" "}
              {msg.tx && (
                <a href={explorerTx(msg.tx)} target="_blank" rel="noreferrer" className="text-sea underline">
                  View tx ↗
                </a>
              )}
            </p>
          )}
        </div>
      </div>
    </Section>
  );
}
