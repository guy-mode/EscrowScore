;; title: EscrowScore
;; version: 1.0.0
;; summary: Escrow agent reputation contract
;; description: Measures transaction completion rates, dispute resolution fairness,
;;              and fund handling security with time-locked scoring

;; ============================================
;; CONSTANTS
;; ============================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-AGENT-NOT-FOUND (err u101))
(define-constant ERR-AGENT-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-SCORE (err u103))
(define-constant ERR-ESCROW-NOT-FOUND (err u104))
(define-constant ERR-ESCROW-ALREADY-EXISTS (err u105))
(define-constant ERR-ESCROW-NOT-ACTIVE (err u106))
(define-constant ERR-SCORE-LOCKED (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))
(define-constant ERR-INVALID-PARTICIPANT (err u109))
(define-constant ERR-DISPUTE-EXISTS (err u110))
(define-constant ERR-NO-DISPUTE (err u111))

;; Score parameters
(define-constant MAX-SCORE u1000)
(define-constant INITIAL-SCORE u500)
(define-constant SCORE-LOCK-PERIOD u144) ;; ~24 hours in blocks (10 min avg block time)

;; Escrow status
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-COMPLETED u2)
(define-constant STATUS-DISPUTED u3)
(define-constant STATUS-RESOLVED u4)
(define-constant STATUS-CANCELLED u5)

;; Dispute resolution outcomes
(define-constant RESOLUTION-BUYER-FAVORED u1)
(define-constant RESOLUTION-SELLER-FAVORED u2)
(define-constant RESOLUTION-SPLIT u3)

;; ============================================
;; DATA VARIABLES
;; ============================================

;; Counter for escrow IDs
(define-data-var escrow-id-nonce uint u0)

;; ============================================
;; DATA MAPS
;; ============================================

;; Escrow agent profiles
(define-map agents
    { agent: principal }
    {
        registered-at: uint,
        total-transactions: uint,
        completed-transactions: uint,
        disputed-transactions: uint,
        resolved-disputes: uint,
        fair-resolutions: uint,  ;; Resolutions deemed fair by both parties
        total-funds-handled: uint,
        security-incidents: uint,
        reputation-score: uint,
        score-last-updated: uint,
        is-active: bool
    }
)

;; Escrow transactions
(define-map escrows
    { escrow-id: uint }
    {
        agent: principal,
        buyer: principal,
        seller: principal,
        amount: uint,
        created-at: uint,
        status: uint,
        has-dispute: bool,
        dispute-filed-at: uint,
        resolution-outcome: uint,
        completed-at: uint
    }
)

;; Score history for time-locked scoring
(define-map score-history
    { agent: principal, block-height: uint }
    {
        score: uint,
        reason: (string-ascii 50)
    }
)

;; Feedback from transaction participants
(define-map transaction-feedback
    { escrow-id: uint, from: principal }
    {
        rating: uint,  ;; 1-5 rating
        was-fair: bool,
        submitted-at: uint
    }
)

;; ============================================
;; PRIVATE FUNCTIONS
;; ============================================

;; Calculate completion rate (scaled by 100 for precision)
(define-private (calculate-completion-rate (completed uint) (total uint))
    (if (is-eq total u0)
        u0
        (/ (* completed u100) total)
    )
)

;; Calculate dispute fairness rate (scaled by 100)
(define-private (calculate-fairness-rate (fair uint) (resolved uint))
    (if (is-eq resolved u0)
        u100  ;; No disputes = 100% fair by default
        (/ (* fair u100) resolved)
    )
)

;; Calculate security score based on incidents vs total funds handled
(define-private (calculate-security-score (incidents uint) (total-funds uint))
    (if (is-eq incidents u0)
        u100
        (if (> incidents u10)
            u0
            (- u100 (* incidents u10))
        )
    )
)

;; Calculate composite reputation score
(define-private (calculate-reputation-score (completion-rate uint) (fairness-rate uint) (security-score uint))
    (let
        (
            ;; Weighted average: completion 40%, fairness 35%, security 25%
            (weighted-score (+
                (/ (* completion-rate u40) u100)
                (/ (* fairness-rate u35) u100)
                (/ (* security-score u25) u100)
            ))
            ;; Scale to MAX-SCORE
            (final-score (/ (* weighted-score MAX-SCORE) u100))
        )
        (if (> final-score MAX-SCORE)
            MAX-SCORE
            final-score
        )
    )
)

