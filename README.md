# LandSecure

An intermediate escrow smart contract for raw land purchases on the Stacks blockchain, utilizing oracle data and legal confirmations before finalizing tokenized property transfers.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

LandSecure provides a secure, decentralized escrow mechanism for raw land transactions. The contract tokenizes land parcels as NFTs and manages the complete purchase lifecycle, requiring both oracle verification (title search, surveys) and legal confirmation (notary/attorney approval) before releasing funds and transferring ownership.

### Problem Statement

Traditional land purchases involve multiple intermediaries, lengthy verification processes, and significant trust requirements. LandSecure addresses these challenges by:

- Tokenizing land parcels as non-fungible tokens (NFTs)
- Holding buyer funds in escrow until all conditions are met
- Requiring dual verification from oracles and legal authorities
- Automating fund release and ownership transfer upon successful verification

## Features

### Core Functionality

- **Land Parcel Tokenization**: Register land parcels as NFTs with location data, area, and metadata
- **Escrow Management**: Create, fund, and manage escrow transactions with expiration controls
- **Dual Verification System**: Requires both oracle and legal verifier confirmations
- **Automated Settlement**: Automatic fund transfer and NFT ownership change upon completion

### Security Features

- **State Machine**: Seven distinct escrow states (Pending, Funded, Oracle-Confirmed, Legal-Confirmed, Completed, Cancelled, Disputed)
- **Expiration Protection**: Time-locked escrows with automatic refund capability
- **Role-Based Access**: Separate authorization for oracles and legal verifiers
- **Owner Controls**: Admin functions for platform management

### Platform Features

- **Configurable Fees**: Platform fee rate in basis points (default 0.25%)
- **Fee Collection**: Automated fee deduction and withdrawal system
- **Listing Management**: List and unlist parcels for sale

## Technical Specifications

| Specification | Details |
|---------------|---------|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Token Standard | Non-Fungible Token (SIP-009 compatible) |
| Epoch | Latest |
| Default Platform Fee | 25 basis points (0.25%) |
| Maximum Fee | 1000 basis points (10%) |

### Escrow States

