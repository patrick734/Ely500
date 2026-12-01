# Ely500 ($E500)

One token backed by a fixed basket of tokenized stocks on **Elysium mainnet** (chain 99901): by default, per index
token, **0.1 wSPYx (S&P 500) + 0.5 wNVDAx (NVIDIA)**. Mint it with the stocks or with HYPE,
redeem it for either, at any time. No manager, no rebalancing, no price feed.

| Folder | What's in it |
|---|---|
| `contracts/` | Foundry: `Ely500Index`, `Ely500Zap`, tests against real Uniswap v4 pools, deploy script |
| `web/` | Next.js site: index dashboard, mint & redeem (HYPE or in kind), the basket, docs |

## The contracts

**Ely500Index** (the `iE500` token) holds fixed units of each stock for every token in existence.
- `mint(amount, to)` takes the basket (rounded up) and mints; `redeem(amount, to)` burns and returns it (rounded down),
  so the backing always covers the supply.
- Mint and redeem fees are fixed at deployment (at most 1% each, 0.1% by default) and paid in `iE500` to the fee
  recipient. The owner can only change the fee recipient. There is no withdraw, pause or upgrade.

**Ely500Zap** mints and redeems with HYPE in one transaction: it buys each stock through its native HYPE / stock v4
pool (exact output) and mints, or redeems and sells each stock (exact input). The caller's own limit (the HYPE sent, or
`minHypeOut`) bounds the price; a partial fill reverts. The owner can point a stock at a different pool, since liquidity
moves; routes never touch the backing.

Which stocks could go in: only wSPYx and wNVDAx have HYPE pools with liquidity on Elysium today. wQQQx had one
until recently; it can be added in a new deployment if its pools refill (the others' pools are empty or missing). The deploy script refuses a route whose pool has no liquidity.

## Tests

```bash
cd contracts && npm install && forge test        # 10 tests, including a backing-covers-supply fuzz test
cd ../web && npm install && npm run typecheck && npm run build
```

`contracts/script/local/LocalScenario.s.sol` deploys three stocks with HYPE pools, the index and the zap on a local
anvil chain (`--chain-id 99901`) for trying the site end to end.

## Launch runbook

1. **Deploy** (before $E500 launches):
   ```bash
   cd contracts
   cp deploy.env.example deploy.env          # fill OWNER (multisig) and FEE_RECIPIENT
   set -a; . ./deploy.env; set +a
   forge script script/Deploy.s.sol --rpc-url elysium --broadcast --account deployer
   ```
2. **Fill in `web/src/config/site.ts`**: `addresses.index`, `addresses.zap`, `addresses.deployBlock`, the site URL and links.
3. **Put the site online** (Vercel, root directory `web`).
4. **After $E500 launches on Montra:** point the fee recipient at a buyback-and-burn vault for its pool.
