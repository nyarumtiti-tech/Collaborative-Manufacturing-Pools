;; title: Collaborative-Manufacturing-Pools
;; version: 1.0.0
;; summary: Smart contract for SMEs to pool resources and share access to heavy machinery
;; description: A DAO-based system where small manufacturers can contribute funds to collectively purchase or rent expensive equipment

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-not-member (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-pool-not-active (err u106))
(define-constant err-booking-conflict (err u107))
(define-constant err-past-date (err u108))
(define-constant err-unauthorized (err u109))
(define-constant err-pool-full (err u110))
(define-constant max-reputation-score u1000)
(define-constant reputation-per-booking u10)
(define-constant reputation-per-contribution u5)
(define-constant high-reputation-threshold u500)
(define-constant discount-rate u10)

;; data vars
(define-data-var pool-nonce uint u0)
(define-data-var booking-nonce uint u0)
(define-data-var proposal-nonce uint u0)

;; data maps
(define-map pools 
    uint 
    {
        name: (string-ascii 100),
        description: (string-ascii 500),
        target-amount: uint,
        current-amount: uint,
        cost-per-hour: uint,
        max-members: uint,
        current-members: uint,
        creator: principal,
        active: bool,
        created-at: uint
    }
)

(define-map pool-members 
    {pool-id: uint, member: principal}
    {
        contribution: uint,
        join-date: uint,
        voting-power: uint
    }
)

(define-map machinery-bookings
    uint
    {
        pool-id: uint,
        member: principal,
        start-block: uint,
        duration-hours: uint,
        cost: uint,
        confirmed: bool,
        created-at: uint
    }
)

(define-map member-balances
    {pool-id: uint, member: principal}
    uint
)

(define-map pool-proposals
    uint
    {
        pool-id: uint,
        proposer: principal,
        description: (string-ascii 500),
        votes-for: uint,
        votes-against: uint,
        executed: bool,
        end-block: uint,
        created-at: uint
    }
)

(define-map member-votes
    {proposal-id: uint, voter: principal}
    bool
)

(define-map time-slots
    {pool-id: uint, start-block: uint}
    {
        booked-by: principal,
        duration: uint,
        booking-id: uint
    }
)

(define-map member-reputation
    {pool-id: uint, member: principal}
    {
        score: uint,
        bookings-completed: uint,
        contributions-made: uint,
        last-updated: uint
    }
)

;; public functions

(define-public (create-pool (name (string-ascii 100)) (description (string-ascii 500)) (target-amount uint) (cost-per-hour uint) (max-members uint))
    (let 
        (
            (pool-id (var-get pool-nonce))
        )
        (asserts! (> target-amount u0) err-invalid-amount)
        (asserts! (> cost-per-hour u0) err-invalid-amount)
        (asserts! (> max-members u0) err-invalid-amount)
        
        (map-set pools pool-id {
            name: name,
            description: description,
            target-amount: target-amount,
            current-amount: u0,
            cost-per-hour: cost-per-hour,
            max-members: max-members,
            current-members: u0,
            creator: tx-sender,
            active: false,
            created-at: stacks-block-height
        })
        
        (var-set pool-nonce (+ pool-id u1))
        (ok pool-id)
    )
)

(define-public (join-pool (pool-id uint) (contribution uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
            (existing-member (map-get? pool-members {pool-id: pool-id, member: tx-sender}))
        )
        (asserts! (is-none existing-member) err-already-exists)
        (asserts! (> contribution u0) err-invalid-amount)
        (asserts! (< (get current-members pool) (get max-members pool)) err-pool-full)
        
        (try! (stx-transfer? contribution tx-sender (as-contract tx-sender)))
        
        (map-set pool-members {pool-id: pool-id, member: tx-sender} {
            contribution: contribution,
            join-date: stacks-block-height,
            voting-power: contribution
        })
        
        (map-set member-balances {pool-id: pool-id, member: tx-sender} contribution)
        
        (let 
            (
                (new-amount (+ (get current-amount pool) contribution))
            )
            (map-set pools pool-id (merge pool {
                current-amount: new-amount,
                current-members: (+ (get current-members pool) u1),
                active: (>= new-amount (get target-amount pool))
            }))
        )
        
        (ok true)
    )
)

