; Clinic and pharmacy queue - 8086 DOS EXE, one day per run.
; Assemble in emu8086. All amounts are unsigned whole pesos.
.model small
.stack 100h

MAX_PATIENTS equ 10
NAME_SIZE    equ 20
SENIOR_AGE   equ 60
MED_COUNT    equ 4
LOW_LIMIT    equ 5
MAX_STOCK    equ 255

; Write a dollar-terminated message at DS:DX. Consumes AX and DX.
; Use character output for user input, which can contain a dollar sign.
say macro msg
    lea     dx, msg
    mov     ah, 09h
    int     21h
endm

.data
; Main menu and validation messages
menu             db 13,10,'========== CLINIC & PHARMACY ==========',13,10
                 db '  1  Register patient',13,10
                 db '  2  View queue',13,10
                 db '  3  Dispense medicine and bill',13,10
                 db '  4  Inventory and restock',13,10
                 db '  5  Daily summary',13,10
                 db '  6  Exit',13,10,'Choice (1-6): $'
nl               db 13,10,'$'
invalid          db 'Enter a whole number in the indicated range.',13,10,'$'

; Intake and queue display
idPrompt         db 'Patient ID (1001-9999): $'
fullMsg          db 'All 10 patient records are in use.',13,10,'$'
duplicate        db 'That ID is already registered.',13,10,'$'
namePrompt       db 'Name (1-20 characters): $'
badName          db 'Use 1-20 printable characters with at least one non-space.',13,10,'$'
agePrompt        db 'Age (1-120): $'
servicePrompt    db '1 General consultation   2 Dental care   3 Lab diagnostics   4 Pharmacy only',13,10
                 db 'Service (1-4): $'
pwdPrompt        db 'PWD (0 no, 1 yes): $'
eligible         db 'Senior/PWD discount enabled (25%).',13,10,'$'
registered       db 'Patient added to queue.',13,10,'$'
queueHead        db '--- CURRENT PATIENT QUEUE ---',13,10
                 db 'ID    Name                  Age    Service                Status',13,10,'$'
emptyMsg         db 'No patients registered.',13,10,'$'
gap              db '  $'
waiting          db 'WAITING',13,10,'$'
served           db 'SERVED',13,10,'$'
svc1             db 'General consultation   $'
svc2             db 'Dental care            $'
svc3             db 'Lab diagnostics        $'
svc4             db 'Pharmacy only          $'
serviceNames     dw offset svc1, offset svc2, offset svc3, offset svc4
missing          db 'Patient ID not found.',13,10,'$'
already          db 'Patient already billed.',13,10,'$'

; Inventory columns begin at offsets 0, 5, 27, 34 and 39.
inventoryHead    db '--- PHARMACY INVENTORY ---',13,10
                 db 'Code Medicine              PHP    Qty  Status',13,10,'$'
med1             db 'Paracetamol 500mg     $'
med2             db 'Amoxicillin 500mg     $'
med3             db 'Cetirizine 10mg       $'
med4             db 'Vitamin C 500mg       $'
okMsg            db '  OK$'
restocked        db 'Restocked. New stock: $'
medNames         dw offset med1, offset med2, offset med3, offset med4
lowMsg           db '  [LOW STOCK]$'
medPrompt        db 'Medicine (1-4, 0 none): $'
qtyPrompt        db 'Quantity (0-255, 0 none): $'
shortMsg         db 'Insufficient stock. Choose again.',13,10,'$'
restockPrompt    db 'Code to restock (1-4, 0 return): $'
addPrompt        db 'Units to add (1-255): $'
overflowMsg      db 'Stock cannot exceed 255. No change made.',13,10,'$'

; Itemized bill and end-of-day totals
paidMsg          db 'Payment recorded. Patient status updated to SERVED.',13,10,'$'
billHead         db '--- PATIENT BILL (PHP) ---',13,10,'ID: $'
medicineMsg      db 'Medicine:               $'
feeMsg           db 'Service fee:            $'
unitsMsg         db 'Quantity x unit price:  $'
timesMsg         db ' x $'
subtotalMsg      db 'Medicine subtotal:      $'
grossMsg         db 'Gross total:            $'
discountMsg      db 'Senior/PWD (25%):       $'
netMsg           db 'Net payable:            $'
summaryHead      db '--- DAILY SUMMARY ---',13,10,'Registered:             $'
servedMsg        db 'Served:                 $'
waitingMsg       db 'Waiting:                $'
stockMsg         db 'Remaining units:        $'
valueMsg         db 'Stock value (PHP):      $'
revenueMsg       db 'Daily revenue (PHP):    $'

