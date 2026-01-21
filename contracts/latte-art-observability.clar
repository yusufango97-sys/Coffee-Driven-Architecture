;; Latte Art Observability
;; Traces milk foam patterns to infer system health

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-pattern (err u202))
(define-constant err-invalid-score (err u203))
(define-constant err-pattern-exists (err u204))
(define-constant err-threshold-exceeded (err u205))

;; Pattern types
(define-constant pattern-type-heart u1)
(define-constant pattern-type-rosetta u2)
(define-constant pattern-type-tulip u3)
(define-constant pattern-type-swan u4)
(define-constant pattern-type-chaotic u5)

;; Health states
(define-constant health-excellent u100)
(define-constant health-good u75)
(define-constant health-moderate u50)
(define-constant health-poor u25)
(define-constant health-critical u10)

;; Data Variables
(define-data-var total-patterns-submitted uint u0)
(define-data-var alert-threshold uint u40)
(define-data-var system-health-score uint u100)
(define-data-var active-alerts uint u0)

;; Data Maps
(define-map patterns
  { pattern-id: uint }
  {
    pattern-type: uint,
    complexity: uint,
    symmetry: uint,
    smoothness: uint,
    overall-score: uint,
    submitter: principal,
    system-component: (string-ascii 64),
    timestamp: uint,
    block-height: uint
  }
)

(define-map component-health
  { component: (string-ascii 64) }
  {
    current-health: uint,
    pattern-count: uint,
    last-pattern-id: uint,
    alert-active: bool,
    last-updated: uint
  }
)

(define-map pattern-traces
  { pattern-id: uint }
  {
    trace-data: (string-ascii 256),
    correlation-id: (string-ascii 64),
    service-name: (string-ascii 64)
  }
)

(define-map alert-history
  { alert-id: uint }
  {
    component: (string-ascii 64),
    severity: uint,
    pattern-id: uint,
    triggered-at: uint,
    resolved: bool
  }
)

(define-map component-metrics
  { component: (string-ascii 64), metric-type: (string-ascii 32) }
  { value: uint, last-updated: uint }
)

;; Private Functions
(define-private (calculate-health-score (complexity uint) (symmetry uint) (smoothness uint))
  (let
    (
      (weighted-complexity (/ (* complexity u30) u100))
      (weighted-symmetry (/ (* symmetry u40) u100))
      (weighted-smoothness (/ (* smoothness u30) u100))
    )
    (+ weighted-complexity (+ weighted-symmetry weighted-smoothness))
  )
)

(define-private (determine-pattern-quality (score uint))
  (if (>= score u80)
    health-excellent
    (if (>= score u60)
      health-good
      (if (>= score u40)
        health-moderate
        (if (>= score u20)
          health-poor
          health-critical
        )
      )
    )
  )
)

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (validate-score (score uint))
  (<= score u100)
)

(define-private (validate-pattern-type (pattern-type uint))
  (and (>= pattern-type u1) (<= pattern-type u5))
)

;; Read-Only Functions
(define-read-only (get-pattern (pattern-id uint))
  (map-get? patterns { pattern-id: pattern-id })
)

(define-read-only (get-component-health (component (string-ascii 64)))
  (map-get? component-health { component: component })
)

(define-read-only (get-pattern-trace (pattern-id uint))
  (map-get? pattern-traces { pattern-id: pattern-id })
)

(define-read-only (get-alert (alert-id uint))
  (map-get? alert-history { alert-id: alert-id })
)

(define-read-only (get-system-health)
  (ok (var-get system-health-score))
)

(define-read-only (get-total-patterns)
  (ok (var-get total-patterns-submitted))
)

(define-read-only (get-active-alerts)
  (ok (var-get active-alerts))
)

(define-read-only (get-alert-threshold)
  (ok (var-get alert-threshold))
)

(define-read-only (get-component-metric (component (string-ascii 64)) (metric-type (string-ascii 32)))
  (ok (map-get? component-metrics { component: component, metric-type: metric-type }))
)

(define-read-only (analyze-pattern-health (pattern-id uint))
  (match (get-pattern pattern-id)
    pattern
    (let
      (
        (score (get overall-score pattern))
        (quality (determine-pattern-quality score))
      )
      (ok { score: score, quality: quality, needs-attention: (< score (var-get alert-threshold)) })
    )
    (err err-not-found)
  )
)

