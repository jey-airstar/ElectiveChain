;; ElectiveChain
;; Collaborative governance of educational pathways, elective offerings, and program-track selection.
;; Supports institutions, instructors, students, and administrators coordinating curriculum on-chain.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-NOT-FOUND              (err u101))
(define-constant ERR-ALREADY-EXISTS         (err u102))
(define-constant ERR-INVALID-PARAM          (err u103))
(define-constant ERR-ENROLLMENT-CLOSED      (err u104))
(define-constant ERR-ALREADY-ENROLLED       (err u105))
(define-constant ERR-NOT-ENROLLED           (err u106))
(define-constant ERR-CAPACITY-REACHED       (err u107))
(define-constant ERR-PROPOSAL-CLOSED        (err u108))
(define-constant ERR-ALREADY-VOTED          (err u109))
(define-constant ERR-QUORUM-NOT-MET         (err u110))
(define-constant ERR-PROPOSAL-ACTIVE        (err u111))
(define-constant ERR-TRACK-LOCKED           (err u112))
(define-constant ERR-PREREQUISITE-NOT-MET   (err u113))
(define-constant ERR-INVALID-STATUS         (err u114))

;; Role constants
(define-constant ROLE-ADMIN      u1)
(define-constant ROLE-INSTRUCTOR u2)
(define-constant ROLE-STUDENT    u3)

;; Elective status
(define-constant STATUS-DRAFT    u1)
(define-constant STATUS-ACTIVE   u2)
(define-constant STATUS-ARCHIVED u3)

;; Proposal types
(define-constant PROPOSAL-ADD-ELECTIVE     u1)
(define-constant PROPOSAL-ARCHIVE-ELECTIVE u2)
(define-constant PROPOSAL-NEW-TRACK        u3)
(define-constant PROPOSAL-MODIFY-TRACK     u4)
(define-constant PROPOSAL-POLICY-CHANGE    u5)

;; Proposal statuses
(define-constant PROPOSAL-PENDING  u1)
(define-constant PROPOSAL-PASSED   u2)
(define-constant PROPOSAL-REJECTED u3)
(define-constant PROPOSAL-EXECUTED u4)

;; Voting period in blocks (~7 days at ~10 min/block)
(define-constant VOTING-PERIOD-BLOCKS u1008)

;; Quorum threshold: percentage in basis points (5000 = 50%)
(define-constant QUORUM-BPS u5000)

;; Approval threshold: percentage of YES votes needed (6000 = 60%)
(define-constant APPROVAL-BPS u6000)

;; ============================================================
;; DATA MAPS AND VARS
;; ============================================================

;; Global counters
(define-data-var next-elective-id    uint u1)
(define-data-var next-track-id       uint u1)
(define-data-var next-proposal-id    uint u1)
(define-data-var next-pathway-id     uint u1)
(define-data-var total-registered    uint u0)

;; Registered participants: principal -> role
(define-map participants
  principal
  {
    role:          uint,
    display-name:  (string-ascii 64),
    registered-at: uint,
    active:        bool
  }
)

;; ---- Elective Offerings ----

(define-map electives
  uint  ;; elective-id
  {
    title:           (string-ascii 128),
    description:     (string-ascii 512),
    instructor:      principal,
    credits:         uint,
    capacity:        uint,
    enrolled-count:  uint,
    status:          uint,
    created-at:      uint,
    updated-at:      uint,
    track-id:        uint,   ;; 0 = unassigned
    prerequisites:   (list 8 uint)  ;; list of elective-ids required
  }
)

;; Student enrollment: (student, elective-id) -> enrollment record
(define-map enrollments
  { student: principal, elective-id: uint }
  {
    enrolled-at: uint,
    completed:   bool,
    grade:       (optional (string-ascii 8))
  }
)

;; Instructor elective index: instructor -> list of elective-ids they own
(define-map instructor-electives
  principal
  (list 32 uint)
)

