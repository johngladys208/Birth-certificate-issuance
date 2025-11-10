;; Birth Certificate Manager
;; Manages birth registrations, hospital reports, certificate generation, and amendments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-not-hospital (err u105))
(define-constant err-already-approved (err u106))
(define-constant err-not-approved (err u107))
(define-constant err-invalid-status (err u108))

;; Data Variables
(define-data-var next-birth-id uint u1)
(define-data-var next-certificate-id uint u1)
(define-data-var next-amendment-id uint u1)

;; Data Maps
(define-map birth-records
    uint
    {
        child-name: (string-ascii 100),
        birth-date: uint,
        birth-location: (string-ascii 100),
        mother-name: (string-ascii 100),
        father-name: (string-ascii 100),
        hospital-id: (optional uint),
        registered-by: principal,
        registration-date: uint,
        status: (string-ascii 20)
    }
)

(define-map certificates
    uint
    {
        birth-id: uint,
        certificate-number: (string-ascii 50),
        issue-date: uint,
        issued-by: principal,
        is-valid: bool
    }
)

(define-map amendments
    uint
    {
        birth-id: uint,
        amendment-type: (string-ascii 50),
        old-value: (string-ascii 200),
        new-value: (string-ascii 200),
        requested-by: principal,
        request-date: uint,
        approved-by: (optional principal),
        approval-date: (optional uint),
        status: (string-ascii 20)
    }
)

(define-map hospitals
    uint
    {
        name: (string-ascii 100),
        location: (string-ascii 100),
        license-number: (string-ascii 50),
        authorized-by: principal,
        is-active: bool
    }
)

(define-map hospital-principals
    principal
    uint
)

(define-map birth-to-certificate
    uint
    uint
)

(define-map certificate-to-birth
    uint
    uint
)

(define-map user-births
    principal
    (list 50 uint)
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-hospital (hospital-id uint))
    (match (map-get? hospitals hospital-id)
        hospital (and (get is-active hospital) 
                     (is-some (map-get? hospital-principals tx-sender)))
        false
    )
)

(define-private (generate-certificate-number (cert-id uint))
    "CERT"
)

;; Public Functions - Hospital Management
(define-public (register-hospital (name (string-ascii 100)) 
                                   (location (string-ascii 100))
                                   (license-number (string-ascii 50)))
    (let
        (
            (hospital-id (var-get next-birth-id))
        )
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (> (len name) u0) err-invalid-data)
        (asserts! (> (len license-number) u0) err-invalid-data)
        
        (map-set hospitals hospital-id
            {
                name: name,
                location: location,
                license-number: license-number,
                authorized-by: tx-sender,
                is-active: true
            }
        )
        
        (var-set next-birth-id (+ hospital-id u1))
        (ok hospital-id)
    )
)

(define-public (authorize-hospital-principal (hospital-id uint) (hospital-principal principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (is-some (map-get? hospitals hospital-id)) err-not-found)
        
        (map-set hospital-principals hospital-principal hospital-id)
        (ok true)
    )
)

;; Public Functions - Birth Registration
(define-public (register-birth (child-name (string-ascii 100))
                               (birth-date uint)
                               (birth-location (string-ascii 100))
                               (mother-name (string-ascii 100))
                               (father-name (string-ascii 100))
                               (hospital-id (optional uint)))
    (let
        (
            (birth-id (var-get next-birth-id))
        )
        (asserts! (> (len child-name) u0) err-invalid-data)
        (asserts! (> birth-date u0) err-invalid-data)
        (asserts! (> (len mother-name) u0) err-invalid-data)
        
        (map-set birth-records birth-id
            {
                child-name: child-name,
                birth-date: birth-date,
                birth-location: birth-location,
                mother-name: mother-name,
                father-name: father-name,
                hospital-id: hospital-id,
                registered-by: tx-sender,
                registration-date: block-height,
                status: "pending"
            }
        )
        
        (map-set user-births tx-sender 
            (unwrap-panic (as-max-len? 
                (append (default-to (list) (map-get? user-births tx-sender)) birth-id) 
                u50))
        )
        
        (var-set next-birth-id (+ birth-id u1))
        (ok birth-id)
    )
)