;; Public Functions
(define-public (submit-pattern 
  (pattern-type uint)
  (complexity uint)
  (symmetry uint)
  (smoothness uint)
  (component (string-ascii 64))
  (trace-data (string-ascii 256))
  (correlation-id (string-ascii 64))
  (service-name (string-ascii 64))
)
  (let
    (
      (pattern-id (+ (var-get total-patterns-submitted) u1))
      (overall-score (calculate-health-score complexity symmetry smoothness))
    )
    (asserts! (validate-pattern-type pattern-type) err-invalid-pattern)
    (asserts! (validate-score complexity) err-invalid-score)
    (asserts! (validate-score symmetry) err-invalid-score)
    (asserts! (validate-score smoothness) err-invalid-score)
    
    (map-set patterns
      { pattern-id: pattern-id }
      {
        pattern-type: pattern-type,
        complexity: complexity,
        symmetry: symmetry,
        smoothness: smoothness,
        overall-score: overall-score,
        submitter: tx-sender,
        system-component: component,
        timestamp: stacks-block-height,
        block-height: stacks-block-height
      }
    )
    
    (map-set pattern-traces
      { pattern-id: pattern-id }
      {
        trace-data: trace-data,
        correlation-id: correlation-id,
        service-name: service-name
      }
    )
    
    (match (get-component-health component)
      existing
      (map-set component-health
        { component: component }
        {
          current-health: overall-score,
          pattern-count: (+ (get pattern-count existing) u1),
          last-pattern-id: pattern-id,
          alert-active: (< overall-score (var-get alert-threshold)),
          last-updated: stacks-block-height
        }
      )
      (map-set component-health
        { component: component }
        {
          current-health: overall-score,
          pattern-count: u1,
          last-pattern-id: pattern-id,
          alert-active: (< overall-score (var-get alert-threshold)),
          last-updated: stacks-block-height
        }
      )
    )
    
    (var-set total-patterns-submitted pattern-id)
    
    (begin
      (if (< overall-score (var-get alert-threshold))
        (begin
          (var-set active-alerts (+ (var-get active-alerts) u1))
          (unwrap-panic (trigger-alert component overall-score pattern-id))
          true
        )
        false
      )
      (ok pattern-id)
    )
  )
)

(define-public (update-component-metric (component (string-ascii 64)) (metric-type (string-ascii 32)) (value uint))
  (begin
    (map-set component-metrics
      { component: component, metric-type: metric-type }
      { value: value, last-updated: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (trigger-alert (component (string-ascii 64)) (severity uint) (pattern-id uint))
  (let
    (
      (alert-id (+ (var-get active-alerts) u1))
    )
    (map-set alert-history
      { alert-id: alert-id }
      {
        component: component,
        severity: severity,
        pattern-id: pattern-id,
        triggered-at: stacks-block-height,
        resolved: false
      }
    )
    
    (ok alert-id)
  )
)

(define-public (resolve-alert (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? alert-history { alert-id: alert-id }) err-not-found))
    )
    (asserts! (not (get resolved alert)) err-not-found)
    
    (map-set alert-history
      { alert-id: alert-id }
      (merge alert { resolved: true })
    )
    
    (var-set active-alerts (if (> (var-get active-alerts) u0) (- (var-get active-alerts) u1) u0))
    (ok true)
  )
)

(define-public (set-alert-threshold (new-threshold uint))
  (begin
    (asserts! (is-owner) err-owner-only)
    (asserts! (validate-score new-threshold) err-invalid-score)
    (var-set alert-threshold new-threshold)
    (ok true)
  )
)

(define-public (update-system-health (new-score uint))
  (begin
    (asserts! (is-owner) err-owner-only)
    (asserts! (validate-score new-score) err-invalid-score)
    (var-set system-health-score new-score)
    (ok true)
  )
)

(define-public (reset-component-health (component (string-ascii 64)))
  (let
    (
      (component-data (unwrap! (get-component-health component) err-not-found))
    )
    (map-set component-health
      { component: component }
      (merge component-data { current-health: u100, alert-active: false })
    )
    (ok true)
  )
)

;; title: latte-art-observability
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