; DOS 0Ah reserves one byte for CR. Extra capacity lets us detect
; overlong names instead of accepting a silently truncated 20th byte.
lineBuf          db 64,0,64 dup(0)

; SI is the zero-based patient index. Byte fields use SI directly.
; IDs use 2*SI and names occupy NAME_SIZE bytes starting at NAME_SIZE*SI.
; Only records below patientCount are visible. Slots are never reused.
patientCount     dw 0
servedCount      dw 0
pat_ids          dw MAX_PATIENTS dup(0)
pat_names        db NAME_SIZE * MAX_PATIENTS dup(' ')     ; ten space-padded fields, no terminator
pat_age          db MAX_PATIENTS dup(0)
pat_service      db MAX_PATIENTS dup(0)
pat_disc         db MAX_PATIENTS dup(0)
pat_status       db MAX_PATIENTS dup(0)       ; 0 waiting, 1 billed

; Codes start at 1. Word prices and fees use offset 2*(code - 1).
service_fees     dw 500,800,1200,0
med_prices       dw 50,120,80,150
med_stock        db 30,20,25,15

; The current bill fits a word (maximum 1200 + 255*150 = 39450).
fee              dw 0
quantity         dw 0
subtotal         dw 0
gross            dw 0
discount         dw 0
net              dw 0

; Totals can exceed 65535. Carry into the next word with ADC.
daily_revenue    dw 0,0          ; low word followed by high word
stockUnits       dw 0
stockValue       dw 0,0

.code
; Initialize DS once and dispatch one validated choice per iteration.
; Menu handlers may change all general registers. Only option 6 exits.
main proc
    mov     ax, @data
    mov     ds, ax
menuLoop:
    lea     dx, menu
    mov     bx, 1
    mov     cx, 6
    call    readNumber
    cmp     ax, 1
    jne     option2
    call    registerPatient
    jmp     menuLoop
option2:
    cmp     ax, 2
    jne     option3
    call    showQueue
    jmp     menuLoop
option3:
    cmp     ax, 3
    jne     option4
    call    checkout
    jmp     menuLoop
option4:
    cmp     ax, 4
    jne     option5
    call    restock
    jmp     menuLoop
option5:
    cmp     ax, 5
    jne     quit                      ; readNumber guarantees the only other choice is 6
    call    summary
    jmp     menuLoop
quit:
    mov     ax, 4c00h
    int     21h
main endp

; Read a DOS buffered line. The count excludes the final carriage return.
; Text starts at lineBuf+2. Reset the recall count on every attempt.
; Changes AX and DX. Keeps the caller's bounds and record indices.
readLine proc
    mov     lineBuf[1], 0
    lea     dx, lineBuf
    mov     ah, 0ah
    int     21h
    say     nl
    ret
readLine endp

; DX = prompt, BX = minimum, CX = maximum. Return AX, preserve SI/DI.
; Reject non-digits and overflow before an invalid value can wrap.
readNumber proc
    push    si
    push    di
    mov     di, dx
numberRetry:
    mov     dx, di
    mov     ah, 09h
    int     21h
    call    readLine
    push    cx                        ; save upper bound while CX counts digits
    xor     cx, cx
    mov     cl, lineBuf[1]
    jcxz    badDigits
    lea     si, lineBuf[2]
    xor     ax, ax
digitLoop:
    mov     dx, 10
    mul     dx
    jc      badDigits                 ; high product word is nonzero
    mov     dl, [si]
    sub     dl, '0'
    cmp     dl, 9
    ja      badDigits                 ; unsigned subtraction also rejects bytes below '0'
    add     ax, dx                    ; DH is zero after successful MUL
    jc      badDigits                 ; adding the final digit can still overflow
    inc     si
    loop    digitLoop
    pop     cx
    cmp     ax, bx
    jb      numberError
    cmp     ax, cx
    ja      numberError
    pop     di
    pop     si
    ret
