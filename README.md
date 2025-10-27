# 🏭 Collaborative Manufacturing Pools

> **Empowering SMEs through shared access to expensive manufacturing equipment** 🤝

A decentralized autonomous organization (DAO) smart contract that enables small and medium enterprises (SMEs) to pool their resources and collectively access heavy machinery and manufacturing equipment they couldn't afford individually.

## 🎯 Overview

The Collaborative Manufacturing Pools contract allows businesses to:
- **Pool Resources** 💰 - Contribute funds collectively toward expensive equipment
- **Share Access** ⏰ - Book time slots for machinery usage
- **Democratic Governance** 🗳️ - Vote on pool decisions and proposals
- **Fair Cost Distribution** 📊 - Pay only for actual usage time

## 🚀 Key Features

### Pool Management
- Create manufacturing pools with target funding goals
- Set hourly rates and maximum member limits
- Automatic activation when funding targets are met

### Resource Sharing
- Book machinery time slots with conflict prevention
- Real-time availability checking
- Automatic cost calculation and deduction

### DAO Governance
- Create and vote on proposals for pool decisions
- Voting power based on contribution amount
- Transparent proposal tracking and execution

### Financial Management
- Secure fund contribution and withdrawal
- Member balance tracking
- Revenue analytics for pools

## 📋 Usage Instructions

### Creating a Pool

```clarity
(contract-call? .collaborative-manufacturing-pools create-pool 
    "CNC Machining Pool" 
    "High-precision CNC machine for metal fabrication" 
    u1000000 ; target amount (1M microSTX)
    u50000   ; cost per hour (50K microSTX)
    u10      ; max members
)
```

### Joining a Pool

```clarity
(contract-call? .collaborative-manufacturing-pools join-pool 
    u0       ; pool ID
    u100000  ; contribution amount
)
```

### Booking Machinery Time

```clarity
(contract-call? .collaborative-manufacturing-pools book-machinery 
    u0  ; pool ID
    u1000 ; start time (block height)
    u8    ; duration in hours
)
```

### Creating Governance Proposals

```clarity
(contract-call? .collaborative-manufacturing-pools create-proposal 
    u0 ; pool ID
    "Upgrade machinery maintenance schedule"
    u144 ; voting period (144 blocks ≈ 24 hours)
)
```

## 🔍 Contract Functions

### Public Functions
- `create-pool` - Create a new manufacturing pool
- `join-pool` - Join an existing pool with initial contribution
- `contribute-to-pool` - Add additional funds to a pool
- `book-machinery` - Reserve time slots for equipment usage
- `create-proposal` - Submit governance proposals
- `vote-on-proposal` - Cast votes on active proposals
- `withdraw-from-pool` - Withdraw available funds
- `cancel-booking` - Cancel future bookings with refund

### Read-Only Functions
- `get-pool` - Retrieve pool information
- `get-member-info` - Get member details and contributions
- `get-member-balance` - Check member's available balance
- `get-booking` - Retrieve booking details
- `calculate-booking-cost` - Calculate cost for time duration
- `is-pool-member` - Check if address is pool member
- `get-pool-utilization` - Get funding percentage
- `can-book-time-slot` - Check time slot availability

## 💡 Example Workflow

1. **Pool Creation** 🎯
   - Manufacturing company creates pool for expensive 3D printer
   - Sets target funding of $100K, $50/hour usage rate

2. **Member Recruitment** 👥
   - 5 SMEs join the pool, each contributing $20K
   - Pool becomes active once fully funded

3. **Equipment Usage** 🔧
   - Members book time slots as needed
   - Automated billing based on actual usage
   - Real-time conflict prevention

4. **Governance** 🏛️
   - Vote on maintenance schedules
   - Decide on equipment upgrades
   - Manage pool policies democratically

## 🛡️ Security Features

- **Access Control** - Only pool members can book equipment
- **Conflict Prevention** - Automatic booking collision detection
- **Fund Security** - Secure STX transfers and balance tracking
- **Proposal Validation** - Time-limited voting with member verification

## 📊 Analytics

Track key metrics:
- Pool funding progress and utilization rates
- Member contribution and usage patterns
- Total revenue generated per pool
- Equipment booking efficiency

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

Check contract compilation:
```bash
clarinet check
```

## 🏗️ Architecture

The contract uses a modular design with separate data structures for:
- Pool management and member tracking
- Equipment booking and scheduling
- Governance proposals and voting
- Financial balances and transactions

---

*Built with ❤️ for the collaborative manufacturing community*
