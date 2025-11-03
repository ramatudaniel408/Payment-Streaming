(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_STREAM_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_BALANCE (err u102))
(define-constant ERR_INVALID_DURATION (err u103))
(define-constant ERR_STREAM_ALREADY_EXISTS (err u104))
(define-constant ERR_STREAM_COMPLETED (err u105))
(define-constant ERR_INVALID_AMOUNT (err u106))
(define-constant ERR_STREAM_CANCELLED (err u107))
(define-constant ERR_STREAM_PAUSED (err u108))
(define-constant ERR_STREAM_NOT_STARTED (err u109))
(define-constant ERR_RECIPIENT_EXISTS (err u110))

(define-data-var stream-counter uint u0)

(define-map streams
  uint
  {
    sender: principal,
    recipient: principal,
    total-amount: uint,
    amount-per-block: uint,
    start-block: uint,
    end-block: uint,
    withdrawn: uint,
    cancelled: bool,
    paused: bool,
    paused-blocks: uint
  }
)

(define-map user-streams principal (list 50 uint))

(define-map withdraw-operators
  { owner: principal, operator: principal }
  bool
)

(define-public (create-stream (recipient principal) (total-amount uint) (duration-blocks uint))
  (let
    (
      (stream-id (+ (var-get stream-counter) u1))
      (current-block stacks-block-height)
      (end-block (+ current-block duration-blocks))
      (amount-per-block (/ total-amount duration-blocks))
    )
    (asserts! (> total-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (>= (stx-get-balance tx-sender) total-amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    
    (map-set streams stream-id
      {
        sender: tx-sender,
        recipient: recipient,
        total-amount: total-amount,
        amount-per-block: amount-per-block,
        start-block: current-block,
        end-block: end-block,
        withdrawn: u0,
        cancelled: false,
        paused: false,
        paused-blocks: u0
      }
    )
    
    (map-set user-streams tx-sender 
      (unwrap! (as-max-len? (append (default-to (list) (map-get? user-streams tx-sender)) stream-id) u50) ERR_INVALID_AMOUNT))
    
    (map-set user-streams recipient
      (unwrap! (as-max-len? (append (default-to (list) (map-get? user-streams recipient)) stream-id) u50) ERR_INVALID_AMOUNT))
    
    (var-set stream-counter stream-id)
    (ok stream-id)
  )
)

(define-public (withdraw-from-stream (stream-id uint))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
      (current-block stacks-block-height)
      (available-amount (get-available-amount stream-id))
    )
    (asserts! (is-eq tx-sender (get recipient stream-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    (asserts! (not (get paused stream-data)) ERR_STREAM_PAUSED)
    (asserts! (> available-amount u0) ERR_INSUFFICIENT_BALANCE)
    
    (try! (as-contract (stx-transfer? available-amount tx-sender (get recipient stream-data))))
    
    (map-set streams stream-id
      (merge stream-data { withdrawn: (+ (get withdrawn stream-data) available-amount) })
    )
    
    (ok available-amount)
  )
)

(define-public (cancel-stream (stream-id uint))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
      (available-to-recipient (get-available-amount stream-id))
      (remaining-amount (- (get total-amount stream-data) (get withdrawn stream-data) available-to-recipient))
    )
    (asserts! (is-eq tx-sender (get sender stream-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    
    (if (> available-to-recipient u0)
      (try! (as-contract (stx-transfer? available-to-recipient tx-sender (get recipient stream-data))))
      true
    )
    
    (if (> remaining-amount u0)
      (try! (as-contract (stx-transfer? remaining-amount tx-sender (get sender stream-data))))
      true
    )
    
    (map-set streams stream-id
      (merge stream-data { 
        cancelled: true,
        withdrawn: (+ (get withdrawn stream-data) available-to-recipient)
      })
    )
    
    (ok true)
  )
)

(define-read-only (get-stream (stream-id uint))
  (map-get? streams stream-id)
)

(define-read-only (get-available-amount (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data
    (let
      (
        (current-block stacks-block-height)
        (start-block (get start-block stream-data))
        (end-block (get end-block stream-data))
        (amount-per-block (get amount-per-block stream-data))
        (withdrawn (get withdrawn stream-data))
        (total-amount (get total-amount stream-data))
      )
      (if (or (get cancelled stream-data) (get paused stream-data))
        u0
        (if (<= current-block start-block)
          u0
          (if (>= current-block end-block)
            (- total-amount withdrawn)
            (let
              (
                (blocks-elapsed (- current-block start-block))
                (adjusted-blocks (- blocks-elapsed (get paused-blocks stream-data)))
                (total-available (* adjusted-blocks amount-per-block))
              )
              (if (> total-available withdrawn)
                (- total-available withdrawn)
                u0
              )
            )
          )
        )
      )
    )
    u0
  )
)

(define-read-only (get-user-streams (user principal))
  (default-to (list) (map-get? user-streams user))
)

(define-read-only (is-operator-approved (owner principal) (operator principal))
  (default-to false (map-get? withdraw-operators { owner: owner, operator: operator }))
)

(define-read-only (get-stream-progress (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data
    (let
      (
        (current-block stacks-block-height)
        (start-block (get start-block stream-data))
        (end-block (get end-block stream-data))
        (total-duration (- end-block start-block))
        (elapsed-duration (if (> current-block start-block) (- current-block start-block) u0))
      )
      (if (>= elapsed-duration total-duration)
        u100
        (/ (* elapsed-duration u100) total-duration)
      )
    )
    u0
  )
)

(define-read-only (is-stream-completed (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data
    (let
      (
        (current-block stacks-block-height)
        (end-block (get end-block stream-data))
        (withdrawn (get withdrawn stream-data))
        (total-amount (get total-amount stream-data))
      )
      (and 
        (>= current-block end-block)
        (>= withdrawn total-amount)
      )
    )
    false
  )
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-public (pause-stream (stream-id uint))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get sender stream-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    (asserts! (not (get paused stream-data)) ERR_STREAM_PAUSED)
    
    (map-set streams stream-id
      (merge stream-data { paused: true })
    )
    
    (ok true)
  )
)

(define-public (resume-stream (stream-id uint))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
      (current-block stacks-block-height)
      (pause-duration (- current-block (get start-block stream-data)))
    )
    (asserts! (is-eq tx-sender (get sender stream-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    (asserts! (get paused stream-data) ERR_STREAM_NOT_FOUND)
    
    (map-set streams stream-id
      (merge stream-data { 
        paused: false,
        paused-blocks: (+ (get paused-blocks stream-data) pause-duration)
      })
    )
    
    (ok true)
  )
)

(define-public (set-withdraw-operator (operator principal) (approved bool))
  (if approved
    (begin
      (map-set withdraw-operators { owner: tx-sender, operator: operator } true)
      (ok true)
    )
    (begin
      (map-delete withdraw-operators { owner: tx-sender, operator: operator })
      (ok true)
    )
  )
)

(define-public (operator-withdraw (stream-id uint))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
      (recipient (get recipient stream-data))
      (available-amount (get-available-amount stream-id))
      (approved (default-to false (map-get? withdraw-operators { owner: recipient, operator: tx-sender })))
    )
    (asserts! approved ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    (asserts! (not (get paused stream-data)) ERR_STREAM_PAUSED)
    (asserts! (> available-amount u0) ERR_INSUFFICIENT_BALANCE)
    (try! (as-contract (stx-transfer? available-amount tx-sender recipient)))
    (map-set streams stream-id
      (merge stream-data { withdrawn: (+ (get withdrawn stream-data) available-amount) })
    )
    (ok available-amount)
  )
)

(define-read-only (is-stream-paused (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data (get paused stream-data)
    false
  )
)

(define-public (create-scheduled-stream (recipient principal) (total-amount uint) (duration-blocks uint) (delay-blocks uint))
  (let
    (
      (stream-id (+ (var-get stream-counter) u1))
      (current-block stacks-block-height)
      (stream-start-block (+ current-block delay-blocks))
      (end-block (+ stream-start-block duration-blocks))
      (amount-per-block (/ total-amount duration-blocks))
    )
    (asserts! (> total-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (>= (stx-get-balance tx-sender) total-amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    
    (map-set streams stream-id
      {
        sender: tx-sender,
        recipient: recipient,
        total-amount: total-amount,
        amount-per-block: amount-per-block,
        start-block: stream-start-block,
        end-block: end-block,
        withdrawn: u0,
        cancelled: false,
        paused: false,
        paused-blocks: u0
      }
    )
    
    (map-set user-streams tx-sender 
      (unwrap! (as-max-len? (append (default-to (list) (map-get? user-streams tx-sender)) stream-id) u50) ERR_INVALID_AMOUNT))
    
    (map-set user-streams recipient
      (unwrap! (as-max-len? (append (default-to (list) (map-get? user-streams recipient)) stream-id) u50) ERR_INVALID_AMOUNT))
    
    (var-set stream-counter stream-id)
    (ok stream-id)
  )
)

(define-read-only (is-stream-active (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data (>= stacks-block-height (get start-block stream-data))
    false
  )
)

(define-public (transfer-stream (stream-id uint) (new-recipient principal))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
      (old-recipient (get recipient stream-data))
      (new-recipient-streams (default-to (list) (map-get? user-streams new-recipient)))
    )
    (asserts! (is-eq tx-sender old-recipient) ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    (asserts! (not (is-eq old-recipient new-recipient)) ERR_RECIPIENT_EXISTS)
    
    (map-set streams stream-id
      (merge stream-data { recipient: new-recipient })
    )
    
    (map-set user-streams new-recipient
      (unwrap! (as-max-len? (append new-recipient-streams stream-id) u50) ERR_INVALID_AMOUNT))
    
    (ok true)
  )
)

(define-read-only (get-stream-recipient (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data (get recipient stream-data)
    tx-sender
  )
)

(define-public (extend-stream (stream-id uint) (additional-amount uint))
  (let
    (
      (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
      (current-block stacks-block-height)
      (blocks-remaining (if (> (get end-block stream-data) current-block)
                           (- (get end-block stream-data) current-block)
                           u0))
      (new-total-amount (+ (get total-amount stream-data) additional-amount))
      (new-end-block (+ (get end-block stream-data) (/ additional-amount (get amount-per-block stream-data))))
    )
    (asserts! (is-eq tx-sender (get sender stream-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get cancelled stream-data)) ERR_STREAM_CANCELLED)
    (asserts! (> additional-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (stx-get-balance tx-sender) additional-amount) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? additional-amount tx-sender (as-contract tx-sender)))
    
    (map-set streams stream-id
      (merge stream-data { 
        total-amount: new-total-amount,
        end-block: new-end-block
      })
    )
    
    (ok new-end-block)
  )
)

(define-read-only (get-stream-remaining-blocks (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data
    (let
      (
        (current-block stacks-block-height)
        (end-block (get end-block stream-data))
      )
      (if (> end-block current-block)
        (- end-block current-block)
        u0
      )
    )
    u0
  )
)