badDigits:
    pop     cx                        ; restore upper bound before retrying
numberError:
    say     invalid
    jmp     numberRetry
readNumber endp

; Print unsigned AX by zero-extending it to DX:AX. Preserves BX, CX, SI, DI.
printWord proc
    xor     dx, dx
    call    printWide
    ret
printWord endp

; Print unsigned DX:AX. Divide the high word first, carrying its remainder
; into the low division. Stack up to ten digits for left-to-right output.
; Preserve BX, CX, SI and DI. A zero dividend still emits one digit.
printWide proc
    push    bx
    push    cx
    push    di
    xor     cx, cx
    mov     bx, 10
divideNext:
    mov     di, ax
    mov     ax, dx
    xor     dx, dx
    div     bx                        ; AX = high quotient, DX = remainder (0..9)
    xchg    ax, di                    ; keep high quotient in DI, restore low dividend
    div     bx                        ; AX = low quotient, DX = next decimal digit
    push    dx
    inc     cx
    mov     dx, di
    or      di, ax                    ; finish only when both quotient words are zero
    jnz     divideNext
emitNext:
    pop     dx
    add     dl, '0'
    mov     ah, 02h
    int     21h
    loop    emitNext
    pop     di
    pop     cx
    pop     bx
    ret
printWide endp

; Print unsigned AX and advance to the next line. Changes AX and DX.
printLine proc
    call    printWord
    say     nl
    ret
printLine endp

; Right-align AX (0-999) in three columns.
printThree proc
    push    ax
    mov     dl, ' '
    cmp     ax, 100
    jae     aligned
    mov     ah, 02h
    int     21h
    pop     ax
    push    ax
    cmp     ax, 10
    jae     aligned
    mov     ah, 02h
    int     21h
aligned:
    pop     ax
    call    printWord
    ret
printThree endp

; Scan registered IDs in arrival order. BX = 2*SI for each word comparison.
; Return AX = ID, SI = record index or patientCount if absent.
findPatient proc
    lea     dx, idPrompt
    mov     bx, 1001
    mov     cx, 9999
    call    readNumber
    xor     si, si
searchNext:
    cmp     si, patientCount
    jae     searchDone                ; never inspect an unused ID slot
    mov     bx, si
    shl     bx, 1
    cmp     pat_ids[bx], ax
    je      searchDone
    inc     si
    jmp     searchNext
searchDone:
    ret
findPatient endp

; Append a unique patient at SI = patientCount. Reject a full queue or
; duplicate before writing any fields. Increment the count only after all
; inputs pass validation. A new slot starts in the waiting state.
registerPatient proc
    cmp     patientCount, MAX_PATIENTS
    jb      roomLeft
    say     fullMsg
    ret
roomLeft:
    call    findPatient
    cmp     si, patientCount
    je      newPatient
    say     duplicate
    ret
newPatient:
    mov     bx, si
    shl     bx, 1
    mov     pat_ids[bx], ax
    call    readName

    lea     dx, agePrompt
    mov     bx, 1
    mov     cx, 120
    call    readNumber
    mov     pat_age[si], al
    lea     dx, servicePrompt
    mov     bx, 1
    mov     cx, 4
    call    readNumber
    mov     pat_service[si], al

    cmp     pat_age[si], SENIOR_AGE
    jae     grantDiscount             ; seniors qualify without a PWD prompt
    lea     dx, pwdPrompt
    xor     bx, bx
    mov     cx, 1
    call    readNumber
    or      ax, ax
    jz      finishIntake              ; younger patient without PWD eligibility
grantDiscount:
    mov     pat_disc[si], 1
    say     eligible
finishIntake:
    inc     patientCount
    say     registered
    ret
registerPatient endp

; Read a printable, nonblank name for patient SI. BX counts checked bytes.
; DI points into the destination field. Preserve SI across retries.
readName proc
askName:
    say     namePrompt
    call    readLine
    xor     cx, cx
    mov     cl, lineBuf[1]
    jcxz    nameError
    cmp     cl, NAME_SIZE
    ja      nameError
    xor     bx, bx
    xor     dl, dl                    ; DL becomes 1 on the first non-space
