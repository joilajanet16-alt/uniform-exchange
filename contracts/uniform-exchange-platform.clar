;; Uniform Exchange Platform Smart Contract
;; A decentralized marketplace for trading second-hand school uniforms with token incentives

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-input (err u106))
(define-constant err-listing-inactive (err u107))
(define-constant err-self-purchase (err u108))
(define-constant err-already-rated (err u109))
(define-constant err-not-confirmed (err u110))
(define-constant err-invalid-condition (err u111))
(define-constant err-invalid-rating (err u112))

;; Minimum and maximum values
(define-constant min-deposit u1000000) ;; 1 STX in microSTX
(define-constant min-price u500000) ;; 0.5 STX
(define-constant max-price u100000000) ;; 100 STX
(define-constant base-reward u100000) ;; 0.1 STX base reward
(define-constant max-reputation u1000)
(define-constant verification-bonus u50000) ;; 0.05 STX bonus for verified listings

;; Data Variables
(define-data-var listing-counter uint u0)
(define-data-var transaction-counter uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee
(define-data-var reward-pool uint u10000000000) ;; 10,000 STX initial reward pool
(define-data-var total-fees-collected uint u0)

;; Condition ratings
(define-constant condition-excellent u4)
(define-constant condition-good u3)
(define-constant condition-fair u2)
(define-constant condition-poor u1)

;; Listing status
(define-constant status-active "active")
(define-constant status-reserved "reserved")
(define-constant status-sold "sold")
(define-constant status-cancelled "cancelled")

;; Data Maps

;; Uniform Listings
(define-map listings
  uint
  {
    seller: principal,
    school-name: (string-ascii 100),
    uniform-type: (string-ascii 50),
    size: (string-ascii 20),
    condition: uint,
    price: uint,
    deposit: uint,
    verified: bool,
    status: (string-ascii 20),
    created-at: uint,
    buyer: (optional principal),
    description: (string-ascii 500)
  }
)

;; User Profiles
(define-map user-profiles
  principal
  {
    total-listings: uint,
    total-sold: uint,
    total-purchases: uint,
    total-confirmed: uint,
    reputation-score: uint,
    rewards-earned: uint,
    rewards-claimed: uint,
    joined-at: uint,
    active-listings: uint
  }
)

;; Transaction Records
(define-map transactions
  uint
  {
    listing-id: uint,
    buyer: principal,
    seller: principal,
    price: uint,
    purchased-at: uint,
    confirmed: bool,
    confirmed-at: uint,
    buyer-rating: uint,
    seller-rating: uint,
    buyer-rated: bool,
    seller-rated: bool
  }
)

;; Listing to Transaction mapping
(define-map listing-transactions uint uint)

;; Escrow balances
(define-map escrow-balances
  { listing-id: uint, user: principal }
  uint
)

;; Private Functions

;; Calculate platform fee
(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

;; Calculate reward based on reputation and condition
(define-private (calculate-reward-amount (reputation uint) (condition uint) (verified bool))
  (let
    (
      (reputation-multiplier (/ reputation u100))
      (condition-multiplier condition)
      (base (* base-reward (+ u1 reputation-multiplier)))
      (with-condition (* base condition-multiplier))
      (final-reward (if verified (+ with-condition verification-bonus) with-condition))
    )
    final-reward
  )
)

;; Initialize user profile if not exists
(define-private (ensure-user-profile (user principal))
  (match (map-get? user-profiles user)
    profile true
    (begin
      (map-set user-profiles user {
        total-listings: u0,
        total-sold: u0,
        total-purchases: u0,
        total-confirmed: u0,
        reputation-score: u500,
        rewards-earned: u0,
        rewards-claimed: u0,
        joined-at: stacks-block-height,
        active-listings: u0
      })
      true
    )
  )
)

;; Update user reputation based on rating
(define-private (update-reputation (user principal) (rating uint) (is-positive bool))
  (let
    (
      (profile (unwrap! (map-get? user-profiles user) false))
      (current-rep (get reputation-score profile))
      (adjustment (if is-positive (* rating u10) (* rating u5)))
      (new-rep (if is-positive
                   (if (< (+ current-rep adjustment) max-reputation)
                       (+ current-rep adjustment)
                       max-reputation)
                   (if (> current-rep adjustment)
                       (- current-rep adjustment)
                       u0)))
    )
    (map-set user-profiles user (merge profile { reputation-score: new-rep }))
    true
  )
)

;; Public Functions

;; Create a new uniform listing
(define-public (create-listing 
    (school-name (string-ascii 100))
    (uniform-type (string-ascii 50))
    (size (string-ascii 20))
    (condition uint)
    (price uint)
    (description (string-ascii 500)))
  (let
    (
      (listing-id (+ (var-get listing-counter) u1))
      (deposit min-deposit)
      (seller tx-sender)
    )
    ;; Validate inputs
    (asserts! (and (>= price min-price) (<= price max-price)) err-invalid-input)
    (asserts! (and (>= condition condition-poor) (<= condition condition-excellent)) err-invalid-condition)
    (asserts! (> (len school-name) u0) err-invalid-input)
    (asserts! (> (len uniform-type) u0) err-invalid-input)
    
    ;; Ensure user profile exists
    (ensure-user-profile seller)
    
    ;; Transfer deposit to contract
    (try! (stx-transfer? deposit seller (as-contract tx-sender)))
    
    ;; Create listing
    (map-set listings listing-id {
      seller: seller,
      school-name: school-name,
      uniform-type: uniform-type,
      size: size,
      condition: condition,
      price: price,
      deposit: deposit,
      verified: false,
      status: status-active,
      created-at: stacks-block-height,
      buyer: none,
      description: description
    })
    
    ;; Update user profile
    (let
      (
        (profile (unwrap! (map-get? user-profiles seller) err-not-found))
      )
      (map-set user-profiles seller {
        total-listings: (+ (get total-listings profile) u1),
        total-sold: (get total-sold profile),
        total-purchases: (get total-purchases profile),
        total-confirmed: (get total-confirmed profile),
        reputation-score: (get reputation-score profile),
        rewards-earned: (get rewards-earned profile),
        rewards-claimed: (get rewards-claimed profile),
        joined-at: (get joined-at profile),
        active-listings: (+ (get active-listings profile) u1)
      })
    )
    
    ;; Increment counter
    (var-set listing-counter listing-id)
    (ok listing-id)
  )
)

;; Purchase a uniform listing
(define-public (purchase-uniform (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? listings listing-id) err-not-found))
      (buyer tx-sender)
      (seller (get seller listing))
      (price (get price listing))
      (total-payment (+ price min-deposit))
      (transaction-id (+ (var-get transaction-counter) u1))
    )
    ;; Validate purchase
    (asserts! (is-eq (get status listing) status-active) err-listing-inactive)
    (asserts! (not (is-eq buyer seller)) err-self-purchase)
    
    ;; Ensure buyer profile exists
    (ensure-user-profile buyer)
    
    ;; Transfer payment and deposit to contract escrow
    (try! (stx-transfer? total-payment buyer (as-contract tx-sender)))
    
    ;; Store escrow balances
    (map-set escrow-balances { listing-id: listing-id, user: buyer } price)
    (map-set escrow-balances { listing-id: listing-id, user: seller } (get deposit listing))
    
    ;; Update listing status
    (map-set listings listing-id (merge listing {
      status: status-reserved,
      buyer: (some buyer)
    }))
    
    ;; Create transaction record
    (map-set transactions transaction-id {
      listing-id: listing-id,
      buyer: buyer,
      seller: seller,
      price: price,
      purchased-at: stacks-block-height,
      confirmed: false,
      confirmed-at: u0,
      buyer-rating: u0,
      seller-rating: u0,
      buyer-rated: false,
      seller-rated: false
    })
    
    ;; Map listing to transaction
    (map-set listing-transactions listing-id transaction-id)
    
    ;; Update buyer profile
    (let
      (
        (buyer-profile (unwrap! (map-get? user-profiles buyer) err-not-found))
      )
      (map-set user-profiles buyer (merge buyer-profile {
        total-purchases: (+ (get total-purchases buyer-profile) u1)
      }))
    )
    
    ;; Increment transaction counter
    (var-set transaction-counter transaction-id)
    (ok transaction-id)
  )
)

