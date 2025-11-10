;; Outage Payouts Contract
;; Manages insurance policies and automated claim settlements
;; Executes parametric payouts based on lightning metrics

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-POLICY-NOT-FOUND (err u301))
(define-constant ERR-INSUFFICIENT-FUNDS (err u302))
(define-constant ERR-INVALID-PREMIUM (err u303))
(define-constant ERR-POLICY-EXPIRED (err u304))
(define-constant ERR-CLAIM-EXISTS (err u305))
(define-constant ERR-THRESHOLD-NOT-MET (err u306))
(define-constant ERR-INVALID-POLICY (err u307))
(define-constant ERR-PAYOUT-FAILED (err u308))

;; Data Variables
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-payouts-made uint u0)
(define-data-var contract-balance uint u0)
(define-data-var payout-multiplier uint u200) ;; 2x multiplier (200%)

;; Data Maps

;; Insurance policies
(define-map insurance-policies
  { policy-id: uint }
  {
    policyholder: principal,
    feeder-id: (string-ascii 20),
    coverage-amount: uint,        ;; in micro-STX
    premium-paid: uint,
    start-height: uint,
    end-height: uint,
    flash-threshold: uint,        ;; trigger point
    current-threshold: uint,      ;; trigger point
    active: bool,
    claims-count: uint
  }
)

;; Feeder thresholds
(define-map feeder-thresholds
  { feeder-id: (string-ascii 20) }
  {
    max-flash-rate: uint,
    max-current: uint,
    base-premium-rate: uint,      ;; per 1000 coverage units
    risk-multiplier: uint,         ;; 100 = 1x
    policies-active: uint
  }
)

;; Claims registry
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    event-id: uint,
    claimant: principal,
    claim-amount: uint,
    flash-rate: uint,
    peak-current: uint,
    claim-timestamp: uint,
    processed: bool,
    approved: bool,
    payout-amount: uint
  }
)

;; Policy holder registry
(define-map policy-holders
  { holder: principal }
  {
    total-policies: uint,
    active-policies: uint,
    total-claims: uint,
    total-payouts-received: uint
  }
)

;; Private Functions

;; Calculate premium based on coverage and risk
(define-private (calculate-premium (coverage uint) (risk-multiplier uint))
  (let
    (
      (base-rate u10)  ;; 10 micro-STX per 1000 coverage
      (base-premium (/ (* coverage base-rate) u1000))
    )
    (/ (* base-premium risk-multiplier) u100)
  )
)

;; Calculate payout amount
(define-private (calculate-payout (coverage uint) (severity-ratio uint))
  (let
    (
      (base-payout coverage)
      (severity-adjusted (/ (* base-payout severity-ratio) u100))
    )
    (if (> severity-adjusted base-payout)
        base-payout
        severity-adjusted
    )
  )
)

;; Check if thresholds are exceeded
(define-private (check-threshold-breach (flash-rate uint) (peak-current uint) (flash-threshold uint) (current-threshold uint))
  (or
    (>= flash-rate flash-threshold)
    (>= peak-current current-threshold)
  )
)

;; Public Functions

;; Create a new insurance policy
(define-public (create-policy
    (feeder-id (string-ascii 20))
    (coverage-amount uint)
    (duration uint)
    (flash-threshold uint)
    (current-threshold uint)
  )
  (let
    (
      (policy-id (+ (var-get policy-counter) u1))
      (premium (calculate-premium coverage-amount u150)) ;; 1.5x risk multiplier
      (holder tx-sender)
    )
    (asserts! (> coverage-amount u0) ERR-INVALID-POLICY)
    (asserts! (> duration u0) ERR-INVALID-POLICY)
    (asserts! (> flash-threshold u0) ERR-INVALID-POLICY)
    
    ;; Transfer premium to contract
    (try! (stx-transfer? premium holder (as-contract tx-sender)))
    
    ;; Create policy
    (map-set insurance-policies
      { policy-id: policy-id }
      {
        policyholder: holder,
        feeder-id: feeder-id,
        coverage-amount: coverage-amount,
        premium-paid: premium,
        start-height: stacks-block-height,
        end-height: (+ stacks-block-height duration),
        flash-threshold: flash-threshold,
        current-threshold: current-threshold,
        active: true,
        claims-count: u0
      }
    )
    
    ;; Update policy holder stats
    (update-policyholder-stats holder)
    
    ;; Update contract balance
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    (var-set contract-balance (+ (var-get contract-balance) premium))
    (var-set policy-counter policy-id)
    
    (ok policy-id)
  )
)

