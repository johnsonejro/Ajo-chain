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

;; Public function: Make contribution for current round
(define-public (contribute (group-id uint))
    (let (
            (group (unwrap! (map-get? groups group-id) ERR-NOT-FOUND))
            (member-info (unwrap!
                (map-get? group-members {
                    group-id: group-id,
                    member: tx-sender,
                })
                ERR-NOT-MEMBER
            ))
        )
        (asserts! (is-eq (get status group) GROUP-STATUS-ACTIVE)
            ERR-GROUP-NOT-ACTIVE
        )
        (asserts! (not (get has-received-payout member-info))
            ERR-ALREADY-RECEIVED-PAYOUT
        )
        (asserts!
            (< (get last-contribution-round member-info)
                (get current-round group)
            )
            ERR-ALREADY-CONTRIBUTED
        )

        ;; Check if we're within the contribution window for this round
        (let ((blocks-since-round-start (- stacks-block-height (get round-start-block group))))
            (asserts! (< blocks-since-round-start CONTRIBUTION-WINDOW)
                ERR-CONTRIBUTION-NOT-DUE
            )
        )

        ;; Transfer contribution amount to contract
        (try! (stx-transfer? (get contribution-amount group) tx-sender
            (as-contract tx-sender)
        ))

        ;; Record contribution
        (map-set round-contributions {
            group-id: group-id,
            round: (get current-round group),
            member: tx-sender,
        } {
            amount: (get contribution-amount group),
            contributed-at: stacks-block-height,
        })

        ;; Update member info
        (map-set group-members {
            group-id: group-id,
            member: tx-sender,
        }
            (merge member-info {
                total-contributed: (+ (get total-contributed member-info)
                    (get contribution-amount group)
                ),
                last-contribution-round: (get current-round group),
            })
        )

        ;; Update group total pool
        (map-set groups group-id
            (merge group { total-pool: (+ (get total-pool group) (get contribution-amount group)) })
        )

        (ok true)
    )
)

;; Public function: Trigger payout for current round
(define-public (trigger-payout (group-id uint))
    (let (
            (group (unwrap! (map-get? groups group-id) ERR-NOT-FOUND))
            (current-round (get current-round group))
            (total-members (get current-members group))
        )
        (asserts! (is-eq (get status group) GROUP-STATUS-ACTIVE)
            ERR-GROUP-NOT-ACTIVE
        )

        ;; Check if enough time has passed since round start
        (let ((blocks-since-round-start (- stacks-block-height (get round-start-block group))))
            (asserts! (>= blocks-since-round-start CONTRIBUTION-WINDOW)
                ERR-ROUND-NOT-READY
            )
        )

        ;; Check if we have minimum contributions
        (asserts!
            (>= (get total-pool group)
                (/ (* (get contribution-amount group) total-members) u2)
            )
            ERR-INSUFFICIENT-CONTRIBUTIONS
        )

        ;; Simple deterministic selection: use round number modulo total members
        ;; This ensures each member gets exactly one payout in order
        (let (
                (selected-index (mod (- current-round u1) total-members))
                (selected-member (unwrap!
                    (map-get? group-member-list {
                        group-id: group-id,
                        index: selected-index,
                    })
                    ERR-NO-ELIGIBLE-MEMBERS
                ))
                (member-info (unwrap!
                    (map-get? group-members {
                        group-id: group-id,
                        member: selected-member,
                    })
                    ERR-NOT-FOUND
                ))
            )
            ;; Verify member hasn't received payout yet
            (asserts! (not (get has-received-payout member-info))
                ERR-ALREADY-RECEIVED-PAYOUT
            )

            ;; Calculate payout amount with fee deduction
            (let (
                    (total-payout (get total-pool group))
                    (contract-fee (/ (* total-payout (var-get contract-fee-rate)) u10000))
                    (net-payout (- total-payout contract-fee))
                )
                ;; Transfer net payout to selected member
                (try! (as-contract (stx-transfer? net-payout tx-sender selected-member)))

                ;; Transfer fee to contract owner
                (if (> contract-fee u0)
                    (try! (as-contract (stx-transfer? contract-fee tx-sender CONTRACT-OWNER)))
                    true
                )

                ;; Record payout
                (map-set payouts {
                    group-id: group-id,
                    round: current-round,
                } {
                    recipient: selected-member,
                    amount: net-payout,
                    paid-at: stacks-block-height,
                })

                ;; Mark member as having received payout
                (map-set group-members {
                    group-id: group-id,
                    member: selected-member,
                }
                    (merge member-info { has-received-payout: true })
                )

                ;; Check completion - if we've done as many rounds as members, we're done
                (if (>= current-round total-members)
                    ;; Group completed
                    (map-set groups group-id
                        (merge group {
                            current-round: (+ current-round u1),
                            total-pool: u0,
                            status: GROUP-STATUS-COMPLETED,
                        })
                    )
                    ;; Continue to next round
                    (map-set groups group-id
                        (merge group {
                            current-round: (+ current-round u1),
                            total-pool: u0,
                            round-start-block: stacks-block-height,
                        })
                    )
                )

                (ok selected-member)
            )
        )
    )
)