;; Confirm receipt of uniform
(define-public (confirm-receipt (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? listings listing-id) err-not-found))
      (transaction-id (unwrap! (map-get? listing-transactions listing-id) err-not-found))
      (transaction (unwrap! (map-get? transactions transaction-id) err-not-found))
      (buyer tx-sender)
      (seller (get seller listing))
      (price (get price listing))
      (seller-deposit (get deposit listing))
      (platform-fee (calculate-platform-fee price))
      (seller-payout (- (+ price seller-deposit) platform-fee))
      (buyer-deposit-refund min-deposit)
    )
    ;; Validate confirmation
    (asserts! (is-eq (get status listing) status-reserved) err-invalid-status)
    (asserts! (is-eq (some buyer) (get buyer listing)) err-unauthorized)
    (asserts! (not (get confirmed transaction)) err-already-exists)
    
    ;; Release funds from escrow
    (try! (as-contract (stx-transfer? seller-payout tx-sender seller)))
    (try! (as-contract (stx-transfer? buyer-deposit-refund tx-sender buyer)))
    
    ;; Update platform fees
    (var-set total-fees-collected (+ (var-get total-fees-collected) platform-fee))
    
    ;; Calculate and allocate rewards
    (let
      (
        (seller-profile (unwrap! (map-get? user-profiles seller) err-not-found))
        (buyer-profile (unwrap! (map-get? user-profiles buyer) err-not-found))
        (seller-reward (calculate-reward-amount 
                        (get reputation-score seller-profile) 
                        (get condition listing)
                        (get verified listing)))
        (buyer-reward (/ base-reward u2))
      )
      ;; Update seller profile with rewards
      (map-set user-profiles seller (merge seller-profile {
        total-sold: (+ (get total-sold seller-profile) u1),
        rewards-earned: (+ (get rewards-earned seller-profile) seller-reward),
        active-listings: (- (get active-listings seller-profile) u1)
      }))
      
      ;; Update buyer profile with rewards
      (map-set user-profiles buyer (merge buyer-profile {
        total-confirmed: (+ (get total-confirmed buyer-profile) u1),
        rewards-earned: (+ (get rewards-earned buyer-profile) buyer-reward)
      }))
      
      ;; Deduct from reward pool
      (var-set reward-pool (- (var-get reward-pool) (+ seller-reward buyer-reward)))
    )
    
    ;; Update listing status
    (map-set listings listing-id (merge listing { status: status-sold }))
    
    ;; Update transaction
    (map-set transactions transaction-id (merge transaction {
      confirmed: true,
      confirmed-at: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Cancel a listing
(define-public (cancel-listing (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? listings listing-id) err-not-found))
      (seller tx-sender)
      (deposit (get deposit listing))
    )
    ;; Validate cancellation
    (asserts! (is-eq seller (get seller listing)) err-unauthorized)
    (asserts! (is-eq (get status listing) status-active) err-invalid-status)
    
    ;; Return deposit to seller
    (try! (as-contract (stx-transfer? deposit tx-sender seller)))
    
    ;; Update listing status
    (map-set listings listing-id (merge listing { status: status-cancelled }))
    
    ;; Update seller profile
    (let
      (
        (profile (unwrap! (map-get? user-profiles seller) err-not-found))
      )
      (map-set user-profiles seller (merge profile {
        active-listings: (- (get active-listings profile) u1)
      }))
    )
    
    (ok true)
  )
)