checkName:
    mov     al, lineBuf[bx+2]
    cmp     al, 32
    jb      nameError
    cmp     al, 126
    ja      nameError
    cmp     al, ' '
    je      nextChar
    mov     dl, 1
nextChar:
    inc     bx
    loop    checkName
    or      dl, dl
    jnz     saveName
nameError:
    say     badName
    jmp     askName
saveName:
    mov     ax, NAME_SIZE
    mul     si
    mov     di, ax                    ; name offset = record * 20
    mov     cx, bx                    ; copy validated bytes only, leaving padding intact
    xor     bx, bx
copyName:
    mov     al, lineBuf[bx+2]
    mov     pat_names[di], al
    inc     bx
    inc     di
    loop    copyName
    ret
readName endp

; Render patient SI without status or newline. Preserve SI and medicine DI.
; Print exactly 20 bytes with DOS 02h so '$' is safe in a name.
printPatient proc
    mov     bx, si
    shl     bx, 1
    mov     ax, pat_ids[bx]
    call    printWord
    say     gap
    mov     ax, NAME_SIZE
    mul     si
    mov     bx, ax
    mov     cx, NAME_SIZE
nameOut:
    mov     dl, pat_names[bx]
    mov     ah, 02h
    int     21h
    inc     bx
    loop    nameOut
    say     gap
    xor     ax, ax
    mov     al, pat_age[si]
    call    printThree
    say     gap
    say     gap
    call    serviceOffset
    mov     dx, serviceNames[bx]
    mov     ah, 09h
    int     21h
    ret
printPatient endp

; Input SI = patient index. Return BX = 2*(service code - 1) for either
; the service label or the matching fee. All other registers are preserved.
serviceOffset proc
    xor     bx, bx
    mov     bl, pat_service[si]
    dec     bx
    shl     bx, 1
    ret
serviceOffset endp

; Visit each registered SI once, including billed patients. An empty queue
; returns before the first array access. Status zero selects WAITING.
showQueue proc
    cmp     patientCount, 0
    jne     queueStart
    say     emptyMsg
    ret
queueStart:
    say     queueHead
    xor     si, si
queueRow:
    call    printPatient
    cmp     pat_status[si], 0
    jne     billedRow
    say     waiting
    jmp     nextRow
billedRow:
    say     served
nextRow:
    inc     si
    cmp     si, patientCount
    jb      queueRow
    ret
showQueue endp

; List all medicines. Keep SI intact for checkout. DI ends at MED_COUNT.
; DI indexes byte stock, BX indexes word prices and name pointers.
inventory proc
    say     inventoryHead
    xor     di, di
medicineRow:
    mov     ax, di
    inc     ax
    call    printWord
    say     gap
    say     gap
    mov     bx, di
    shl     bx, 1
    mov     dx, medNames[bx]
    mov     ah, 09h
    int     21h
    mov     ax, med_prices[bx]
    call    printThree
    say     gap
    say     gap
    xor     ax, ax
    mov     al, med_stock[di]
    call    printThree
    cmp     med_stock[di], LOW_LIMIT
    ja      stockOK                   ; five units or fewer need a warning
    say     lowMsg
    jmp     stockEnd
stockOK:
    say     okMsg
stockEnd:
    say     nl
    inc     di
    cmp     di, MED_COUNT
    jb      medicineRow
    ret
inventory endp

; Repeat until code zero. DI holds the selected stock index across input.
; Compute the proposed byte count in AL so overflow leaves stock unchanged.
restock proc
stockMenu:
    call    inventory
    lea     dx, restockPrompt
    xor     bx, bx
    mov     cx, MED_COUNT
    call    readNumber
    or      ax, ax
    jz      stockDone
    dec     ax
    mov     di, ax
    lea     dx, addPrompt
    mov     bx, 1
    mov     cx, MAX_STOCK
    call    readNumber
    add     al, med_stock[di]
    jc      tooMany                   ; byte carry means result > 255
    mov     med_stock[di], al
    say     restocked
    xor     ax, ax
    mov     al, med_stock[di]
    call    printLine
    jmp     stockMenu
tooMany:
    say     overflowMsg
    jmp     stockMenu
stockDone:
    ret
restock endp

