;; title: LandSecure
;; version: 1.0.0
;; summary: Escrow contract for raw land purchases with oracle/legal confirmations
;; description: An intermediate escrow contract for raw land purchases, utilizing
;; oracle data or legal confirmations before finalizing the tokenized transfer.

;; traits
;;

;; token definitions
(define-non-fungible-token land-parcel uint)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-state (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-transfer-failed (err u106))
(define-constant err-invalid-oracle (err u107))
(define-constant err-escrow-not-funded (err u108))
(define-constant err-already-confirmed (err u109))
(define-constant err-not-expired (err u110))

;; Escrow states
(define-constant STATE-PENDING u0)
(define-constant STATE-FUNDED u1)
(define-constant STATE-ORACLE-CONFIRMED u2)
(define-constant STATE-LEGAL-CONFIRMED u3)
(define-constant STATE-COMPLETED u4)
(define-constant STATE-CANCELLED u5)
(define-constant STATE-DISPUTED u6)

;; data vars
(define-data-var next-parcel-id uint u1)
(define-data-var next-escrow-id uint u1)
(define-data-var platform-fee-rate uint u25) ;; 0.25% = 25 basis points

;; data maps

;; Land parcel information
(define-map land-parcels
  uint
  {
    owner: principal,
    location-hash: (buff 32),     ;; Hash of location data (GPS coords, legal description)
    area-sqm: uint,               ;; Area in square meters
    price-ustx: uint,             ;; Listing price in microSTX
    is-listed: bool,
    metadata-uri: (string-utf8 256)
  }
)

;; Escrow records
(define-map escrows
  uint
  {
    parcel-id: uint,
    seller: principal,
    buyer: principal,
    amount-ustx: uint,
    state: uint,
    oracle-confirmed: bool,
    legal-confirmed: bool,
    created-at: uint,
    expires-at: uint
  }
)

;; Authorized oracles (can confirm land verification)
(define-map authorized-oracles principal bool)

;; Authorized legal verifiers (notaries, attorneys)
(define-map authorized-legal-verifiers principal bool)

;; Escrow funds held
(define-map escrow-balances uint uint)

;; Platform collected fees
(define-data-var collected-fees uint u0)

;; public functions

;; Register a new land parcel (mint NFT)
(define-public (register-land-parcel
    (location-hash (buff 32))
    (area-sqm uint)
    (price-ustx uint)
    (metadata-uri (string-utf8 256)))
  (let
    (
      (parcel-id (var-get next-parcel-id))
    )
    ;; Mint the land NFT to the caller
    (try! (nft-mint? land-parcel parcel-id tx-sender))

    ;; Store parcel data
    (map-set land-parcels parcel-id {
      owner: tx-sender,
      location-hash: location-hash,
      area-sqm: area-sqm,
      price-ustx: price-ustx,
      is-listed: false,
      metadata-uri: metadata-uri
    })

    ;; Increment parcel ID
    (var-set next-parcel-id (+ parcel-id u1))

    (ok parcel-id)
  )
)

;; List a land parcel for sale
(define-public (list-parcel (parcel-id uint) (price-ustx uint))
  (let
    (
      (parcel (unwrap! (map-get? land-parcels parcel-id) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner parcel) tx-sender) err-unauthorized)

    ;; Update listing status and price
    (map-set land-parcels parcel-id (merge parcel {
      price-ustx: price-ustx,
      is-listed: true
    }))

    (ok true)
  )
)

;; Unlist a land parcel
(define-public (unlist-parcel (parcel-id uint))
  (let
    (
      (parcel (unwrap! (map-get? land-parcels parcel-id) err-not-found))
    )
    ;; Verify ownership
    (asserts! (is-eq (get owner parcel) tx-sender) err-unauthorized)

    ;; Update listing status
    (map-set land-parcels parcel-id (merge parcel {
      is-listed: false
    }))

    (ok true)
  )
)