| State | Value | Description |
|-------|-------|-------------|
| PENDING | 0 | Escrow created, awaiting funding |
| FUNDED | 1 | Buyer has deposited funds |
| ORACLE-CONFIRMED | 2 | Oracle has verified the land |
| LEGAL-CONFIRMED | 3 | Both oracle and legal verification complete |
| COMPLETED | 4 | Transaction finalized |
| CANCELLED | 5 | Escrow cancelled, funds refunded |
| DISPUTED | 6 | Transaction under dispute |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Only contract owner can perform this action |
| u101 | err-not-found | Resource not found |
| u102 | err-unauthorized | Caller not authorized |
| u103 | err-already-exists | Resource already exists |
| u104 | err-invalid-state | Invalid state for operation |
| u105 | err-insufficient-funds | Insufficient funds |
| u106 | err-transfer-failed | Token or STX transfer failed |
| u107 | err-invalid-oracle | Caller is not an authorized oracle |
| u108 | err-escrow-not-funded | Escrow has not been funded |
| u109 | err-already-confirmed | Confirmation already provided |
| u110 | err-not-expired | Escrow has not expired yet |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0+)
- [Node.js](https://nodejs.org/) (v16+)
- [Stacks Wallet](https://www.hiro.so/wallet)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/LandSecure.git
cd LandSecure
```

2. Install dependencies:
```bash
cd LandSecure_contract
npm install
```

3. Run tests:
```bash
clarinet test
```

4. Start local development console:
```bash
clarinet console
```

## Usage

### Registering a Land Parcel

Sellers register their land parcels by providing location data, area, and metadata:

```clarity
(contract-call? .LandSecure register-land-parcel
  0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef  ;; location-hash
  u10000                                                                ;; area-sqm (10,000 sq meters)
  u100000000                                                            ;; price-ustx (100 STX)
  u"ipfs://QmXYZ..."                                                    ;; metadata-uri
)
```

### Listing a Parcel for Sale

```clarity
(contract-call? .LandSecure list-parcel u1 u150000000)  ;; parcel-id, price in microSTX
```

### Creating an Escrow (Buyer)

```clarity
(contract-call? .LandSecure create-escrow
  u1      ;; parcel-id
  u4320   ;; duration-blocks (~30 days at ~10 min/block)
)
```

### Funding the Escrow (Buyer)

```clarity
(contract-call? .LandSecure fund-escrow u1)  ;; escrow-id
```

### Oracle Confirmation

Authorized oracles confirm land verification:

```clarity
(contract-call? .LandSecure oracle-confirm u1)  ;; escrow-id
```

### Legal Confirmation

Authorized legal verifiers (notaries/attorneys) confirm:

```clarity
(contract-call? .LandSecure legal-confirm u1)  ;; escrow-id
```

### Completing the Escrow

Once both confirmations are received, either party can complete:

```clarity
(contract-call? .LandSecure complete-escrow u1)  ;; escrow-id
```

### Cancelling an Escrow

```clarity
(contract-call? .LandSecure cancel-escrow u1)  ;; escrow-id
```

### Claiming Expired Escrow

```clarity
(contract-call? .LandSecure claim-expired-escrow u1)  ;; escrow-id
```

## Contract Functions

### Public Functions

#### Land Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-land-parcel` | location-hash, area-sqm, price-ustx, metadata-uri | Register a new land parcel as NFT |
| `list-parcel` | parcel-id, price-ustx | List a parcel for sale |
| `unlist-parcel` | parcel-id | Remove parcel from listings |

#### Escrow Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-escrow` | parcel-id, duration-blocks | Create a new escrow for a listed parcel |
| `fund-escrow` | escrow-id | Deposit funds into escrow |
| `oracle-confirm` | escrow-id | Oracle confirms land verification |
| `legal-confirm` | escrow-id | Legal verifier confirms transaction |
| `complete-escrow` | escrow-id | Finalize transaction, transfer NFT and funds |
| `cancel-escrow` | escrow-id | Cancel escrow and refund buyer |
| `claim-expired-escrow` | escrow-id | Claim refund for expired escrow |

#### Admin Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `add-oracle` | oracle | Authorize a new oracle address |
| `remove-oracle` | oracle | Remove oracle authorization |
| `add-legal-verifier` | verifier | Authorize a new legal verifier |
| `remove-legal-verifier` | verifier | Remove legal verifier authorization |
| `set-platform-fee-rate` | new-rate | Set platform fee (max 1000 basis points) |
| `withdraw-fees` | - | Withdraw collected platform fees |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-parcel` | parcel-id | Land parcel details |
| `get-escrow` | escrow-id | Escrow details |
| `get-escrow-balance` | escrow-id | Current escrow balance |
| `is-oracle` | oracle | Boolean if authorized oracle |
| `is-legal-verifier` | verifier | Boolean if authorized verifier |
| `get-platform-fee-rate` | - | Current fee rate in basis points |
| `get-collected-fees` | - | Total collected platform fees |
| `get-next-parcel-id` | - | Next available parcel ID |
| `get-next-escrow-id` | - | Next available escrow ID |
| `get-parcel-owner` | parcel-id | NFT owner principal |

## Deployment

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy to testnet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Ensure sufficient STX for deployment fees

3. Deploy to mainnet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

After deployment, the contract owner should:

1. Add authorized oracles:
```clarity
(contract-call? .LandSecure add-oracle 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

2. Add authorized legal verifiers:
```clarity
(contract-call? .LandSecure add-legal-verifier 'SP3GWX3NE58KXHESRYE4DYQ1S31PQJTCRXB3PE9SB)
```

3. Configure platform fee rate (optional):
```clarity
(contract-call? .LandSecure set-platform-fee-rate u50)  ;; 0.5%
```

## Security Notes

### Access Control

- **Contract Owner**: Has exclusive access to admin functions (oracle/verifier management, fee configuration, fee withdrawal)
- **Oracles**: Can only call `oracle-confirm` for funded escrows
- **Legal Verifiers**: Can only call `legal-confirm` for funded escrows
- **Buyers/Sellers**: Can only interact with their own escrows

### Escrow Safety

- Funds are held in the contract until both oracle and legal confirmations are received
- Expired escrows automatically allow buyer refunds
- Cancellation refunds the full escrow amount to the buyer
- Platform fees are only deducted upon successful completion

### Best Practices

1. **Verify Oracle and Legal Verifier Addresses**: Ensure all authorized addresses are from trusted entities
2. **Set Appropriate Escrow Durations**: Allow sufficient time for verification processes
3. **Monitor Escrow Expirations**: Track pending escrows to avoid unnecessary cancellations
4. **Secure Private Keys**: Protect deployer and admin wallet private keys
5. **Test on Testnet First**: Always deploy and test on testnet before mainnet

### Known Limitations

- The contract does not include a dispute resolution mechanism beyond cancellation
- Location data is stored as a hash; off-chain storage required for full details
- No built-in price oracle for land valuation
- Single contract owner model (consider multisig for production)

### Audit Recommendations

Before mainnet deployment:
- Conduct a professional security audit
- Perform extensive testnet testing
- Verify all state transitions
- Test edge cases (expiration, concurrent operations)
- Validate fee calculations

## Project Structure

```
LandSecure/
├── README.md
├── LandSecure_contract/
│   ├── Clarinet.toml
│   ├── contracts/
│   │   └── LandSecure.clar
│   ├── settings/
│   │   ├── Devnet.toml
│   │   ├── Testnet.toml
│   │   └── Mainnet.toml
│   └── tests/
│       └── LandSecure.test.ts
└── .gitignore
```

## License

This project is licensed under the MIT License - see the LICENSE file for details.

---

**Version**: 1.0.0
**Blockchain**: Stacks
**Language**: Clarity 3
