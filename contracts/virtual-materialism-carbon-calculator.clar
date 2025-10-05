;; Virtual Materialism Carbon Calculator
;; Measures the environmental impact of digital hoarding and NFT collections
;; Implements carbon credit mechanisms and sustainability metrics

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_ASSET_NOT_FOUND (err u404))
(define-constant ERR_INSUFFICIENT_BALANCE (err u403))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_CALCULATION_FAILED (err u500))

;; Carbon footprint calculation constants (in grams CO2)
(define-constant BASE_STORAGE_CARBON u10) ;; 10g CO2 per MB per year
(define-constant NFT_MINTING_CARBON u1500) ;; 1.5kg CO2 per NFT mint
(define-constant TRANSACTION_CARBON u35) ;; 35g CO2 per transaction
(define-constant VALIDATION_CARBON u5) ;; 5g CO2 per validation

;; Data structures
(define-map digital-assets 
    { asset-id: uint }
    {
        owner: principal,
        asset-type: (string-ascii 50),
        size-mb: uint,
        carbon-footprint: uint,
        creation-timestamp: uint,
        last-updated: uint,
        metadata-hash: (buff 32)
    }
)

(define-map carbon-credits
    { user: principal }
    {
        total-credits: uint,
        used-credits: uint,
        last-purchase: uint,
        reputation-score: uint
    }
)

(define-map sustainability-metrics
    { user: principal, metric-type: (string-ascii 30) }
    {
        value: uint,
        timestamp: uint,
        period: uint
    }
)

(define-map nft-collections
    { collection-id: uint }
    {
        creator: principal,
        name: (string-ascii 100),
        total-items: uint,
        total-carbon: uint,
        average-size: uint,
        creation-date: uint
    }
)

;; Data variables
(define-data-var next-asset-id uint u1)
(define-data-var next-collection-id uint u1)
(define-data-var total-carbon-calculated uint u0)
(define-data-var carbon-credit-price uint u100) ;; 100 microSTX per credit
(define-data-var total-users uint u0)

;; Private functions
(define-private (calculate-storage-carbon (size-mb uint) (days-stored uint))
    (* (* size-mb BASE_STORAGE_CARBON) (/ days-stored u365))
)

(define-private (calculate-nft-carbon (collection-size uint))
    (+ NFT_MINTING_CARBON (* collection-size TRANSACTION_CARBON))
)

(define-private (get-current-timestamp)
    u1000
)

(define-private (validate-asset-data (asset-type (string-ascii 50)) (size-mb uint))
    (and 
        (> (len asset-type) u0)
        (> size-mb u0)
        (<= size-mb u1000000) ;; Max 1TB
    )
)

(define-private (update-user-reputation (user principal) (carbon-saved uint))
    (let 
        (
            (current-credits (default-to 
                { total-credits: u0, used-credits: u0, last-purchase: u0, reputation-score: u0 }
                (map-get? carbon-credits { user: user })
            ))
            (new-reputation (+ (get reputation-score current-credits) (/ carbon-saved u100)))
        )
        (map-set carbon-credits { user: user }
            (merge current-credits { reputation-score: new-reputation })
        )
    )
)

;; Public functions
(define-public (register-digital-asset 
    (asset-type (string-ascii 50)) 
    (size-mb uint) 
    (metadata-hash (buff 32))
)
    (let 
        (
            (asset-id (var-get next-asset-id))
            (current-time (get-current-timestamp))
            (carbon-footprint (calculate-storage-carbon size-mb u365))
        )
        (asserts! (validate-asset-data asset-type size-mb) ERR_INVALID_INPUT)
        (asserts! (is-none (map-get? digital-assets { asset-id: asset-id })) ERR_ALREADY_EXISTS)
        
        (map-set digital-assets { asset-id: asset-id }
            {
                owner: tx-sender,
                asset-type: asset-type,
                size-mb: size-mb,
                carbon-footprint: carbon-footprint,
                creation-timestamp: current-time,
                last-updated: current-time,
                metadata-hash: metadata-hash
            }
        )
        
        (var-set next-asset-id (+ asset-id u1))
        (var-set total-carbon-calculated (+ (var-get total-carbon-calculated) carbon-footprint))
        
        (ok asset-id)
    )
)

