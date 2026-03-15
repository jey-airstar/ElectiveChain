# ElectiveChain

ElectiveChain is a Clarity smart contract deployed on the Stacks blockchain that enables collaborative, on-chain governance of educational pathways, elective offerings, and program-track selection. Institutions, administrators, instructors, and students can coordinate curriculum decisions transparently through a role-based permission system and a token-weighted governance mechanism.

---

## Table of Contents

- [Features](#features)
- [Roles](#roles)
- [Contract Architecture](#contract-architecture)
- [Error Codes](#error-codes)
- [Governance Parameters](#governance-parameters)
- [Contract Functions](#contract-functions)
  - [Participant Management](#participant-management)
  - [Elective Management](#elective-management)
  - [Enrollment](#enrollment)
  - [Program Tracks](#program-tracks)
  - [Learning Pathways](#learning-pathways)
  - [Governance Proposals](#governance-proposals)
  - [Read-Only Queries](#read-only-queries)
- [Installation](#installation)
- [Deployment](#deployment)
- [Testing](#testing)

---

## Features

- **Role-based access control** with three participant roles: admin, instructor, and student.
- **Elective lifecycle management**: instructors create draft electives, activate them, update metadata, and archive them.
- **Prerequisite enforcement**: students can only enroll in electives after completing all specified prerequisites.
- **Capacity management**: electives have a defined seat limit enforced at enrollment.
- **Program tracks**: admins create and manage curated collections of electives with required credit thresholds; tracks can be permanently locked against modification.
- **Learning pathways**: any registered participant can define and share ordered sequences of electives as reusable learning plans.
- **On-chain governance**: any registered participant can submit proposals to add electives, archive electives, create program tracks, modify tracks, or enact policy changes. Proposals are resolved by community vote with configurable quorum and approval thresholds.
- **Transparent vote records**: every vote is recorded on-chain and is auditable at any time.

---

## Roles

| Role | Constant | Description |
|---|---|---|
| Admin | `ROLE-ADMIN` (`u1`) | Full administrative privileges. Registers participants, manages tracks, and executes passed proposals. |
| Instructor | `ROLE-INSTRUCTOR` (`u2`) | Creates and manages elective offerings, activates or archives them, and records student completions. |
| Student | `ROLE-STUDENT` (`u3`) | Enrolls in electives, selects program tracks, and manages personal learning pathways. |

---

## Contract Architecture

The contract stores state across the following primary data maps:

| Map | Key | Description |
|---|---|---|
| `participants` | `principal` | Registered users and their roles |
| `electives` | `elective-id (uint)` | Elective offering records |
| `enrollments` | `{ student, elective-id }` | Individual student enrollment records |
| `instructor-electives` | `principal` | Index of electives owned by each instructor |
| `student-enrollments` | `principal` | Index of electives each student is enrolled in |
| `tracks` | `track-id (uint)` | Program track definitions |
| `student-tracks` | `principal` | A student's currently selected program track |
| `pathways` | `pathway-id (uint)` | Named, ordered elective sequences |
| `student-pathway` | `principal` | A student's active pathway |
| `proposals` | `proposal-id (uint)` | Governance proposal records |
| `votes` | `{ voter, proposal-id }` | Individual vote records |
| `proposal-elective-data` | `proposal-id (uint)` | Pending elective spec attached to an ADD-ELECTIVE proposal |
| `proposal-track-data` | `proposal-id (uint)` | Pending track spec attached to a NEW-TRACK proposal |

---

## Error Codes

| Constant | Code | Meaning |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller lacks the required role or ownership |
| `ERR-NOT-FOUND` | `u101` | The requested record does not exist |
| `ERR-ALREADY-EXISTS` | `u102` | A record with this identity already exists |
| `ERR-INVALID-PARAM` | `u103` | A parameter failed a validation check |
| `ERR-ENROLLMENT-CLOSED` | `u104` | The elective is not in active status |
| `ERR-ALREADY-ENROLLED` | `u105` | The student is already enrolled in this elective |
| `ERR-NOT-ENROLLED` | `u106` | The student has no enrollment record for this elective |
| `ERR-CAPACITY-REACHED` | `u107` | The elective has no remaining seats |
| `ERR-PROPOSAL-CLOSED` | `u108` | The proposal is no longer in a voteable or executable state |
| `ERR-ALREADY-VOTED` | `u109` | The caller has already cast a vote on this proposal |
| `ERR-QUORUM-NOT-MET` | `u110` | Reserved for quorum failure signaling |
| `ERR-PROPOSAL-ACTIVE` | `u111` | The voting period has not yet ended |
| `ERR-TRACK-LOCKED` | `u112` | The track is permanently locked against modification |
| `ERR-PREREQUISITE-NOT-MET` | `u113` | The student has not completed one or more prerequisite electives |
| `ERR-INVALID-STATUS` | `u114` | The record is in a status that does not permit this operation |

---

## Governance Parameters

| Parameter | Value | Description |
|---|---|---|
| `VOTING-PERIOD-BLOCKS` | `u1008` | Voting window in Stacks blocks (approximately 7 days at ~10 minutes per block) |
| `QUORUM-BPS` | `u5000` | Minimum participation required, expressed in basis points (50% of all registered participants) |
| `APPROVAL-BPS` | `u6000` | Minimum share of yes votes (of yes + no votes) required for a proposal to pass, in basis points (60%) |

---

## Contract Functions

### Participant Management

---

#### `bootstrap-admin`

```clarity
(bootstrap-admin (display-name (string-ascii 64)))
```

Registers the contract deployer as the first administrator. Can only be called once by the `CONTRACT-OWNER` principal. This is the required first step before any other participants can be registered.

| Parameter | Type | Description |
|---|---|---|
| `display-name` | `(string-ascii 64)` | Human-readable name for the admin account |

Returns: `(ok true)` on success.

---

#### `register-participant`

```clarity
(register-participant (participant principal) (role uint) (display-name (string-ascii 64)))
```

Registers a new participant with either the instructor or student role. Only admins may call this function. The participant principal must not already be registered.

| Parameter | Type | Description |
|---|---|---|
| `participant` | `principal` | The Stacks address to register |
| `role` | `uint` | `u2` for instructor, `u3` for student |
| `display-name` | `(string-ascii 64)` | Human-readable name for the participant |

Returns: `(ok true)` on success.

---

#### `deactivate-participant`

```clarity
(deactivate-participant (participant principal))
```

Deactivates a participant, revoking their access to role-gated functions. The contract owner principal cannot be deactivated. Only admins may call this function.

| Parameter | Type | Description |
|---|---|---|
| `participant` | `principal` | The Stacks address to deactivate |

Returns: `(ok true)` on success.

---

#### `update-display-name`

```clarity
(update-display-name (display-name (string-ascii 64)))
```

Allows any active registered participant to update their own display name.

| Parameter | Type | Description |
|---|---|---|
| `display-name` | `(string-ascii 64)` | The new display name |

Returns: `(ok true)` on success.

---

### Elective Management

---

#### `create-elective`

```clarity
(create-elective
  (title (string-ascii 128))
  (description (string-ascii 512))
  (credits uint)
  (capacity uint)
  (track-id uint)
  (prerequisites (list 8 uint)))
```

Creates a new elective offering in `STATUS-DRAFT` state. Only instructors may call this function. If `track-id` is non-zero, the referenced track must exist and must not be locked.

| Parameter | Type | Description |
|---|---|---|
| `title` | `(string-ascii 128)` | Title of the elective |
| `description` | `(string-ascii 512)` | Detailed description |
| `credits` | `uint` | Credit value (must be greater than zero) |
| `capacity` | `uint` | Maximum number of enrolled students |
| `track-id` | `uint` | Associated program track ID, or `u0` if unassigned |
| `prerequisites` | `(list 8 uint)` | List of elective IDs that must be completed before enrollment |

Returns: `(ok elective-id)` — the newly assigned elective ID.

---

#### `activate-elective`

```clarity
(activate-elective (elective-id uint))
```

Transitions an elective from `STATUS-DRAFT` to `STATUS-ACTIVE`, opening it for student enrollment. The caller must be the owning instructor or an admin.

| Parameter | Type | Description |
|---|---|---|
| `elective-id` | `uint` | ID of the elective to activate |

Returns: `(ok true)` on success.

---

#### `archive-elective`

```clarity
(archive-elective (elective-id uint))
```

Transitions an elective to `STATUS-ARCHIVED`, closing it to new enrollments. The caller must be the owning instructor or an admin.

| Parameter | Type | Description |
|---|---|---|
| `elective-id` | `uint` | ID of the elective to archive |

Returns: `(ok true)` on success.

---

#### `update-elective`

```clarity
(update-elective
  (elective-id uint)
  (title (string-ascii 128))
  (description (string-ascii 512))
  (credits uint)
  (capacity uint))
```

Updates the title, description, credit value, and seat capacity of an elective. Can only be called by the owning instructor. The new capacity must be at least equal to the current enrolled count. The elective must not be archived.

| Parameter | Type | Description |
|---|---|---|
| `elective-id` | `uint` | ID of the elective to update |
| `title` | `(string-ascii 128)` | New title |
| `description` | `(string-ascii 512)` | New description |
| `credits` | `uint` | New credit value |
| `capacity` | `uint` | New seat capacity |

Returns: `(ok true)` on success.

---

### Enrollment

---

#### `enroll`

```clarity
(enroll (elective-id uint))
```

Enrolls the calling student in the specified elective. The elective must be active, must have available capacity, and all prerequisite electives must be marked completed for the student.

| Parameter | Type | Description |
|---|---|---|
| `elective-id` | `uint` | ID of the elective to enroll in |

Returns: `(ok true)` on success.

---

#### `withdraw`

```clarity
(withdraw (elective-id uint))
```

Removes the calling student from an elective they are currently enrolled in, provided the enrollment has not yet been marked as completed. Decrements the elective's enrolled count.

| Parameter | Type | Description |
|---|---|---|
| `elective-id` | `uint` | ID of the elective to withdraw from |

Returns: `(ok true)` on success.

---

#### `record-completion`

```clarity
(record-completion (student principal) (elective-id uint) (grade (string-ascii 8)))
```

Marks a student's enrollment as completed and records the assigned grade. Only the instructor who owns the elective may call this function.

| Parameter | Type | Description |
|---|---|---|
| `student` | `principal` | The student's Stacks address |
| `elective-id` | `uint` | ID of the completed elective |
| `grade` | `(string-ascii 8)` | Grade string to record (e.g., `"A"`, `"B+"`, `"PASS"`) |

Returns: `(ok true)` on success.

---

### Program Tracks

---

#### `create-track`

```clarity
(create-track
  (name (string-ascii 128))
  (description (string-ascii 512))
  (required-credits uint)
  (elective-ids (list 32 uint)))
```

Creates a new program track. Only admins may call this function. Tracks are created in an active, unlocked state.

| Parameter | Type | Description |
|---|---|---|
| `name` | `(string-ascii 128)` | Track name |
| `description` | `(string-ascii 512)` | Track description |
| `required-credits` | `uint` | Minimum credits needed to complete the track |
| `elective-ids` | `(list 32 uint)` | Elective IDs included in this track (up to 32) |

Returns: `(ok track-id)` — the newly assigned track ID.

---

#### `update-track`

```clarity
(update-track
  (track-id uint)
  (name (string-ascii 128))
  (description (string-ascii 512))
  (required-credits uint)
  (elective-ids (list 32 uint)))
```

Updates a track's metadata. Only admins may call this function. The track must be active and unlocked.

| Parameter | Type | Description |
|---|---|---|
| `track-id` | `uint` | ID of the track to update |
| `name` | `(string-ascii 128)` | New track name |
| `description` | `(string-ascii 512)` | New track description |
| `required-credits` | `uint` | New required credits |
| `elective-ids` | `(list 32 uint)` | Updated list of elective IDs |

Returns: `(ok true)` on success.

---

#### `lock-track`

```clarity
(lock-track (track-id uint))
```

Permanently locks a track, preventing any future modifications to its metadata. This action is irreversible. Only admins may call this function.

| Parameter | Type | Description |
|---|---|---|
| `track-id` | `uint` | ID of the track to lock |

Returns: `(ok true)` on success.

---

#### `deactivate-track`

```clarity
(deactivate-track (track-id uint))
```

Deactivates a track, preventing students from selecting it. Only admins may call this function.

| Parameter | Type | Description |
|---|---|---|
| `track-id` | `uint` | ID of the track to deactivate |

Returns: `(ok true)` on success.

---

#### `select-track`

```clarity
(select-track (track-id uint))
```

Sets the calling student's selected program track. The track must be active.

| Parameter | Type | Description |
|---|---|---|
| `track-id` | `uint` | ID of the track to select |

Returns: `(ok true)` on success.

---

### Learning Pathways

---

#### `create-pathway`

```clarity
(create-pathway
  (name (string-ascii 128))
  (elective-ids (list 16 uint))
  (public bool))
```

Creates a named learning pathway — an ordered sequence of up to 16 elective IDs. Any registered participant may call this function. The new pathway is also set as the creator's active pathway.

| Parameter | Type | Description |
|---|---|---|
| `name` | `(string-ascii 128)` | Pathway name |
| `elective-ids` | `(list 16 uint)` | Ordered list of elective IDs (at least one required) |
| `public` | `bool` | Whether the pathway is visible and selectable by other students |

Returns: `(ok pathway-id)` — the newly assigned pathway ID.

---

#### `update-pathway`

```clarity
(update-pathway
  (pathway-id uint)
  (name (string-ascii 128))
  (elective-ids (list 16 uint))
  (public bool))
```

Updates the name, elective sequence, and visibility of a pathway. Only the pathway's owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| `pathway-id` | `uint` | ID of the pathway to update |
| `name` | `(string-ascii 128)` | New pathway name |
| `elective-ids` | `(list 16 uint)` | Updated ordered elective list |
| `public` | `bool` | Updated visibility flag |

Returns: `(ok true)` on success.

---

#### `set-active-pathway`

```clarity
(set-active-pathway (pathway-id uint))
```

Sets the calling student's active pathway. The student may set their own pathway or any pathway marked as public.

| Parameter | Type | Description |
|---|---|---|
| `pathway-id` | `uint` | ID of the pathway to activate |

Returns: `(ok true)` on success.

---

### Governance Proposals

---

#### `submit-proposal`

```clarity
(submit-proposal
  (proposal-type uint)
  (title (string-ascii 128))
  (description (string-ascii 512))
  (payload-id uint))
```

Submits a general governance proposal. Any registered participant may call this function. The proposal enters a pending state and opens a voting window of approximately 7 days.

| Parameter | Type | Description |
|---|---|---|
| `proposal-type` | `uint` | One of: `u1` (add elective), `u2` (archive elective), `u3` (new track), `u4` (modify track), `u5` (policy change) |
| `title` | `(string-ascii 128)` | Proposal title |
| `description` | `(string-ascii 512)` | Proposal description |
| `payload-id` | `uint` | Reference ID relevant to the proposal type (e.g., an elective ID for archive proposals) |

Returns: `(ok proposal-id)` — the newly assigned proposal ID.

---

#### `propose-new-elective`

```clarity
(propose-new-elective
  (title (string-ascii 128))
  (description (string-ascii 512))
  (instructor principal)
  (credits uint)
  (capacity uint)
  (track-id uint)
  (prerequisites (list 8 uint))
  (prop-title (string-ascii 128))
  (prop-desc (string-ascii 512)))
```

Submits a governance proposal that includes the full specification for a new elective. If the proposal passes and is executed, the elective is created from the attached data. Any registered participant may call this function.

| Parameter | Type | Description |
|---|---|---|
| `title` | `(string-ascii 128)` | Title of the proposed elective |
| `description` | `(string-ascii 512)` | Description of the proposed elective |
| `instructor` | `principal` | Principal to assign as the elective's instructor |
| `credits` | `uint` | Credit value for the proposed elective |
| `capacity` | `uint` | Seat capacity for the proposed elective |
| `track-id` | `uint` | Track to assign the elective to, or `u0` for unassigned |
| `prerequisites` | `(list 8 uint)` | Prerequisite elective IDs |
| `prop-title` | `(string-ascii 128)` | Title of the governance proposal itself |
| `prop-desc` | `(string-ascii 512)` | Description of the governance proposal itself |

Returns: `(ok proposal-id)` — the newly assigned proposal ID.

---

#### `propose-new-track`

```clarity
(propose-new-track
  (name (string-ascii 128))
  (description (string-ascii 512))
  (required-credits uint)
  (elective-ids (list 32 uint))
  (prop-title (string-ascii 128))
  (prop-desc (string-ascii 512)))
```

Submits a governance proposal that includes the full specification for a new program track. If the proposal passes and is executed, the track is created from the attached data. Any registered participant may call this function.

| Parameter | Type | Description |
|---|---|---|
| `name` | `(string-ascii 128)` | Name of the proposed track |
| `description` | `(string-ascii 512)` | Description of the proposed track |
| `required-credits` | `uint` | Required credits for the proposed track |
| `elective-ids` | `(list 32 uint)` | Elective IDs to include in the proposed track |
| `prop-title` | `(string-ascii 128)` | Title of the governance proposal itself |
| `prop-desc` | `(string-ascii 512)` | Description of the governance proposal itself |

Returns: `(ok proposal-id)` — the newly assigned proposal ID.

---

#### `cast-vote`

```clarity
(cast-vote (proposal-id uint) (vote uint))
```

Casts a vote on an active proposal. Any registered participant may vote once per proposal. Voting must occur before the proposal's `voting-ends-at` block height.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | ID of the proposal to vote on |
| `vote` | `uint` | `u1` for yes, `u2` for no, `u3` for abstain |

Returns: `(ok true)` on success.

---

#### `finalize-proposal`

```clarity
(finalize-proposal (proposal-id uint))
```

Finalizes a proposal after its voting period has ended. Any principal may call this function. Evaluates whether quorum was reached (at least 50% of all registered participants voted) and whether the approval threshold was met (at least 60% of yes + no votes were yes). Sets the proposal status to either `PROPOSAL-PASSED` or `PROPOSAL-REJECTED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | ID of the proposal to finalize |

Returns: `(ok true)` if the proposal passed, `(ok false)` if it was rejected.

---

#### `execute-proposal`

```clarity
(execute-proposal (proposal-id uint))
```

Executes a passed proposal, applying its on-chain effects. Only admins may call this function. Supported execution effects:

- `PROPOSAL-ADD-ELECTIVE`: Creates the elective from the attached `proposal-elective-data`.
- `PROPOSAL-ARCHIVE-ELECTIVE`: Archives the elective referenced by `payload-id`.
- `PROPOSAL-NEW-TRACK`: Creates the track from the attached `proposal-track-data`.

Sets the proposal status to `PROPOSAL-EXECUTED` upon completion.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | ID of the passed proposal to execute |

Returns: `(ok true)` on success.

---

### Read-Only Queries

| Function | Parameters | Returns |
|---|---|---|
| `get-participant` | `(who principal)` | Participant record or `none` |
| `get-elective` | `(elective-id uint)` | Elective record or `none` |
| `get-track` | `(track-id uint)` | Track record or `none` |
| `get-enrollment` | `(student principal) (elective-id uint)` | Enrollment record or `none` |
| `get-student-enrollments` | `(student principal)` | List of enrolled elective IDs or `none` |
| `get-instructor-electives` | `(instructor principal)` | List of owned elective IDs or `none` |
| `get-student-track` | `(student principal)` | Selected track record or `none` |
| `get-pathway` | `(pathway-id uint)` | Pathway record or `none` |
| `get-student-active-pathway` | `(student principal)` | Active pathway record or `none` |
| `get-proposal` | `(proposal-id uint)` | Proposal record or `none` |
| `get-vote` | `(voter principal) (proposal-id uint)` | Vote record or `none` |
| `get-proposal-elective-data` | `(proposal-id uint)` | Pending elective data or `none` |
| `get-proposal-track-data` | `(proposal-id uint)` | Pending track data or `none` |
| `get-counters` | none | Tuple of all global ID counters and total registered count |
| `is-voting-open` | `(proposal-id uint)` | `true` if the proposal is in the active voting window |
| `has-completed` | `(student principal) (elective-id uint)` | `true` if the student has completed the elective |
| `get-elective-credits` | `(elective-id uint)` | `(some uint)` credit value, or `none` |
| `get-governance-params` | none | Tuple of `voting-period-blocks`, `quorum-bps`, and `approval-bps` |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

### Install Clarinet

Using Homebrew (macOS and Linux):

```bash
brew install clarinet
```

Using the installer script:

```bash
curl -L https://install.clarinet.sh | sh
```

Verify the installation:

```bash
clarinet --version
```

### Project Setup

1. Clone the repository:

```bash
git clone https://github.com/your-org/elective-chain.git
cd elective-chain
```

2. Verify the contract is recognized by Clarinet:

```bash
clarinet check
```

This command parses all Clarity files in the `contracts/` directory and reports any syntax or type errors.

---

## Deployment

### Local Development (Clarinet Console)

Start an interactive Clarity REPL session with the contract loaded:

```bash
clarinet console
```

Bootstrap the first admin from the deployer principal:

```clarinet
(contract-call? .elective-chain bootstrap-admin "Root Admin")
```

Register an instructor:

```clarinet
(contract-call? .elective-chain register-participant
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
  u2
  "Dr. Alice")
```

Register a student:

```clarinet
(contract-call? .elective-chain register-participant
  'ST3NBRSFKX28FQ2ZJ1MAKX58HKHSDGNV5N7R21XCP
  u3
  "Bob Student")
```

### Devnet Deployment

Clarinet ships with a local Stacks devnet. Start it with:

```bash
clarinet integrate
```

This launches a local Bitcoin node, Stacks node, and the Hiro API server. Contracts are deployed automatically according to your `Clarinet.toml` configuration.

### Testnet Deployment

1. Ensure your `Clarinet.toml` defines the contract under `[contracts.elective-chain]`.

2. Fund a deployment wallet with testnet STX from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Deploy using the Clarinet CLI:

```bash
clarinet deployments apply --testnet
```

Or deploy with the Stacks CLI directly:

```bash
stx deploy_contract contracts/elective-chain.clar elective-chain 2000 0 --testnet
```

4. After deployment, call `bootstrap-admin` once from the deploying wallet to initialize the contract's first administrator before any other operations are performed.

### Mainnet Deployment

1. Audit the contract thoroughly before deploying to mainnet.

2. Fund your deployment principal with sufficient STX to cover the deployment transaction fee.

3. Apply the mainnet deployment plan:

```bash
clarinet deployments apply --mainnet
```

4. Confirm the transaction on the [Stacks Explorer](https://explorer.hiro.so).

5. Call `bootstrap-admin` from the deploying wallet to complete initialization.

---

## Testing

Run the full test suite with Clarinet:

```bash
clarinet test
```

Run a specific test file:

```bash
clarinet test tests/elective-chain_test.ts
```

Generate a coverage report:

```bash
clarinet test --coverage
```

The coverage report is written to `coverage.lcov` and can be visualized with any LCOV-compatible tool.

---

## License

This project is released under the MIT License. See [LICENSE](LICENSE) for details.