(define-public (contribute-to-pool (pool-id uint) (amount uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
            (member-info (unwrap! (map-get? pool-members {pool-id: pool-id, member: tx-sender}) err-not-member))
            (current-balance (default-to u0 (map-get? member-balances {pool-id: pool-id, member: tx-sender})))
        )
        (asserts! (> amount u0) err-invalid-amount)
        
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        (map-set member-balances {pool-id: pool-id, member: tx-sender} (+ current-balance amount))
        
        (map-set pool-members {pool-id: pool-id, member: tx-sender} (merge member-info {
            contribution: (+ (get contribution member-info) amount),
            voting-power: (+ (get voting-power member-info) amount)
        }))
        
        (increase-reputation pool-id tx-sender reputation-per-contribution u0 u1)
        
        (let 
            (
                (new-amount (+ (get current-amount pool) amount))
            )
            (map-set pools pool-id (merge pool {
                current-amount: new-amount,
                active: (>= new-amount (get target-amount pool))
            }))
        )
        
        (ok true)
    )
)

(define-public (book-machinery (pool-id uint) (start-block uint) (duration-hours uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
            (member-info (unwrap! (map-get? pool-members {pool-id: pool-id, member: tx-sender}) err-not-member))
            (booking-id (var-get booking-nonce))
            (base-cost (* duration-hours (get cost-per-hour pool)))
            (discounted-cost (calculate-discounted-cost pool-id tx-sender base-cost))
            (member-balance (default-to u0 (map-get? member-balances {pool-id: pool-id, member: tx-sender})))
            (existing-booking (map-get? time-slots {pool-id: pool-id, start-block: start-block}))
        )
        (asserts! (get active pool) err-pool-not-active)
        (asserts! (>= start-block stacks-block-height) err-past-date)
        (asserts! (> duration-hours u0) err-invalid-amount)
        (asserts! (>= member-balance discounted-cost) err-insufficient-funds)
        (asserts! (is-none existing-booking) err-booking-conflict)
        
        (map-set machinery-bookings booking-id {
            pool-id: pool-id,
            member: tx-sender,
            start-block: start-block,
            duration-hours: duration-hours,
            cost: discounted-cost,
            confirmed: true,
            created-at: stacks-block-height
        })
        
        (map-set time-slots {pool-id: pool-id, start-block: start-block} {
            booked-by: tx-sender,
            duration: duration-hours,
            booking-id: booking-id
        })
        
        (map-set member-balances {pool-id: pool-id, member: tx-sender} (- member-balance discounted-cost))
        
        (increase-reputation pool-id tx-sender reputation-per-booking u1 u0)
        
        (var-set booking-nonce (+ booking-id u1))
        (ok booking-id)
    )
)

(define-public (create-proposal (pool-id uint) (description (string-ascii 500)) (voting-period uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
            (member-info (unwrap! (map-get? pool-members {pool-id: pool-id, member: tx-sender}) err-not-member))
            (proposal-id (var-get proposal-nonce))
        )
        (asserts! (get active pool) err-pool-not-active)
        (asserts! (> voting-period u0) err-invalid-amount)
        
        (map-set pool-proposals proposal-id {
            pool-id: pool-id,
            proposer: tx-sender,
            description: description,
            votes-for: u0,
            votes-against: u0,
            executed: false,
            end-block: (+ stacks-block-height voting-period),
            created-at: stacks-block-height
        })
        
        (var-set proposal-nonce (+ proposal-id u1))
        (ok proposal-id)
    )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
    (let 
        (
            (proposal (unwrap! (map-get? pool-proposals proposal-id) err-not-found))
            (member-info (unwrap! (map-get? pool-members {pool-id: (get pool-id proposal), member: tx-sender}) err-not-member))
            (existing-vote (map-get? member-votes {proposal-id: proposal-id, voter: tx-sender}))
        )
        (asserts! (is-none existing-vote) err-already-exists)
        (asserts! (< stacks-block-height (get end-block proposal)) err-past-date)
        
        (map-set member-votes {proposal-id: proposal-id, voter: tx-sender} vote-for)
        
        (map-set pool-proposals proposal-id 
            (if vote-for
                (merge proposal {votes-for: (+ (get votes-for proposal) (get voting-power member-info))})
                (merge proposal {votes-against: (+ (get votes-against proposal) (get voting-power member-info))})
            )
        )
        
        (ok true)
    )
)

(define-public (withdraw-from-pool (pool-id uint) (amount uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
            (member-balance (default-to u0 (map-get? member-balances {pool-id: pool-id, member: tx-sender})))
        )
        (asserts! (is-some (map-get? pool-members {pool-id: pool-id, member: tx-sender})) err-not-member)
        (asserts! (>= member-balance amount) err-insufficient-funds)
        (asserts! (> amount u0) err-invalid-amount)
        
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        
        (map-set member-balances {pool-id: pool-id, member: tx-sender} (- member-balance amount))
        
        (ok true)
    )
)