;; ============================================
;; PUBLIC FUNCTIONS
;; ============================================

;; Register a new escrow agent
(define-public (register-agent)
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? agents { agent: caller })) ERR-AGENT-ALREADY-EXISTS)
        (ok (map-set agents
            { agent: caller }
            {
                registered-at: stacks-block-height,
                total-transactions: u0,
                completed-transactions: u0,
                disputed-transactions: u0,
                resolved-disputes: u0,
                fair-resolutions: u0,
                total-funds-handled: u0,
                security-incidents: u0,
                reputation-score: INITIAL-SCORE,
                score-last-updated: stacks-block-height,
                is-active: true
            }
        ))
    )
)

;; Create a new escrow transaction
(define-public (create-escrow (buyer principal) (seller principal) (amount uint))
    (let
        (
            (agent tx-sender)
            (new-escrow-id (+ (var-get escrow-id-nonce) u1))
            (agent-data (unwrap! (map-get? agents { agent: agent }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (get is-active agent-data) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (and (not (is-eq buyer seller)) (not (is-eq buyer agent)) (not (is-eq seller agent))) ERR-INVALID-PARTICIPANT)

        ;; Create the escrow
        (map-set escrows
            { escrow-id: new-escrow-id }
            {
                agent: agent,
                buyer: buyer,
                seller: seller,
                amount: amount,
                created-at: stacks-block-height,
                status: STATUS-ACTIVE,
                has-dispute: false,
                dispute-filed-at: u0,
                resolution-outcome: u0,
                completed-at: u0
            }
        )

        ;; Update agent statistics
        (map-set agents
            { agent: agent }
            (merge agent-data {
                total-transactions: (+ (get total-transactions agent-data) u1),
                total-funds-handled: (+ (get total-funds-handled agent-data) amount)
            })
        )

        ;; Increment nonce
        (var-set escrow-id-nonce new-escrow-id)
        (ok new-escrow-id)
    )
)

;; Complete an escrow transaction successfully
(define-public (complete-escrow (escrow-id uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (agent (get agent escrow-data))
            (agent-data (unwrap! (map-get? agents { agent: agent }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender agent) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-ACTIVE) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (not (get has-dispute escrow-data)) ERR-DISPUTE-EXISTS)

        ;; Update escrow status
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-COMPLETED,
                completed-at: stacks-block-height
            })
        )

        ;; Update agent statistics and recalculate score
        (let
            (
                (new-completed (+ (get completed-transactions agent-data) u1))
                (total-txs (get total-transactions agent-data))
                (completion-rate (calculate-completion-rate new-completed total-txs))
                (fairness-rate (calculate-fairness-rate (get fair-resolutions agent-data) (get resolved-disputes agent-data)))
                (security-score (calculate-security-score (get security-incidents agent-data) (get total-funds-handled agent-data)))
                (new-score (calculate-reputation-score completion-rate fairness-rate security-score))
            )
            (map-set agents
                { agent: agent }
                (merge agent-data {
                    completed-transactions: new-completed,
                    reputation-score: new-score,
                    score-last-updated: stacks-block-height
                })
            )

            ;; Record score history
            (map-set score-history
                { agent: agent, block-height: stacks-block-height }
                { score: new-score, reason: "escrow-completed" }
            )
        )
        (ok true)
    )
)

;; File a dispute on an escrow
(define-public (file-dispute (escrow-id uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (agent (get agent escrow-data))
            (agent-data (unwrap! (map-get? agents { agent: agent }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender (get buyer escrow-data)) (is-eq tx-sender (get seller escrow-data))) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-ACTIVE) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (not (get has-dispute escrow-data)) ERR-DISPUTE-EXISTS)

        ;; Update escrow with dispute
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-DISPUTED,
                has-dispute: true,
                dispute-filed-at: stacks-block-height
            })
        )

        ;; Update agent dispute count
        (map-set agents
            { agent: agent }
            (merge agent-data {
                disputed-transactions: (+ (get disputed-transactions agent-data) u1)
            })
        )
        (ok true)
    )
)

