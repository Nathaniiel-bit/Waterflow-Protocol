;; --------------------------------------------------------
;; WaterFlow Protocol - Decentralized Water Credit System
;; Author: Your Name
;; License: MIT
;; --------------------------------------------------------

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_VERIFIED (err u102))
(define-constant ERR_UPDATE_FAILED (err u103))
(define-constant ERR_INVALID_INPUT (err u104))

;; --------------------------------------------------------
;; Data Maps and Variables
;; --------------------------------------------------------
(define-data-var water-usage-counter uint u0)
(define-map water-usage-records
  uint
  {
    user: principal,
    usage-litres: uint,
    conserved-litres: uint,
    verified: bool,
    reward: uint
  }
)

(define-map verifier-registry principal bool)

(define-data-var contract-owner (optional principal) none)

(define-fungible-token water-credit)

;; --------------------------------------------------------
;; User Functions
;; --------------------------------------------------------

;; Fixed submit-water-record: removed incorrect asserts on map-set/var-set which don't return booleans
(define-public (submit-water-record (usage-litres uint) (conserved-litres uint))
  (begin
    ;; Basic validation: conserved litres cannot exceed usage
    (asserts! (<= conserved-litres usage-litres) ERR_INVALID_INPUT)
    (let ((record-id (+ (var-get water-usage-counter) u1))
          (reward (* conserved-litres u1))) ;; 1 credit per litre saved
      (begin
        (map-set water-usage-records record-id
          {
            user: tx-sender,
            usage-litres: usage-litres,
            conserved-litres: conserved-litres,
            verified: false,
            reward: reward
          })
        (var-set water-usage-counter record-id)
        (ok (tuple (record-id record-id) (status "submitted")))
      )
    )
  )
)

;; --------------------------------------------------------
;; Verifier Management
;; Fixed register-verifier: removed incorrect asserts on map-set
(define-public (register-verifier (verifier principal))
  (let ((owner (var-get contract-owner)))
    (begin
      ;; If owner is not set, the first caller becomes the contract owner.
      (if (is-none owner)
          (var-set contract-owner (some tx-sender))
          (asserts! (is-eq tx-sender (unwrap-panic owner)) ERR_UNAUTHORIZED)
      )
      (map-set verifier-registry verifier true)
      (ok "Verifier registered successfully")
    )
  )
)

;; Fixed verify-water-record: ft-mint? requires token name, amount, and recipient
(define-public (verify-water-record (record-id uint))
  (let ((record (map-get? water-usage-records record-id)))
    (begin
      (asserts! (default-to false (map-get? verifier-registry tx-sender)) ERR_UNAUTHORIZED)
      (asserts! (is-some record) ERR_NOT_FOUND)
      (let ((data (unwrap-panic record)))
        (if (not (get verified data))
            (begin
              (map-set water-usage-records record-id
                {
                  user: (get user data),
                  usage-litres: (get usage-litres data),
                  conserved-litres: (get conserved-litres data),
                  verified: true,
                  reward: (get reward data)
                })
              (unwrap-panic (ft-mint? water-credit (get reward data) (get user data)))
              (ok (tuple (verified true) (credits (get reward data))))
            )
            ;; Return error directly instead of wrapping in (err ...) to fix type mismatch
            ERR_ALREADY_VERIFIED
        )
      )
    )
  )
)

;; --------------------------------------------------------
;; View Functions

(define-read-only (get-water-record (record-id uint))
  (map-get? water-usage-records record-id)
)

(define-read-only (is-verifier (account principal))
  (default-to false (map-get? verifier-registry account))
)
