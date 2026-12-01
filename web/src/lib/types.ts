/** One stock in the basket. Big numbers are decimal strings. */
export type Component = {
  address: string;
  symbol: string;
  name: string;
  decimals: number;
  /** Smallest units of the stock behind one whole index token. */
  units: string;
  /** What the index contract holds. */
  held: string;
  /** HYPE per whole stock token in its zap pool, or null if the pool has no price. */
  priceHype: number | null;
  /** HYPE value of the units behind one index token, at that pool price. */
  valueHype: number | null;
};

export type IndexStats = {
  live: boolean;
  updatedAt: number;
  chain: { ok: boolean; block: number | null };
  index: { address: string | null; zap: string | null; supply: string; mintFeeBps: number; redeemFeeBps: number; feeRecipient: string | null };
  components: Component[];
  /** HYPE value of one index token at pool prices (display only: minting and redeeming never use it). */
  navHype: number | null;
  activity: { mints: number; redeems: number; minted: string; redeemed: string };
};
