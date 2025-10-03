;; Inspection Records Smart Contract
;; Manages inspection data including results, compliance status, and remediation actions

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-INSPECTION-NOT-FOUND (err u201))
(define-constant ERR-INSPECTION-EXISTS (err u202))
(define-constant ERR-INVALID-INSPECTOR (err u203))
(define-constant ERR-INVALID-INSPECTION-ID (err u204))
(define-constant ERR-INVALID-SCORE (err u205))
(define-constant ERR-INVALID-STATUS (err u206))
(define-constant ERR-INSPECTION-CLOSED (err u207))
(define-constant ERR-INSUFFICIENT-PRIVILEGES (err u208))
(define-constant ERR-INVALID-FACILITY (err u209))
(define-constant ERR-INVALID-DATE (err u210))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Inspection status constants
(define-constant STATUS-SCHEDULED u1)
(define-constant STATUS-IN-PROGRESS u2)
(define-constant STATUS-COMPLETED u3)
(define-constant STATUS-FAILED u4)
(define-constant STATUS-REMEDIATION-REQUIRED u5)

;; Compliance level constants
(define-constant COMPLIANCE-EXCELLENT u5)
(define-constant COMPLIANCE-GOOD u4)
(define-constant COMPLIANCE-SATISFACTORY u3)
(define-constant COMPLIANCE-NEEDS-IMPROVEMENT u2)
(define-constant COMPLIANCE-CRITICAL u1)

;; Data structures
(define-map inspections
  { inspection-id: (string-ascii 50) }
  {
    facility-id: (string-ascii 100),
    facility-address: principal,
    inspector: principal,
    inspection-date: uint,
    inspection-type: (string-ascii 100),
    overall-score: uint,
    compliance-level: uint,
    inspection-status: uint,
    findings: (string-ascii 500),
    recommendations: (string-ascii 500),
    next-inspection-due: uint,
    creation-block: uint,
    last-updated: uint
  }
)

(define-map inspector-registrations
  { inspector: principal }
  {
    inspector-name: (string-ascii 200),
    license-number: (string-ascii 100),
    specialization: (string-ascii 100),
    certification-date: uint,
    is-active: bool,
    total-inspections: uint,
    average-score: uint
  }
)

(define-map facility-registrations
  { facility-id: (string-ascii 100) }
  {
    facility-name: (string-ascii 200),
    facility-type: (string-ascii 100),
    owner-address: principal,
    location: (string-ascii 300),
    registration-date: uint,
    is-certified: bool,
    total-inspections: uint,
    last-inspection-date: uint,
    certification-expiry: uint
  }
)

(define-map inspection-violations
  { inspection-id: (string-ascii 50), violation-id: uint }
  {
    violation-type: (string-ascii 200),
    severity: uint,
    description: (string-ascii 400),
    corrective-action: (string-ascii 400),
    deadline: uint,
    is-resolved: bool,
    resolution-date: uint
  }
)

(define-map remediation-actions
  { inspection-id: (string-ascii 50), action-id: uint }
  {
    action-description: (string-ascii 400),
    assigned-to: principal,
    due-date: uint,
    priority: uint,
    status: uint,
    completion-date: uint,
    verification-inspector: principal
  }
)

;; Data variables for counters
(define-data-var total-inspections uint u0)
(define-data-var total-inspectors uint u0)
(define-data-var total-facilities uint u0)
(define-data-var violation-counter uint u0)
(define-data-var action-counter uint u0)

;; Admin functions
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; Inspector registration functions
(define-public (register-inspector 
    (inspector-name (string-ascii 200))
    (license-number (string-ascii 100))
    (specialization (string-ascii 100))
  )
  (let ((existing-inspector (map-get? inspector-registrations { inspector: tx-sender })))
    (asserts! (is-none existing-inspector) ERR-INSPECTION-EXISTS)
    (asserts! (> (len inspector-name) u0) ERR-INVALID-INSPECTOR)
    (asserts! (> (len license-number) u0) ERR-INVALID-INSPECTOR)
    
    (map-set inspector-registrations
      { inspector: tx-sender }
      {
        inspector-name: inspector-name,
        license-number: license-number,
        specialization: specialization,
        certification-date: stacks-block-height,
        is-active: true,
        total-inspections: u0,
        average-score: u0
      }
    )
    (var-set total-inspectors (+ (var-get total-inspectors) u1))
    (ok true)
  )
)

