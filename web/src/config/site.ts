/**
 * Every setting for the Ely500 site lives here. Until the index address is set, the site shows its pre-launch state.
 * Fill in the addresses after deploying and the site reads the index live from Elysium mainnet.
 */

export const SITE = {
  brand: {
    name: "Ely500",
    ticker: "E500",
    /** The index token's own symbol (what you mint and redeem). */
    indexSymbol: "iE500",
    tagline: "One token for a basket of tokenized stocks on Elysium. Mint and redeem it any time, backed one to one.",
  },

  /** On-chain addresses on Elysium mainnet (chain 99901). Empty = not deployed yet. */
  addresses: {
    /** Ely500Index (contracts/script/Deploy.s.sol prints it). */
    index: "0x4C7520F81478FC6f1aF16C39dfcF797e6F9eE594" as `0x${string}` | "",
    /** Ely500Zap: mint and redeem with HYPE. */
    zap: "0xB5e732FeEE81ADAdCA8eD831c039170A41CA106f" as `0x${string}` | "",
    /** Block the contracts were deployed at, so activity reads don't scan the whole chain. */
    deployBlock: 14630566,
    /** Uniswap v4 PoolManager on Elysium. */
    poolManager: "0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1" as `0x${string}`,
    /** The $E500 token, once launched on Montra. */
    token: "" as `0x${string}` | "",
  },

  /** Display names for the basket's stocks (the contract is the source of truth for which ones and how many). */
  names: {
    "0x437c847644ff22cbcf0ea56896aa25504aad93b4": "S&P 500",
    "0x11265018bf2d5a99fb71efae73ad670203c1df44": "NVIDIA",
  } as Record<string, string>,

  /** Slippage the site allows on HYPE mints and redemptions (basis points). */
  slippageBps: 150,

  links: {
    /** The site's own address: share cards and links on X point here. NEXT_PUBLIC_SITE_URL overrides it. */
    site: process.env.NEXT_PUBLIC_SITE_URL || "https://ely500.example",
    montraTrade: "https://montramarkets.xyz",
    x: "",
    telegram: "",
  },
} as const;

/** Elysium mainnet (Kinetiq's Hyperliquid L2). */
export const ELYSIUM = {
  id: 99901,
  name: "Elysium",
  rpc: process.env.NEXT_PUBLIC_ELYSIUM_RPC_URL || "https://rpc.elysium.kinetiq.xyz",
  explorer: "https://elysium.kinetiq.xyz/explorer",
  multicall3: "0xcA11bde05977b3631167028862bE2a173976CA11" as `0x${string}`,
} as const;

/** Live once the index and zap are set. */
export const IS_LIVE = Boolean(SITE.addresses.index && SITE.addresses.zap);