(define-public (cancel-booking (booking-id uint))
    (let 
        (
            (booking (unwrap! (map-get? machinery-bookings booking-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get member booking)) err-unauthorized)
        (asserts! (> (get start-block booking) stacks-block-height) err-past-date)
        
        (let 
            (
                (refund-amount (get cost booking))
                (current-balance (default-to u0 (map-get? member-balances {pool-id: (get pool-id booking), member: tx-sender})))
            )
            (map-set member-balances {pool-id: (get pool-id booking), member: tx-sender} (+ current-balance refund-amount))
            (map-delete time-slots {pool-id: (get pool-id booking), start-block: (get start-block booking)})
        )
        
        (map-delete machinery-bookings booking-id)
        (ok true)
    )
)

;; read only functions

(define-read-only (get-pool (pool-id uint))
    (map-get? pools pool-id)
)

(define-read-only (get-member-info (pool-id uint) (member principal))
    (map-get? pool-members {pool-id: pool-id, member: member})
)

(define-read-only (get-member-balance (pool-id uint) (member principal))
    (default-to u0 (map-get? member-balances {pool-id: pool-id, member: member}))
)

(define-read-only (get-booking (booking-id uint))
    (map-get? machinery-bookings booking-id)
)

(define-read-only (get-proposal (proposal-id uint))
    (map-get? pool-proposals proposal-id)
)

(define-read-only (get-member-vote (proposal-id uint) (voter principal))
    (map-get? member-votes {proposal-id: proposal-id, voter: voter})
)

(define-read-only (calculate-booking-cost (pool-id uint) (duration-hours uint))
    (match (map-get? pools pool-id)
        pool (* duration-hours (get cost-per-hour pool))
        u0
    )
)

(define-read-only (is-pool-member (pool-id uint) (member principal))
    (is-some (map-get? pool-members {pool-id: pool-id, member: member}))
)

(define-read-only (get-pool-utilization (pool-id uint))
    (match (map-get? pools pool-id)
        pool (if (> (get target-amount pool) u0)
                (/ (* (get current-amount pool) u100) (get target-amount pool))
                u0)
        u0
    )
)

(define-read-only (is-time-slot-available (pool-id uint) (start-block uint))
    (is-none (map-get? time-slots {pool-id: pool-id, start-block: start-block}))
)

(define-read-only (get-time-slot (pool-id uint) (start-block uint))
    (map-get? time-slots {pool-id: pool-id, start-block: start-block})
)

(define-read-only (get-total-pools)
    (var-get pool-nonce)
)

(define-read-only (get-total-bookings)
    (var-get booking-nonce)
)

(define-read-only (get-total-proposals)
    (var-get proposal-nonce)
)

(define-read-only (get-pool-stats (pool-id uint))
    (match (map-get? pools pool-id)
        pool (some {
            funding-progress: (if (> (get target-amount pool) u0)
                                (/ (* (get current-amount pool) u100) (get target-amount pool))
                                u0),
            members-count: (get current-members pool),
            capacity-used: (if (> (get max-members pool) u0)
                            (/ (* (get current-members pool) u100) (get max-members pool))
                            u0),
            is-active: (get active pool)
        })
        none
    )
)

(define-read-only (get-member-contribution-percentage (pool-id uint) (member principal))
    (match (map-get? pools pool-id)
        pool 
        (match (map-get? pool-members {pool-id: pool-id, member: member})
            member-info
            (if (> (get current-amount pool) u0)
                (/ (* (get contribution member-info) u100) (get current-amount pool))
                u0)
            u0)
        u0
    )
)

(define-read-only (can-afford-booking (pool-id uint) (member principal) (duration-hours uint))
    (let 
        (
            (cost (calculate-booking-cost pool-id duration-hours))
            (balance (get-member-balance pool-id member))
        )
        (>= balance cost)
    )
)

;; governance functions

(define-public (execute-proposal (proposal-id uint))
    (let 
        (
            (proposal (unwrap! (map-get? pool-proposals proposal-id) err-not-found))
            (pool (unwrap! (map-get? pools (get pool-id proposal)) err-not-found))
        )
        (asserts! (>= stacks-block-height (get end-block proposal)) err-past-date)
        (asserts! (not (get executed proposal)) err-already-exists)
        (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-unauthorized)
        
        (map-set pool-proposals proposal-id (merge proposal {executed: true}))
        (ok true)
    )
)

(define-public (emergency-pause-pool (pool-id uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
        )
        (asserts! (or (is-eq tx-sender (get creator pool)) (is-eq tx-sender contract-owner)) err-unauthorized)
        
        (map-set pools pool-id (merge pool {active: false}))
        (ok true)
    )
)

(define-public (reactivate-pool (pool-id uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
        )
        (asserts! (or (is-eq tx-sender (get creator pool)) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (>= (get current-amount pool) (get target-amount pool)) err-insufficient-funds)
        
        (map-set pools pool-id (merge pool {active: true}))
        (ok true)
    )
)

;; utility functions

(define-public (bulk-book-slots (pool-id uint) (start-blocks (list 10 uint)) (duration uint))
    (let 
        (
            (pool (unwrap! (map-get? pools pool-id) err-not-found))
            (cost-per-booking (* duration (get cost-per-hour pool)))
            (total-cost (* (len start-blocks) cost-per-booking))
            (member-balance (get-member-balance pool-id tx-sender))
        )
        (asserts! (get active pool) err-pool-not-active)
        (asserts! (is-pool-member pool-id tx-sender) err-not-member)
        (asserts! (>= member-balance total-cost) err-insufficient-funds)
        
        (let 
            (
                (result (fold process-bulk-booking start-blocks {pool-id: pool-id, duration: duration, cost: cost-per-booking, success: true}))
            )
            (if (get success result)
                (ok true)
                (err u107)
            )
        )
    )
)

(define-private (process-bulk-booking (start-block uint) (context {pool-id: uint, duration: uint, cost: uint, success: bool}))
    (if (get success context)
        (match (map-get? time-slots {pool-id: (get pool-id context), start-block: start-block})
            existing-slot {pool-id: (get pool-id context), duration: (get duration context), cost: (get cost context), success: false}
            (let 
                (
                    (booking-id (var-get booking-nonce))
                )
                (map-set machinery-bookings booking-id {
                    pool-id: (get pool-id context),
                    member: tx-sender,
                    start-block: start-block,
                    duration-hours: (get duration context),
                    cost: (get cost context),
                    confirmed: true,
                    created-at: stacks-block-height
                })
                (map-set time-slots {pool-id: (get pool-id context), start-block: start-block} {
                    booked-by: tx-sender,
                    duration: (get duration context),
                    booking-id: booking-id
                })
                (var-set booking-nonce (+ booking-id u1))
                context
            )
        )
        context
    )
)

(define-read-only (get-available-balance (pool-id uint))
    (match (map-get? pools pool-id)
        pool (get current-amount pool)
        u0
    )
)

(define-private (increase-reputation (pool-id uint) (member principal) (points uint) (bookings uint) (contributions uint))
    (let 
        (
            (current-rep (default-to {score: u0, bookings-completed: u0, contributions-made: u0, last-updated: u0} 
                         (map-get? member-reputation {pool-id: pool-id, member: member})))
            (new-score (if (< (+ (get score current-rep) points) max-reputation-score)
                          (+ (get score current-rep) points)
                          max-reputation-score))
        )
        (map-set member-reputation {pool-id: pool-id, member: member} {
            score: new-score,
            bookings-completed: (+ (get bookings-completed current-rep) bookings),
            contributions-made: (+ (get contributions-made current-rep) contributions),
            last-updated: stacks-block-height
        })
        true
    )
)

(define-read-only (get-member-reputation (pool-id uint) (member principal))
    (default-to {score: u0, bookings-completed: u0, contributions-made: u0, last-updated: u0}
                (map-get? member-reputation {pool-id: pool-id, member: member}))
)

(define-read-only (calculate-discounted-cost (pool-id uint) (member principal) (base-cost uint))
    (let 
        (
            (reputation (get-member-reputation pool-id member))
            (rep-score (get score reputation))
        )
        (if (>= rep-score high-reputation-threshold)
            (- base-cost (/ (* base-cost discount-rate) u100))
            base-cost)
    )
)

(define-read-only (get-reputation-tier (pool-id uint) (member principal))
    (let 
        (
            (reputation (get-member-reputation pool-id member))
            (score (get score reputation))
        )
        (if (>= score u800)
            "elite"
            (if (>= score u500)
                "high"
                (if (>= score u200)
                    "medium"
                    "low")))
    )
)

(define-read-only (is-high-reputation-member (pool-id uint) (member principal))
    (>= (get score (get-member-reputation pool-id member)) high-reputation-threshold)
)
