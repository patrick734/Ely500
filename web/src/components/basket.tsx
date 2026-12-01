"use client";

import { SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";
import { amount, toNum } from "@/lib/format";
import { useIndex } from "@/lib/hooks";
import { Section } from "./ui";

/** What backs each index token, what the contract holds, and each stock's weight at pool prices. */
export function Basket() {
  const { data: s } = useIndex();
  const comps = s?.live ? s.components : [];
  const nav = s?.navHype ?? null;
  const sym = SITE.brand.indexSymbol;
  return (
    <Section id="basket" index="03" title="The basket" right={<span className="num text-[11px] text-muted">fixed at deployment</span>}>
      {comps.length === 0 ? (
        <p className="text-sm text-muted">
          The basket shows here once the index is live: each stock, how much of it backs one {sym}, how much the contract holds, and its weight at current pool prices.
        </p>
      ) : (
        <div className="overflow-x-auto border border-line">
          <table className="num w-full min-w-[680px] text-[12.5px]">
            <thead className="text-left text-muted">
              <tr className="border-b border-line">
                {["Stock", `Per ${sym}`, "Held by the index", "Pool price", "Weight"].map((h) => (
                  <th key={h} className="px-3 py-2 font-normal">{h}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {comps.map((c) => (
                <tr key={c.address} className="border-b border-line/60 last:border-0">
                  <td className="px-3 py-2.5">
                    <a href={explorerAddress(c.address)} target="_blank" rel="noreferrer" className="text-text hover:text-sea">
                      {c.symbol}
                    </a>
                    <span className="ml-2 text-muted">{c.name}</span>
                  </td>
                  <td className="px-3 py-2.5 text-gold">{amount(toNum(c.units, c.decimals), 0, 6)}</td>
                  <td className="px-3 py-2.5">{amount(BigInt(c.held), c.decimals)}</td>
                  <td className="px-3 py-2.5">{c.priceHype ? `${amount(c.priceHype, 0, 4)} HYPE` : "—"}</td>
                  <td className="px-3 py-2.5 text-sea">{nav && c.valueHype != null ? `${((c.valueHype / nav) * 100).toFixed(1)}%` : "—"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <p className="mt-3 text-[12.5px] leading-relaxed text-muted">
        The units never change, so the weights drift with prices, like holding the stocks yourself. The contract always holds at least the units behind every {sym} in
        existence; minting rounds up what it takes and redeeming rounds down what it pays.
      </p>
    </Section>
  );
}