;; Read-only function: Get group information
(define-read-only (get-group-info (group-id uint))
    (map-get? groups group-id)
)

;; Read-only function: Get member status in a group
(define-read-only (get-member-status
        (group-id uint)
        (member principal)
    )
    (map-get? group-members {
        group-id: group-id,
        member: member,
    })
)

;; Read-only function: Get payout information for a round
(define-read-only (get-payout-info
        (group-id uint)
        (round uint)
    )
    (map-get? payouts {
        group-id: group-id,
        round: round,
    })
)

;; Read-only function: Get contribution for specific round and member
(define-read-only (get-contribution-info
        (group-id uint)
        (round uint)
        (member principal)
    )
    (map-get? round-contributions {
        group-id: group-id,
        round: round,
        member: member,
    })
)

;; Read-only function: Get next payout amount (after fees)
(define-read-only (get-next-payout-amount (group-id uint))
    (let ((group (map-get? groups group-id)))
        (match group
            group-info (let (
                    (total-amount (* (get contribution-amount group-info)
                        (get current-members group-info)
                    ))
                    (fee (/ (* total-amount (var-get contract-fee-rate)) u10000))
                )
                (- total-amount fee)
            )
            u0
        )
    )
)

;; Read-only function: Check if member is eligible for next payout
(define-read-only (is-eligible-for-payout
        (group-id uint)
        (member principal)
    )
    (let ((member-info (map-get? group-members {
            group-id: group-id,
            member: member,
        })))
        (match member-info
            info (not (get has-received-payout info))
            false
        )
    )
)

;; Read-only function: Get total number of groups
(define-read-only (get-total-groups)
    (- (var-get next-group-id) u1)
)

;; Read-only function: Get group member by index
(define-read-only (get-group-member-by-index
        (group-id uint)
        (index uint)
    )
    (map-get? group-member-list {
        group-id: group-id,
        index: index,
    })
)

;; Read-only function: Check if round is ready for payout
(define-read-only (is-round-ready-for-payout (group-id uint))
    (let ((group (map-get? groups group-id)))
        (match group
            group-info (and
                (is-eq (get status group-info) GROUP-STATUS-ACTIVE)
                (>= (- stacks-block-height (get round-start-block group-info))
                    CONTRIBUTION-WINDOW
                )
                (>= (get total-pool group-info)
                    (/
                        (* (get contribution-amount group-info)
                            (get current-members group-info)
                        )
                        u2
                    ))
            )
            false
        )
    )
)

;; Read-only function: Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-groups: (get-total-groups),
        contract-fee-rate: (var-get contract-fee-rate),
        max-group-size: MAX-GROUP-SIZE,
        min-group-size: MIN-GROUP-SIZE,
        blocks-per-week: BLOCKS-PER-WEEK,
        contribution-window: CONTRIBUTION-WINDOW,
    }
)

;; Read-only function: Get eligible members count for a group (simplified)
(define-read-only (get-eligible-members-count (group-id uint))
    (let ((group (map-get? groups group-id)))
        (match group
            group-info (let (
                    (total-members (get current-members group-info))
                    (current-round (get current-round group-info))
                )
                ;; Simple approximation: total members minus current round (assuming one payout per round)
                (if (>= current-round total-members)
                    u0
                    (- total-members (- current-round u1))
                )
            )
            u0
        )
    )
)

;; Administrative function: Update contract fee rate (only owner)
(define-public (update-fee-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-rate u1000) ERR-INVALID-AMOUNT) ;; Max 10% fee
        (var-set contract-fee-rate new-rate)
        (ok true)
    )
)

;; Emergency function: Pause/unpause group (only owner)
(define-public (emergency-pause-group (group-id uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (let ((group (unwrap! (map-get? groups group-id) ERR-NOT-FOUND)))
            (asserts! (not (is-eq (get status group) GROUP-STATUS-COMPLETED))
                ERR-GROUP-COMPLETED
            )
            (map-set groups group-id
                (merge group { status: GROUP-STATUS-COMPLETED })
            )
            (ok true)
        )
    )
)
