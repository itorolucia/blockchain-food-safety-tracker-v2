;; Batch Registry Smart Contract
;; Records and manages food batch information including origins and safety certifications

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-BATCH-NOT-FOUND (err u101))
(define-constant ERR-BATCH-EXISTS (err u102))
(define-constant ERR-INVALID-PRODUCER (err u103))
(define-constant ERR-INVALID-BATCH-ID (err u104))
(define-constant ERR-INVALID-QUANTITY (err u105))
(define-constant ERR-INVALID-QUALITY-SCORE (err u106))
(define-constant ERR-INVALID-CERTIFICATION (err u107))
(define-constant ERR-BATCH-EXPIRED (err u108))
(define-constant ERR-INSUFFICIENT-PRIVILEGES (err u109))
(define-constant ERR-INVALID-STATUS (err u110))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Batch status constants
(define-constant STATUS-REGISTERED u1)
(define-constant STATUS-IN-TRANSIT u2)
(define-constant STATUS-DELIVERED u3)
(define-constant STATUS-RECALLED u4)

;; Data structures
(define-map batches
  { batch-id: (string-ascii 50) }
  {
    producer: principal,
    product-type: (string-ascii 100),
    origin-location: (string-ascii 200),
    production-date: uint,
    expiry-date: uint,
    quantity: uint,
    quality-score: uint,
    safety-certification: (string-ascii 100),
    certifying-authority: principal,
    batch-status: uint,
    registration-block: uint,
    last-updated: uint
  }
)

(define-map producer-registrations
  { producer: principal }
  {
    company-name: (string-ascii 200),
    license-number: (string-ascii 100),
    registration-date: uint,
    is-active: bool,
    total-batches: uint
  }
)

(define-map certifying-authorities
  { authority: principal }
  {
    authority-name: (string-ascii 200),
    license-type: (string-ascii 100),
    registration-date: uint,
    is-authorized: bool,
    total-certifications: uint
  }
)

(define-map batch-transfers
  { batch-id: (string-ascii 50), transfer-id: uint }
  {
    from-address: principal,
    to-address: principal,
    transfer-date: uint,
    location: (string-ascii 200),
    temperature: int,
    humidity: uint
  }
)

;; Data variables for counters
(define-data-var total-batches uint u0)
(define-data-var total-producers uint u0)
(define-data-var total-authorities uint u0)
(define-data-var transfer-counter uint u0)

;; Admin functions
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; Producer registration functions
(define-public (register-producer (company-name (string-ascii 200)) (license-number (string-ascii 100)))
  (let ((existing-producer (map-get? producer-registrations { producer: tx-sender })))
    (asserts! (is-none existing-producer) ERR-BATCH-EXISTS)
    (asserts! (> (len company-name) u0) ERR-INVALID-PRODUCER)
    (asserts! (> (len license-number) u0) ERR-INVALID-PRODUCER)
    
    (map-set producer-registrations
      { producer: tx-sender }
      {
        company-name: company-name,
        license-number: license-number,
        registration-date: stacks-block-height,
        is-active: true,
        total-batches: u0
      }
    )
    (var-set total-producers (+ (var-get total-producers) u1))
    (ok true)
  )
)