(define-public (create-nft-collection 
    (name (string-ascii 100)) 
    (total-items uint)
    (average-size uint)
)
    (let 
        (
            (collection-id (var-get next-collection-id))
            (total-carbon (calculate-nft-carbon total-items))
            (current-time (get-current-timestamp))
        )
        (asserts! (> (len name) u0) ERR_INVALID_INPUT)
        (asserts! (> total-items u0) ERR_INVALID_INPUT)
        (asserts! (> average-size u0) ERR_INVALID_INPUT)
        
        (map-set nft-collections { collection-id: collection-id }
            {
                creator: tx-sender,
                name: name,
                total-items: total-items,
                total-carbon: total-carbon,
                average-size: average-size,
                creation-date: current-time
            }
        )
        
        (var-set next-collection-id (+ collection-id u1))
        (var-set total-carbon-calculated (+ (var-get total-carbon-calculated) total-carbon))
        
        (ok collection-id)
    )
)

(define-public (purchase-carbon-credits (amount uint))
    (let 
        (
            (cost (* amount (var-get carbon-credit-price)))
            (current-credits (default-to 
                { total-credits: u0, used-credits: u0, last-purchase: u0, reputation-score: u0 }
                (map-get? carbon-credits { user: tx-sender })
            ))
            (current-time (get-current-timestamp))
        )
        (asserts! (> amount u0) ERR_INVALID_INPUT)
        
        ;; In a real implementation, this would handle STX payment
        (map-set carbon-credits { user: tx-sender }
            {
                total-credits: (+ (get total-credits current-credits) amount),
                used-credits: (get used-credits current-credits),
                last-purchase: current-time,
                reputation-score: (get reputation-score current-credits)
            }
        )
        
        (ok amount)
    )
)

(define-public (offset-carbon-footprint (asset-id uint) (credits-to-use uint))
    (let 
        (
            (asset-data (unwrap! (map-get? digital-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND))
            (user-credits (unwrap! (map-get? carbon-credits { user: tx-sender }) ERR_INSUFFICIENT_BALANCE))
            (available-credits (- (get total-credits user-credits) (get used-credits user-credits)))
        )
        (asserts! (is-eq (get owner asset-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (>= available-credits credits-to-use) ERR_INSUFFICIENT_BALANCE)
        
        (map-set carbon-credits { user: tx-sender }
            (merge user-credits { used-credits: (+ (get used-credits user-credits) credits-to-use) })
        )
        
        (update-user-reputation tx-sender (* credits-to-use u100))
        
        (ok credits-to-use)
    )
)

(define-public (update-sustainability-metric 
    (metric-type (string-ascii 30)) 
    (value uint) 
    (period uint)
)
    (let 
        (
            (current-time (get-current-timestamp))
        )
        (asserts! (> (len metric-type) u0) ERR_INVALID_INPUT)
        (asserts! (> value u0) ERR_INVALID_INPUT)
        
        (map-set sustainability-metrics 
            { user: tx-sender, metric-type: metric-type }
            {
                value: value,
                timestamp: current-time,
                period: period
            }
        )
        
        (ok true)
    )
)

;; Read-only functions
(define-read-only (get-asset-details (asset-id uint))
    (map-get? digital-assets { asset-id: asset-id })
)

(define-read-only (get-user-carbon-credits (user principal))
    (map-get? carbon-credits { user: user })
)

(define-read-only (get-collection-details (collection-id uint))
    (map-get? nft-collections { collection-id: collection-id })
)

(define-read-only (get-sustainability-metric (user principal) (metric-type (string-ascii 30)))
    (map-get? sustainability-metrics { user: user, metric-type: metric-type })
)

(define-read-only (get-contract-stats)
    {
        total-assets: (- (var-get next-asset-id) u1),
        total-collections: (- (var-get next-collection-id) u1),
        total-carbon-calculated: (var-get total-carbon-calculated),
        carbon-credit-price: (var-get carbon-credit-price),
        total-users: (var-get total-users)
    }
)

(define-read-only (estimate-storage-cost (size-mb uint) (days uint))
    (calculate-storage-carbon size-mb days)
)

(define-read-only (estimate-nft-collection-cost (items uint))
    (calculate-nft-carbon items)
)
