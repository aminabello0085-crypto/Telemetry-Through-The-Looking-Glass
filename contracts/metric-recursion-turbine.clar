;; Metric Recursion Turbine
;; Powers dashboards with the number of dashboards.
;; This contract manages recursive metric collection and dashboard analytics.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var total-dashboards uint u0)
(define-data-var total-metrics-collected uint u0)
(define-data-var system-active bool true)

;; Data Maps
(define-map dashboards
  { dashboard-id: uint }
  {
    name: (string-ascii 64),
    owner: principal,
    creation-height: uint,
    total-views: uint,
    total-metrics: uint,
    active: bool
  }
)

(define-map dashboard-metrics
  { dashboard-id: uint, metric-id: uint }
  {
    metric-name: (string-ascii 64),
    metric-value: uint,
    timestamp: uint,
    metric-type: (string-ascii 32)
  }
)

(define-map user-dashboards
  { user: principal }
  { dashboard-count: uint, last-created: uint }
)

(define-map metric-aggregates
  { metric-type: (string-ascii 32) }
  { total-count: uint, average-value: uint, last-updated: uint }
)

;; Read-only functions
(define-read-only (get-dashboard (dashboard-id uint))
  (ok (map-get? dashboards { dashboard-id: dashboard-id }))
)

(define-read-only (get-dashboard-metric (dashboard-id uint) (metric-id uint))
  (ok (map-get? dashboard-metrics { dashboard-id: dashboard-id, metric-id: metric-id }))
)

(define-read-only (get-total-dashboards)
  (ok (var-get total-dashboards))
)

(define-read-only (get-total-metrics-collected)
  (ok (var-get total-metrics-collected))
)

(define-read-only (get-user-dashboard-stats (user principal))
  (ok (map-get? user-dashboards { user: user }))
)

(define-read-only (get-metric-aggregate (metric-type (string-ascii 32)))
  (ok (map-get? metric-aggregates { metric-type: metric-type }))
)

(define-read-only (is-system-active)
  (ok (var-get system-active))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; Public functions
(define-public (register-dashboard (name (string-ascii 64)))
  (let
    (
      (dashboard-id (+ (var-get total-dashboards) u1))
      (current-height stacks-block-height)
      (user-stats (default-to
        { dashboard-count: u0, last-created: u0 }
        (map-get? user-dashboards { user: tx-sender })
      ))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set dashboards
      { dashboard-id: dashboard-id }
      {
        name: name,
        owner: tx-sender,
        creation-height: current-height,
        total-views: u0,
        total-metrics: u0,
        active: true
      }
    )
    
    (map-set user-dashboards
      { user: tx-sender }
      {
        dashboard-count: (+ (get dashboard-count user-stats) u1),
        last-created: current-height
      }
    )
    
    (var-set total-dashboards dashboard-id)
    (ok dashboard-id)
  )
)

(define-public (record-dashboard-metric 
  (dashboard-id uint) 
  (metric-id uint)
  (metric-name (string-ascii 64))
  (metric-value uint)
  (metric-type (string-ascii 32))
)
  (let
    (
      (dashboard (unwrap! (map-get? dashboards { dashboard-id: dashboard-id }) err-not-found))
      (current-height stacks-block-height)
      (aggregate (default-to
        { total-count: u0, average-value: u0, last-updated: u0 }
        (map-get? metric-aggregates { metric-type: metric-type })
      ))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (is-eq (get owner dashboard) tx-sender) err-owner-only)
    (asserts! (get active dashboard) err-unauthorized)
    (asserts! (> (len metric-name) u0) err-invalid-input)
    
    (map-set dashboard-metrics
      { dashboard-id: dashboard-id, metric-id: metric-id }
      {
        metric-name: metric-name,
        metric-value: metric-value,
        timestamp: current-height,
        metric-type: metric-type
      }
    )
    
    (map-set dashboards
      { dashboard-id: dashboard-id }
      (merge dashboard { total-metrics: (+ (get total-metrics dashboard) u1) })
    )
    
    (let
      (
        (new-count (+ (get total-count aggregate) u1))
        (new-average (/ (+ (* (get average-value aggregate) (get total-count aggregate)) metric-value) new-count))
      )
      (map-set metric-aggregates
        { metric-type: metric-type }
        {
          total-count: new-count,
          average-value: new-average,
          last-updated: current-height
        }
      )
    )
    
    (var-set total-metrics-collected (+ (var-get total-metrics-collected) u1))
    (ok true)
  )
)

(define-public (increment-dashboard-views (dashboard-id uint))
  (let
    (
      (dashboard (unwrap! (map-get? dashboards { dashboard-id: dashboard-id }) err-not-found))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (get active dashboard) err-unauthorized)
    
    (map-set dashboards
      { dashboard-id: dashboard-id }
      (merge dashboard { total-views: (+ (get total-views dashboard) u1) })
    )
    (ok true)
  )
)

(define-public (toggle-dashboard-status (dashboard-id uint))
  (let
    (
      (dashboard (unwrap! (map-get? dashboards { dashboard-id: dashboard-id }) err-not-found))
    )
    (asserts! (is-eq (get owner dashboard) tx-sender) err-owner-only)
    
    (map-set dashboards
      { dashboard-id: dashboard-id }
      (merge dashboard { active: (not (get active dashboard)) })
    )
    (ok true)
  )
)

;; Admin functions
(define-public (toggle-system-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set system-active (not (var-get system-active)))
    (ok (var-get system-active))
  )
)

(define-public (update-dashboard-name (dashboard-id uint) (new-name (string-ascii 64)))
  (let
    (
      (dashboard (unwrap! (map-get? dashboards { dashboard-id: dashboard-id }) err-not-found))
    )
    (asserts! (is-eq (get owner dashboard) tx-sender) err-owner-only)
    (asserts! (> (len new-name) u0) err-invalid-input)
    
    (map-set dashboards
      { dashboard-id: dashboard-id }
      (merge dashboard { name: new-name })
    )
    (ok true)
  )
)

;; Helper functions for recursive metrics
(define-read-only (calculate-dashboard-efficiency (dashboard-id uint))
  (let
    (
      (dashboard (unwrap! (map-get? dashboards { dashboard-id: dashboard-id }) err-not-found))
      (views (get total-views dashboard))
      (metrics (get total-metrics dashboard))
    )
    (if (is-eq views u0)
      (ok u0)
      (ok (/ (* metrics u100) views))
    )
  )
)

(define-read-only (get-dashboard-age (dashboard-id uint))
  (let
    (
      (dashboard (unwrap! (map-get? dashboards { dashboard-id: dashboard-id }) err-not-found))
    )
    (ok (- stacks-block-height (get creation-height dashboard)))
  )
)

;; title: metric-recursion-turbine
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

