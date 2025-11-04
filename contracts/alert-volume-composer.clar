;; Alert Volume Composer
;; Writes symphonies in pager minor.
;; This contract handles alert pattern recognition, volume orchestration, and pager management.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-threshold-exceeded (err u205))

;; Alert severity levels
(define-constant severity-info u1)
(define-constant severity-warning u2)
(define-constant severity-error u3)
(define-constant severity-critical u4)

;; Data Variables
(define-data-var total-alerts uint u0)
(define-data-var total-pager-notifications uint u0)
(define-data-var system-active bool true)
(define-data-var alert-threshold uint u100)

;; Data Maps
(define-map alerts
  { alert-id: uint }
  {
    source: (string-ascii 64),
    severity: uint,
    message: (string-ascii 256),
    created-by: principal,
    creation-height: uint,
    acknowledged: bool,
    resolved: bool
  }
)

(define-map alert-patterns
  { pattern-id: uint }
  {
    pattern-name: (string-ascii 64),
    source-filter: (string-ascii 64),
    severity-threshold: uint,
    alert-count: uint,
    last-triggered: uint,
    active: bool
  }
)

(define-map pager-policies
  { policy-id: uint }
  {
    policy-name: (string-ascii 64),
    target-user: principal,
    severity-filter: uint,
    enabled: bool,
    notification-count: uint
  }
)

(define-map alert-volume-stats
  { time-window: uint }
  {
    alert-count: uint,
    critical-count: uint,
    average-severity: uint,
    last-updated: uint
  }
)

(define-map user-alert-stats
  { user: principal }
  {
    alerts-created: uint,
    alerts-acknowledged: uint,
    alerts-resolved: uint
  }
)

;; Read-only functions
(define-read-only (get-alert (alert-id uint))
  (ok (map-get? alerts { alert-id: alert-id }))
)

(define-read-only (get-alert-pattern (pattern-id uint))
  (ok (map-get? alert-patterns { pattern-id: pattern-id }))
)

(define-read-only (get-pager-policy (policy-id uint))
  (ok (map-get? pager-policies { policy-id: policy-id }))
)

(define-read-only (get-total-alerts)
  (ok (var-get total-alerts))
)

(define-read-only (get-total-pager-notifications)
  (ok (var-get total-pager-notifications))
)

(define-read-only (get-alert-volume-stats (time-window uint))
  (ok (map-get? alert-volume-stats { time-window: time-window }))
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-alert-stats { user: user }))
)

(define-read-only (is-system-active)
  (ok (var-get system-active))
)

(define-read-only (get-alert-threshold)
  (ok (var-get alert-threshold))
)

;; Public functions
(define-public (create-alert 
  (source (string-ascii 64))
  (severity uint)
  (message (string-ascii 256))
)
  (let
    (
      (alert-id (+ (var-get total-alerts) u1))
      (current-height stacks-block-height)
      (user-stats (default-to
        { alerts-created: u0, alerts-acknowledged: u0, alerts-resolved: u0 }
        (map-get? user-alert-stats { user: tx-sender })
      ))
      (time-window (/ current-height u144)) ;; ~daily window
      (volume-stats (default-to
        { alert-count: u0, critical-count: u0, average-severity: u0, last-updated: u0 }
        (map-get? alert-volume-stats { time-window: time-window })
      ))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (> (len source) u0) err-invalid-input)
    (asserts! (> (len message) u0) err-invalid-input)
    (asserts! (and (>= severity severity-info) (<= severity severity-critical)) err-invalid-input)
    
    (map-set alerts
      { alert-id: alert-id }
      {
        source: source,
        severity: severity,
        message: message,
        created-by: tx-sender,
        creation-height: current-height,
        acknowledged: false,
        resolved: false
      }
    )
    
    (map-set user-alert-stats
      { user: tx-sender }
      (merge user-stats { alerts-created: (+ (get alerts-created user-stats) u1) })
    )
    
    (let
      (
        (new-alert-count (+ (get alert-count volume-stats) u1))
        (new-critical-count (if (is-eq severity severity-critical)
          (+ (get critical-count volume-stats) u1)
          (get critical-count volume-stats)
        ))
        (new-avg-severity (/ (+ (* (get average-severity volume-stats) (get alert-count volume-stats)) severity) new-alert-count))
      )
      (map-set alert-volume-stats
        { time-window: time-window }
        {
          alert-count: new-alert-count,
          critical-count: new-critical-count,
          average-severity: new-avg-severity,
          last-updated: current-height
        }
      )
    )
    
    (var-set total-alerts alert-id)
    (ok alert-id)
  )
)