(define-public (register-certifying-authority (authority-name (string-ascii 200)) (license-type (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (asserts! (> (len authority-name) u0) ERR-INVALID-CERTIFICATION)
    (asserts! (> (len license-type) u0) ERR-INVALID-CERTIFICATION)
    
    (map-set certifying-authorities
      { authority: tx-sender }
      {
        authority-name: authority-name,
        license-type: license-type,
        registration-date: stacks-block-height,
        is-authorized: true,
        total-certifications: u0
      }
    )
    (var-set total-authorities (+ (var-get total-authorities) u1))
    (ok true)
  )
)

;; Batch management functions
(define-public (register-batch 
    (batch-id (string-ascii 50))
    (product-type (string-ascii 100))
    (origin-location (string-ascii 200))
    (production-date uint)
    (expiry-date uint)
    (quantity uint)
    (quality-score uint)
    (safety-certification (string-ascii 100))
    (certifying-authority principal)
  )
  (let ((existing-batch (map-get? batches { batch-id: batch-id }))
        (producer-info (map-get? producer-registrations { producer: tx-sender }))
        (authority-info (map-get? certifying-authorities { authority: certifying-authority })))
    
    ;; Validations
    (asserts! (is-none existing-batch) ERR-BATCH-EXISTS)
    (asserts! (is-some producer-info) ERR-INVALID-PRODUCER)
    (asserts! (get is-active (unwrap! producer-info ERR-INVALID-PRODUCER)) ERR-INVALID-PRODUCER)
    (asserts! (is-some authority-info) ERR-INVALID-CERTIFICATION)
    (asserts! (get is-authorized (unwrap! authority-info ERR-INVALID-CERTIFICATION)) ERR-INVALID-CERTIFICATION)
    (asserts! (> (len batch-id) u0) ERR-INVALID-BATCH-ID)
    (asserts! (> quantity u0) ERR-INVALID-QUANTITY)
    (asserts! (<= quality-score u100) ERR-INVALID-QUALITY-SCORE)
    (asserts! (> expiry-date production-date) ERR-BATCH-EXPIRED)
    (asserts! (> expiry-date stacks-block-height) ERR-BATCH-EXPIRED)
    
    ;; Register the batch
    (map-set batches
      { batch-id: batch-id }
      {
        producer: tx-sender,
        product-type: product-type,
        origin-location: origin-location,
        production-date: production-date,
        expiry-date: expiry-date,
        quantity: quantity,
        quality-score: quality-score,
        safety-certification: safety-certification,
        certifying-authority: certifying-authority,
        batch-status: STATUS-REGISTERED,
        registration-block: stacks-block-height,
        last-updated: stacks-block-height
      }
    )
    
    ;; Update counters
    (var-set total-batches (+ (var-get total-batches) u1))
    (map-set producer-registrations
      { producer: tx-sender }
      (merge (unwrap! producer-info ERR-INVALID-PRODUCER)
             { total-batches: (+ (get total-batches (unwrap! producer-info ERR-INVALID-PRODUCER)) u1) })
    )
    
    (ok true)
  )
)

(define-public (update-batch-status (batch-id (string-ascii 50)) (new-status uint))
  (let ((batch-info (map-get? batches { batch-id: batch-id })))
    (asserts! (is-some batch-info) ERR-BATCH-NOT-FOUND)
    (asserts! (is-eq tx-sender (get producer (unwrap! batch-info ERR-BATCH-NOT-FOUND))) ERR-UNAUTHORIZED)
    (asserts! (<= new-status STATUS-RECALLED) ERR-INVALID-STATUS)
    (asserts! (>= new-status STATUS-REGISTERED) ERR-INVALID-STATUS)
    
    (map-set batches
      { batch-id: batch-id }
      (merge (unwrap! batch-info ERR-BATCH-NOT-FOUND)
             { 
               batch-status: new-status,
               last-updated: stacks-block-height
             })
    )
    (ok true)
  )
)

(define-public (record-batch-transfer
    (batch-id (string-ascii 50))
    (to-address principal)
    (location (string-ascii 200))
    (temperature int)
    (humidity uint)
  )
  (let ((batch-info (map-get? batches { batch-id: batch-id }))
        (transfer-id (var-get transfer-counter)))
    
    (asserts! (is-some batch-info) ERR-BATCH-NOT-FOUND)
    (asserts! (is-eq tx-sender (get producer (unwrap! batch-info ERR-BATCH-NOT-FOUND))) ERR-UNAUTHORIZED)
    
    (map-set batch-transfers
      { batch-id: batch-id, transfer-id: transfer-id }
      {
        from-address: tx-sender,
        to-address: to-address,
        transfer-date: stacks-block-height,
        location: location,
        temperature: temperature,
        humidity: humidity
      }
    )
    
    (var-set transfer-counter (+ transfer-id u1))
    (update-batch-status batch-id STATUS-IN-TRANSIT)
  )
)

;; Read-only functions
(define-read-only (get-batch-info (batch-id (string-ascii 50)))
  (map-get? batches { batch-id: batch-id })
)

(define-read-only (get-producer-info (producer principal))
  (map-get? producer-registrations { producer: producer })
)

(define-read-only (get-authority-info (authority principal))
  (map-get? certifying-authorities { authority: authority })
)

(define-read-only (get-transfer-info (batch-id (string-ascii 50)) (transfer-id uint))
  (map-get? batch-transfers { batch-id: batch-id, transfer-id: transfer-id })
)

(define-read-only (get-contract-stats)
  {
    total-batches: (var-get total-batches),
    total-producers: (var-get total-producers),
    total-authorities: (var-get total-authorities),
    total-transfers: (var-get transfer-counter),
    contract-owner: (var-get contract-owner)
  }
)

(define-read-only (is-batch-valid (batch-id (string-ascii 50)))
  (match (map-get? batches { batch-id: batch-id })
    batch-info (< stacks-block-height (get expiry-date batch-info))
    false
  )
)

(define-read-only (get-batch-status (batch-id (string-ascii 50)))
  (match (map-get? batches { batch-id: batch-id })
    batch-info (some (get batch-status batch-info))
    none
  )
)

(define-read-only (verify-certification (batch-id (string-ascii 50)) (authority principal))
  (match (map-get? batches { batch-id: batch-id })
    batch-info (is-eq (get certifying-authority batch-info) authority)
    false
  )
)

;; title: batch-registry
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