; Bill a waiting patient exactly once. SI identifies the patient throughout.
; Reject unknown or served IDs before dispensing. DI = medicine code - 1
; when a code is selected. A zero quantity incurs only the service fee.
checkout proc
    call    findPatient
    cmp     si, patientCount
    jb      foundPatient
    say     missing
    ret
foundPatient:
    cmp     pat_status[si], 0
    je      startBill
    say     already
    ret
startBill:
    call    printPatient
    say     nl
    call    serviceOffset
    mov     ax, service_fees[bx]
    mov     fee, ax
    mov     quantity, 0
    mov     subtotal, 0
    call    inventory
chooseMed:
    lea     dx, medPrompt
    xor     bx, bx
    mov     cx, MED_COUNT
    call    readNumber
    or      ax, ax
    jz      totals                    ; code zero skips the entire medicine lookup
    dec     ax
    mov     di, ax
    lea     dx, qtyPrompt
    xor     bx, bx
    mov     cx, MAX_STOCK
    call    readNumber
    cmp     al, med_stock[di]
    jbe     dispense                  ; allow exact depletion, retry before any write
    say     shortMsg
    jmp     chooseMed
dispense:
    mov     quantity, ax
    sub     med_stock[di], al
    mov     bx, di
    shl     bx, 1
    mul     med_prices[bx]            ; 255 * 150 fits in AX
    mov     subtotal, ax
totals:
    mov     ax, fee
    add     ax, subtotal
    mov     gross, ax
    mov     discount, 0
    cmp     pat_disc[si], 1
    jne     collect                   ; leave discount zero for an ineligible patient
    shr     ax, 1                     ; original 8086 supports immediate count 1
    shr     ax, 1                     ; floor(gross / 4), applied only once
    mov     discount, ax
collect:
    mov     ax, gross
    sub     ax, discount
    mov     net, ax
    ; Commit once, after all input and stock checks have succeeded.
    add     daily_revenue, ax
    adc     daily_revenue[2], 0
    mov     pat_status[si], 1
    inc     servedCount
    call    printBill
    ret
checkout endp

; Print the committed bill for SI. Only use medicine index DI for a
; positive quantity. BX then selects both the name pointer and unit price.
printBill proc
    say     billHead
    call    printPatient
    say     nl
    say     feeMsg
    mov     ax, fee
    call    printLine
    cmp     quantity, 0
    je      billTotals                ; DI may be past the table when no code was selected
    say     medicineMsg
    mov     bx, di
    shl     bx, 1
    mov     dx, medNames[bx]
    mov     ah, 09h
    int     21h
    say     nl
    say     unitsMsg
    mov     ax, quantity
    call    printWord
    say     timesMsg
    mov     ax, med_prices[bx]
    call    printLine
billTotals:
    say     subtotalMsg
    mov     ax, subtotal
    call    printLine
    say     grossMsg
    mov     ax, gross
    call    printLine
    say     discountMsg
    mov     ax, discount
    call    printLine
    say     netMsg
    mov     ax, net
    call    printLine
    say     paidMsg
    ret
printBill endp

; Recompute stock from the live inventory on each visit. DI indexes units
; and BX = 2*DI indexes prices. Sum DX:AX products into a two-word value.
; Waiting = registered - served. Reporting never changes revenue or stock.
summary proc
    mov     stockUnits, 0
    mov     stockValue, 0
    mov     stockValue[2], 0
    xor     di, di
sumStock:
    xor     ax, ax
    mov     al, med_stock[di]
    add     stockUnits, ax
    mov     bx, di
    shl     bx, 1
    mul     med_prices[bx]
    add     stockValue, ax
    adc     stockValue[2], dx
    inc     di
    cmp     di, MED_COUNT
    jb      sumStock
    say     summaryHead
    mov     ax, patientCount
    call    printLine
    say     servedMsg
    mov     ax, servedCount
    call    printLine
    say     waitingMsg
    mov     ax, patientCount
    sub     ax, servedCount
    call    printLine
    say     stockMsg
    mov     ax, stockUnits
    call    printLine
    say     valueMsg
    mov     ax, stockValue
    mov     dx, stockValue[2]
    call    printWide
    say     nl
    say     revenueMsg
    mov     ax, daily_revenue
    mov     dx, daily_revenue[2]
    call    printWide
    say     nl
    ret
summary endp
end main
