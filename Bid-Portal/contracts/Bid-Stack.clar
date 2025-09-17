;; Validate image URL (basic check)
(define-private (is-valid-image-url (url (optional (string-ascii 200))))
  (match url
    some-url (and (> (len some-url) u0) (<= (len some-url) u200))
    true ;; None is valid
  )
);; Auction Marketplace Smart Contract
;; A comprehensive auction platform supporting multiple auction types

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-AUCTION-ENDED (err u104))
(define-constant ERR-AUCTION-NOT-ENDED (err u105))
(define-constant ERR-INSUFFICIENT-BID (err u106))
(define-constant ERR-ALREADY-CLAIMED (err u107))
(define-constant ERR-NO-BIDS (err u108))
(define-constant ERR-INVALID-DURATION (err u109))
(define-constant ERR-AUCTION-ACTIVE (err u110))
(define-constant ERR-SELF-BID (err u111))
(define-constant ERR-RESERVE-NOT-MET (err u112))
(define-constant ERR-INVALID-PARAMS (err u113))
(define-constant ERR-INVALID-INPUT (err u114))

;; Platform fee (2.5%)
(define-constant PLATFORM-FEE u250) ;; Basis points (250 = 2.5%)
(define-constant FEE-DENOMINATOR u10000)

;; Minimum auction duration (1 hour in blocks, assuming 10-minute blocks)
(define-constant MIN-AUCTION-DURATION u6)

;; Maximum auction duration (30 days in blocks)
(define-constant MAX-AUCTION-DURATION u4320)

;; Data Variables
(define-data-var auction-counter uint u0)
(define-data-var platform-fee-enabled bool true)

;; Data Maps
(define-map auctions
  { auction-id: uint }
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
    auction-type: (string-ascii 20), ;; "english", "dutch", "sealed-bid"
    category: (string-ascii 50),
    image-url: (optional (string-ascii 200))
  }
)

(define-map bids
  { auction-id: uint, bidder: principal }
  { amount: uint, block-height: uint, timestamp: uint }
)

(define-map bid-history
  { auction-id: uint }
  { bid-count: uint, total-volume: uint }
)

(define-map user-stats
  { user: principal }
  { auctions-created: uint, bids-placed: uint, auctions-won: uint }
)

(define-map refunds
  { auction-id: uint, bidder: principal }
  { amount: uint, claimed: bool }
)

(define-map auction-extensions
  { auction-id: uint }
  { extensions-used: uint, last-extension-block: uint }
)

;; Authorization Map for contract admins
(define-map contract-admins principal bool)

;; Input validation functions

;; Validate string input (check for empty strings and basic sanitization)
(define-private (is-valid-string (input (string-ascii 500)))
  (and
    (> (len input) u0)
    (<= (len input) u500)
  )
)

;; Validate auction type
(define-private (is-valid-auction-type (auction-type (string-ascii 20)))
  (or 
    (is-eq auction-type "english") 
    (is-eq auction-type "dutch") 
    (is-eq auction-type "sealed-bid")
  )
)

;; Validate category
(define-private (is-valid-category (category (string-ascii 50)))
  (and
    (> (len category) u0)
    (<= (len category) u50)
  )
)

;; Validate reserve price
(define-private (validate-reserve-price (reserve (optional uint)) (starting-price uint))
  (match reserve
    some-reserve 
      (if (>= some-reserve starting-price)
        (some some-reserve)
        none)
    none
  )
)

;; Validate auction ID exists and return auction data
(define-private (get-validated-auction (auction-id uint))
  (map-get? auctions { auction-id: auction-id })
)