;; Resolve a dispute
(define-public (resolve-dispute (escrow-id uint) (resolution uint))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (agent (get agent escrow-data))
            (agent-data (unwrap! (map-get? agents { agent: agent }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender agent) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status escrow-data) STATUS-DISPUTED) ERR-NO-DISPUTE)
        (asserts! (or (is-eq resolution RESOLUTION-BUYER-FAVORED)
                      (is-eq resolution RESOLUTION-SELLER-FAVORED)
                      (is-eq resolution RESOLUTION-SPLIT)) ERR-INVALID-SCORE)

        ;; Update escrow
        (map-set escrows
            { escrow-id: escrow-id }
            (merge escrow-data {
                status: STATUS-RESOLVED,
                resolution-outcome: resolution,
                completed-at: stacks-block-height
            })
        )

        ;; Update agent resolved disputes
        (let
            (
                (new-resolved (+ (get resolved-disputes agent-data) u1))
                (completion-rate (calculate-completion-rate (get completed-transactions agent-data) (get total-transactions agent-data)))
                (fairness-rate (calculate-fairness-rate (get fair-resolutions agent-data) new-resolved))
                (security-score (calculate-security-score (get security-incidents agent-data) (get total-funds-handled agent-data)))
                (new-score (calculate-reputation-score completion-rate fairness-rate security-score))
            )
            (map-set agents
                { agent: agent }
                (merge agent-data {
                    resolved-disputes: new-resolved,
                    reputation-score: new-score,
                    score-last-updated: stacks-block-height
                })
            )

            ;; Record score history
            (map-set score-history
                { agent: agent, block-height: stacks-block-height }
                { score: new-score, reason: "dispute-resolved" }
            )
        )
        (ok true)
    )
)