(define-public (acknowledge-alert (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? alerts { alert-id: alert-id }) err-not-found))
      (user-stats (default-to
        { alerts-created: u0, alerts-acknowledged: u0, alerts-resolved: u0 }
        (map-get? user-alert-stats { user: tx-sender })
      ))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (not (get acknowledged alert)) err-already-exists)
    
    (map-set alerts
      { alert-id: alert-id }
      (merge alert { acknowledged: true })
    )
    
    (map-set user-alert-stats
      { user: tx-sender }
      (merge user-stats { alerts-acknowledged: (+ (get alerts-acknowledged user-stats) u1) })
    )
    
    (ok true)
  )
)

(define-public (resolve-alert (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? alerts { alert-id: alert-id }) err-not-found))
      (user-stats (default-to
        { alerts-created: u0, alerts-acknowledged: u0, alerts-resolved: u0 }
        (map-get? user-alert-stats { user: tx-sender })
      ))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (not (get resolved alert)) err-already-exists)
    
    (map-set alerts
      { alert-id: alert-id }
      (merge alert { resolved: true })
    )
    
    (map-set user-alert-stats
      { user: tx-sender }
      (merge user-stats { alerts-resolved: (+ (get alerts-resolved user-stats) u1) })
    )
    
    (ok true)
  )
)

(define-public (create-alert-pattern
  (pattern-name (string-ascii 64))
  (source-filter (string-ascii 64))
  (severity-threshold uint)
)
  (let
    (
      (pattern-id (+ u1 (default-to u0 (some (var-get total-alerts)))))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> (len pattern-name) u0) err-invalid-input)
    (asserts! (and (>= severity-threshold severity-info) (<= severity-threshold severity-critical)) err-invalid-input)
    
    (map-set alert-patterns
      { pattern-id: pattern-id }
      {
        pattern-name: pattern-name,
        source-filter: source-filter,
        severity-threshold: severity-threshold,
        alert-count: u0,
        last-triggered: u0,
        active: true
      }
    )
    (ok pattern-id)
  )
)

(define-public (create-pager-policy
  (policy-name (string-ascii 64))
  (target-user principal)
  (severity-filter uint)
)
  (let
    (
      (policy-id (+ u1 (default-to u0 (some (var-get total-pager-notifications)))))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> (len policy-name) u0) err-invalid-input)
    (asserts! (and (>= severity-filter severity-info) (<= severity-filter severity-critical)) err-invalid-input)
    
    (map-set pager-policies
      { policy-id: policy-id }
      {
        policy-name: policy-name,
        target-user: target-user,
        severity-filter: severity-filter,
        enabled: true,
        notification-count: u0
      }
    )
    (ok policy-id)
  )
)

(define-public (trigger-pager-notification (policy-id uint) (alert-id uint))
  (let
    (
      (policy (unwrap! (map-get? pager-policies { policy-id: policy-id }) err-not-found))
      (alert (unwrap! (map-get? alerts { alert-id: alert-id }) err-not-found))
    )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (get enabled policy) err-unauthorized)
    (asserts! (>= (get severity alert) (get severity-filter policy)) err-threshold-exceeded)
    
    (map-set pager-policies
      { policy-id: policy-id }
      (merge policy { notification-count: (+ (get notification-count policy) u1) })
    )
    
    (var-set total-pager-notifications (+ (var-get total-pager-notifications) u1))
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

(define-public (update-alert-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-threshold u0) err-invalid-input)
    (var-set alert-threshold new-threshold)
    (ok true)
  )
)

(define-public (toggle-pager-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? pager-policies { policy-id: policy-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set pager-policies
      { policy-id: policy-id }
      (merge policy { enabled: (not (get enabled policy)) })
    )
    (ok true)
  )
)

;; Helper functions
(define-read-only (calculate-alert-fatigue-risk (user principal))
  (let
    (
      (stats (default-to
        { alerts-created: u0, alerts-acknowledged: u0, alerts-resolved: u0 }
        (map-get? user-alert-stats { user: user })
      ))
      (created (get alerts-created stats))
      (resolved (get alerts-resolved stats))
    )
    (if (is-eq created u0)
      (ok u0)
      (ok (- u100 (/ (* resolved u100) created)))
    )
  )
)

(define-read-only (get-unresolved-alert-count)
  (ok (var-get total-alerts))
)

;; title: alert-volume-composer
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