;; Validate principal is not contract or zero address
(define-private (is-valid-principal (user principal))
  (and
    (not (is-eq user (as-contract tx-sender)))
    (not (is-eq user 'SP000000000000000000002Q6VF78))
  )
)

;; Read-only functions

;; Get auction details
(define-read-only (get-auction (auction-id uint))
  (get-validated-auction auction-id)
)

;; Get current auction counter
(define-read-only (get-auction-counter)
  (var-get auction-counter)
)

;; Get bid information
(define-read-only (get-bid (auction-id uint) (bidder principal))
  (if (is-valid-principal bidder)
    (map-get? bids { auction-id: auction-id, bidder: bidder })
    none
  )
)

;; Get bid history for auction
(define-read-only (get-bid-history (auction-id uint))
  (map-get? bid-history { auction-id: auction-id })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (if (is-valid-principal user)
    (map-get? user-stats { user: user })
    none
  )
)

;; Check if auction has ended
(define-read-only (is-auction-ended (auction-id uint))
  (match (get-validated-auction auction-id)
    auction (>= stacks-block-height (get end-block auction))
    false
  )
)

;; Get time remaining for auction (in blocks)
(define-read-only (get-time-remaining (auction-id uint))
  (match (get-validated-auction auction-id)
    auction 
      (if (>= stacks-block-height (get end-block auction))
        u0
        (- (get end-block auction) stacks-block-height)
      )
    u0
  )
)

;; Check if user is contract admin
(define-read-only (is-admin (user principal))
  (if (is-valid-principal user)
    (default-to false (map-get? contract-admins user))
    false
  )
)

;; Get platform fee status
(define-read-only (get-platform-fee-enabled)
  (var-get platform-fee-enabled)
)

;; Calculate platform fee
(define-read-only (calculate-platform-fee (amount uint))
  (if (var-get platform-fee-enabled)
    (/ (* amount PLATFORM-FEE) FEE-DENOMINATOR)
    u0
  )
)

;; Get refund amount for bidder
(define-read-only (get-refund (auction-id uint) (bidder principal))
  (if (is-valid-principal bidder)
    (map-get? refunds { auction-id: auction-id, bidder: bidder })
    none
  )
)

;; Private helper functions

;; Update user auction creation count
(define-private (update-user-auctions-created (user principal))
  (let (
    (current-stats (default-to 
      { auctions-created: u0, bids-placed: u0, auctions-won: u0 }
      (map-get? user-stats { user: user })
    ))
  )
    (map-set user-stats
      { user: user }
      (merge current-stats { auctions-created: (+ (get auctions-created current-stats) u1) })
    )
  )
)

;; Update user bid count
(define-private (update-user-bids-placed (user principal))
  (let (
    (current-stats (default-to 
      { auctions-created: u0, bids-placed: u0, auctions-won: u0 }
      (map-get? user-stats { user: user })
    ))
  )
    (map-set user-stats
      { user: user }
      (merge current-stats { bids-placed: (+ (get bids-placed current-stats) u1) })
    )
  )
)

;; Update user auctions won count
(define-private (update-user-auctions-won (user principal))
  (let (
    (current-stats (default-to 
      { auctions-created: u0, bids-placed: u0, auctions-won: u0 }
      (map-get? user-stats { user: user })
    ))
  )
    (map-set user-stats
      { user: user }
      (merge current-stats { auctions-won: (+ (get auctions-won current-stats) u1) })
    )
  )
)

;; Public functions

;; Create a new auction
(define-public (create-auction 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (starting-price uint)
  (reserve-price (optional uint))
  (duration uint)
  (auction-type (string-ascii 20))
  (category (string-ascii 50))
  (image-url (optional (string-ascii 200)))
)
  (let (
    (new-auction-id (+ (var-get auction-counter) u1))
    (end-block (+ stacks-block-height duration))
  )
    ;; Validate all inputs
    (asserts! (is-valid-string title) ERR-INVALID-INPUT)
    (asserts! (is-valid-string description) ERR-INVALID-INPUT)
    (asserts! (is-valid-category category) ERR-INVALID-INPUT)
    (asserts! (is-valid-auction-type auction-type) ERR-INVALID-INPUT)
    (asserts! (is-valid-image-url image-url) ERR-INVALID-INPUT)
    (asserts! (> starting-price u0) ERR-INVALID-AMOUNT)
    (asserts! (and (>= duration MIN-AUCTION-DURATION) (<= duration MAX-AUCTION-DURATION)) ERR-INVALID-DURATION)
    
    ;; Validate reserve price and ensure it's valid
    (let (
      (validated-reserve-price (validate-reserve-price reserve-price starting-price))
    )
      ;; Check that reserve price validation passed
      (match reserve-price
        some-reserve (asserts! (is-some validated-reserve-price) ERR-INVALID-PARAMS)
        true
      )
      
      ;; Create auction entry with validated inputs
      (map-set auctions
        { auction-id: new-auction-id }
        {
          seller: tx-sender,
          title: title,
          description: description,
          starting-price: starting-price,
          reserve-price: validated-reserve-price,
          current-bid: starting-price,
          highest-bidder: none,
          end-block: end-block,
          ended: false,
          claimed: false,
          auction-type: auction-type,
          category: category,
          image-url: image-url
        }
      )
    )
    
    ;; Initialize bid history
    (map-set bid-history
      { auction-id: new-auction-id }
      { bid-count: u0, total-volume: u0 }
    )
    
    ;; Update user stats
    (update-user-auctions-created tx-sender)
    
    ;; Update auction counter
    (var-set auction-counter new-auction-id)
    
    (print {
      event: "auction-created",
      auction-id: new-auction-id,
      seller: tx-sender,
      title: title,
      starting-price: starting-price,
      end-block: end-block
    })
    
    (ok new-auction-id)
  )
)

;; Place a bid on an auction
(define-public (place-bid (auction-id uint) (bid-amount uint))
  (begin
    ;; Basic input validation
    (asserts! (> auction-id u0) ERR-INVALID-INPUT)
    (asserts! (> bid-amount u0) ERR-INVALID-AMOUNT)
    
    (let (
      (auction (unwrap! (get-validated-auction auction-id) ERR-NOT-FOUND))
      (current-time stacks-block-height)
    )
      ;; Auction-specific validation
      (asserts! (not (is-eq tx-sender (get seller auction))) ERR-SELF-BID)
      (asserts! (< current-time (get end-block auction)) ERR-AUCTION-ENDED)
      (asserts! (> bid-amount (get current-bid auction)) ERR-INSUFFICIENT-BID)
      (asserts! (not (get ended auction)) ERR-AUCTION-ENDED)
      
      ;; Transfer STX from bidder
      (try! (stx-transfer? bid-amount tx-sender (as-contract tx-sender)))
      
      ;; Refund previous highest bidder if exists
      (match (get highest-bidder auction)
        prev-bidder 
          (begin
            (try! (as-contract (stx-transfer? (get current-bid auction) tx-sender prev-bidder)))
            ;; Store refund record for transparency
            (map-set refunds
              { auction-id: auction-id, bidder: prev-bidder }
              { amount: (get current-bid auction), claimed: true }
            )
          )
        true
      )
      
      ;; Update auction with new highest bid
      (map-set auctions
        { auction-id: auction-id }
        (merge auction {
          current-bid: bid-amount,
          highest-bidder: (some tx-sender)
        })
      )
      
      ;; Record bid
      (map-set bids
        { auction-id: auction-id, bidder: tx-sender }
        { 
          amount: bid-amount, 
          block-height: current-time,
          timestamp: (unwrap-panic (get-stacks-block-info? time current-time))
        }
      )
      
      ;; Update bid history
      (let (
        (history (default-to { bid-count: u0, total-volume: u0 } 
                             (map-get? bid-history { auction-id: auction-id })))
      )
        (map-set bid-history
          { auction-id: auction-id }
          {
            bid-count: (+ (get bid-count history) u1),
            total-volume: (+ (get total-volume history) bid-amount)
          }
        )
      )
      
      ;; Update user stats
      (update-user-bids-placed tx-sender)
      
      ;; Auto-extend auction if bid placed in last 10 blocks
      (let (
        (time-remaining (- (get end-block auction) current-time))
        (extension-info (default-to { extensions-used: u0, last-extension-block: u0 } 
                                    (map-get? auction-extensions { auction-id: auction-id })))
      )
        (if (and (<= time-remaining u10) (< (get extensions-used extension-info) u3))
          (begin
            (map-set auctions
              { auction-id: auction-id }
              (merge (unwrap-panic (map-get? auctions { auction-id: auction-id })) {
                end-block: (+ (get end-block auction) u10)
              })
            )
            (map-set auction-extensions
              { auction-id: auction-id }
              {
                extensions-used: (+ (get extensions-used extension-info) u1),
                last-extension-block: current-time
              }
            )
          )
          true
        )
      )
      
      (print {
        event: "bid-placed",
        auction-id: auction-id,
        bidder: tx-sender,
        amount: bid-amount,
        block-height: current-time
      })
      
      (ok true)
    )
  )
)

;; End an auction (can be called by anyone after end time)
(define-public (end-auction (auction-id uint))
  (begin
    ;; Basic input validation
    (asserts! (> auction-id u0) ERR-INVALID-INPUT)
    
    (let (
      (auction (unwrap! (get-validated-auction auction-id) ERR-NOT-FOUND))
    )
      ;; Auction-specific validation
      (asserts! (>= stacks-block-height (get end-block auction)) ERR-AUCTION-NOT-ENDED)
      (asserts! (not (get ended auction)) ERR-AUCTION-ENDED)
      
      ;; Mark auction as ended
      (map-set auctions
        { auction-id: auction-id }
        (merge auction { ended: true })
      )
      
      (print {
        event: "auction-ended",
        auction-id: auction-id,
        winner: (get highest-bidder auction),
        final-bid: (get current-bid auction)
      })
      
      (ok true)
    )
  )
)

;; Claim auction proceeds (seller) or item (winner)
(define-public (claim-auction (auction-id uint))
  (begin
    ;; Basic input validation
    (asserts! (> auction-id u0) ERR-INVALID-INPUT)
    
    (let (
      (auction (unwrap! (get-validated-auction auction-id) ERR-NOT-FOUND))
      (is-seller (is-eq tx-sender (get seller auction)))
      (is-winner (match (get highest-bidder auction)
                    winner (is-eq tx-sender winner)
                    false))
    )
      ;; Auction-specific validation
      (asserts! (get ended auction) ERR-AUCTION-NOT-ENDED)
      (asserts! (not (get claimed auction)) ERR-ALREADY-CLAIMED)
      (asserts! (or is-seller is-winner) ERR-UNAUTHORIZED)
      
      ;; Check if reserve price was met (if set)
      (match (get reserve-price auction)
        reserve (asserts! (>= (get current-bid auction) reserve) ERR-RESERVE-NOT-MET)
        true
      )
      
      ;; Process claim based on who's claiming
      (if is-seller
        (begin
          ;; Seller claiming proceeds
          (asserts! (is-some (get highest-bidder auction)) ERR-NO-BIDS)
          (let (
            (final-bid (get current-bid auction))
            (platform-fee (if (var-get platform-fee-enabled)
                            (/ (* final-bid PLATFORM-FEE) FEE-DENOMINATOR)
                            u0))
            (seller-proceeds (- final-bid platform-fee))
          )
            ;; Transfer proceeds to seller
            (try! (as-contract (stx-transfer? seller-proceeds tx-sender (get seller auction))))
            
            ;; Transfer platform fee if enabled
            (if (> platform-fee u0)
              (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT-OWNER)))
              true
            )
            
            ;; Update winner stats
            (match (get highest-bidder auction)
              winner (update-user-auctions-won winner)
              true
            )
          )
        )
        ;; Winner claiming (placeholder for NFT transfer logic)
        true
      )
      
      ;; Mark as claimed
      (map-set auctions
        { auction-id: auction-id }
        (merge auction { claimed: true })
      )
      
      (print {
        event: "auction-claimed",
        auction-id: auction-id,
        claimer: tx-sender,
        amount: (get current-bid auction)
      })
      
      (ok true)
    )
  )
)

