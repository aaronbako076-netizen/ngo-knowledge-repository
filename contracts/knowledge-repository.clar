;; NGO Knowledge Repository Smart Contract
;; A decentralized platform for storing and verifying educational resources, reports, and training materials

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-not-verifier (err u105))
(define-constant err-already-verified (err u106))
(define-constant err-document-flagged (err u107))
(define-constant err-invalid-status (err u108))

;; Data Variables
(define-data-var contract-admin principal contract-owner)
(define-data-var document-counter uint u0)
(define-data-var total-documents uint u0)
(define-data-var total-verified-documents uint u0)
(define-data-var platform-active bool true)

;; Data Maps

;; Store document details
(define-map documents
  { document-id: uint }
  {
    title: (string-ascii 256),
    description: (string-utf8 1024),
    content-hash: (string-ascii 128),
    category: (string-ascii 64),
    organization: (string-ascii 128),
    contributor: principal,
    verified: bool,
    verifier: (optional principal),
    flagged: bool,
    flag-reason: (optional (string-utf8 256)),
    submission-timestamp: uint,
    verification-timestamp: (optional uint),
    version: uint,
    downloads: uint,
    tags: (string-ascii 256)
  }
)

;; Track verifiers
(define-map verifiers principal bool)

;; Track organization documents
(define-map organization-documents
  { organization: (string-ascii 128), index: uint }
  { document-id: uint }
)

(define-map organization-doc-count (string-ascii 128) uint)

;; Track category documents
(define-map category-documents
  { category: (string-ascii 64), index: uint }
  { document-id: uint }
)

(define-map category-doc-count (string-ascii 64) uint)

;; Track contributor activity
(define-map contributor-stats
  principal
  {
    total-submissions: uint,
    verified-submissions: uint,
    last-submission: uint
  }
)

;; Track document versions
(define-map document-history
  { document-id: uint, version: uint }
  {
    content-hash: (string-ascii 128),
    updated-by: principal,
    update-timestamp: uint,
    update-reason: (string-utf8 256)
  }
)

;; Administrative Functions

(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-admin tx-sender)
    (map-set verifiers tx-sender true)
    (ok true)
  )
)

(define-public (update-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

(define-public (add-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (map-set verifiers verifier true)
    (ok true)
  )
)

(define-public (remove-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (map-delete verifiers verifier)
    (ok true)
  )
)

(define-public (toggle-platform-status)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (var-set platform-active (not (var-get platform-active)))
    (ok (var-get platform-active))
  )
)

;; Document Management Functions

(define-public (submit-document 
  (title (string-ascii 256))
  (description (string-utf8 1024))
  (content-hash (string-ascii 128))
  (category (string-ascii 64))
  (organization (string-ascii 128))
  (tags (string-ascii 256))
)
  (let
    (
      (new-doc-id (+ (var-get document-counter) u1))
      (org-count (default-to u0 (map-get? organization-doc-count organization)))
      (cat-count (default-to u0 (map-get? category-doc-count category)))
      (contributor-data (default-to 
        { total-submissions: u0, verified-submissions: u0, last-submission: u0 }
        (map-get? contributor-stats tx-sender)
      ))
    )
    (asserts! (var-get platform-active) err-unauthorized)
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> (len content-hash) u0) err-invalid-input)
    
    (map-set documents
      { document-id: new-doc-id }
      {
        title: title,
        description: description,
        content-hash: content-hash,
        category: category,
        organization: organization,
        contributor: tx-sender,
        verified: false,
        verifier: none,
        flagged: false,
        flag-reason: none,
        submission-timestamp: burn-block-height,
        verification-timestamp: none,
        version: u1,
        downloads: u0,
        tags: tags
      }
    )
    
    (map-set organization-documents
      { organization: organization, index: org-count }
      { document-id: new-doc-id }
    )
    (map-set organization-doc-count organization (+ org-count u1))
    
    (map-set category-documents
      { category: category, index: cat-count }
      { document-id: new-doc-id }
    )
    (map-set category-doc-count category (+ cat-count u1))
    
    (map-set contributor-stats tx-sender
      {
        total-submissions: (+ (get total-submissions contributor-data) u1),
        verified-submissions: (get verified-submissions contributor-data),
        last-submission: burn-block-height
      }
    )
    
    (var-set document-counter new-doc-id)
    (var-set total-documents (+ (var-get total-documents) u1))
    (ok new-doc-id)
  )
)

