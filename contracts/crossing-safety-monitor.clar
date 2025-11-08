;; Crossing Safety Monitor
;; Monitors railroad crossing signals, tracks maintenance, documents incidents,
;; coordinates repairs, and ensures safety compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-not-operator (err u104))

;; Status constants
(define-constant signal-operational u1)
(define-constant signal-degraded u2)
(define-constant signal-non-functional u3)
(define-constant maintenance-scheduled u1)
(define-constant maintenance-completed u2)
(define-constant repair-pending u1)
(define-constant repair-in-progress u2)
(define-constant repair-completed u3)

;; Data Variables
(define-data-var crossing-nonce uint u0)
(define-data-var maintenance-nonce uint u0)
(define-data-var incident-nonce uint u0)
(define-data-var repair-nonce uint u0)

;; Railroad Crossings Registry
(define-map crossings
  { crossing-id: uint }
  {
    location: (string-ascii 200),
    crossing-type: (string-ascii 50),
    signal-status: uint,
    last-inspection: uint,
    operator: principal,
    is-active: bool,
    registered-at: uint
  }
)

;; Maintenance Schedules
(define-map maintenance-records
  { maintenance-id: uint }
  {
    crossing-id: uint,
    scheduled-date: uint,
    maintenance-type: (string-ascii 100),
    description: (string-ascii 300),
    status: uint,
    completed-date: (optional uint),
    performed-by: principal,
    created-at: uint
  }
)

;; Safety Incidents
(define-map incidents
  { incident-id: uint }
  {
    crossing-id: uint,
    incident-type: (string-ascii 100),
    severity: uint,
    description: (string-ascii 500),
    reported-by: principal,
    reported-at: uint,
    resolved: bool
  }
)

;; Repair Requests
(define-map repairs
  { repair-id: uint }
  {
    crossing-id: uint,
    issue-description: (string-ascii 300),
    priority: uint,
    status: uint,
    assigned-to: (optional principal),
    started-at: (optional uint),
    completed-at: (optional uint),
    created-at: uint
  }
)

;; Operator Authorization
(define-map authorized-operators
  { operator: principal }
  { authorized: bool, role: (string-ascii 50), authorized-at: uint }
)

;; Public Functions