;; Student elective index: student -> list of elective-ids enrolled
(define-map student-enrollments
  principal
  (list 64 uint)
)

;; ---- Program Tracks ----

(define-map tracks
  uint  ;; track-id
  {
    name:             (string-ascii 128),
    description:      (string-ascii 512),
    required-credits: uint,
    elective-ids:     (list 32 uint),
    created-by:       principal,
    created-at:       uint,
    locked:           bool,
    active:           bool
  }
)

;; Student track selection: student -> track-id
(define-map student-tracks
  principal
  {
    track-id:    uint,
    selected-at: uint
  }
)

;; ---- Learning Pathways ----
;; A pathway is an ordered sequence of electives a student plans to complete.

(define-map pathways
  uint  ;; pathway-id
  {
    owner:        principal,
    name:         (string-ascii 128),
    elective-ids: (list 16 uint),
    created-at:   uint,
    public:       bool
  }
)

(define-map student-pathway
  principal
  uint  ;; active pathway-id
)

;; ---- Governance Proposals ----

(define-map proposals
  uint  ;; proposal-id
  {
    proposer:       principal,
    proposal-type:  uint,
    title:          (string-ascii 128),
    description:    (string-ascii 512),
    payload-id:     uint,    ;; context-dependent reference id (elective-id, track-id, etc.)
    status:         uint,
    votes-yes:      uint,
    votes-no:       uint,
    votes-abstain:  uint,
    created-at:     uint,
    voting-ends-at: uint,
    executed-at:    uint
  }
)

;; Vote record: (voter, proposal-id) -> vote (1=yes, 2=no, 3=abstain)
(define-map votes
  { voter: principal, proposal-id: uint }
  { vote: uint, voted-at: uint }
)

;; Pending elective data attached to a proposal (before it is finalized)
(define-map proposal-elective-data
  uint  ;; proposal-id
  {
    title:         (string-ascii 128),
    description:   (string-ascii 512),
    instructor:    principal,
    credits:       uint,
    capacity:      uint,
    track-id:      uint,
    prerequisites: (list 8 uint)
  }
)

;; Pending track data attached to a proposal
(define-map proposal-track-data
  uint  ;; proposal-id
  {
    name:             (string-ascii 128),
    description:      (string-ascii 512),
    required-credits: uint,
    elective-ids:     (list 32 uint)
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-admin (who principal))
  (match (map-get? participants who)
    p (and (get active p) (is-eq (get role p) ROLE-ADMIN))
    false
  )
)

(define-private (is-instructor (who principal))
  (match (map-get? participants who)
    p (and (get active p) (is-eq (get role p) ROLE-INSTRUCTOR))
    false
  )
)

(define-private (is-student (who principal))
  (match (map-get? participants who)
    p (and (get active p) (is-eq (get role p) ROLE-STUDENT))
    false
  )
)

(define-private (is-admin-or-instructor (who principal))
  (or (is-admin who) (is-instructor who))
)

(define-private (is-registered (who principal))
  (match (map-get? participants who)
    p (get active p)
    false
  )
)

(define-private (elective-exists (id uint))
  (is-some (map-get? electives id))
)

(define-private (track-exists (id uint))
  (is-some (map-get? tracks id))
)

;; fold helper - checks each prereq against tx-sender (used in enrollment guard)
(define-private (check-prereq-fold (prereq-id uint) (acc bool))
  (if acc
    (match (map-get? enrollments { student: tx-sender, elective-id: prereq-id })
      enr (get completed enr)
      false
    )
    false
  )
)

(define-private (all-prerequisites-met (prereqs (list 8 uint)))
  (fold check-prereq-fold prereqs true)
)

(define-private (append-to-instructor-list (instructor principal) (elective-id uint))
  (let ((current (default-to (list) (map-get? instructor-electives instructor))))
    (map-set instructor-electives instructor
      (unwrap-panic (as-max-len? (append current elective-id) u32))
    )
  )
)

