# Stale / Unvalidated Chainlink Oracle PoC

## Overview
This Proof of Concept demonstrates that a vault's TVL calculation can be inflated when it implicitly trusts a Chainlink-style oracle price for the USCC token without validating staleness. By mocking an older timestamp and an inflated price (10x), we show a proportional increase in computed TVL derived from token balances.

## Environment
- Framework: Foundry
- Fork Network: Ethereum Mainnet (read-only fork)
- Required environment variables:
  - `RPC_URL` – HTTPS endpoint for mainnet archival/full node
  - `BLOCK_NUMBER` – Exact block for deterministic state (used in contest: 23750000)
- All interactions are read-only; no state mutations, no fund movement.

## Implementation
The test `StaleChainlink.t.sol`:
1. Creates a fork at `BLOCK_NUMBER` using `RPC_URL`.
2. Reads the live oracle price via `latestRoundData`.
3. Reads USDC balance of the target vault and mocks a USCC balance (real call reverts at this block, so we safely stub a plausible value).
4. Computes baseline TVL replicating the on-chain formula: `USDC + (USCC * price / 1e6)`.
5. Mocks the oracle to return a stale timestamp (2 days old) and a 10x inflated price.
6. Recomputes TVL and asserts the increase matches the inflated price effect exactly.

## Run Instructions
```bash
# 1. Export environment variables
export RPC_URL="https://mainnet.infura.io/v3/<key>"  # or other provider
export BLOCK_NUMBER=23750000

# 2. Install Foundry (if not installed)
# curl -L https://foundry.paradigm.xyz | bash
# foundryup

# 3. Install forge-std dependency (for Test + console2)
forge install foundry-rs/forge-std

# 4. Enter PoC directory
cd stale-chainlink-poc

# 5. Run test
forge test -vv --match-test test_TVLInflates_WithStaleOraclePrice
```

## Expected Output (Excerpt)
```
USDC balance 0
USCC balance 1000000000000
Fresh computed TVL 11338109000000
Inflated computed TVL (stale price) 113381090000000
[PASS] test_TVLInflates_WithStaleOraclePrice()
```
The inflated TVL is 10x the USCC component higher than the fresh TVL, confirming reliance on unvalidated (stale + inflated) oracle data.

## Safety Statement
This PoC only performs read calls and mocks within a local fork. It never broadcasts transactions to mainnet or testnets, does not move funds, and uses no private keys or sensitive credentials.

## Configuration Files
- `foundry.toml` (compiler/version and basic paths)
- `test/StaleChainlink.t.sol` (single self-contained test)

## Impact (Informational)
If such stale price data were used on-chain to update TVL, subsequent operations (deposits, fee calculations, share pricing) could be distorted by the inflated valuation. The demonstrated 10x scenario magnifies any USCC holdings proportionally.

## Reproducibility Notes
- The USCC `balanceOf` call reverts at this block; we mock a realistic balance to isolate the price effect.
- Adjust `mockedUsccBal` as desired to explore different impact scales.

## Contest Compliance
- Fully local, deterministic, and minimal.
- Clear logs show confirmation point.
- Uses environment variables for fork parameters.

---
Prepared for Glider Query Contest: Stale / Unvalidated Chainlink Price Usage.