;; Cancel auction (only seller, before any bids)
(define-public (cancel-auction (auction-id uint))
  (begin
    ;; Basic input validation
    (asserts! (> auction-id u0) ERR-INVALID-INPUT)
    
    (let (
      (auction (unwrap! (get-validated-auction auction-id) ERR-NOT-FOUND))
    )
      ;; Auction-specific validation
      (asserts! (is-eq tx-sender (get seller auction)) ERR-UNAUTHORIZED)
      (asserts! (is-none (get highest-bidder auction)) ERR-AUCTION-ACTIVE)
      (asserts! (not (get ended auction)) ERR-AUCTION-ENDED)
      
      ;; Mark auction as ended and claimed
      (map-set auctions
        { auction-id: auction-id }
        (merge auction { ended: true, claimed: true })
      )
      
      (print {
        event: "auction-cancelled",
        auction-id: auction-id,
        seller: tx-sender
      })
      
      (ok true)
    )
  )
)

;; Emergency functions (admin only)

;; Add contract admin
(define-public (add-admin (new-admin principal))
  (begin
    ;; Validate inputs
    (asserts! (is-valid-principal new-admin) ERR-INVALID-INPUT)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set contract-admins new-admin true)
    (ok true)
  )
)

;; Remove contract admin
(define-public (remove-admin (admin principal))
  (begin
    ;; Validate inputs
    (asserts! (is-valid-principal admin) ERR-INVALID-INPUT)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-delete contract-admins admin)
    (ok true)
  )
)

;; Toggle platform fee
(define-public (toggle-platform-fee)
  (let (
    (caller-is-owner (is-eq tx-sender CONTRACT-OWNER))
    (caller-is-admin (default-to false (map-get? contract-admins tx-sender)))
  )
    (asserts! (or caller-is-owner caller-is-admin) ERR-UNAUTHORIZED)
    (var-set platform-fee-enabled (not (var-get platform-fee-enabled)))
    (ok (var-get platform-fee-enabled))
  )
)

;; Initialize contract with owner as admin
(define-private (init-contract)
  (map-set contract-admins CONTRACT-OWNER true)
)

;; Call initialization
(init-contract)