(define-private (append-to-student-list (student principal) (elective-id uint))
  (let ((current (default-to (list) (map-get? student-enrollments student))))
    (map-set student-enrollments student
      (unwrap-panic (as-max-len? (append current elective-id) u64))
    )
  )
)

;; Minimum votes needed to satisfy quorum
(define-private (quorum-needed (total uint))
  (/ (* total QUORUM-BPS) u10000)
)

;; Check whether a proposal is still within its voting window
(define-private (proposal-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (and
        (is-eq (get status p) PROPOSAL-PENDING)
        (<= stacks-block-height (get voting-ends-at p))
      )
    false
  )
)

;; ============================================================
;; PARTICIPANT MANAGEMENT
;; ============================================================

;; Contract owner bootstraps the first admin account
(define-public (bootstrap-admin (display-name (string-ascii 64)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? participants tx-sender)) ERR-ALREADY-EXISTS)
    (map-set participants tx-sender
      {
        role:          ROLE-ADMIN,
        display-name:  display-name,
        registered-at: stacks-block-height,
        active:        true
      }
    )
    (var-set total-registered (+ (var-get total-registered) u1))
    (ok true)
  )
)

;; Admin registers a new participant with a given role
(define-public (register-participant
    (participant  principal)
    (role         uint)
    (display-name (string-ascii 64)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? participants participant)) ERR-ALREADY-EXISTS)
    (asserts! (or (is-eq role ROLE-INSTRUCTOR) (is-eq role ROLE-STUDENT)) ERR-INVALID-PARAM)
    (asserts! (> (len display-name) u0) ERR-INVALID-PARAM)
    (map-set participants participant
      {
        role:          role,
        display-name:  display-name,
        registered-at: stacks-block-height,
        active:        true
      }
    )
    (var-set total-registered (+ (var-get total-registered) u1))
    (ok true)
  )
)

