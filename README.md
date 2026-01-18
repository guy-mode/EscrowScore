# EscrowScore

A Clarity smart contract for the Stacks blockchain that provides a comprehensive escrow agent reputation system. The contract measures transaction completion rates, dispute resolution fairness, and fund handling security with time-locked scoring mechanisms.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

EscrowScore enables trustless reputation tracking for escrow agents on the Stacks blockchain. The system calculates composite reputation scores based on three key metrics:

1. **Transaction Completion Rate** - Percentage of successfully completed escrow transactions
2. **Dispute Resolution Fairness** - Rating of how fairly disputes are resolved, validated by participant feedback
3. **Fund Handling Security** - Track record of security incidents relative to total funds managed

The contract implements time-locked scoring to prevent score manipulation and provides historical score tracking for transparency.

## Features

- **Agent Registration**: Self-service registration for escrow agents with automatic score initialization
- **Escrow Management**: Complete lifecycle management for escrow transactions (create, complete, cancel)
- **Dispute Handling**: Built-in dispute filing and resolution system with three outcome types
- **Reputation Scoring**: Weighted composite scoring algorithm (40% completion, 35% fairness, 25% security)
- **Time-Locked Scores**: 24-hour score lock period (~144 blocks) to prevent gaming
- **Score History**: On-chain historical record of score changes with reasons
- **Participant Feedback**: Post-transaction feedback system affecting agent reputation
- **Admin Controls**: Contract owner capabilities for security incident reporting and agent management

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Maximum Score | 1000 |
| Initial Score | 500 |
| Score Lock Period | 144 blocks (~24 hours) |

### Score Calculation Weights

| Metric | Weight |
|--------|--------|
| Completion Rate | 40% |
| Fairness Rate | 35% |
| Security Score | 25% |

### Escrow Statuses

| Status | Code | Description |
|--------|------|-------------|
| Active | 1 | Escrow is in progress |
| Completed | 2 | Successfully completed |
| Disputed | 3 | Dispute has been filed |
| Resolved | 4 | Dispute has been resolved |
| Cancelled | 5 | Escrow was cancelled |

### Dispute Resolution Outcomes