;; Create an escrow for land purchase
(define-public (create-escrow (parcel-id uint) (duration-blocks uint))
  (let
    (
      (parcel (unwrap! (map-get? land-parcels parcel-id) err-not-found))
      (escrow-id (var-get next-escrow-id))
      (expires-at (+ stacks-block-height duration-blocks))
    )
    ;; Verify parcel is listed
    (asserts! (get is-listed parcel) err-invalid-state)

    ;; Buyer cannot be seller
    (asserts! (not (is-eq tx-sender (get owner parcel))) err-unauthorized)

    ;; Create escrow record
    (map-set escrows escrow-id {
      parcel-id: parcel-id,
      seller: (get owner parcel),
      buyer: tx-sender,
      amount-ustx: (get price-ustx parcel),
      state: STATE-PENDING,
      oracle-confirmed: false,
      legal-confirmed: false,
      created-at: stacks-block-height,
      expires-at: expires-at
    })

    ;; Initialize escrow balance
    (map-set escrow-balances escrow-id u0)

    ;; Increment escrow ID
    (var-set next-escrow-id (+ escrow-id u1))

    ;; Unlist the parcel while in escrow
    (map-set land-parcels parcel-id (merge parcel {
      is-listed: false
    }))

    (ok escrow-id)
  )
)

;; Fund an escrow (buyer deposits funds)
(define-public (fund-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (amount (get amount-ustx escrow))
    )
    ;; Verify caller is buyer
    (asserts! (is-eq tx-sender (get buyer escrow)) err-unauthorized)

    ;; Verify escrow is in pending state
    (asserts! (is-eq (get state escrow) STATE-PENDING) err-invalid-state)

    ;; Verify not expired
    (asserts! (< stacks-block-height (get expires-at escrow)) err-invalid-state)

    ;; Transfer funds to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    ;; Update escrow balance
    (map-set escrow-balances escrow-id amount)

    ;; Update escrow state
    (map-set escrows escrow-id (merge escrow {
      state: STATE-FUNDED
    }))

    (ok true)
  )
)

;; Oracle confirms land verification (title search, survey, etc.)
(define-public (oracle-confirm (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
    )
    ;; Verify caller is authorized oracle
    (asserts! (default-to false (map-get? authorized-oracles tx-sender)) err-invalid-oracle)

    ;; Verify escrow is funded
    (asserts! (>= (get state escrow) STATE-FUNDED) err-escrow-not-funded)

    ;; Verify not already confirmed
    (asserts! (not (get oracle-confirmed escrow)) err-already-confirmed)

    ;; Verify not expired
    (asserts! (< stacks-block-height (get expires-at escrow)) err-invalid-state)

    ;; Update escrow with oracle confirmation
    (map-set escrows escrow-id (merge escrow {
      oracle-confirmed: true,
      state: (if (get legal-confirmed escrow)
                 STATE-LEGAL-CONFIRMED
                 STATE-ORACLE-CONFIRMED)
    }))

    (ok true)
  )
)

;; Legal verifier confirms (notary, attorney approval)
(define-public (legal-confirm (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
    )
    ;; Verify caller is authorized legal verifier
    (asserts! (default-to false (map-get? authorized-legal-verifiers tx-sender)) err-unauthorized)

    ;; Verify escrow is funded
    (asserts! (>= (get state escrow) STATE-FUNDED) err-escrow-not-funded)

    ;; Verify not already confirmed
    (asserts! (not (get legal-confirmed escrow)) err-already-confirmed)

    ;; Verify not expired
    (asserts! (< stacks-block-height (get expires-at escrow)) err-invalid-state)

    ;; Update escrow with legal confirmation
    (map-set escrows escrow-id (merge escrow {
      legal-confirmed: true,
      state: (if (get oracle-confirmed escrow)
                 STATE-LEGAL-CONFIRMED
                 STATE-FUNDED)
    }))

    (ok true)
  )
)

;; Complete the escrow (transfer NFT and funds)
(define-public (complete-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (parcel (unwrap! (map-get? land-parcels (get parcel-id escrow)) err-not-found))
      (balance (default-to u0 (map-get? escrow-balances escrow-id)))
      (fee (/ (* balance (var-get platform-fee-rate)) u10000))
      (seller-amount (- balance fee))
    )
    ;; Verify both confirmations received
    (asserts! (get oracle-confirmed escrow) err-invalid-state)
    (asserts! (get legal-confirmed escrow) err-invalid-state)

    ;; Verify not expired
    (asserts! (< stacks-block-height (get expires-at escrow)) err-invalid-state)

    ;; Verify caller is buyer or seller
    (asserts! (or (is-eq tx-sender (get buyer escrow))
                  (is-eq tx-sender (get seller escrow)))
              err-unauthorized)

    ;; Transfer NFT from seller to buyer
    (try! (nft-transfer? land-parcel (get parcel-id escrow) (get seller escrow) (get buyer escrow)))

    ;; Transfer funds to seller (minus fee)
    (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller escrow))))

    ;; Collect platform fee
    (var-set collected-fees (+ (var-get collected-fees) fee))

    ;; Update parcel ownership
    (map-set land-parcels (get parcel-id escrow) (merge parcel {
      owner: (get buyer escrow)
    }))

    ;; Update escrow state
    (map-set escrows escrow-id (merge escrow {
      state: STATE-COMPLETED
    }))

    ;; Clear escrow balance
    (map-set escrow-balances escrow-id u0)

    (ok true)
  )
)

