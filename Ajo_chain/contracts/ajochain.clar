;; title: ajochain
;; version: 2.0.0
;; summary: Blockchain-based rotating savings group (tontine) smart contract
;; description: Participants contribute fixed amounts weekly. A smart contract locks funds 
;;              and randomly selects one unpaid participant each round to receive the total pot.
;;              This continues until all participants have received one payout.

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-EXISTS (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-GROUP-FULL (err u104))
(define-constant ERR-ALREADY-MEMBER (err u105))
(define-constant ERR-NOT-MEMBER (err u106))
(define-constant ERR-INSUFFICIENT-BALANCE (err u107))
(define-constant ERR-GROUP-NOT-ACTIVE (err u108))
(define-constant ERR-CONTRIBUTION-NOT-DUE (err u109))
(define-constant ERR-ALREADY-CONTRIBUTED (err u110))
(define-constant ERR-ALREADY-RECEIVED-PAYOUT (err u111))
(define-constant ERR-NO-ELIGIBLE-MEMBERS (err u112))
(define-constant ERR-GROUP-COMPLETED (err u113))
(define-constant ERR-INSUFFICIENT-CONTRIBUTIONS (err u114))
(define-constant ERR-ROUND-NOT-READY (err u115))
(define-constant ERR-MINIMUM-MEMBERS-NOT-MET (err u116))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Group status constants
(define-constant GROUP-STATUS-CREATED u0)
(define-constant GROUP-STATUS-ACTIVE u1)
(define-constant GROUP-STATUS-COMPLETED u2)

;; Maximum and minimum group sizes
(define-constant MAX-GROUP-SIZE u50)
(define-constant MIN-GROUP-SIZE u3)

;; Contribution timing constants (in blocks)
(define-constant BLOCKS-PER-WEEK u1008) ;; ~7 days at 10min per block
(define-constant CONTRIBUTION-WINDOW u144) ;; ~24 hours window to contribute

;; Data variables
(define-data-var next-group-id uint u1)
(define-data-var contract-fee-rate uint u50) ;; 0.5% fee (50/10000)

;; Group data structure
(define-map groups
    uint
    {
        creator: principal,
        contribution-amount: uint,
        max-members: uint,
        current-members: uint,
        total-pool: uint,
        current-round: uint,
        status: uint,
        created-at: uint,
        round-start-block: uint,
        total-rounds: uint,
    }
)

;; Group members mapping
(define-map group-members
    {
        group-id: uint,
        member: principal,
    }
    {
        joined-at: uint,
        has-received-payout: bool,
        total-contributed: uint,
        last-contribution-round: uint,
        member-index: uint,
    }
)

;; Round contributions tracking
(define-map round-contributions
    {
        group-id: uint,
        round: uint,
        member: principal,
    }
    {
        amount: uint,
        contributed-at: uint,
    }
)

;; Group member list (for iteration)
(define-map group-member-list
    {
        group-id: uint,
        index: uint,
    }
    principal
)

;; Payout history
(define-map payouts
    {
        group-id: uint,
        round: uint,
    }
    {
        recipient: principal,
        amount: uint,
        paid-at: uint,
    }
)

;; Public function: Create a new tontine group
(define-public (create-group
        (contribution-amount uint)
        (max-members uint)
    )
    (let ((group-id (var-get next-group-id)))
        (asserts! (> contribution-amount u0) ERR-INVALID-AMOUNT)
        (asserts!
            (and (>= max-members MIN-GROUP-SIZE) (<= max-members MAX-GROUP-SIZE))
            ERR-INVALID-AMOUNT
        )

        (map-set groups group-id {
            creator: tx-sender,
            contribution-amount: contribution-amount,
            max-members: max-members,
            current-members: u0,
            total-pool: u0,
            current-round: u1,
            status: GROUP-STATUS-CREATED,
            created-at: stacks-block-height,
            round-start-block: u0,
            total-rounds: max-members,
        })

        (var-set next-group-id (+ group-id u1))
        (ok group-id)
    )
)

;; Public function: Join a group
(define-public (join-group (group-id uint))
    (let ((group (unwrap! (map-get? groups group-id) ERR-NOT-FOUND)))
        (asserts! (is-eq (get status group) GROUP-STATUS-CREATED)
            ERR-GROUP-NOT-ACTIVE
        )
        (asserts! (< (get current-members group) (get max-members group))
            ERR-GROUP-FULL
        )
        (asserts!
            (is-none (map-get? group-members {
                group-id: group-id,
                member: tx-sender,
            }))
            ERR-ALREADY-MEMBER
        )

        (let ((member-index (get current-members group)))
            ;; Add member to group
            (map-set group-members {
                group-id: group-id,
                member: tx-sender,
            } {
                joined-at: stacks-block-height,
                has-received-payout: false,
                total-contributed: u0,
                last-contribution-round: u0,
                member-index: member-index,
            })

            ;; Add to member list for iteration
            (map-set group-member-list {
                group-id: group-id,
                index: member-index,
            }
                tx-sender
            )

            ;; Update group member count and activate if full
            (let ((new-member-count (+ (get current-members group) u1)))
                (if (>= new-member-count MIN-GROUP-SIZE)
                    (map-set groups group-id
                        (merge group {
                            current-members: new-member-count,
                            status: GROUP-STATUS-ACTIVE,
                            round-start-block: stacks-block-height,
                        })
                    )
                    (map-set groups group-id
                        (merge group { current-members: new-member-count })
                    )
                )
            )
        )

        (ok true)
    )
)