;; Submit a claim
(define-public (submit-claim
    (policy-id uint)
    (event-id uint)
    (flash-rate uint)
    (peak-current uint)
  )
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
      (claim-id (+ (var-get claim-counter) u1))
      (threshold-breached (check-threshold-breach
        flash-rate
        peak-current
        (get flash-threshold policy)
        (get current-threshold policy)
      ))
    )
    ;; Validate claim
    (asserts! (is-eq tx-sender (get policyholder policy)) ERR-NOT-AUTHORIZED)
    (asserts! (get active policy) ERR-POLICY-EXPIRED)
    (asserts! (<= stacks-block-height (get end-height policy)) ERR-POLICY-EXPIRED)
    (asserts! threshold-breached ERR-THRESHOLD-NOT-MET)
    
    ;; Create claim
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        event-id: event-id,
        claimant: tx-sender,
        claim-amount: (get coverage-amount policy),
        flash-rate: flash-rate,
        peak-current: peak-current,
        claim-timestamp: stacks-block-height,
        processed: false,
        approved: false,
        payout-amount: u0
      }
    )
    
    (var-set claim-counter claim-id)
    (ok claim-id)
  )
)

;; Process and approve claim (automated)
(define-public (process-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-POLICY-NOT-FOUND))
      (policy (unwrap! (map-get? insurance-policies { policy-id: (get policy-id claim) }) ERR-POLICY-NOT-FOUND))
      (payout-amount (get claim-amount claim))
    )
    ;; Only contract owner can process
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (get processed claim)) ERR-CLAIM-EXISTS)
    (asserts! (>= (var-get contract-balance) payout-amount) ERR-INSUFFICIENT-FUNDS)
    
    ;; Execute payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get claimant claim))))
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        processed: true,
        approved: true,
        payout-amount: payout-amount
      })
    )
    
    ;; Update policy
    (map-set insurance-policies
      { policy-id: (get policy-id claim) }
      (merge policy {
        claims-count: (+ (get claims-count policy) u1)
      })
    )
    
    ;; Update contract stats
    (var-set total-payouts-made (+ (var-get total-payouts-made) payout-amount))
    (var-set contract-balance (- (var-get contract-balance) payout-amount))
    
    (ok payout-amount)
  )
)

;; Set feeder thresholds
(define-public (set-feeder-threshold
    (feeder-id (string-ascii 20))
    (max-flash-rate uint)
    (max-current uint)
    (base-premium-rate uint)
    (risk-multiplier uint)
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (ok (map-set feeder-thresholds
      { feeder-id: feeder-id }
      {
        max-flash-rate: max-flash-rate,
        max-current: max-current,
        base-premium-rate: base-premium-rate,
        risk-multiplier: risk-multiplier,
        policies-active: u0
      }
    ))
  )
)

;; Cancel policy
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get policyholder policy)) ERR-NOT-AUTHORIZED)
    (asserts! (get active policy) ERR-POLICY-EXPIRED)
    
    (ok (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { active: false })
    ))
  )
)

;; Private helper to update policyholder stats
(define-private (update-policyholder-stats (holder principal))
  (let
    (
      (current-stats (default-to
        { total-policies: u0, active-policies: u0, total-claims: u0, total-payouts-received: u0 }
        (map-get? policy-holders { holder: holder })
      ))
    )
    (map-set policy-holders
      { holder: holder }
      {
        total-policies: (+ (get total-policies current-stats) u1),
        active-policies: (+ (get active-policies current-stats) u1),
        total-claims: (get total-claims current-stats),
        total-payouts-received: (get total-payouts-received current-stats)
      }
    )
  )
)

;; Read-only Functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

;; Get feeder threshold
(define-read-only (get-feeder-threshold (feeder-id (string-ascii 20)))
  (map-get? feeder-thresholds { feeder-id: feeder-id })
)

;; Get policyholder stats
(define-read-only (get-policyholder-stats (holder principal))
  (map-get? policy-holders { holder: holder })
)

;; Get total premiums collected
(define-read-only (get-total-premiums)
  (var-get total-premiums-collected)
)

;; Get total payouts made
(define-read-only (get-total-payouts)
  (var-get total-payouts-made)
)

;; Get contract balance
(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

;; Get policy counter
(define-read-only (get-policy-counter)
  (var-get policy-counter)
)

;; Get claim counter
(define-read-only (get-claim-counter)
  (var-get claim-counter)
)

;; title: outage-payouts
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

