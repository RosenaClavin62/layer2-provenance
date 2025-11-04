;; provenance-governor
;; Governance logic and proposal lifecycle for provenance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-proposal-not-found (err u102))
(define-constant err-invalid-proposal (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-voting-closed (err u105))
(define-constant err-proposal-not-passed (err u106))
(define-constant err-already-executed (err u107))
(define-constant err-insufficient-tokens (err u108))

;; Proposal status constants
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-passed u3)
(define-constant status-rejected u4)
(define-constant status-executed u5)
(define-constant status-cancelled u6)

;; Data Variables
(define-data-var proposal-counter uint u0)
(define-data-var voting-period uint u1440) ;; ~10 days in blocks
(define-data-var quorum-threshold uint u1000) ;; 10% in basis points
(define-data-var approval-threshold uint u5100) ;; 51% in basis points
(define-data-var proposal-deposit uint u1000) ;; minimum tokens to create proposal

;; Data Maps
(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 128),
    description: (string-ascii 512),
    status: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    execution-data: (optional (buff 256))
  }
)

(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote-for: bool,
    voting-power: uint,
    voted-at: uint
  }
)

(define-map user-voting-power
  { user: principal }
  { power: uint }
)

(define-map proposal-creators
  { creator: principal }
  { proposal-ids: (list 50 uint) }
)

(define-map governance-members
  { member: principal }
  {
    active: bool,
    joined-at: uint,
    proposals-created: uint,
    votes-cast: uint
  }
)

;; Governance Member Management
(define-public (add-governance-member (member principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set governance-members
      { member: member }
      {
        active: true,
        joined-at: stacks-block-height,
        proposals-created: u0,
        votes-cast: u0
      }
    ))
  )
)

(define-public (remove-governance-member (member principal))
  (let
    (
      (member-data (unwrap! (map-get? governance-members { member: member }) err-not-authorized))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set governance-members
      { member: member }
      (merge member-data { active: false })
    ))
  )
)

(define-public (set-voting-power (user principal) (power uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set user-voting-power { user: user } { power: power }))
  )
)

;; Proposal Management
(define-public (create-proposal
  (title (string-ascii 128))
  (description (string-ascii 512))
  (execution-data (optional (buff 256)))
)
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
      (user-power (get-user-voting-power tx-sender))
      (member-data (get-governance-member tx-sender))
      (creator-proposals (default-to { proposal-ids: (list) } (map-get? proposal-creators { creator: tx-sender })))
    )
    (asserts! (>= user-power (var-get proposal-deposit)) err-insufficient-tokens)
    (asserts! (is-some member-data) err-not-authorized)
    (asserts! (get active (unwrap-panic member-data)) err-not-authorized)
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        title: title,
        description: description,
        status: status-active,
        votes-for: u0,
        votes-against: u0,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height (var-get voting-period)),
        executed: false,
        execution-data: execution-data
      }
    )
    
    (map-set proposal-creators
      { creator: tx-sender }
      { proposal-ids: (unwrap-panic (as-max-len? (append (get proposal-ids creator-proposals) proposal-id) u50)) }
    )
    
    (map-set governance-members
      { member: tx-sender }
      (merge (unwrap-panic member-data) { proposals-created: (+ (get proposals-created (unwrap-panic member-data)) u1) })
    )
    
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-proposal-not-found))
      (user-power (get-user-voting-power tx-sender))
      (member-data (unwrap! (map-get? governance-members { member: tx-sender }) err-not-authorized))
    )
    (asserts! (get active member-data) err-not-authorized)
    (asserts! (> user-power u0) err-insufficient-tokens)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) err-already-voted)
    (asserts! (is-eq (get status proposal) status-active) err-voting-closed)
    (asserts! (< stacks-block-height (get end-block proposal)) err-voting-closed)
    
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      {
        vote-for: vote-for,
        voting-power: user-power,
        voted-at: stacks-block-height
      }
    )
    
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        votes-for: (if vote-for (+ (get votes-for proposal) user-power) (get votes-for proposal)),
        votes-against: (if vote-for (get votes-against proposal) (+ (get votes-against proposal) user-power))
      })
    )
    
    (map-set governance-members
      { member: tx-sender }
      (merge member-data { votes-cast: (+ (get votes-cast member-data) u1) })
    )
    
    (ok true)
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-proposal-not-found))
      (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
      (approval-rate (if (> total-votes u0) (/ (* (get votes-for proposal) u10000) total-votes) u0))
    )
    (asserts! (>= stacks-block-height (get end-block proposal)) err-voting-closed)
    (asserts! (is-eq (get status proposal) status-active) err-invalid-proposal)
    
    (let
      (
        (new-status (if (and (>= approval-rate (var-get approval-threshold))
                             (>= total-votes (var-get quorum-threshold)))
                        status-passed
                        status-rejected))
      )
      (ok (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { status: new-status })
      ))
    )
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-proposal-not-found))
    )
    (asserts! (is-eq (get status proposal) status-passed) err-proposal-not-passed)
    (asserts! (not (get executed proposal)) err-already-executed)
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (ok (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { executed: true, status: status-executed })
    ))
  )
)

(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-proposal-not-found))
    )
    (asserts! (or (is-eq tx-sender (get proposer proposal)) (is-eq tx-sender contract-owner)) err-not-authorized)
    (asserts! (is-eq (get status proposal) status-active) err-invalid-proposal)
    
    (ok (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: status-cancelled })
    ))
  )
)

;; Configuration Functions
(define-public (set-voting-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set voting-period new-period))
  )
)

(define-public (set-quorum-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-threshold u10000) err-invalid-proposal)
    (ok (var-set quorum-threshold new-threshold))
  )
)

(define-public (set-approval-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-threshold u10000) err-invalid-proposal)
    (ok (var-set approval-threshold new-threshold))
  )
)

(define-public (set-proposal-deposit (new-deposit uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set proposal-deposit new-deposit))
  )
)

;; Read-only Functions
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-user-voting-power (user principal))
  (default-to u0 (get power (map-get? user-voting-power { user: user })))
)

(define-read-only (get-governance-member (member principal))
  (map-get? governance-members { member: member })
)

(define-read-only (get-proposal-creators (creator principal))
  (map-get? proposal-creators { creator: creator })
)

(define-read-only (get-proposal-counter)
  (ok (var-get proposal-counter))
)

(define-read-only (get-voting-period)
  (ok (var-get voting-period))
)

(define-read-only (get-quorum-threshold)
  (ok (var-get quorum-threshold))
)

(define-read-only (get-approval-threshold)
  (ok (var-get approval-threshold))
)

(define-read-only (get-proposal-deposit)
  (ok (var-get proposal-deposit))
)

(define-read-only (is-proposal-passed (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal (ok (is-eq (get status proposal) status-passed))
    err-proposal-not-found
  )
)

(define-read-only (calculate-approval-rate (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (let
        (
          (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
        )
        (ok (if (> total-votes u0)
                (/ (* (get votes-for proposal) u10000) total-votes)
                u0))
      )
    err-proposal-not-found
  )
)

;; title: provenance-governor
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