(define-public (register-facility
    (facility-id (string-ascii 100))
    (facility-name (string-ascii 200))
    (facility-type (string-ascii 100))
    (location (string-ascii 300))
  )
  (let ((existing-facility (map-get? facility-registrations { facility-id: facility-id })))
    (asserts! (is-none existing-facility) ERR-INSPECTION-EXISTS)
    (asserts! (> (len facility-id) u0) ERR-INVALID-FACILITY)
    (asserts! (> (len facility-name) u0) ERR-INVALID-FACILITY)
    
    (map-set facility-registrations
      { facility-id: facility-id }
      {
        facility-name: facility-name,
        facility-type: facility-type,
        owner-address: tx-sender,
        location: location,
        registration-date: stacks-block-height,
        is-certified: false,
        total-inspections: u0,
        last-inspection-date: u0,
        certification-expiry: u0
      }
    )
    (var-set total-facilities (+ (var-get total-facilities) u1))
    (ok true)
  )
)

;; Inspection management functions
(define-public (create-inspection
    (inspection-id (string-ascii 50))
    (facility-id (string-ascii 100))
    (facility-address principal)
    (inspection-date uint)
    (inspection-type (string-ascii 100))
  )
  (let ((existing-inspection (map-get? inspections { inspection-id: inspection-id }))
        (inspector-info (map-get? inspector-registrations { inspector: tx-sender }))
        (facility-info (map-get? facility-registrations { facility-id: facility-id })))
    
    ;; Validations
    (asserts! (is-none existing-inspection) ERR-INSPECTION-EXISTS)
    (asserts! (is-some inspector-info) ERR-INVALID-INSPECTOR)
    (asserts! (get is-active (unwrap! inspector-info ERR-INVALID-INSPECTOR)) ERR-INVALID-INSPECTOR)
    (asserts! (is-some facility-info) ERR-INVALID-FACILITY)
    (asserts! (> (len inspection-id) u0) ERR-INVALID-INSPECTION-ID)
    (asserts! (>= inspection-date stacks-block-height) ERR-INVALID-DATE)
    
    ;; Create the inspection
    (map-set inspections
      { inspection-id: inspection-id }
      {
        facility-id: facility-id,
        facility-address: facility-address,
        inspector: tx-sender,
        inspection-date: inspection-date,
        inspection-type: inspection-type,
        overall-score: u0,
        compliance-level: u0,
        inspection-status: STATUS-SCHEDULED,
        findings: "",
        recommendations: "",
        next-inspection-due: u0,
        creation-block: stacks-block-height,
        last-updated: stacks-block-height
      }
    )
    
    (var-set total-inspections (+ (var-get total-inspections) u1))
    (ok true)
  )
)

(define-public (update-inspection-results
    (inspection-id (string-ascii 50))
    (overall-score uint)
    (compliance-level uint)
    (findings (string-ascii 500))
    (recommendations (string-ascii 500))
    (next-inspection-due uint)
  )
  (let ((inspection-info (map-get? inspections { inspection-id: inspection-id })))
    (asserts! (is-some inspection-info) ERR-INSPECTION-NOT-FOUND)
    (asserts! (is-eq tx-sender (get inspector (unwrap! inspection-info ERR-INSPECTION-NOT-FOUND))) ERR-UNAUTHORIZED)
    (asserts! (<= overall-score u100) ERR-INVALID-SCORE)
    (asserts! (<= compliance-level COMPLIANCE-EXCELLENT) ERR-INVALID-STATUS)
    (asserts! (>= compliance-level COMPLIANCE-CRITICAL) ERR-INVALID-STATUS)
    
    (map-set inspections
      { inspection-id: inspection-id }
      (merge (unwrap! inspection-info ERR-INSPECTION-NOT-FOUND)
             {
               overall-score: overall-score,
               compliance-level: compliance-level,
               inspection-status: STATUS-COMPLETED,
               findings: findings,
               recommendations: recommendations,
               next-inspection-due: next-inspection-due,
               last-updated: stacks-block-height
             })
    )
    
    ;; Update facility information
    (let ((facility-info (map-get? facility-registrations 
                         { facility-id: (get facility-id (unwrap! inspection-info ERR-INSPECTION-NOT-FOUND)) })))
      (match facility-info
        facility-data
        (map-set facility-registrations
          { facility-id: (get facility-id (unwrap! inspection-info ERR-INSPECTION-NOT-FOUND)) }
          (merge facility-data
                 {
                   last-inspection-date: stacks-block-height,
                   total-inspections: (+ (get total-inspections facility-data) u1),
                   is-certified: (>= overall-score u70)
                 })
        )
        true
      )
    )
    
    (ok true)
  )
)