;; Rate a completed transaction
(define-public (rate-transaction (listing-id uint) (rating uint))
  (let
    (
      (transaction-id (unwrap! (map-get? listing-transactions listing-id) err-not-found))
      (transaction (unwrap! (map-get? transactions transaction-id) err-not-found))
      (rater tx-sender)
      (is-buyer (is-eq rater (get buyer transaction)))
      (is-seller (is-eq rater (get seller transaction)))
    )
    ;; Validate rating
    (asserts! (get confirmed transaction) err-not-confirmed)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (asserts! (or is-buyer is-seller) err-unauthorized)
    
    ;; Check if already rated
    (if is-buyer
      (begin
        (asserts! (not (get buyer-rated transaction)) err-already-rated)
        ;; Update transaction with buyer rating
        (map-set transactions transaction-id (merge transaction {
          seller-rating: rating,
          buyer-rated: true
        }))
        ;; Update seller reputation
        (update-reputation (get seller transaction) rating (>= rating u3))
      )
      (begin
        (asserts! (not (get seller-rated transaction)) err-already-rated)
        ;; Update transaction with seller rating
        (map-set transactions transaction-id (merge transaction {
          buyer-rating: rating,
          seller-rated: true
        }))
        ;; Update buyer reputation
        (update-reputation (get buyer transaction) rating (>= rating u3))
      )
    )
    (ok true)
  )
)

