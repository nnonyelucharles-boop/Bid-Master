# Auction Marketplace Smart Contract

A comprehensive auction platform smart contract built for the Stacks blockchain, supporting multiple auction types and providing a complete marketplace experience.

## Overview

This smart contract implements a decentralized auction marketplace that allows users to create, bid on, and manage auctions. The platform supports English auctions, Dutch auctions, and sealed-bid auctions with built-in security features, automatic bid refunds, and platform fee collection.

## Features

### Core Functionality
- **Multiple Auction Types**: English, Dutch, and sealed-bid auctions
- **Automatic Bid Management**: Automatic refunds for outbid participants
- **Reserve Price Support**: Optional minimum sale price protection
- **Auction Extensions**: Automatic time extensions for late bids
- **Platform Fees**: Configurable platform fee collection (default 2.5%)
- **User Statistics**: Track user activity and auction history

### Security Features
- **Input Validation**: Comprehensive validation for all user inputs
- **Access Controls**: Owner and admin-based permissions
- **Anti-Self-Bidding**: Prevents sellers from bidding on their own auctions
- **Reserve Price Protection**: Ensures minimum sale price requirements are met

## Contract Constants

### Error Codes
- `ERR-OWNER-ONLY (100)`: Operation restricted to contract owner
- `ERR-NOT-FOUND (101)`: Auction not found
- `ERR-UNAUTHORIZED (102)`: Unauthorized access
- `ERR-INVALID-AMOUNT (103)`: Invalid bid amount
- `ERR-AUCTION-ENDED (104)`: Auction has already ended
- `ERR-AUCTION-NOT-ENDED (105)`: Auction has not ended yet
- `ERR-INSUFFICIENT-BID (106)`: Bid amount too low
- `ERR-ALREADY-CLAIMED (107)`: Auction already claimed
- `ERR-NO-BIDS (108)`: No bids placed on auction
- `ERR-INVALID-DURATION (109)`: Invalid auction duration
- `ERR-AUCTION-ACTIVE (110)`: Auction is currently active
- `ERR-SELF-BID (111)`: Seller cannot bid on own auction
- `ERR-RESERVE-NOT-MET (112)`: Reserve price not met
- `ERR-INVALID-PARAMS (113)`: Invalid parameters provided
- `ERR-INVALID-INPUT (114)`: Invalid input data

### Platform Settings
- **Platform Fee**: 2.5% (250 basis points)
- **Minimum Duration**: 6 blocks (approximately 1 hour)
- **Maximum Duration**: 4320 blocks (approximately 30 days)
- **Maximum Extensions**: 3 per auction
- **Extension Trigger**: 10 blocks remaining
- **Extension Length**: 10 blocks

## Data Structures

### Auction Structure
```clarity
{
  seller: principal,
  title: (string-ascii 100),
  description: (string-ascii 500),
  starting-price: uint,
  reserve-price: (optional uint),
  current-bid: uint,
  highest-bidder: (optional principal),
  end-block: uint,
  ended: bool,
  claimed: bool,
  auction-type: (string-ascii 20),
  category: (string-ascii 50),
  image-url: (optional (string-ascii 200))
}
```

### Bid Structure
```clarity
{
  amount: uint,
  block-height: uint,
  timestamp: uint
}
```

### User Statistics
```clarity
{
  auctions-created: uint,
  bids-placed: uint,
  auctions-won: uint
}
```

## Public Functions

### Creating Auctions

#### `create-auction`
Creates a new auction with specified parameters.

**Parameters:**
- `title`: Auction title (max 100 characters)
- `description`: Auction description (max 500 characters)
- `starting-price`: Initial bid amount in microSTX
- `reserve-price`: Optional minimum sale price
- `duration`: Auction duration in blocks
- `auction-type`: Type of auction ("english", "dutch", "sealed-bid")
- `category`: Auction category (max 50 characters)
- `image-url`: Optional image URL (max 200 characters)

**Returns:** `(ok auction-id)` on success

### Bidding Functions

#### `place-bid`
Places a bid on an active auction.

**Parameters:**
- `auction-id`: ID of the auction
- `bid-amount`: Bid amount in microSTX

**Returns:** `(ok true)` on success

**Requirements:**
- Bid must be higher than current bid
- Auction must be active
- Bidder cannot be the seller
- Sufficient STX balance required

### Auction Management

#### `end-auction`
Ends an auction after the duration expires.

**Parameters:**
- `auction-id`: ID of the auction to end

**Returns:** `(ok true)` on success

#### `claim-auction`
Allows sellers to claim proceeds or winners to claim items.

**Parameters:**
- `auction-id`: ID of the auction to claim

**Returns:** `(ok true)` on success

#### `cancel-auction`
Cancels an auction (only before any bids are placed).

**Parameters:**
- `auction-id`: ID of the auction to cancel

**Returns:** `(ok true)` on success

### Administrative Functions

#### `add-admin`
Adds a new contract administrator (owner only).

**Parameters:**
- `new-admin`: Principal to grant admin privileges

#### `remove-admin`
Removes an administrator (owner only).

**Parameters:**
- `admin`: Principal to revoke admin privileges

#### `toggle-platform-fee`
Enables or disables platform fee collection (owner/admin only).

**Returns:** `(ok current-fee-status)`

## Read-Only Functions

### Auction Information
- `get-auction(auction-id)`: Get auction details
- `get-auction-counter()`: Get total number of auctions created
- `is-auction-ended(auction-id)`: Check if auction has ended
- `get-time-remaining(auction-id)`: Get blocks remaining in auction

### Bid Information
- `get-bid(auction-id, bidder)`: Get specific bid details
- `get-bid-history(auction-id)`: Get auction bid statistics
- `get-refund(auction-id, bidder)`: Get refund information

### User Information
- `get-user-stats(user)`: Get user activity statistics
- `is-admin(user)`: Check if user is an admin

### Platform Information
- `get-platform-fee-enabled()`: Check if platform fees are enabled
- `calculate-platform-fee(amount)`: Calculate fee for given amount

## Usage Examples

### Creating an Auction
```clarity
(contract-call? .auction-marketplace create-auction
  "Vintage Watch"
  "A beautiful vintage Rolex from 1960"
  u1000000 ;; 1 STX starting price
  (some u5000000) ;; 5 STX reserve price
  u144 ;; 24 hours duration
  "english"
  "collectibles"
  (some "https://example.com/image.jpg")
)
```

### Placing a Bid
```clarity
(contract-call? .auction-marketplace place-bid
  u1 ;; auction ID
  u2000000 ;; 2 STX bid
)
```

### Ending an Auction
```clarity
(contract-call? .auction-marketplace end-auction u1)
```

### Claiming Auction
```clarity
(contract-call? .auction-marketplace claim-auction u1)
```

## Security Considerations

### Input Validation
- All string inputs are validated for length and content
- Numeric inputs are checked for valid ranges
- Principal addresses are validated to prevent contract interactions

### Financial Security
- Automatic refunds prevent fund loss
- Reserve price protection for sellers
- Platform fee calculated using safe arithmetic
- Bid validation prevents insufficient or invalid bids

### Access Control
- Owner-only functions for critical operations
- Admin system for delegated management
- Seller verification for auction management
- Winner verification for claims