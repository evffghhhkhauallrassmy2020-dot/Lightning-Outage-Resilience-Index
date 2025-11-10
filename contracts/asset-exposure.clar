;; Asset Exposure Contract
;; Maps electrical grid infrastructure and vulnerability models
;; Tracks feeder topology and fragility curves

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-ASSET-NOT-FOUND (err u201))
(define-constant ERR-INVALID-FEEDER (err u202))
(define-constant ERR-INVALID-FRAGILITY (err u203))
(define-constant ERR-ASSET-EXISTS (err u204))
(define-constant ERR-INVALID-COORDINATES (err u205))
(define-constant ERR-INVALID-EXPOSURE (err u206))

;; Data Variables
(define-data-var asset-counter uint u0)
(define-data-var total-feeders uint u0)
(define-data-var system-exposure-index uint u0)
(define-data-var last-assessment-height uint u0)

;; Data Maps

;; Grid asset registry
(define-map grid-assets
  { asset-id: uint }
  {
    asset-name: (string-ascii 50),
    feeder-id: (string-ascii 20),
    asset-type: (string-ascii 20),  ;; "transformer", "line", "substation"
    latitude: int,
    longitude: int,
    capacity: uint,              ;; in kW
    installation-date: uint,
    active: bool
  }
)

;; Feeder topology data
(define-map feeder-topology
  { feeder-id: (string-ascii 20) }
  {
    feeder-name: (string-ascii 50),
    voltage-level: uint,         ;; in kV
    length: uint,                ;; in meters
    connected-assets: uint,
    service-area: uint,          ;; in square km
    critical-infrastructure: bool,
    total-capacity: uint         ;; in kW
  }
)

;; Fragility curves - vulnerability to lightning
(define-map fragility-curves
  { feeder-id: (string-ascii 20) }
  {
    flash-threshold: uint,       ;; strikes per minute before risk
    current-threshold: uint,     ;; peak current in kA * 100
    vulnerability-score: uint,   ;; 0-1000 scale
    historical-failures: uint,
    last-failure-height: uint,
    protection-level: uint       ;; 0-100 (lightning protection rating)
  }
)

;; Exposure tracking
(define-map asset-exposure
  { asset-id: uint, event-id: uint }
  {
    exposure-level: uint,        ;; 0-1000
    distance-to-strike: uint,    ;; in meters
    risk-assessment: (string-ascii 20),
    timestamp: uint
  }
)

;; Authorized assessors
(define-map authorized-assessors
  { assessor: principal }
  { active: bool, assessments-made: uint }
)

;; Private Functions

;; Calculate exposure based on distance and severity
(define-private (calculate-exposure (distance uint) (severity uint))
  (if (<= distance u1000)  ;; Within 1km
      (let
        ((distance-factor (/ (* (- u1000 distance) u1000) u1000)))
        (/ (* distance-factor severity) u1000)
      )
      u0  ;; No exposure beyond 1km
  )
)

;; Validate coordinates
(define-private (validate-coordinates (lat int) (lon int))
  (and
    (>= lat (* -90 1000000))
    (<= lat (* 90 1000000))
    (>= lon (* -180 1000000))
    (<= lon (* 180 1000000))
  )
)

;; Public Functions

;; Register a new grid asset
(define-public (register-asset
    (asset-name (string-ascii 50))
    (feeder-id (string-ascii 20))
    (asset-type (string-ascii 20))
    (latitude int)
    (longitude int)
    (capacity uint)
  )
  (let
    (
      (asset-id (+ (var-get asset-counter) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (validate-coordinates latitude longitude) ERR-INVALID-COORDINATES)
    (asserts! (> capacity u0) ERR-INVALID-FEEDER)
    
    (map-set grid-assets
      { asset-id: asset-id }
      {
        asset-name: asset-name,
        feeder-id: feeder-id,
        asset-type: asset-type,
        latitude: latitude,
        longitude: longitude,
        capacity: capacity,
        installation-date: stacks-block-height,
        active: true
      }
    )
    
    (var-set asset-counter asset-id)
    (ok asset-id)
  )
)

;; Register feeder topology
(define-public (register-feeder
    (feeder-id (string-ascii 20))
    (feeder-name (string-ascii 50))
    (voltage-level uint)
    (length uint)
    (service-area uint)
    (critical-infrastructure bool)
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> voltage-level u0) ERR-INVALID-FEEDER)
    (asserts! (> length u0) ERR-INVALID-FEEDER)
    
    (map-set feeder-topology
      { feeder-id: feeder-id }
      {
        feeder-name: feeder-name,
        voltage-level: voltage-level,
        length: length,
        connected-assets: u0,
        service-area: service-area,
        critical-infrastructure: critical-infrastructure,
        total-capacity: u0
      }
    )
    
    (var-set total-feeders (+ (var-get total-feeders) u1))
    (ok true)
  )
)

