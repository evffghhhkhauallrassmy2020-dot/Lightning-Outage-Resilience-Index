;; Lightning Oracle Contract
;; Ingests and stores lightning event data from GLM and ground networks
;; Tracks flash rate, peak current, and geographic data

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-FLASH-RATE (err u101))
(define-constant ERR-INVALID-CURRENT (err u102))
(define-constant ERR-EVENT-NOT-FOUND (err u103))
(define-constant ERR-INVALID-COORDINATES (err u104))
(define-constant ERR-ALREADY-EXISTS (err u105))

;; Data Variables
(define-data-var event-counter uint u0)
(define-data-var total-events-recorded uint u0)
(define-data-var oracle-active bool true)
(define-data-var last-update-height uint u0)

;; Data Maps
(define-map lightning-events
  { event-id: uint }
  {
    flash-rate: uint,         ;; strikes per minute
    peak-current: uint,        ;; in kiloamperes (multiplied by 100 for precision)
    latitude: int,             ;; multiplied by 1000000 for precision
    longitude: int,            ;; multiplied by 1000000 for precision
    timestamp: uint,
    block-height: uint,
    severity-score: uint,      ;; calculated severity (0-1000)
    verified: bool
  }
)

(define-map regional-stats
  { region-code: (string-ascii 10) }
  {
    total-events: uint,
    max-flash-rate: uint,
    max-peak-current: uint,
    last-event-timestamp: uint
  }
)

(define-map authorized-reporters
  { reporter: principal }
  { active: bool, reports-submitted: uint }
)

;; Private Functions
(define-private (calculate-severity (flash-rate uint) (peak-current uint))
  (let
    (
      (flash-component (/ (* flash-rate u500) u100))  ;; max flash rate assumed 100
      (current-component (/ (* peak-current u500) u30000)) ;; max current assumed 300kA
    )
    (if (> (+ flash-component current-component) u1000)
        u1000
        (+ flash-component current-component)
    )
  )
)

(define-private (validate-coordinates (lat int) (lon int))
  (and
    (>= lat (* -90 1000000))
    (<= lat (* 90 1000000))
    (>= lon (* -180 1000000))
    (<= lon (* 180 1000000))
  )
)

;; Public Functions

;; Record a new lightning event
(define-public (record-lightning-event
    (flash-rate uint)
    (peak-current uint)
    (latitude int)
    (longitude int)
    (region-code (string-ascii 10))
  )
  (let
    (
      (event-id (+ (var-get event-counter) u1))
      (severity (calculate-severity flash-rate peak-current))
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (is-authorized-reporter caller) ERR-NOT-AUTHORIZED)
    (asserts! (> flash-rate u0) ERR-INVALID-FLASH-RATE)
    (asserts! (> peak-current u0) ERR-INVALID-CURRENT)
    (asserts! (validate-coordinates latitude longitude) ERR-INVALID-COORDINATES)
    
    ;; Store event
    (map-set lightning-events
      { event-id: event-id }
      {
        flash-rate: flash-rate,
        peak-current: peak-current,
        latitude: latitude,
        longitude: longitude,
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        severity-score: severity,
        verified: true
      }
    )
    
    ;; Update regional stats
    (update-regional-stats region-code flash-rate peak-current)
    
    ;; Update counters
    (var-set event-counter event-id)
    (var-set total-events-recorded (+ (var-get total-events-recorded) u1))
    (var-set last-update-height stacks-block-height)
    
    (ok event-id)
  )
)

;; Update regional statistics
(define-private (update-regional-stats (region-code (string-ascii 10)) (flash-rate uint) (peak-current uint))
  (let
    (
      (current-stats (default-to
        { total-events: u0, max-flash-rate: u0, max-peak-current: u0, last-event-timestamp: u0 }
        (map-get? regional-stats { region-code: region-code })
      ))
    )
    (map-set regional-stats
      { region-code: region-code }
      {
        total-events: (+ (get total-events current-stats) u1),
        max-flash-rate: (if (> flash-rate (get max-flash-rate current-stats)) flash-rate (get max-flash-rate current-stats)),
        max-peak-current: (if (> peak-current (get max-peak-current current-stats)) peak-current (get max-peak-current current-stats)),
        last-event-timestamp: stacks-block-height
      }
    )
  )
)

;; Add authorized reporter
(define-public (add-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-reporters
      { reporter: reporter }
      { active: true, reports-submitted: u0 }
    ))
  )
)

;; Remove reporter authorization
(define-public (remove-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-delete authorized-reporters { reporter: reporter }))
  )
)

;; Toggle oracle active status
(define-public (toggle-oracle-status)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (var-set oracle-active (not (var-get oracle-active))))
  )
)

;; Read-only Functions

;; Get lightning event by ID
(define-read-only (get-event (event-id uint))
  (map-get? lightning-events { event-id: event-id })
)

;; Get regional statistics
(define-read-only (get-regional-stats (region-code (string-ascii 10)))
  (map-get? regional-stats { region-code: region-code })
)

;; Check if reporter is authorized
(define-read-only (is-authorized-reporter (reporter principal))
  (match (map-get? authorized-reporters { reporter: reporter })
    auth-data (get active auth-data)
    false
  )
)

;; Get total events recorded
(define-read-only (get-total-events)
  (var-get total-events-recorded)
)

;; Get oracle status
(define-read-only (get-oracle-status)
  (var-get oracle-active)
)

;; Get last update height
(define-read-only (get-last-update-height)
  (var-get last-update-height)
)

;; Get current event counter
(define-read-only (get-event-counter)
  (var-get event-counter)
)

;; Initialize contract owner as authorized reporter
(map-set authorized-reporters
  { reporter: CONTRACT-OWNER }
  { active: true, reports-submitted: u0 }
)

;; title: lightning-oracle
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