;; Claim accumulated rewards
(define-public (claim-rewards)
  (let
    (
      (user tx-sender)
      (profile (unwrap! (map-get? user-profiles user) err-not-found))
      (earned (get rewards-earned profile))
      (claimed (get rewards-claimed profile))
      (claimable (- earned claimed))
    )
    ;; Validate claim
    (asserts! (> claimable u0) err-insufficient-funds)
    
    ;; Transfer rewards from reward pool
    (try! (as-contract (stx-transfer? claimable tx-sender user)))
    
    ;; Update profile
    (map-set user-profiles user (merge profile {
      rewards-claimed: earned
    }))
    
    (ok claimable)
  )
)

;; Admin: Verify a listing
(define-public (verify-listing (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? listings listing-id) err-not-found))
    )
    ;; Only contract owner can verify
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status listing) status-active) err-invalid-status)
    
    ;; Update listing
    (map-set listings listing-id (merge listing { verified: true }))
    (ok true)
  )
)

;; Admin: Update platform fee percentage
(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-input)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

;; Admin: Add funds to reward pool
(define-public (fund-reward-pool (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (ok true)
  )
)

;; Read-only Functions

;; Get listing details
(define-read-only (get-listing (listing-id uint))
  (map-get? listings listing-id)
)

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles user)
)

;; Get transaction details
(define-read-only (get-transaction (transaction-id uint))
  (map-get? transactions transaction-id)
)

;; Get transaction by listing
(define-read-only (get-listing-transaction (listing-id uint))
  (match (map-get? listing-transactions listing-id)
    transaction-id (map-get? transactions transaction-id)
    none
  )
)

;; Calculate potential reward for a listing
(define-read-only (calculate-potential-reward (user principal) (condition uint) (verified bool))
  (match (map-get? user-profiles user)
    profile (ok (calculate-reward-amount (get reputation-score profile) condition verified))
    (ok base-reward)
  )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  (ok {
    total-listings: (var-get listing-counter),
    total-transactions: (var-get transaction-counter),
    platform-fee: (var-get platform-fee-percentage),
    reward-pool: (var-get reward-pool),
    fees-collected: (var-get total-fees-collected)
  })
)

;; Get claimable rewards for user
(define-read-only (get-claimable-rewards (user principal))
  (match (map-get? user-profiles user)
    profile (ok (- (get rewards-earned profile) (get rewards-claimed profile)))
    (ok u0)
  )
)

;; Check if user can purchase listing
(define-read-only (can-purchase (listing-id uint) (user principal))
  (match (map-get? listings listing-id)
    listing (ok (and
                 (is-eq (get status listing) status-active)
                 (not (is-eq user (get seller listing)))))
    (ok false)
  )
)

;; Get user's active listings count
(define-read-only (get-user-active-listings (user principal))
  (match (map-get? user-profiles user)
    profile (ok (get active-listings profile))
    (ok u0)
  )
)

;; title: uniform-exchange-platform
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

