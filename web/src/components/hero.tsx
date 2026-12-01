"use client";

import { SITE } from "@/config/site";
import { amount } from "@/lib/format";
import { useIndex } from "@/lib/hooks";
import { Stat } from "./ui";

/** Headline and the index's live figures. Before launch the figures read "—". */
export function Hero() {
  const { data: s } = useIndex();
  const live = s?.live ? s : null;
  const sym = SITE.brand.indexSymbol;
  const names = live ? live.components.map((c) => c.name) : Object.values(SITE.names);
  const list = names.length > 1 ? `${names.slice(0, -1).join(", ")} and ${names[names.length - 1]}` : names[0];
  const supply = live ? BigInt(live.index.supply) : 0n;

  return (
    <div id="index" className="scroll-mt-24">
      <div className="py-8 sm:py-12">
        <span className="label !text-sea">Tokenized stocks · Elysium mainnet</span>
        <h1 className="mt-3 max-w-[900px] text-[32px] font-semibold leading-[1.08] tracking-tight sm:text-[48px]">
          One token. <span className="text-gold">{list}</span>.
        </h1>
        <p className="mt-4 max-w-[700px] text-[15px] leading-relaxed text-soft">
          {sym} is backed by a fixed basket of tokenized stocks held in its contract. Mint it with HYPE or with the stocks themselves, and redeem it for either at any time.
          No manager, no rebalancing, no price feed: every token always stands for the same units of each stock.
        </p>
      </div>

      <div className="grid grid-cols-2 gap-2.5 lg:grid-cols-4">
        <Stat label={`${sym} supply`} value={live ? amount(supply) : "—"} sub={live ? `${live.activity.mints} mints · ${live.activity.redeems} redemptions` : "from launch"} />
        <Stat
          label={`One ${sym} at pool prices`}
          accent="gold"
          value={live?.navHype != null ? `${amount(live.navHype, 0, 4)} HYPE` : "—"}
          sub="the basket's HYPE value, for reference"
        />
        <Stat
          label="Backing at pool prices"
          accent="sea"
          value={live?.navHype != null ? `${amount(live.navHype * Number(supply) / 1e18)} HYPE` : "—"}
          sub="held by the index contract"
        />
        <Stat label="Mint / redeem fee" value={live ? `${live.index.mintFeeBps / 100}% / ${live.index.redeemFeeBps / 100}%` : "—"} sub="paid in index tokens" />
      </div>
    </div>
  );
}