(define-public (update-document
  (document-id uint)
  (new-title (string-ascii 256))
  (new-description (string-utf8 1024))
  (new-content-hash (string-ascii 128))
  (new-tags (string-ascii 256))
  (update-reason (string-utf8 256))
)
  (let
    (
      (document (unwrap! (map-get? documents { document-id: document-id }) err-not-found))
      (current-version (get version document))
      (new-version (+ current-version u1))
    )
    (asserts! (is-eq tx-sender (get contributor document)) err-unauthorized)
    (asserts! (not (get flagged document)) err-document-flagged)
    (asserts! (> (len new-title) u0) err-invalid-input)
    
    (map-set document-history
      { document-id: document-id, version: current-version }
      {
        content-hash: (get content-hash document),
        updated-by: tx-sender,
        update-timestamp: burn-block-height,
        update-reason: update-reason
      }
    )
    
    (map-set documents
      { document-id: document-id }
      (merge document {
        title: new-title,
        description: new-description,
        content-hash: new-content-hash,
        tags: new-tags,
        version: new-version,
        verified: false,
        verifier: none,
        verification-timestamp: none
      })
    )
    
    (ok new-version)
  )
)

(define-public (verify-document (document-id uint))
  (let
    (
      (document (unwrap! (map-get? documents { document-id: document-id }) err-not-found))
      (contributor (get contributor document))
      (contributor-data (unwrap! (map-get? contributor-stats contributor) err-not-found))
    )
    (asserts! (default-to false (map-get? verifiers tx-sender)) err-not-verifier)
    (asserts! (not (get verified document)) err-already-verified)
    (asserts! (not (get flagged document)) err-document-flagged)
    
    (map-set documents
      { document-id: document-id }
      (merge document {
        verified: true,
        verifier: (some tx-sender),
        verification-timestamp: (some burn-block-height)
      })
    )
    
    (map-set contributor-stats contributor
      (merge contributor-data {
        verified-submissions: (+ (get verified-submissions contributor-data) u1)
      })
    )
    
    (var-set total-verified-documents (+ (var-get total-verified-documents) u1))
    (ok true)
  )
)

(define-public (flag-document (document-id uint) (reason (string-utf8 256)))
  (let
    (
      (document (unwrap! (map-get? documents { document-id: document-id }) err-not-found))
    )
    (asserts! (default-to false (map-get? verifiers tx-sender)) err-not-verifier)
    (asserts! (> (len reason) u0) err-invalid-input)
    
    (map-set documents
      { document-id: document-id }
      (merge document {
        flagged: true,
        flag-reason: (some reason)
      })
    )
    (ok true)
  )
)

(define-public (unflag-document (document-id uint))
  (let
    (
      (document (unwrap! (map-get? documents { document-id: document-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    
    (map-set documents
      { document-id: document-id }
      (merge document {
        flagged: false,
        flag-reason: none
      })
    )
    (ok true)
  )
)

(define-public (increment-download-count (document-id uint))
  (let
    (
      (document (unwrap! (map-get? documents { document-id: document-id }) err-not-found))
    )
    (asserts! (get verified document) err-invalid-status)
    
    (map-set documents
      { document-id: document-id }
      (merge document {
        downloads: (+ (get downloads document) u1)
      })
    )
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-document (document-id uint))
  (ok (map-get? documents { document-id: document-id }))
)

(define-read-only (get-document-history (document-id uint) (version uint))
  (ok (map-get? document-history { document-id: document-id, version: version }))
)

(define-read-only (get-admin)
  (ok (var-get contract-admin))
)

(define-read-only (is-verifier (address principal))
  (ok (default-to false (map-get? verifiers address)))
)

(define-read-only (get-total-documents)
  (ok (var-get total-documents))
)

(define-read-only (get-total-verified-documents)
  (ok (var-get total-verified-documents))
)

(define-read-only (is-platform-active)
  (ok (var-get platform-active))
)

(define-read-only (get-verification-status (document-id uint))
  (let
    (
      (document (unwrap! (map-get? documents { document-id: document-id }) err-not-found))
    )
    (ok {
      verified: (get verified document),
      verifier: (get verifier document),
      verification-timestamp: (get verification-timestamp document),
      flagged: (get flagged document)
    })
  )
)

(define-read-only (get-organization-document (organization (string-ascii 128)) (index uint))
  (ok (map-get? organization-documents { organization: organization, index: index }))
)

(define-read-only (get-organization-document-count (organization (string-ascii 128)))
  (ok (default-to u0 (map-get? organization-doc-count organization)))
)

(define-read-only (get-category-document (category (string-ascii 64)) (index uint))
  (ok (map-get? category-documents { category: category, index: index }))
)

(define-read-only (get-category-document-count (category (string-ascii 64)))
  (ok (default-to u0 (map-get? category-doc-count category)))
)

(define-read-only (get-contributor-stats (contributor principal))
  (ok (map-get? contributor-stats contributor))
)

(define-read-only (get-document-count)
  (ok (var-get document-counter))
)

(define-read-only (get-platform-stats)
  (ok {
    total-documents: (var-get total-documents),
    total-verified: (var-get total-verified-documents),
    active: (var-get platform-active),
    document-counter: (var-get document-counter)
  })
)

;; title: knowledge-repository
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

