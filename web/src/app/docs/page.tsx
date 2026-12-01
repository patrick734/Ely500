import type { Metadata } from "next";
import { Bullets, DocLayout, type DocSection } from "@/components/doc-layout";
import { ELYSIUM, SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";

export const metadata: Metadata = { title: `Docs · ${SITE.brand.name}` };

function A({ address }: { address?: string }) {
  if (!address) return <span className="num text-[12px] text-dim">at launch</span>;
  return (
    <a href={explorerAddress(address)} target="_blank" rel="noreferrer" className="num break-all text-[12px] text-sea hover:underline">
      {address} ↗
    </a>
  );
}

export default function Docs() {
  const sym = SITE.brand.indexSymbol;
  const t = SITE.brand.ticker;
  const sections: DocSection[] = [
    {
      id: "overview",
      title: `What ${sym} is`,
      body: (
        <>
          <p>
            {sym} is a token on Elysium mainnet (chain {ELYSIUM.id}) backed by a fixed basket of tokenized stocks: the default basket per token is 0.1 wSPYx (S&amp;P 500),
            0.1 wQQQx (Nasdaq-100) and 0.5 wNVDAx (NVIDIA). The contract holds those stocks for every {sym} in existence.
          </p>
          <p>It works like holding the three stocks yourself, in one token you can move, trade or redeem.</p>
        </>
      ),
    },
    {
      id: "mint",
      title: "Minting and redeeming",
      body: (
        <Bullets
          items={[
            <><b className="text-text">With the stocks:</b> deposit the basket and get {sym}; redeem {sym} and get the basket back. Nothing is swapped and no price is involved.</>,
            <><b className="text-text">With HYPE:</b> the zap buys each stock through its HYPE / stock Uniswap v4 pool and mints in the same transaction, or redeems and sells each stock for HYPE. You set the most HYPE you&apos;ll pay or the least you&apos;ll accept; if the pools move past that, the transaction fails instead.</>,
            <>Mints and redemptions are open at all times. There is no pause, no queue and no manager.</>,
            <>A small fee, fixed when the index is deployed (0.1% each way by default, at most 1%), is paid in {sym}.</>,
          ]}
        />
      ),
    },
    {
      id: "weights",
      title: "Fixed units, moving weights",
      body: (
        <p>
          The basket holds fixed units, not fixed percentages: one {sym} always stands for the same number of each stock. As prices move, each stock&apos;s share of the
          value moves with it. Nothing is ever rebalanced, so nothing needs a price feed and nobody can trade the basket against you.
        </p>
      ),
    },
    {
      id: "safety",
      title: "What the contracts guarantee",
      body: (
        <Bullets
          items={[
            <>The stocks backing {sym} can only leave through a redemption. There is no withdraw, upgrade or pause function.</>,
            <>Minting rounds up what it takes and redeeming rounds down what it pays, so the contract always holds at least the units behind every {sym}.</>,
            <>The owner can change who receives the fees, and on the zap, which pool a stock is bought and sold through. Neither touches the backing.</>,
          ]}
        />
      ),
    },
    {
      id: "token",
      title: `$${t}`,
      body: <p>${t} is the project token on Montra Markets. Once it launches, the mint and redeem fees go to a vault that buys ${t} back and burns it.</p>,
    },
    {
      id: "contracts",
      title: "Contracts & addresses",
      body: (
        <div className="space-y-2">
          {[
            [`${sym} index`, SITE.addresses.index],
            ["Zap", SITE.addresses.zap],
            ...Object.entries(SITE.names).map(([addr, name]) => [name, addr]),
            ["Uniswap v4 PoolManager", SITE.addresses.poolManager],
            [`$${t} token`, SITE.addresses.token],
          ].map(([k, v]) => (
            <div key={k} className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 border-b border-line pb-2">
              <span className="text-text">{k}</span>
              <A address={v || undefined} />
            </div>
          ))}
        </div>
      ),
    },
  ];

  return (
    <DocLayout
      label="Docs"
      title={`How ${SITE.brand.name} works`}
      summary={<p>One token backed by S&amp;P 500, Nasdaq-100 and NVIDIA tokens. Mint and redeem it any time, with HYPE or with the stocks themselves.</p>}
      sections={sections}
    />
  );
}