(define-public (record-violation
    (inspection-id (string-ascii 50))
    (violation-type (string-ascii 200))
    (severity uint)
    (description (string-ascii 400))
    (corrective-action (string-ascii 400))
    (deadline uint)
  )
  (let ((inspection-info (map-get? inspections { inspection-id: inspection-id }))
        (violation-id (var-get violation-counter)))
    
    (asserts! (is-some inspection-info) ERR-INSPECTION-NOT-FOUND)
    (asserts! (is-eq tx-sender (get inspector (unwrap! inspection-info ERR-INSPECTION-NOT-FOUND))) ERR-UNAUTHORIZED)
    (asserts! (<= severity u5) ERR-INVALID-STATUS)
    (asserts! (>= severity u1) ERR-INVALID-STATUS)
    (asserts! (> deadline stacks-block-height) ERR-INVALID-DATE)
    
    (map-set inspection-violations
      { inspection-id: inspection-id, violation-id: violation-id }
      {
        violation-type: violation-type,
        severity: severity,
        description: description,
        corrective-action: corrective-action,
        deadline: deadline,
        is-resolved: false,
        resolution-date: u0
      }
    )
    
    (var-set violation-counter (+ violation-id u1))
    (ok true)
  )
)

(define-public (resolve-violation (inspection-id (string-ascii 50)) (violation-id uint))
  (let ((violation-info (map-get? inspection-violations { inspection-id: inspection-id, violation-id: violation-id }))
        (inspection-info (map-get? inspections { inspection-id: inspection-id })))
    
    (asserts! (is-some violation-info) ERR-INSPECTION-NOT-FOUND)
    (asserts! (is-some inspection-info) ERR-INSPECTION-NOT-FOUND)
    (asserts! (is-eq tx-sender (get inspector (unwrap! inspection-info ERR-INSPECTION-NOT-FOUND))) ERR-UNAUTHORIZED)
    (asserts! (not (get is-resolved (unwrap! violation-info ERR-INSPECTION-NOT-FOUND))) ERR-INSPECTION-CLOSED)
    
    (map-set inspection-violations
      { inspection-id: inspection-id, violation-id: violation-id }
      (merge (unwrap! violation-info ERR-INSPECTION-NOT-FOUND)
             {
               is-resolved: true,
               resolution-date: stacks-block-height
             })
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-inspection-info (inspection-id (string-ascii 50)))
  (map-get? inspections { inspection-id: inspection-id })
)

(define-read-only (get-inspector-info (inspector principal))
  (map-get? inspector-registrations { inspector: inspector })
)

(define-read-only (get-facility-info (facility-id (string-ascii 100)))
  (map-get? facility-registrations { facility-id: facility-id })
)

(define-read-only (get-violation-info (inspection-id (string-ascii 50)) (violation-id uint))
  (map-get? inspection-violations { inspection-id: inspection-id, violation-id: violation-id })
)

(define-read-only (get-contract-stats)
  {
    total-inspections: (var-get total-inspections),
    total-inspectors: (var-get total-inspectors),
    total-facilities: (var-get total-facilities),
    total-violations: (var-get violation-counter),
    total-actions: (var-get action-counter),
    contract-owner: (var-get contract-owner)
  }
)

(define-read-only (is-facility-compliant (facility-id (string-ascii 100)))
  (match (map-get? facility-registrations { facility-id: facility-id })
    facility-info 
    (and 
      (get is-certified facility-info)
      (> (get certification-expiry facility-info) stacks-block-height)
    )
    false
  )
)

(define-read-only (get-inspection-status (inspection-id (string-ascii 50)))
  (match (map-get? inspections { inspection-id: inspection-id })
    inspection-info (some (get inspection-status inspection-info))
    none
  )
)

(define-read-only (get-facility-compliance-level (facility-id (string-ascii 100)))
  (match (map-get? facility-registrations { facility-id: facility-id })
    facility-info
    (if (get is-certified facility-info)
      (some COMPLIANCE-GOOD)
      (some COMPLIANCE-NEEDS-IMPROVEMENT)
    )
    none
  )
)

;; title: inspection-records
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