| Outcome | Code |
|---------|------|
| Buyer Favored | 1 |
| Seller Favored | 2 |
| Split | 3 |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks permission |
| u101 | ERR-AGENT-NOT-FOUND | Agent does not exist |
| u102 | ERR-AGENT-ALREADY-EXISTS | Agent already registered |
| u103 | ERR-INVALID-SCORE | Invalid score/resolution value |
| u104 | ERR-ESCROW-NOT-FOUND | Escrow does not exist |
| u105 | ERR-ESCROW-ALREADY-EXISTS | Escrow ID collision |
| u106 | ERR-ESCROW-NOT-ACTIVE | Escrow not in active state |
| u107 | ERR-SCORE-LOCKED | Score modification locked |
| u108 | ERR-INVALID-AMOUNT | Invalid escrow amount |
| u109 | ERR-INVALID-PARTICIPANT | Invalid buyer/seller configuration |
| u110 | ERR-DISPUTE-EXISTS | Dispute already filed |
| u111 | ERR-NO-DISPUTE | No dispute to resolve |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Node.js](https://nodejs.org/) (v16 or higher) - For running tests
- [Git](https://git-scm.com/) - Version control

### Setup

1. Clone the repository:

```bash
git clone https://github.com/your-username/EscrowScore.git
cd EscrowScore
```

2. Navigate to the contract directory:

```bash
cd EscrowScore_contract
```

3. Install dependencies:

```bash
npm install
```

4. Verify the installation:

```bash
clarinet check
```

### Running Tests

Execute the test suite using Vitest:

```bash
npm test
```

Or run tests with Clarinet console:

```bash
clarinet console
```

## Usage Examples

### Register as an Escrow Agent

```clarity
;; Any principal can register as an escrow agent
(contract-call? .EscrowScore register-agent)
;; Returns: (ok true)
;; Agent is initialized with score of 500
```

### Create an Escrow Transaction

```clarity
;; Agent creates an escrow between buyer and seller
(contract-call? .EscrowScore create-escrow
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; buyer
    'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE  ;; seller
    u1000000)                                     ;; amount in microSTX
;; Returns: (ok u1) - the escrow ID
```

### Complete an Escrow

```clarity
;; Agent marks escrow as successfully completed
(contract-call? .EscrowScore complete-escrow u1)
;; Returns: (ok true)
;; Agent's reputation score is recalculated
```

### File a Dispute

```clarity
;; Buyer or seller can file a dispute on an active escrow
(contract-call? .EscrowScore file-dispute u1)
;; Returns: (ok true)
;; Escrow status changes to DISPUTED
```

### Resolve a Dispute

```clarity
;; Agent resolves the dispute with one of three outcomes
(contract-call? .EscrowScore resolve-dispute u1 u3) ;; u3 = SPLIT
;; Returns: (ok true)
```

### Submit Feedback

```clarity
;; Buyer or seller submits feedback after transaction completion
(contract-call? .EscrowScore submit-feedback
    u1      ;; escrow-id
    u5      ;; rating (1-5)
    true)   ;; was-fair
;; Returns: (ok true)
;; If marked fair and was disputed, improves agent's fairness score
```

### Query Agent Reputation

```clarity
;; Get current reputation score
(contract-call? .EscrowScore get-reputation-score 'SP1AGENT...)
;; Returns: (ok u750)

;; Get comprehensive agent statistics
(contract-call? .EscrowScore get-agent-stats 'SP1AGENT...)
;; Returns: (ok {
;;     completion-rate: u85,
;;     fairness-rate: u90,
;;     security-score: u100,
;;     total-transactions: u20,
;;     disputed-transactions: u2,
;;     reputation-score: u750
;; })

;; Get time-locked score (from ~24 hours ago)
(contract-call? .EscrowScore get-locked-score 'SP1AGENT...)
;; Returns: (ok u745)
```

## Contract Functions

### Public Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-agent` | none | Register the caller as a new escrow agent |
| `create-escrow` | buyer, seller, amount | Create a new escrow transaction |
| `complete-escrow` | escrow-id | Mark escrow as successfully completed |
| `file-dispute` | escrow-id | File a dispute on an active escrow |
| `resolve-dispute` | escrow-id, resolution | Resolve a disputed escrow |
| `submit-feedback` | escrow-id, rating, was-fair | Submit feedback on completed transaction |
| `report-security-incident` | agent-principal | Report security incident (owner only) |
| `deactivate-agent` | agent-principal | Deactivate an agent (self or owner) |
| `reactivate-agent` | agent-principal | Reactivate an agent (owner only) |

### Read-Only Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `get-agent` | agent-principal | Get full agent profile |
| `get-reputation-score` | agent-principal | Get current reputation score |
| `get-locked-score` | agent-principal | Get time-locked historical score |
| `get-escrow` | escrow-id | Get escrow transaction details |
| `get-feedback` | escrow-id, from | Get feedback from specific participant |
| `get-agent-stats` | agent-principal | Get computed agent statistics |
| `is-score-locked` | agent-principal | Check if score is in lock period |
| `get-score-at-block` | agent-principal, target-block | Get historical score at block |
| `get-escrow-nonce` | none | Get current escrow ID counter |
| `is-agent-active` | agent-principal | Check if agent is active |

## Deployment Guide

### Local Development

1. Start Clarinet console:

```bash
cd EscrowScore_contract
clarinet console
```

2. Deploy and test interactively:

```clarity
::advance_chain_tip 10
(contract-call? .EscrowScore register-agent)
```

### Testnet Deployment

1. Configure your deployment settings in `settings/Devnet.toml` or create a testnet configuration.

2. Deploy using Clarinet:

```bash
clarinet deploy --testnet
```

3. Alternatively, deploy via Stacks CLI:

```bash
stx deploy_contract EscrowScore.clar EscrowScore 500 0 <private-key> -t
```

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Audit the contract code

3. Deploy using Clarinet with mainnet configuration:

```bash
clarinet deploy --mainnet
```

4. Verify the deployment on the Stacks Explorer

## Security Notes

### Access Control

- **Contract Owner**: Set at deployment time as `tx-sender`. Has exclusive rights to:
  - Report security incidents against agents
  - Reactivate deactivated agents

- **Escrow Agents**: Registered principals who can:
  - Create escrow transactions
  - Complete their own escrows
  - Resolve disputes on their escrows

- **Participants (Buyers/Sellers)**: Can only:
  - File disputes on their escrows
  - Submit feedback on completed transactions

### Score Manipulation Prevention

- **Time-Locked Scoring**: Scores are locked for 144 blocks (~24 hours) to prevent rapid manipulation
- **Historical Tracking**: All score changes are recorded with block height and reason
- **Weighted Algorithm**: Multiple factors prevent gaming any single metric

### Validation Checks

- Escrow amounts must be greater than zero
- Buyer, seller, and agent must be distinct principals
- State transitions are strictly enforced (e.g., can only complete active escrows)
- Ratings must be within valid range (1-5)

### Best Practices

1. **Before Integration**: Verify the contract address matches official deployment
2. **For Agents**: Maintain high completion rates and fair dispute resolutions
3. **For Users**: Check agent reputation scores before engaging in escrow
4. **For Developers**: Use `get-locked-score` for decisions requiring manipulation-resistant scores

### Known Limitations

- Score history queries require exact block height; no range queries available
- Security incidents can only be reported by contract owner
- No mechanism for transferring agent status between principals

## License

This project is open source. Please refer to the LICENSE file for details.

---

Built with Clarity for the Stacks blockchain.
