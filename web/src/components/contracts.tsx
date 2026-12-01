"use client";

import { SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";
import { useIndex } from "@/lib/hooks";
import { Section } from "./ui";

/** What the contracts guarantee, and every address worth checking. */
export function Contracts() {
  const { data: s } = useIndex();
  const live = s?.live ? s : null;
  const a = SITE.addresses;
  const sym = SITE.brand.indexSymbol;
  const rows: [string, string | null | undefined][] = [
    [`${sym} index`, a.index || null],
    ["Zap (mint & redeem with HYPE)", a.zap || null],
    ...((live?.components ?? []).map((c) => [`${c.symbol} (${c.name})`, c.address]) as [string, string][]),
    ["Uniswap v4 PoolManager", a.poolManager],
    ["Fee recipient", live?.index.feeRecipient],
    [`$${SITE.brand.ticker} token`, a.token || null],
  ];
  const rules = [
    `Every ${sym} is backed by the same units of each stock, set at deployment. Nobody can change them.`,
    `Anyone can mint by depositing the basket and redeem for it at any time. The contract has no pause.`,
    `No one can take the stocks backing ${sym}: there is no withdraw function. The owner can only change who receives the fees.`,
    `Fees are fixed at deployment (${live ? `${live.index.mintFeeBps / 100}% to mint, ${live.index.redeemFeeBps / 100}% to redeem` : "at most 1% each"}) and paid in ${sym}.`,
    `The zap swaps through HYPE pools with your own limit and holds nothing between transactions. The owner can point a stock at a deeper pool; that never touches the backing.`,
  ];
  return (
    <Section id="contracts" index="04" title="Contracts & guarantees">
      <div className="grid gap-5 lg:grid-cols-2">
        <ul className="space-y-2 text-[13.5px] leading-relaxed text-soft">
          {rules.map((r) => (
            <li key={r} className="flex gap-2.5">
              <span className="num text-gold">›</span>
              {r}
            </li>
          ))}
        </ul>
        <div className="divide-y divide-line border border-line">
          {rows.map(([label, addr]) => (
            <div key={label} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 px-3.5 py-2.5">
              <span className="text-[13px] text-soft">{label}</span>
              {addr ? (
                <a href={explorerAddress(addr)} target="_blank" rel="noreferrer" className="num break-all text-[11.5px] text-sea hover:underline">
                  {addr} ↗
                </a>
              ) : (
                <span className="num text-[11.5px] text-dim">at launch</span>
              )}
            </div>
          ))}
        </div>
      </div>
    </Section>
  );
}
