This project focuses on simplicity and clear on-chain records:
- One contract, no cross-contract calls or traits
- Escrowed purchase flow using `stx-transfer?`
- Item life‑cycle: list → purchase → ship → deliver → payout
- Buyer quality rating and condition notes appended to a per‑item history
- Refund path that returns escrow to the buyer if seller approves

## Key Concepts

- Listings are immutable identifiers with rich metadata (school, size, condition, description, price, seller).
- Buyers escrow STX to the contract on purchase; the contract holds funds until delivery confirmation.
- Sellers mark shipments; buyers confirm delivery and rate condition (1–5), adding a traceable entry.
- Sellers may approve a refund any time after purchase and before completion, returning escrow to the buyer.
- State transitions prohibit invalid actions (e.g., only seller can ship, only buyer can confirm delivery).

## Data Structures

- `next-item-id` counter for unique listing IDs
- `items` map: item-id → core listing and state
- `condition-history` map: (item-id, index) → quality snapshot
- `item-stats` map: item-id → { entries-count }

## Public Interfaces (high level)

- `list-item` — create a new listing
- `set-price`, `set-condition`, `set-description` — seller updates while listed
- `cancel-listing` — seller cancels before purchase
- `purchase` — buyer escrows STX = price to the contract
- `mark-shipped` — seller marks shipment
- `confirm-delivered` — buyer confirms delivery, rates condition, contract pays seller
- `request-refund` — buyer requests (off-chain), `approve-refund` — seller returns escrow and closes order

## Build and Checks

- Create project (already done): `echo "y" | clarinet new uniform-exchange`
- Create contract scaffold: `clarinet contract new uniform-exchange`
- Syntax/type check: `clarinet check`

## Notes

- No tokens or external calls; only native STX movements with `stx-transfer?`.
- Strings have fixed maximum lengths to satisfy Clarity typing.
- All state transitions are validated; improper calls return descriptive errors.

## Development

- Contract: `contracts/uniform-exchange.clar`
- Config: `Clarinet.toml`, `package.json`
- Docs: `docs/`

## License

MIT