;; Submit feedback on a resolved transaction
(define-public (submit-feedback (escrow-id uint) (rating uint) (was-fair bool))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
            (caller tx-sender)
            (agent (get agent escrow-data))
            (agent-data (unwrap! (map-get? agents { agent: agent }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (or (is-eq caller (get buyer escrow-data)) (is-eq caller (get seller escrow-data))) ERR-NOT-AUTHORIZED)
        (asserts! (or (is-eq (get status escrow-data) STATUS-COMPLETED)
                      (is-eq (get status escrow-data) STATUS-RESOLVED)) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-SCORE)

        ;; Record feedback
        (map-set transaction-feedback
            { escrow-id: escrow-id, from: caller }
            {
                rating: rating,
                was-fair: was-fair,
                submitted-at: stacks-block-height
            }
        )

        ;; If marked as fair and this was a disputed transaction, update fair resolutions
        (if (and was-fair (get has-dispute escrow-data))
            (let
                (
                    (new-fair (+ (get fair-resolutions agent-data) u1))
                    (completion-rate (calculate-completion-rate (get completed-transactions agent-data) (get total-transactions agent-data)))
                    (fairness-rate (calculate-fairness-rate new-fair (get resolved-disputes agent-data)))
                    (security-score (calculate-security-score (get security-incidents agent-data) (get total-funds-handled agent-data)))
                    (new-score (calculate-reputation-score completion-rate fairness-rate security-score))
                )
                (map-set agents
                    { agent: agent }
                    (merge agent-data {
                        fair-resolutions: new-fair,
                        reputation-score: new-score,
                        score-last-updated: stacks-block-height
                    })
                )
                (map-set score-history
                    { agent: agent, block-height: stacks-block-height }
                    { score: new-score, reason: "fair-feedback-received" }
                )
                (ok true)
            )
            (ok true)
        )
    )
)

;; Report a security incident (contract owner only)
(define-public (report-security-incident (agent-principal principal))
    (let
        (
            (agent-data (unwrap! (map-get? agents { agent: agent-principal }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        (let
            (
                (new-incidents (+ (get security-incidents agent-data) u1))
                (completion-rate (calculate-completion-rate (get completed-transactions agent-data) (get total-transactions agent-data)))
                (fairness-rate (calculate-fairness-rate (get fair-resolutions agent-data) (get resolved-disputes agent-data)))
                (security-score (calculate-security-score new-incidents (get total-funds-handled agent-data)))
                (new-score (calculate-reputation-score completion-rate fairness-rate security-score))
            )
            (map-set agents
                { agent: agent-principal }
                (merge agent-data {
                    security-incidents: new-incidents,
                    reputation-score: new-score,
                    score-last-updated: stacks-block-height
                })
            )

            ;; Record score history
            (map-set score-history
                { agent: agent-principal, block-height: stacks-block-height }
                { score: new-score, reason: "security-incident-reported" }
            )
        )
        (ok true)
    )
)

;; Deactivate an agent (self or contract owner)
(define-public (deactivate-agent (agent-principal principal))
    (let
        (
            (agent-data (unwrap! (map-get? agents { agent: agent-principal }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender agent-principal) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)

        (ok (map-set agents
            { agent: agent-principal }
            (merge agent-data { is-active: false })
        ))
    )
)

;; Reactivate an agent (contract owner only)
(define-public (reactivate-agent (agent-principal principal))
    (let
        (
            (agent-data (unwrap! (map-get? agents { agent: agent-principal }) ERR-AGENT-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        (ok (map-set agents
            { agent: agent-principal }
            (merge agent-data { is-active: true })
        ))
    )
)

;; ============================================
;; READ-ONLY FUNCTIONS
;; ============================================

;; Get agent profile
(define-read-only (get-agent (agent-principal principal))
    (map-get? agents { agent: agent-principal })
)

;; Get agent reputation score
(define-read-only (get-reputation-score (agent-principal principal))
    (match (map-get? agents { agent: agent-principal })
        agent-data (ok (get reputation-score agent-data))
        ERR-AGENT-NOT-FOUND
    )
)

;; Get time-locked score (returns score from SCORE-LOCK-PERIOD blocks ago if available)
(define-read-only (get-locked-score (agent-principal principal))
    (let
        (
            (lock-block (if (> stacks-block-height SCORE-LOCK-PERIOD)
                           (- stacks-block-height SCORE-LOCK-PERIOD)
                           u0))
        )
        (match (map-get? score-history { agent: agent-principal, block-height: lock-block })
            history-data (ok (get score history-data))
            (match (map-get? agents { agent: agent-principal })
                agent-data (ok (get reputation-score agent-data))
                ERR-AGENT-NOT-FOUND
            )
        )
    )
)

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
    (map-get? escrows { escrow-id: escrow-id })
)

;; Get transaction feedback
(define-read-only (get-feedback (escrow-id uint) (from principal))
    (map-get? transaction-feedback { escrow-id: escrow-id, from: from })
)

;; Get agent statistics
(define-read-only (get-agent-stats (agent-principal principal))
    (match (map-get? agents { agent: agent-principal })
        agent-data (ok {
            completion-rate: (calculate-completion-rate
                (get completed-transactions agent-data)
                (get total-transactions agent-data)),
            fairness-rate: (calculate-fairness-rate
                (get fair-resolutions agent-data)
                (get resolved-disputes agent-data)),
            security-score: (calculate-security-score
                (get security-incidents agent-data)
                (get total-funds-handled agent-data)),
            total-transactions: (get total-transactions agent-data),
            disputed-transactions: (get disputed-transactions agent-data),
            reputation-score: (get reputation-score agent-data)
        })
        ERR-AGENT-NOT-FOUND
    )
)

;; Check if score is within lock period
(define-read-only (is-score-locked (agent-principal principal))
    (match (map-get? agents { agent: agent-principal })
        agent-data (ok (< (- stacks-block-height (get score-last-updated agent-data)) SCORE-LOCK-PERIOD))
        ERR-AGENT-NOT-FOUND
    )
)

;; Get score history at specific block
(define-read-only (get-score-at-block (agent-principal principal) (target-block uint))
    (map-get? score-history { agent: agent-principal, block-height: target-block })
)

;; Get current escrow ID nonce
(define-read-only (get-escrow-nonce)
    (var-get escrow-id-nonce)
)

;; Check if agent is registered and active
(define-read-only (is-agent-active (agent-principal principal))
    (match (map-get? agents { agent: agent-principal })
        agent-data (get is-active agent-data)
        false
    )
)
