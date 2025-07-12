# 💰 Payment Streaming Contract

> 🚀 Stream STX payments over time instead of sending them all at once!

## 📖 Overview

The Payment Streaming Contract allows users to create **time-based payment streams** where funds are released gradually over a specified duration. Perfect for salaries, subscriptions, vesting schedules, or any scenario where you want to distribute payments over time! ⏰

## ✨ Key Features

- 🎯 **Create Streams**: Set up payment streams with custom duration and amounts
- 💸 **Withdraw Funds**: Recipients can withdraw available funds at any time
- ❌ **Cancel Streams**: Senders can cancel streams and recover remaining funds
- 📊 **Track Progress**: Monitor stream progress and status in real-time
- 🔒 **Emergency Withdrawal**: Recipients can claim remaining funds after stream expires
- 📈 **Analytics**: View contract statistics and withdrawal history

## 🛠️ Core Functions

### Public Functions

#### `create-stream`
```clarity
(create-stream recipient total-amount duration-blocks)
```
Creates a new payment stream.
- `recipient`: Principal who will receive the streamed payments
- `total-amount`: Total STX amount to be streamed (in microSTX)
- `duration-blocks`: Number of blocks over which to stream the payment

#### `withdraw-from-stream`
```clarity
(withdraw-from-stream stream-id)
```
Allows recipients to withdraw available funds from their stream.

#### `cancel-stream`
```clarity
(cancel-stream stream-id)
```
Allows senders to cancel a stream and recover remaining funds.

#### `emergency-withdraw`
```clarity
(emergency-withdraw stream-id)
```
Allows recipients to withdraw all remaining funds 24 hours after stream completion.

### Read-Only Functions

#### `get-stream`
Returns complete stream information by ID.

#### `get-available-amount`
Calculates how much STX is currently available for withdrawal.

#### `get-stream-progress`
Returns completion percentage (0-100).

#### `get-stream-status`
Returns current status: "pending", "active", "completed", or "cancelled".

#### `get-user-sent-streams` / `get-user-received-streams`
Lists all stream IDs for a user.

## 🚀 Quick Start

### 1. Deploy the Contract
```bash
clarinet deploy
```

### 2. Create Your First Stream
```bash
clarinet console
```

```clarity
;; Create a stream of 1000 STX over 1000 blocks
(contract-call? .payment-streaming create-stream 'ST1RECIPIENT 1000000000 u1000)
```

### 3. Check Stream Status
```clarity
;; Get stream details
(contract-call? .payment-streaming get-stream u1)

;; Check available amount
(contract-call? .payment-streaming get-available-amount u1)
```

### 4. Withdraw Funds (as recipient)
```clarity
(contract-call? .payment-streaming withdraw-from-stream u1)
```

## 💡 Use Cases

- 💼 **Payroll**: Stream employee salaries over time
- 🎮 **Gaming**: Reward distribution for tournaments
- 💰 ** 