(define-public (submit-hospital-report (child-name (string-ascii 100))
                                        (birth-date uint)
                                        (birth-location (string-ascii 100))
                                        (mother-name (string-ascii 100))
                                        (father-name (string-ascii 100)))
    (let
        (
            (hospital-id (unwrap! (map-get? hospital-principals tx-sender) err-not-hospital))
            (birth-id (var-get next-birth-id))
        )
        (asserts! (is-authorized-hospital hospital-id) err-unauthorized)
        (asserts! (> (len child-name) u0) err-invalid-data)
        
        (map-set birth-records birth-id
            {
                child-name: child-name,
                birth-date: birth-date,
                birth-location: birth-location,
                mother-name: mother-name,
                father-name: father-name,
                hospital-id: (some hospital-id),
                registered-by: tx-sender,
                registration-date: block-height,
                status: "hospital-verified"
            }
        )
        
        (var-set next-birth-id (+ birth-id u1))
        (ok birth-id)
    )
)

;; Public Functions - Certificate Generation
(define-public (approve-registration (birth-id uint))
    (let
        (
            (birth-record (unwrap! (map-get? birth-records birth-id) err-not-found))
        )
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (is-eq (get status birth-record) "pending") err-invalid-status)
        
        (map-set birth-records birth-id
            (merge birth-record { status: "approved" })
        )
        
        (ok true)
    )
)

(define-public (generate-certificate (birth-id uint))
    (let
        (
            (birth-record (unwrap! (map-get? birth-records birth-id) err-not-found))
            (certificate-id (var-get next-certificate-id))
            (cert-number (generate-certificate-number certificate-id))
        )
        (asserts! (or (is-contract-owner) 
                     (is-eq tx-sender (get registered-by birth-record)))
                 err-unauthorized)
        (asserts! (or (is-eq (get status birth-record) "approved")
                     (is-eq (get status birth-record) "hospital-verified"))
                 err-not-approved)
        (asserts! (is-none (map-get? birth-to-certificate birth-id)) err-already-exists)
        
        (map-set certificates certificate-id
            {
                birth-id: birth-id,
                certificate-number: cert-number,
                issue-date: block-height,
                issued-by: tx-sender,
                is-valid: true
            }
        )
        
        (map-set birth-to-certificate birth-id certificate-id)
        (map-set certificate-to-birth certificate-id birth-id)
        
        (var-set next-certificate-id (+ certificate-id u1))
        (ok certificate-id)
    )
)

;; Public Functions - Amendment Processing
(define-public (request-amendment (birth-id uint)
                                   (amendment-type (string-ascii 50))
                                   (old-value (string-ascii 200))
                                   (new-value (string-ascii 200)))
    (let
        (
            (amendment-id (var-get next-amendment-id))
            (birth-record (unwrap! (map-get? birth-records birth-id) err-not-found))
        )
        (asserts! (> (len amendment-type) u0) err-invalid-data)
        (asserts! (> (len new-value) u0) err-invalid-data)
        
        (map-set amendments amendment-id
            {
                birth-id: birth-id,
                amendment-type: amendment-type,
                old-value: old-value,
                new-value: new-value,
                requested-by: tx-sender,
                request-date: block-height,
                approved-by: none,
                approval-date: none,
                status: "pending"
            }
        )
        
        (var-set next-amendment-id (+ amendment-id u1))
        (ok amendment-id)
    )
)

(define-public (approve-amendment (amendment-id uint))
    (let
        (
            (amendment (unwrap! (map-get? amendments amendment-id) err-not-found))
        )
        (asserts! (is-contract-owner) err-owner-only)
        (asserts! (is-eq (get status amendment) "pending") err-already-approved)
        
        (map-set amendments amendment-id
            (merge amendment 
                {
                    approved-by: (some tx-sender),
                    approval-date: (some block-height),
                    status: "approved"
                }
            )
        )
        
        (ok true)
    )
)

;; Read Only Functions
(define-read-only (get-birth-record (birth-id uint))
    (ok (map-get? birth-records birth-id))
)

(define-read-only (get-certificate (certificate-id uint))
    (ok (map-get? certificates certificate-id))
)

(define-read-only (get-certificate-by-birth (birth-id uint))
    (match (map-get? birth-to-certificate birth-id)
        cert-id (ok (map-get? certificates cert-id))
        (ok none)
    )
)

(define-read-only (verify-certificate (certificate-id uint))
    (match (map-get? certificates certificate-id)
        certificate (ok (get is-valid certificate))
        (ok false)
    )
)

(define-read-only (get-amendment (amendment-id uint))
    (ok (map-get? amendments amendment-id))
)

(define-read-only (get-hospital (hospital-id uint))
    (ok (map-get? hospitals hospital-id))
)

(define-read-only (get-user-births (user principal))
    (ok (map-get? user-births user))
)

(define-read-only (get-next-birth-id)
    (ok (var-get next-birth-id))
)

(define-read-only (get-next-certificate-id)
    (ok (var-get next-certificate-id))
)

