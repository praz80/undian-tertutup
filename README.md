# Undian Tertutup — The Sealed Draw

**Zama Season 5 · Confidential Gaming** entry by Anastasia (indie builder, Indonesia).

A 1–10 guessing game where **your pick and the winning number stay encrypted
the whole time**. Zama's brief asked for *"draws that anyone can verify and
nobody can spy on"* — this is exactly that, kept as small as possible so every
encrypted step is easy to audit.

## Why this needs FHE

On a transparent chain, a draw leaks everything: every player's pick is
public before the round closes, and the winning number is public the moment
it exists — so the house, or a fast player, can adjust. A fair draw needs
public, auditable rules **and** hidden picks/draw at the same time. Three
fhEVM operations make that possible here:

1. **Encrypted input** — the pick is encrypted in the player's browser
   (relayer SDK) and arrives on-chain as ciphertext (`externalEuint8` +
   input proof, validated by `FHE.fromExternal`).
2. **Encrypted random** — when a round closes, the contract draws the
   winning number inside the contract (`FHE.randEuint8`, reduced mod 10,
   shifted to 1–10). The draw handle is ACL-allowed to nobody but the
   contract itself; it is never revealed.
3. **Encrypted comparison** — win/lose is `FHE.eq(pick, draw)`, computed
   without decrypting either side. Each result handle is `FHE.allow`-ed
   only to its owner, who opens it with an EIP-712 user-decryption request.

Out-of-range picks are clamped to 0 with encrypted comparison + `FHE.select`
(the contract never branches on a plaintext value), so they can never match
a 1–10 draw. No token, no betting, no server to trust.

## How to play (Sepolia)

1. Open the live demo, connect a Sepolia wallet.
2. Pick 1–10 → **Join round with encrypted pick**.
3. **Close round & draw** (anyone may close a round with ≥1 player).
4. **Open my result** — sign the EIP-712 request; only you see your result.

- Live demo: https://praz80.github.io/undian-tertutup/
- Contract (Sepolia): [0xAdE1d6d35bC3416B328F7b689662BD1F0469Eb42](https://sepolia.etherscan.io/address/0xAdE1d6d35bC3416B328F7b689662BD1F0469Eb42)
- Deploy tx: [0xe68aefef86b70ea54d4a459b655d9a81330d5051354b29dac8a8a1be614c5ca1](https://sepolia.etherscan.io/tx/0xe68aefef86b70ea54d4a459b655d9a81330d5051354b29dac8a8a1be614c5ca1)

## Develop

Built from the official
[zama-ai/fhevm-hardhat-template](https://github.com/zama-ai/fhevm-hardhat-template)
(`@fhevm/solidity` 0.11.1, `@zama-fhe/relayer-sdk` 0.4.1, Hardhat).

```bash
npm install
npx hardhat test            # mock FHEVM: full sealed-draw flow + ACL checks
npx hardhat deploy --network sepolia
```

The mock test proves the whole flow locally: encrypted pick → encrypted
draw → owner-only decryption, out-of-range clamp, double-join rejection, and
that one player **cannot** decrypt another player's result.

## Files

- `contracts/UndianTertutup.sol` — the whole game, one small contract.
- `test/UndianTertutup.ts` — end-to-end mock test.
- `frontend/index.html` — one-page demo (ethers + relayer SDK via CDN).