;; Authorize an operator
(define-public (authorize-operator (operator principal) (role (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-operators
      { operator: operator }
      { authorized: true, role: role, authorized-at: block-height }
    )
    (ok true)
  )
)

;; Register a railroad crossing
(define-public (register-crossing
  (location (string-ascii 200))
  (crossing-type (string-ascii 50)))
  (let
    ((crossing-id (+ (var-get crossing-nonce) u1)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (map-set crossings
      { crossing-id: crossing-id }
      {
        location: location,
        crossing-type: crossing-type,
        signal-status: signal-operational,
        last-inspection: block-height,
        operator: tx-sender,
        is-active: true,
        registered-at: block-height
      }
    )
    (var-set crossing-nonce crossing-id)
    (ok crossing-id)
  )
)

;; Update signal status
(define-public (update-signal-status
  (crossing-id uint)
  (new-status uint))
  (let
    ((crossing (unwrap! (map-get? crossings { crossing-id: crossing-id }) err-not-found)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (asserts! (<= new-status u3) err-invalid-data)
    (map-set crossings
      { crossing-id: crossing-id }
      (merge crossing {
        signal-status: new-status,
        last-inspection: block-height
      })
    )
    (ok true)
  )
)

;; Schedule maintenance
(define-public (schedule-maintenance
  (crossing-id uint)
  (scheduled-date uint)
  (maintenance-type (string-ascii 100))
  (description (string-ascii 300)))
  (let
    ((maintenance-id (+ (var-get maintenance-nonce) u1)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (asserts! (is-some (map-get? crossings { crossing-id: crossing-id })) err-not-found)
    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      {
        crossing-id: crossing-id,
        scheduled-date: scheduled-date,
        maintenance-type: maintenance-type,
        description: description,
        status: maintenance-scheduled,
        completed-date: none,
        performed-by: tx-sender,
        created-at: block-height
      }
    )
    (var-set maintenance-nonce maintenance-id)
    (ok maintenance-id)
  )
)

;; Complete maintenance
(define-public (complete-maintenance (maintenance-id uint))
  (let
    ((maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) err-not-found)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (asserts! (is-eq (get status maintenance) maintenance-scheduled) err-invalid-data)
    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      (merge maintenance {
        status: maintenance-completed,
        completed-date: (some block-height)
      })
    )
    (ok true)
  )
)

;; Report incident
(define-public (report-incident
  (crossing-id uint)
  (incident-type (string-ascii 100))
  (severity uint)
  (description (string-ascii 500)))
  (let
    ((incident-id (+ (var-get incident-nonce) u1)))
    (asserts! (is-some (map-get? crossings { crossing-id: crossing-id })) err-not-found)
    (asserts! (<= severity u5) err-invalid-data)
    (map-set incidents
      { incident-id: incident-id }
      {
        crossing-id: crossing-id,
        incident-type: incident-type,
        severity: severity,
        description: description,
        reported-by: tx-sender,
        reported-at: block-height,
        resolved: false
      }
    )
    (var-set incident-nonce incident-id)
    (ok incident-id)
  )
)

;; Create repair request
(define-public (create-repair
  (crossing-id uint)
  (issue-description (string-ascii 300))
  (priority uint))
  (let
    ((repair-id (+ (var-get repair-nonce) u1)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (asserts! (is-some (map-get? crossings { crossing-id: crossing-id })) err-not-found)
    (map-set repairs
      { repair-id: repair-id }
      {
        crossing-id: crossing-id,
        issue-description: issue-description,
        priority: priority,
        status: repair-pending,
        assigned-to: none,
        started-at: none,
        completed-at: none,
        created-at: block-height
      }
    )
    (var-set repair-nonce repair-id)
    (ok repair-id)
  )
)

;; Start repair
(define-public (start-repair (repair-id uint))
  (let
    ((repair (unwrap! (map-get? repairs { repair-id: repair-id }) err-not-found)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (asserts! (is-eq (get status repair) repair-pending) err-invalid-data)
    (map-set repairs
      { repair-id: repair-id }
      (merge repair {
        status: repair-in-progress,
        assigned-to: (some tx-sender),
        started-at: (some block-height)
      })
    )
    (ok true)
  )
)

;; Complete repair
(define-public (complete-repair (repair-id uint))
  (let
    ((repair (unwrap! (map-get? repairs { repair-id: repair-id }) err-not-found)))
    (asserts! (is-operator tx-sender) err-not-operator)
    (asserts! (is-eq (get status repair) repair-in-progress) err-invalid-data)
    (map-set repairs
      { repair-id: repair-id }
      (merge repair {
        status: repair-completed,
        completed-at: (some block-height)
      })
    )
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (is-operator (user principal))
  (default-to false (get authorized (map-get? authorized-operators { operator: user })))
)

(define-read-only (get-crossing (crossing-id uint))
  (map-get? crossings { crossing-id: crossing-id })
)

(define-read-only (get-maintenance (maintenance-id uint))
  (map-get? maintenance-records { maintenance-id: maintenance-id })
)

(define-read-only (get-incident (incident-id uint))
  (map-get? incidents { incident-id: incident-id })
)

(define-read-only (get-repair (repair-id uint))
  (map-get? repairs { repair-id: repair-id })
)

(define-read-only (get-nonces)
  (ok {
    crossing-nonce: (var-get crossing-nonce),
    maintenance-nonce: (var-get maintenance-nonce),
    incident-nonce: (var-get incident-nonce),
    repair-nonce: (var-get repair-nonce)
  })
)

