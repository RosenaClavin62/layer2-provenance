## Overview

This PR introduces the provenance-governor contract, delivering a comprehensive governance system for provenance tracking with proposal management, voting mechanisms, and configurable thresholds.

## Changes

### New Contract: provenance-governor

A complete governance framework for decentralized decision-making:

**Proposal Lifecycle**
- Create proposals with title, description, and optional execution data
- Active voting period with configurable duration (~10 days default)
- Automatic status transitions (pending → active → passed/rejected → executed)
- Proposal cancellation by creator or contract owner
- Execution tracking and status management

**Voting System**
- Weighted voting based on user voting power
- One vote per user per proposal
- Support for yes/no voting
- Vote tracking with timestamps
- Voting power validation before proposal creation and voting

**Governance Membership**
- Contract owner manages member registry
- Active/inactive status tracking
- Member statistics (proposals created, votes cast)
- Membership requirement for proposal creation
- Timestamped member additions

**Quorum & Thresholds**
- Configurable quorum requirement (default 10%)
- Configurable approval threshold (default 51%)
- Basis point precision (10000 = 100%)
- Automatic proposal finalization based on thresholds
- Approval rate calculation

**Configuration**
- Adjustable voting periods
- Modifiable quorum thresholds
- Configurable approval thresholds
- Variable proposal deposit requirements
- Owner-controlled parameter updates

**Member & Proposal Tracking**
- Track proposals by creator
- Monitor member activity and participation
- Maintain proposal and vote history
- Support up to 50 proposals per creator

## Technical Details

- **Lines of Code**: 349
- **Functions**: 20 (12 public, 8 read-only)
- **Data Maps**: 5 (proposals, votes, user-voting-power, proposal-creators, governance-members)
- **Proposal Statuses**: 6 distinct states
- **Default Voting Period**: 1440 blocks (~10 days)
- **Default Quorum**: 1000 basis points (10%)
- **Default Approval**: 5100 basis points (51%)

## Testing

Contract passes Clarinet syntax validation with standard warnings for unchecked data (expected for governance configuration and proposal management functions).

## Security Considerations

- Owner-only functions for critical governance parameters
- Member authentication for proposal creation
- Voting power validation prevents unauthorized voting
- Duplicate vote prevention per proposal
- Voting period enforcement prevents late votes
- Execution restricted to passed proposals only
- Proposal deposit requirement prevents spam