;; Admin deactivates a participant (cannot deactivate the contract owner)
(define-public (deactivate-participant (participant principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq participant CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (match (map-get? participants participant)
      p (begin
          (map-set participants participant (merge p { active: false }))
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Participant updates their own display name
(define-public (update-display-name (display-name (string-ascii 64)))
  (begin
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len display-name) u0) ERR-INVALID-PARAM)
    (match (map-get? participants tx-sender)
      p (begin
          (map-set participants tx-sender (merge p { display-name: display-name }))
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; ELECTIVE MANAGEMENT
;; ============================================================

;; Instructor creates a draft elective offering
(define-public (create-elective
    (title         (string-ascii 128))
    (description   (string-ascii 512))
    (credits       uint)
    (capacity      uint)
    (track-id      uint)
    (prerequisites (list 8 uint)))
  (let ((elective-id (var-get next-elective-id)))
    (asserts! (is-instructor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts! (> credits u0) ERR-INVALID-PARAM)
    (asserts! (> capacity u0) ERR-INVALID-PARAM)
    ;; If a track is specified, it must exist and must not be locked
    (if (> track-id u0)
      (begin
        (asserts! (track-exists track-id) ERR-NOT-FOUND)
        (asserts!
          (not (get locked (unwrap-panic (map-get? tracks track-id))))
          ERR-TRACK-LOCKED
        )
      )
      true
    )
    (map-set electives elective-id
      {
        title:          title,
        description:    description,
        instructor:     tx-sender,
        credits:        credits,
        capacity:       capacity,
        enrolled-count: u0,
        status:         STATUS-DRAFT,
        created-at:     stacks-block-height,
        updated-at:     stacks-block-height,
        track-id:       track-id,
        prerequisites:  prerequisites
      }
    )
    (append-to-instructor-list tx-sender elective-id)
    (var-set next-elective-id (+ elective-id u1))
    (ok elective-id)
  )
)

;; Instructor or admin activates a draft elective
(define-public (activate-elective (elective-id uint))
  (begin
    (asserts! (is-admin-or-instructor tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? electives elective-id)
      e (begin
          (asserts!
            (or (is-admin tx-sender) (is-eq (get instructor e) tx-sender))
            ERR-NOT-AUTHORIZED
          )
          (asserts! (is-eq (get status e) STATUS-DRAFT) ERR-INVALID-STATUS)
          (map-set electives elective-id
            (merge e {
              status:     STATUS-ACTIVE,
              updated-at: stacks-block-height
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Instructor or admin archives an elective (closes it to new enrollments)
(define-public (archive-elective (elective-id uint))
  (begin
    (asserts! (is-admin-or-instructor tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? electives elective-id)
      e (begin
          (asserts!
            (or (is-admin tx-sender) (is-eq (get instructor e) tx-sender))
            ERR-NOT-AUTHORIZED
          )
          (asserts! (not (is-eq (get status e) STATUS-ARCHIVED)) ERR-INVALID-STATUS)
          (map-set electives elective-id
            (merge e {
              status:     STATUS-ARCHIVED,
              updated-at: stacks-block-height
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Instructor updates elective metadata (title, description, credits, capacity)
(define-public (update-elective
    (elective-id uint)
    (title       (string-ascii 128))
    (description (string-ascii 512))
    (credits     uint)
    (capacity    uint))
  (begin
    (asserts! (is-instructor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts! (> credits u0) ERR-INVALID-PARAM)
    (asserts! (> capacity u0) ERR-INVALID-PARAM)
    (match (map-get? electives elective-id)
      e (begin
          (asserts! (is-eq (get instructor e) tx-sender) ERR-NOT-AUTHORIZED)
          (asserts! (not (is-eq (get status e) STATUS-ARCHIVED)) ERR-INVALID-STATUS)
          (asserts! (>= capacity (get enrolled-count e)) ERR-INVALID-PARAM)
          (map-set electives elective-id
            (merge e {
              title:       title,
              description: description,
              credits:     credits,
              capacity:    capacity,
              updated-at:  stacks-block-height
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; ENROLLMENT
;; ============================================================

;; Student enrolls in an active elective
(define-public (enroll (elective-id uint))
  (begin
    (asserts! (is-student tx-sender) ERR-NOT-AUTHORIZED)
    (asserts!
      (is-none (map-get? enrollments { student: tx-sender, elective-id: elective-id }))
      ERR-ALREADY-ENROLLED
    )
    (match (map-get? electives elective-id)
      e (begin
          (asserts! (is-eq (get status e) STATUS-ACTIVE) ERR-ENROLLMENT-CLOSED)
          (asserts! (< (get enrolled-count e) (get capacity e)) ERR-CAPACITY-REACHED)
          (asserts! (all-prerequisites-met (get prerequisites e)) ERR-PREREQUISITE-NOT-MET)
          (map-set enrollments
            { student: tx-sender, elective-id: elective-id }
            { enrolled-at: stacks-block-height, completed: false, grade: none }
          )
          (map-set electives elective-id
            (merge e { enrolled-count: (+ (get enrolled-count e) u1) })
          )
          (append-to-student-list tx-sender elective-id)
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Student withdraws from an incomplete elective
(define-public (withdraw (elective-id uint))
  (begin
    (asserts! (is-student tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? enrollments { student: tx-sender, elective-id: elective-id })
      enr (begin
            (asserts! (not (get completed enr)) ERR-INVALID-STATUS)
            (match (map-get? electives elective-id)
              e (begin
                  (map-delete enrollments { student: tx-sender, elective-id: elective-id })
                  (map-set electives elective-id
                    (merge e {
                      enrolled-count: (- (get enrolled-count e) u1),
                      updated-at:     stacks-block-height
                    })
                  )
                  (ok true)
                )
              ERR-NOT-FOUND
            )
          )
      ERR-NOT-ENROLLED
    )
  )
)

;; Instructor marks a student as having completed their elective and records a grade
(define-public (record-completion
    (student     principal)
    (elective-id uint)
    (grade       (string-ascii 8)))
  (begin
    (asserts! (is-instructor tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? electives elective-id)
      e (begin
          (asserts! (is-eq (get instructor e) tx-sender) ERR-NOT-AUTHORIZED)
          (match (map-get? enrollments { student: student, elective-id: elective-id })
            enr (begin
                  (asserts! (not (get completed enr)) ERR-INVALID-STATUS)
                  (map-set enrollments
                    { student: student, elective-id: elective-id }
                    (merge enr { completed: true, grade: (some grade) })
                  )
                  (ok true)
                )
            ERR-NOT-ENROLLED
          )
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; PROGRAM TRACKS
;; ============================================================

;; Admin creates a new program track
(define-public (create-track
    (name             (string-ascii 128))
    (description      (string-ascii 512))
    (required-credits uint)
    (elective-ids     (list 32 uint)))
  (let ((track-id (var-get next-track-id)))
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (asserts! (> required-credits u0) ERR-INVALID-PARAM)
    (map-set tracks track-id
      {
        name:             name,
        description:      description,
        required-credits: required-credits,
        elective-ids:     elective-ids,
        created-by:       tx-sender,
        created-at:       stacks-block-height,
        locked:           false,
        active:           true
      }
    )
    (var-set next-track-id (+ track-id u1))
    (ok track-id)
  )
)

;; Admin updates track metadata (only allowed when the track is not locked)
(define-public (update-track
    (track-id         uint)
    (name             (string-ascii 128))
    (description      (string-ascii 512))
    (required-credits uint)
    (elective-ids     (list 32 uint)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (match (map-get? tracks track-id)
      t (begin
          (asserts! (not (get locked t)) ERR-TRACK-LOCKED)
          (asserts! (get active t) ERR-INVALID-STATUS)
          (map-set tracks track-id
            (merge t {
              name:             name,
              description:      description,
              required-credits: required-credits,
              elective-ids:     elective-ids
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Admin permanently locks a track to prevent further modification
(define-public (lock-track (track-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? tracks track-id)
      t (begin
          (asserts! (not (get locked t)) ERR-TRACK-LOCKED)
          (map-set tracks track-id (merge t { locked: true }))
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Admin deactivates a track (students can no longer select it)
(define-public (deactivate-track (track-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? tracks track-id)
      t (begin
          (asserts! (get active t) ERR-INVALID-STATUS)
          (map-set tracks track-id (merge t { active: false }))
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Student selects an active program track
(define-public (select-track (track-id uint))
  (begin
    (asserts! (is-student tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? tracks track-id)
      t (begin
          (asserts! (get active t) ERR-INVALID-STATUS)
          (map-set student-tracks tx-sender
            { track-id: track-id, selected-at: stacks-block-height }
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; LEARNING PATHWAYS
;; ============================================================

;; Registered participant creates a learning pathway
(define-public (create-pathway
    (name         (string-ascii 128))
    (elective-ids (list 16 uint))
    (public       bool))
  (let ((pathway-id (var-get next-pathway-id)))
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (asserts! (> (len elective-ids) u0) ERR-INVALID-PARAM)
    (map-set pathways pathway-id
      {
        owner:        tx-sender,
        name:         name,
        elective-ids: elective-ids,
        created-at:   stacks-block-height,
        public:       public
      }
    )
    (map-set student-pathway tx-sender pathway-id)
    (var-set next-pathway-id (+ pathway-id u1))
    (ok pathway-id)
  )
)

;; Pathway owner updates name, elective sequence, and visibility
(define-public (update-pathway
    (pathway-id   uint)
    (name         (string-ascii 128))
    (elective-ids (list 16 uint))
    (public       bool))
  (begin
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (asserts! (> (len elective-ids) u0) ERR-INVALID-PARAM)
    (match (map-get? pathways pathway-id)
      pw (begin
           (asserts! (is-eq (get owner pw) tx-sender) ERR-NOT-AUTHORIZED)
           (map-set pathways pathway-id
             (merge pw {
               name:         name,
               elective-ids: elective-ids,
               public:       public
             })
           )
           (ok true)
         )
      ERR-NOT-FOUND
    )
  )
)

;; Student sets their active pathway (own pathway, or any public one)
(define-public (set-active-pathway (pathway-id uint))
  (begin
    (asserts! (is-student tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? pathways pathway-id)
      pw (begin
           (asserts!
             (or (is-eq (get owner pw) tx-sender) (get public pw))
             ERR-NOT-AUTHORIZED
           )
           (map-set student-pathway tx-sender pathway-id)
           (ok true)
         )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; GOVERNANCE - PROPOSALS
;; ============================================================

;; Any registered participant can submit a general governance proposal
(define-public (submit-proposal
    (proposal-type uint)
    (title         (string-ascii 128))
    (description   (string-ascii 512))
    (payload-id    uint))
  (let ((proposal-id (var-get next-proposal-id)))
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts!
      (or
        (is-eq proposal-type PROPOSAL-ADD-ELECTIVE)
        (is-eq proposal-type PROPOSAL-ARCHIVE-ELECTIVE)
        (is-eq proposal-type PROPOSAL-NEW-TRACK)
        (is-eq proposal-type PROPOSAL-MODIFY-TRACK)
        (is-eq proposal-type PROPOSAL-POLICY-CHANGE)
      )
      ERR-INVALID-PARAM
    )
    (map-set proposals proposal-id
      {
        proposer:       tx-sender,
        proposal-type:  proposal-type,
        title:          title,
        description:    description,
        payload-id:     payload-id,
        status:         PROPOSAL-PENDING,
        votes-yes:      u0,
        votes-no:       u0,
        votes-abstain:  u0,
        created-at:     stacks-block-height,
        voting-ends-at: (+ stacks-block-height VOTING-PERIOD-BLOCKS),
        executed-at:    u0
      }
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Submit a proposal to add a new elective via governance (includes full elective spec)
(define-public (propose-new-elective
    (title         (string-ascii 128))
    (description   (string-ascii 512))
    (instructor    principal)
    (credits       uint)
    (capacity      uint)
    (track-id      uint)
    (prerequisites (list 8 uint))
    (prop-title    (string-ascii 128))
    (prop-desc     (string-ascii 512)))
  (let ((proposal-id (var-get next-proposal-id)))
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts! (> credits u0) ERR-INVALID-PARAM)
    (asserts! (> capacity u0) ERR-INVALID-PARAM)
    (map-set proposals proposal-id
      {
        proposer:       tx-sender,
        proposal-type:  PROPOSAL-ADD-ELECTIVE,
        title:          prop-title,
        description:    prop-desc,
        payload-id:     u0,
        status:         PROPOSAL-PENDING,
        votes-yes:      u0,
        votes-no:       u0,
        votes-abstain:  u0,
        created-at:     stacks-block-height,
        voting-ends-at: (+ stacks-block-height VOTING-PERIOD-BLOCKS),
        executed-at:    u0
      }
    )
    (map-set proposal-elective-data proposal-id
      {
        title:         title,
        description:   description,
        instructor:    instructor,
        credits:       credits,
        capacity:      capacity,
        track-id:      track-id,
        prerequisites: prerequisites
      }
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Submit a proposal to create a new program track via governance
(define-public (propose-new-track
    (name             (string-ascii 128))
    (description      (string-ascii 512))
    (required-credits uint)
    (elective-ids     (list 32 uint))
    (prop-title       (string-ascii 128))
    (prop-desc        (string-ascii 512)))
  (let ((proposal-id (var-get next-proposal-id)))
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (asserts! (> required-credits u0) ERR-INVALID-PARAM)
    (map-set proposals proposal-id
      {
        proposer:       tx-sender,
        proposal-type:  PROPOSAL-NEW-TRACK,
        title:          prop-title,
        description:    prop-desc,
        payload-id:     u0,
        status:         PROPOSAL-PENDING,
        votes-yes:      u0,
        votes-no:       u0,
        votes-abstain:  u0,
        created-at:     stacks-block-height,
        voting-ends-at: (+ stacks-block-height VOTING-PERIOD-BLOCKS),
        executed-at:    u0
      }
    )
    (map-set proposal-track-data proposal-id
      {
        name:             name,
        description:      description,
        required-credits: required-credits,
        elective-ids:     elective-ids
      }
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Any registered participant casts a vote: 1=yes, 2=no, 3=abstain
(define-public (cast-vote (proposal-id uint) (vote uint))
  (begin
    (asserts! (is-registered tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq vote u1) (is-eq vote u2) (is-eq vote u3)) ERR-INVALID-PARAM)
    (asserts! (proposal-voting-open proposal-id) ERR-PROPOSAL-CLOSED)
    (asserts!
      (is-none (map-get? votes { voter: tx-sender, proposal-id: proposal-id }))
      ERR-ALREADY-VOTED
    )
    (map-set votes
      { voter: tx-sender, proposal-id: proposal-id }
      { vote: vote, voted-at: stacks-block-height }
    )
    (match (map-get? proposals proposal-id)
      p (begin
          (map-set proposals proposal-id
            (merge p {
              votes-yes:
                (if (is-eq vote u1) (+ (get votes-yes p) u1) (get votes-yes p)),
              votes-no:
                (if (is-eq vote u2) (+ (get votes-no p) u1) (get votes-no p)),
              votes-abstain:
                (if (is-eq vote u3) (+ (get votes-abstain p) u1) (get votes-abstain p))
            })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; Anyone can finalize a proposal after the voting period closes.
;; Checks quorum (>=50% of registered) and approval (>=60% of yes+no votes).
(define-public (finalize-proposal (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (begin
        (asserts! (is-eq (get status p) PROPOSAL-PENDING) ERR-PROPOSAL-CLOSED)
        (asserts! (> stacks-block-height (get voting-ends-at p)) ERR-PROPOSAL-ACTIVE)
        (let (
          (total-votes (+ (get votes-yes p) (+ (get votes-no p) (get votes-abstain p))))
          (yes-votes   (get votes-yes p))
          (no-votes    (get votes-no p))
          (quorum      (quorum-needed (var-get total-registered)))
        )
          (let (
            (passed (and
                      (>= total-votes quorum)
                      (> (* yes-votes u10000)
                         (* (+ yes-votes no-votes) (- u10000 APPROVAL-BPS)))
                    ))
          )
            (map-set proposals proposal-id
              (merge p {
                status: (if passed PROPOSAL-PASSED PROPOSAL-REJECTED)
              })
            )
            (ok passed)
          )
        )
      )
    ERR-NOT-FOUND
  )
)

;; Admin executes a passed proposal, materializing on-chain effects
(define-public (execute-proposal (proposal-id uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? proposals proposal-id)
      p (begin
          (asserts! (is-eq (get status p) PROPOSAL-PASSED) ERR-PROPOSAL-CLOSED)
          (let ((ptype (get proposal-type p)))
            ;; --- ADD-ELECTIVE ---
            (if (is-eq ptype PROPOSAL-ADD-ELECTIVE)
              (match (map-get? proposal-elective-data proposal-id)
                edata
                  (let ((new-id (var-get next-elective-id)))
                    (map-set electives new-id
                      {
                        title:          (get title edata),
                        description:    (get description edata),
                        instructor:     (get instructor edata),
                        credits:        (get credits edata),
                        capacity:       (get capacity edata),
                        enrolled-count: u0,
                        status:         STATUS-DRAFT,
                        created-at:     stacks-block-height,
                        updated-at:     stacks-block-height,
                        track-id:       (get track-id edata),
                        prerequisites:  (get prerequisites edata)
                      }
                    )
                    (var-set next-elective-id (+ new-id u1))
                  )
                true
              )
              true
            )
            ;; --- ARCHIVE-ELECTIVE ---
            (if (is-eq ptype PROPOSAL-ARCHIVE-ELECTIVE)
              (match (map-get? electives (get payload-id p))
                e (map-set electives (get payload-id p)
                    (merge e {
                      status:     STATUS-ARCHIVED,
                      updated-at: stacks-block-height
                    })
                  )
                true
              )
              true
            )
            ;; --- NEW-TRACK ---
            (if (is-eq ptype PROPOSAL-NEW-TRACK)
              (match (map-get? proposal-track-data proposal-id)
                tdata
                  (let ((new-track-id (var-get next-track-id)))
                    (map-set tracks new-track-id
                      {
                        name:             (get name tdata),
                        description:      (get description tdata),
                        required-credits: (get required-credits tdata),
                        elective-ids:     (get elective-ids tdata),
                        created-by:       tx-sender,
                        created-at:       stacks-block-height,
                        locked:           false,
                        active:           true
                      }
                    )
                    (var-set next-track-id (+ new-track-id u1))
                  )
                true
              )
              true
            )
            (map-set proposals proposal-id
              (merge p {
                status:      PROPOSAL-EXECUTED,
                executed-at: stacks-block-height
              })
            )
            (ok true)
          )
        )
      ERR-NOT-FOUND
    )
  )
)

;; ============================================================
;; READ-ONLY QUERIES
;; ============================================================

(define-read-only (get-participant (who principal))
  (map-get? participants who)
)

(define-read-only (get-elective (elective-id uint))
  (map-get? electives elective-id)
)

(define-read-only (get-track (track-id uint))
  (map-get? tracks track-id)
)

(define-read-only (get-enrollment (student principal) (elective-id uint))
  (map-get? enrollments { student: student, elective-id: elective-id })
)

(define-read-only (get-student-enrollments (student principal))
  (map-get? student-enrollments student)
)

(define-read-only (get-instructor-electives (instructor principal))
  (map-get? instructor-electives instructor)
)

(define-read-only (get-student-track (student principal))
  (map-get? student-tracks student)
)

(define-read-only (get-pathway (pathway-id uint))
  (map-get? pathways pathway-id)
)

(define-read-only (get-student-active-pathway (student principal))
  (match (map-get? student-pathway student)
    pid (map-get? pathways pid)
    none
  )
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote (voter principal) (proposal-id uint))
  (map-get? votes { voter: voter, proposal-id: proposal-id })
)

(define-read-only (get-proposal-elective-data (proposal-id uint))
  (map-get? proposal-elective-data proposal-id)
)

(define-read-only (get-proposal-track-data (proposal-id uint))
  (map-get? proposal-track-data proposal-id)
)

(define-read-only (get-counters)
  {
    next-elective-id: (var-get next-elective-id),
    next-track-id:    (var-get next-track-id),
    next-proposal-id: (var-get next-proposal-id),
    next-pathway-id:  (var-get next-pathway-id),
    total-registered: (var-get total-registered)
  }
)

(define-read-only (is-voting-open (proposal-id uint))
  (proposal-voting-open proposal-id)
)

;; Returns true if the student has completed the given elective
(define-read-only (has-completed (student principal) (elective-id uint))
  (match (map-get? enrollments { student: student, elective-id: elective-id })
    enr (get completed enr)
    false
  )
)

;; Returns the credit value of an elective, if it exists
(define-read-only (get-elective-credits (elective-id uint))
  (match (map-get? electives elective-id)
    e (some (get credits e))
    none
  )
)

;; Returns the current on-chain governance configuration
(define-read-only (get-governance-params)
  {
    voting-period-blocks: VOTING-PERIOD-BLOCKS,
    quorum-bps:           QUORUM-BPS,
    approval-bps:         APPROVAL-BPS
  }
)
