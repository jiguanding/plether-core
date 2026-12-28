# Local state for an indexer replay

This test prepares two settled deposit requests against the existing junior TrancheVault fixture. The holder approves a local test operator. The operator can claim 30 USDG three times, reading both request balances after the first two calls.

From this branch with Forge 1.7.1 and Solidity 0.8.39, run these commands in a clean checkout.

```sh
git submodule update --init lib/forge-std lib/openzeppelin-contracts lib/morpho-blue
mkdir -p artifacts/epochweft
FOUNDRY_PROFILE=indexer forge test --match-contract '^IndexingStateTest$' -vv
```

The indexer profile limits test file writes to the ignored `artifacts/epochweft` directory. It saves `fixture.json` and `alloc.json` before the claims. The test then exercises one order and checks the observed balances. Keep these files local. The allocation contains compiled fixture code. No live state, wallet or external RPC is needed.

For the two competing histories, restore the exported allocation on an isolated Anvil chain. Call `replay(true)` to claim the older request first, roll back to the common parent, then call `replay(false)` to claim the newer request first. The two final balances must agree. The first pair of observations must differ.

The operator and its approval are only for this isolated mock setup. This branch changes no production contract.