;; Cancel escrow (refund buyer)
(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (parcel (unwrap! (map-get? land-parcels (get parcel-id escrow)) err-not-found))
      (balance (default-to u0 (map-get? escrow-balances escrow-id)))
    )
    ;; Can only cancel if not completed
    (asserts! (< (get state escrow) STATE-COMPLETED) err-invalid-state)

    ;; Verify caller is buyer, seller, or contract owner
    (asserts! (or (is-eq tx-sender (get buyer escrow))
                  (is-eq tx-sender (get seller escrow))
                  (is-eq tx-sender contract-owner))
              err-unauthorized)

    ;; Refund buyer if escrow was funded
    (if (> balance u0)
        (try! (as-contract (stx-transfer? balance tx-sender (get buyer escrow))))
        true)

    ;; Re-list the parcel
    (map-set land-parcels (get parcel-id escrow) (merge parcel {
      is-listed: true
    }))

    ;; Update escrow state
    (map-set escrows escrow-id (merge escrow {
      state: STATE-CANCELLED
    }))

    ;; Clear escrow balance
    (map-set escrow-balances escrow-id u0)

    (ok true)
  )
)

;; Claim expired escrow (refund buyer after expiration)
(define-public (claim-expired-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
      (parcel (unwrap! (map-get? land-parcels (get parcel-id escrow)) err-not-found))
      (balance (default-to u0 (map-get? escrow-balances escrow-id)))
    )
    ;; Verify escrow is expired
    (asserts! (>= stacks-block-height (get expires-at escrow)) err-not-expired)

    ;; Verify escrow is not completed or cancelled
    (asserts! (< (get state escrow) STATE-COMPLETED) err-invalid-state)

    ;; Refund buyer if escrow was funded
    (if (> balance u0)
        (try! (as-contract (stx-transfer? balance tx-sender (get buyer escrow))))
        true)

    ;; Re-list the parcel
    (map-set land-parcels (get parcel-id escrow) (merge parcel {
      is-listed: true
    }))

    ;; Update escrow state
    (map-set escrows escrow-id (merge escrow {
      state: STATE-CANCELLED
    }))

    ;; Clear escrow balance
    (map-set escrow-balances escrow-id u0)

    (ok true)
  )
)

;; Admin functions

;; Add authorized oracle
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-oracles oracle true)
    (ok true)
  )
)

;; Remove authorized oracle
(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete authorized-oracles oracle)
    (ok true)
  )
)

;; Add authorized legal verifier
(define-public (add-legal-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-legal-verifiers verifier true)
    (ok true)
  )
)

;; Remove authorized legal verifier
(define-public (remove-legal-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete authorized-legal-verifiers verifier)
    (ok true)
  )
)

;; Update platform fee rate (in basis points)
(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-state) ;; Max 10%
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

;; Withdraw collected fees
(define-public (withdraw-fees)
  (let
    (
      (fees (var-get collected-fees))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> fees u0) err-insufficient-funds)

    (try! (as-contract (stx-transfer? fees tx-sender contract-owner)))
    (var-set collected-fees u0)

    (ok fees)
  )
)

;; read only functions

;; Get land parcel details
(define-read-only (get-parcel (parcel-id uint))
  (map-get? land-parcels parcel-id)
)

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows escrow-id)
)

;; Get escrow balance
(define-read-only (get-escrow-balance (escrow-id uint))
  (default-to u0 (map-get? escrow-balances escrow-id))
)

;; Check if principal is authorized oracle
(define-read-only (is-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

;; Check if principal is authorized legal verifier
(define-read-only (is-legal-verifier (verifier principal))
  (default-to false (map-get? authorized-legal-verifiers verifier))
)

;; Get current platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; Get collected fees
(define-read-only (get-collected-fees)
  (var-get collected-fees)
)

;; Get next parcel ID
(define-read-only (get-next-parcel-id)
  (var-get next-parcel-id)
)

;; Get next escrow ID
(define-read-only (get-next-escrow-id)
  (var-get next-escrow-id)
)

;; Get parcel owner
(define-read-only (get-parcel-owner (parcel-id uint))
  (nft-get-owner? land-parcel parcel-id)
)

;; private functions
;;