;; Set fragility curve for a feeder
(define-public (set-fragility-curve
    (feeder-id (string-ascii 20))
    (flash-threshold uint)
    (current-threshold uint)
    (vulnerability-score uint)
    (protection-level uint)
  )
  (begin
    (asserts! (is-authorized-assessor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= vulnerability-score u1000) ERR-INVALID-FRAGILITY)
    (asserts! (<= protection-level u100) ERR-INVALID-FRAGILITY)
    
    (map-set fragility-curves
      { feeder-id: feeder-id }
      {
        flash-threshold: flash-threshold,
        current-threshold: current-threshold,
        vulnerability-score: vulnerability-score,
        historical-failures: u0,
        last-failure-height: u0,
        protection-level: protection-level
      }
    )
    
    (ok true)
  )
)

;; Record asset exposure to lightning event
(define-public (record-exposure
    (asset-id uint)
    (event-id uint)
    (distance-to-strike uint)
    (severity uint)
  )
  (let
    (
      (exposure (calculate-exposure distance-to-strike severity))
      (risk (if (>= exposure u700) "high" (if (>= exposure u400) "medium" "low")))
    )
    (asserts! (is-authorized-assessor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? grid-assets { asset-id: asset-id })) ERR-ASSET-NOT-FOUND)
    
    (map-set asset-exposure
      { asset-id: asset-id, event-id: event-id }
      {
        exposure-level: exposure,
        distance-to-strike: distance-to-strike,
        risk-assessment: risk,
        timestamp: stacks-block-height
      }
    )
    
    (var-set last-assessment-height stacks-block-height)
    (ok exposure)
  )
)

;; Update feeder failure history
(define-public (record-feeder-failure (feeder-id (string-ascii 20)))
  (let
    (
      (current-curve (unwrap! (map-get? fragility-curves { feeder-id: feeder-id }) ERR-INVALID-FEEDER))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set fragility-curves
      { feeder-id: feeder-id }
      (merge current-curve {
        historical-failures: (+ (get historical-failures current-curve) u1),
        last-failure-height: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Add authorized assessor
(define-public (add-assessor (assessor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-assessors
      { assessor: assessor }
      { active: true, assessments-made: u0 }
    ))
  )
)

;; Remove assessor authorization
(define-public (remove-assessor (assessor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-delete authorized-assessors { assessor: assessor }))
  )
)

;; Read-only Functions

;; Get asset details
(define-read-only (get-asset (asset-id uint))
  (map-get? grid-assets { asset-id: asset-id })
)

;; Get feeder topology
(define-read-only (get-feeder-topology (feeder-id (string-ascii 20)))
  (map-get? feeder-topology { feeder-id: feeder-id })
)

;; Get fragility curve
(define-read-only (get-fragility-curve (feeder-id (string-ascii 20)))
  (map-get? fragility-curves { feeder-id: feeder-id })
)

;; Get asset exposure to event
(define-read-only (get-asset-exposure (asset-id uint) (event-id uint))
  (map-get? asset-exposure { asset-id: asset-id, event-id: event-id })
)

;; Check if assessor is authorized
(define-read-only (is-authorized-assessor (assessor principal))
  (match (map-get? authorized-assessors { assessor: assessor })
    auth-data (get active auth-data)
    false
  )
)

;; Get total assets registered
(define-read-only (get-total-assets)
  (var-get asset-counter)
)

;; Get total feeders
(define-read-only (get-total-feeders)
  (var-get total-feeders)
)

;; Get system exposure index
(define-read-only (get-system-exposure-index)
  (var-get system-exposure-index)
)

;; Initialize contract owner as authorized assessor
(map-set authorized-assessors
  { assessor: CONTRACT-OWNER }
  { active: true, assessments-made: u0 }
)

;; title: asset-exposure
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

