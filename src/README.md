# Clinic and pharmacy queue

[clinic.asm](clinic.asm) is a menu-driven 8086 DOS program. One run represents one day. It holds up to ten patients in memory, tracks four medicines, and records payments in whole Philippine pesos. Exiting discards the day's changes.

## Run it

Open [clinic.asm](clinic.asm) in emu8086, assemble it as a DOS EXE, and run it in the emulator. Type one answer per prompt and press Enter. Numeric prompts accept decimal digits only. An invalid number repeats the prompt.

| Choice | What happens | First line |
| --- | --- | --- |
| 1 | Register a unique ID, name, age and service. Patients under 60 also answer the PWD question. | [316](#registration) |
| 2 | List everyone in registration order. Served patients still occupy their slots. | [449](#queue-display) |
| 3 | Select any waiting patient by ID and bill up to one medicine. Choosing zero for the medicine or quantity still completes checkout. | [544](#checkout) |
| 4 | View stock and add units repeatedly. Enter 0 at the medicine prompt to return. | [511](#restocking) |
| 5 | Show counts, remaining stock, stock value and collected revenue. | [655](#daily-summary) |
| 6 | Return to DOS with exit code 0. | [164](#main-menu) |

For the automated checks, run `python tests/clinic.py` from the repository root on Windows with DOSBox, TASM and LINK installed. The [test script](../tests/clinic.py) accepts `DOSBOX_EXE` for the DOSBox executable and `DOS_TOOLS` for the directory containing the assembler and linker.

## Follow one patient through the program

Start a fresh run and enter each value below on its own line.

1. Enter `1`, `1001`, `Elena Navarro`, `65`, `1`. Registration uses slot 0. Age 65 enables the discount and skips the PWD question. Service 1 costs PHP 500.
2. Enter `2`. Elena appears as **WAITING**. The display reads the same slot from several arrays to assemble one row.
3. Enter `3`, `1001`, `1`, `3`. Three units of Paracetamol cost 3 × 50 = PHP 150. Stock drops from 30 to 27. The gross is PHP 650. Two right shifts give 650 → 325 → 162, so the discount rounds down and the net is **PHP 488**. Checkout records payment immediately and marks Elena **SERVED**. A second checkout for 1001 stops before stock changes.
4. Enter `5`. Expect 1 registered, 1 served, 0 waiting, 87 units, PHP 8,000 in stock and PHP 488 in revenue. The initial stock was worth 30 × 50 + 20 × 120 + 25 × 80 + 15 × 150 = PHP 8,150.
5. Enter `6` to exit.

## Reading the assembly

- **Registers** are small storage locations in the CPU. AX, BX, CX and DX each hold 16 bits. AH and AL are the high and low bytes of AX. The same naming rule applies to the other three. DX:AX treats DX as the upper half and AX as the lower half of a 32-bit number.
- **Addressing** uses byte offsets. DS selects the data segment. `lea dx, menu` loads the address of the menu within it. `mov ax, fee` loads the value stored at fee. SI usually selects a patient and DI often selects a medicine. For patient index 2, age starts at byte 2, ID at byte 4 and name at byte 40 in their respective arrays.
- **Data** uses `db` for bytes and `dw` for two-byte words. `dup` repeats an initial value. A trailing `h` marks hexadecimal. DOS function 09h prints up to a dollar sign. Bytes 13 and 10 move the cursor to the start of the next line.
- **Control flow** normally advances one instruction at a time. A label names a destination. `cmp` sets flags as if subtracting the second operand from the first. Conditional jumps read those flags. The comparisons here use unsigned values. `loop` decrements CX and jumps if CX remains nonzero.
- **Calls** save a return address on the stack. `ret` resumes there. `push` and `pop` save and retrieve words in reverse order. A macro such as `say` expands into instructions at assembly time.
- **DOS services** run through `int 21h`. AH selects the service. Function 02h prints one character from DL, 09h prints text at DS:DX, 0Ah reads a buffered line and 4Ch exits.

## Line-by-line guide

Line numbers refer to [clinic.asm](clinic.asm). Each row shows the source and its effect. Blank lines separate blocks. Consecutive comment lines share a row and describe the surrounding block, and inline comments are covered by the explanation.

[Setup](#setup-and-output-macro) · [Messages](#messages) · [Storage](#working-storage) · [Menu](#main-menu) · [Input](#line-input) · [Number output](#number-output) · [Patient lookup](#patient-lookup) · [Registration](#registration) · [Names](#name-validation) · [Patient display](#patient-display) · [Queue](#queue-display) · [Inventory](#inventory) · [Restocking](#restocking) · [Checkout](#checkout) · [Bill](#bill-display) · [Summary](#daily-summary)

### Setup and output macro

| Line | Source | Explanation |
| ---: | --- | --- |
| 1–2 | `;` comment | Clinic and pharmacy queue - 8086 DOS EXE, one day per run. Assemble in emu8086. All amounts are unsigned whole pesos. |
| 3 | `.model small` | Select the small memory model with one code segment and one data segment. |
| 4 | `.stack 100h` | Reserve 100h (256) bytes for calls, saved registers and digits. |
| 6 | `MAX_PATIENTS equ 10` | Cap registrations per run at ten. |
| 7 | `NAME_SIZE equ 20` | Allocate 20 bytes per name. |
| 8 | `SENIOR_AGE equ 60` | Set the minimum age for automatic eligibility. |
| 9 | `MED_COUNT equ 4` | Set the number of medicine entries. |
| 10 | `LOW_LIMIT equ 5` | Warn at five remaining units or fewer. |
| 11 | `MAX_STOCK equ 255` | Use the largest unsigned byte as the stock ceiling. |
| 13–14 | `;` comment | Write a dollar-terminated message at DS:DX. Consumes AX and DX. Use character output for user input, which can contain a dollar sign. |
| 15 | `say macro msg` | Define a reusable output macro with one argument. |
| 16 | `lea dx, msg` | Point DX at the supplied message. |
| 17 | `mov ah, 09h` | Select DOS string output. |
| 18 | `int 21h` | Write the message up to its dollar terminator. |
| 19 | `endm` | End the macro definition. |

### Messages

| Line | Source | Explanation |
| ---: | --- | --- |
| 21 | `.data` | Begin the data segment. |
| 22 | `;` comment | Main menu and validation messages |
| 23 | `menu db 13,10,'========== CLINIC & PHARMACY ==========',13,10` | Start the menu with a newline and title. |
| 24 | `db '  1  Register patient',13,10` | Append the registration choice. |
| 25 | `db '  2  View queue',13,10` | Append the queue choice. |
| 26 | `db '  3  Dispense medicine and bill',13,10` | Append the billing choice. |
| 27 | `db '  4  Inventory and restock',13,10` | Append the inventory choice. |
| 28 | `db '  5  Daily summary',13,10` | Append the summary choice. |
| 29 | `db '  6  Exit',13,10,'Choice (1-6): $'` | Append exit and the input prompt. The final dollar sign ends the entire menu. |
| 30 | `nl db 13,10,'$'` | Store a reusable line break. |
| 31 | `invalid db 'Enter a whole number in the indicated range.',13,10,'$'` | Explain a failed numeric conversion or range check. |
| 33 | `;` comment | Intake and queue display |
| 34 | `idPrompt db 'Patient ID (1001-9999): $'` | Ask for the lookup or registration ID. |
| 35 | `fullMsg db 'All 10 patient records are in use.',13,10,'$'` | Report that no unused slot remains. |
| 36 | `duplicate db 'That ID is already registered.',13,10,'$'` | Explain why registration rejected an existing ID. |
| 37 | `namePrompt db 'Name (1-20 characters): $'` | Ask for the name. |
| 38 | `badName db 'Use 1-20 printable characters with at least one non-space.',13,10,'$'` | Explain the length and printable character rules. |
| 39 | `agePrompt db 'Age (1-120): $'` | Ask for age. |
| 40 | `servicePrompt db '1 General consultation   2 Dental care   3 Lab diagnostics   4 Pharmacy only',13,10` | Begin the service prompt with four choices. |
| 41 | `db 'Service (1-4): $'` | Finish the same string with the accepted range. |
| 42 | `pwdPrompt db 'PWD (0 no, 1 yes): $'` | Request a yes or no eligibility flag. |
| 43 | `eligible db 'Senior/PWD discount enabled (25%).',13,10,'$'` | Confirm the single discount. |
| 44 | `registered db 'Patient added to queue.',13,10,'$'` | Confirm that intake finished. |
| 45 | `queueHead db '--- CURRENT PATIENT QUEUE ---',13,10` | Start the queue heading. |
| 46 | `db 'ID    Name                  Age    Service                Status',13,10,'$'` | Append labels aligned with the patient fields. |
| 47 | `emptyMsg db 'No patients registered.',13,10,'$'` | Handle a queue with no records. |
| 48 | `gap db '  $'` | Store two spaces for column separation. |
| 49 | `waiting db 'WAITING',13,10,'$'` | End an unbilled row with its status and newline. |
| 50 | `served db 'SERVED',13,10,'$'` | End a billed row with its status and newline. |
| 51 | `svc1 db 'General consultation   $'` | Store the padded label for service 1. |
| 52 | `svc2 db 'Dental care            $'` | Store the padded label for service 2. |
| 53 | `svc3 db 'Lab diagnostics        $'` | Store the padded label for service 3. |
| 54 | `svc4 db 'Pharmacy only          $'` | Store the padded label for service 4. |
| 55 | `serviceNames dw offset svc1, offset svc2, offset svc3, offset svc4` | Store four word addresses so the service code can select a label. |
| 56 | `missing db 'Patient ID not found.',13,10,'$'` | Report an unsuccessful checkout search. |
| 57 | `already db 'Patient already billed.',13,10,'$'` | Explain why checkout cannot repeat. |
| 59 | `;` comment | Inventory columns begin at offsets 0, 5, 27, 34 and 39. |
| 60 | `inventoryHead db '--- PHARMACY INVENTORY ---',13,10` | Start the inventory title. |
| 61 | `db 'Code Medicine              PHP    Qty  Status',13,10,'$'` | Append column headings. |
| 62 | `med1 db 'Paracetamol 500mg     $'` | Label medicine 1 with padding for alignment. |
| 63 | `med2 db 'Amoxicillin 500mg     $'` | Label medicine 2. |
| 64 | `med3 db 'Cetirizine 10mg       $'` | Label medicine 3. |
| 65 | `med4 db 'Vitamin C 500mg       $'` | Label medicine 4. |
| 66 | `okMsg db '  OK$'` | Mark stock above the warning threshold. |
| 67 | `restocked db 'Restocked. New stock: $'` | Introduce the updated quantity. |
| 68 | `medNames dw offset med1, offset med2, offset med3, offset med4` | Store medicine label addresses in code order. |
| 69 | `lowMsg db '  [LOW STOCK]$'` | Mark stock at or below the threshold. |
| 70 | `medPrompt db 'Medicine (1-4, 0 none): $'` | Offer a medicine or a service-only bill. |
| 71 | `qtyPrompt db 'Quantity (0-255, 0 none): $'` | Ask for the number of units to dispense. |
| 72 | `shortMsg db 'Insufficient stock. Choose again.',13,10,'$'` | Explain why selection must restart. |
| 73 | `restockPrompt db 'Code to restock (1-4, 0 return): $'` | Offer a restock target or return to the menu. |
| 74 | `addPrompt db 'Units to add (1-255): $'` | Ask for a positive increment. |
| 75 | `overflowMsg db 'Stock cannot exceed 255. No change made.',13,10,'$'` | Explain why the current stock was kept. |
| 77 | `;` comment | Itemized bill and end-of-day totals |
| 78 | `paidMsg db 'Payment recorded. Patient status updated to SERVED.',13,10,'$'` | Confirm the completed transaction. |
| 79 | `billHead db '--- PATIENT BILL (PHP) ---',13,10,'ID: $'` | Start the bill and introduce the patient ID. |
| 80 | `medicineMsg db 'Medicine:               $'` | Label the selected item. |
| 81 | `feeMsg db 'Service fee:            $'` | Label the service charge. |
| 82 | `unitsMsg db 'Quantity x unit price:  $'` | Introduce the multiplication shown on the bill. |
| 83 | `timesMsg db ' x $'` | Separate quantity and price. |
| 84 | `subtotalMsg db 'Medicine subtotal:      $'` | Label the medicine cost. |
| 85 | `grossMsg db 'Gross total:            $'` | Label the combined charge. |
| 86 | `discountMsg db 'Senior/PWD (25%):       $'` | Label the amount deducted, including zero. |
| 87 | `netMsg db 'Net payable:            $'` | Label the amount recorded as revenue. |
| 88 | `summaryHead db '--- DAILY SUMMARY ---',13,10,'Registered:             $'` | Start the report and introduce the registration count. |
| 89 | `servedMsg db 'Served:                 $'` | Label the completed count. |
| 90 | `waitingMsg db 'Waiting:                $'` | Label the unserved count. |
| 91 | `stockMsg db 'Remaining units:        $'` | Label the combined unit count. |
| 92 | `valueMsg db 'Stock value (PHP):      $'` | Label the remaining inventory value. |
| 93 | `revenueMsg db 'Daily revenue (PHP):    $'` | Label total payments for this run. |

### Working storage

| Line | Source | Explanation |
| ---: | --- | --- |
| 95–96 | `;` comment | DOS 0Ah reserves one byte for CR. Extra capacity lets us detect overlong names instead of accepting a silently truncated 20th byte. |
| 97 | `lineBuf db 64,0,64 dup(0)` | Set capacity to 64, initialize the length byte to zero and reserve 64 bytes for up to 63 characters plus Enter. |
| 99–101 | `;` comment | SI is the zero-based patient index. Byte fields use SI directly. IDs use 2*SI and names occupy NAME_SIZE bytes starting at NAME_SIZE*SI. Only records below patientCount are visible. Slots are never reused. |
| 102 | `patientCount dw 0` | Count visible records and identify the next free slot. |
| 103 | `servedCount dw 0` | Count completed checkouts. |
| 104 | `pat_ids dw MAX_PATIENTS dup(0)` | Reserve ten word IDs. |
| 105 | `pat_names db NAME_SIZE * MAX_PATIENTS dup(' ')` | Pre-fill 200 bytes with spaces so short names stay aligned. |
| 106 | `pat_age db MAX_PATIENTS dup(0)` | Reserve one age byte per slot. |
| 107 | `pat_service db MAX_PATIENTS dup(0)` | Store one service code per slot. |
| 108 | `pat_disc db MAX_PATIENTS dup(0)` | Start every discount flag at zero. |
| 109 | `pat_status db MAX_PATIENTS dup(0)` | Start every slot in the waiting state. |
| 111 | `;` comment | Codes start at 1. Word prices and fees use offset 2*(code - 1). |
| 112 | `service_fees dw 500,800,1200,0` | Map service codes 1–4 to PHP fees. Pharmacy only has no service fee. |
| 113 | `med_prices dw 50,120,80,150` | Map medicine codes 1–4 to unit prices in PHP. |
| 114 | `med_stock db 30,20,25,15` | Set initial quantities in the same order. |
| 116 | `;` comment | The current bill fits a word (maximum 1200 + 255*150 = 39450). |
| 117 | `fee dw 0` | Hold the current service charge. |
| 118 | `quantity dw 0` | Hold the number dispensed. |
| 119 | `subtotal dw 0` | Hold quantity times unit price. |
| 120 | `gross dw 0` | Hold fee plus medicine cost. |
| 121 | `discount dw 0` | Hold the deduction in pesos. |
| 122 | `net dw 0` | Hold the final payment. |
| 124 | `;` comment | Totals can exceed 65535. Carry into the next word with ADC. |
| 125 | `daily_revenue dw 0,0` | Start the two-word revenue counter at zero. |
| 126 | `stockUnits dw 0` | Reserve a word for up to 4 × 255 units. |
| 127 | `stockValue dw 0,0` | Reserve two words for the total value of all remaining units. |

### Main menu

| Line | Source | Explanation |
| ---: | --- | --- |
| 129 | `.code` | Begin executable code. |
| 130–131 | `;` comment | Initialize DS once and dispatch one validated choice per iteration. Menu handlers may change all general registers. Only option 6 exits. |
| 132 | `main proc` | Begin the main procedure. |
| 133 | `mov ax, @data` | Load the data segment address into a general register. |
| 134 | `mov ds, ax` | Initialize DS so data references reach the program's variables. |
| 135 | `menuLoop:` | Return here after each menu action. |
| 136 | `lea dx, menu` | Point to the menu and prompt. |
| 137 | `mov bx, 1` | Set the minimum choice. |
| 138 | `mov cx, 6` | Set the maximum choice. |
| 139 | `call readNumber` | Read a validated choice into AX. |
| 140 | `cmp ax, 1` | Check whether AX equals 1. |
| 141 | `jne option2` | On a mismatch, try choice 2. |
| 142 | `call registerPatient` | Run patient intake. |
| 143 | `jmp menuLoop` | Prompt for another action. |
| 144 | `option2:` | Test choice 2 after the previous comparison failed. |
| 145 | `cmp ax, 2` | Check whether AX equals 2. |
| 146 | `jne option3` | On a mismatch, try choice 3. |
| 147 | `call showQueue` | Run the queue display. |
| 148 | `jmp menuLoop` | Prompt for another action. |
| 149 | `option3:` | Test choice 3 after the previous comparison failed. |
| 150 | `cmp ax, 3` | Check whether AX equals 3. |
| 151 | `jne option4` | On a mismatch, try choice 4. |
| 152 | `call checkout` | Run checkout. |
| 153 | `jmp menuLoop` | Prompt for another action. |
| 154 | `option4:` | Test choice 4 after the previous comparison failed. |
| 155 | `cmp ax, 4` | Check whether AX equals 4. |
| 156 | `jne option5` | On a mismatch, try choice 5. |
| 157 | `call restock` | Run the inventory and restock screen. |
| 158 | `jmp menuLoop` | Prompt for another action. |
| 159 | `option5:` | Test choice 5 after the previous comparison failed. |
| 160 | `cmp ax, 5` | Check whether AX equals 5. |
| 161 | `jne quit` | Only choice 6 remains, so exit on a mismatch. |
| 162 | `call summary` | Run the daily report. |
| 163 | `jmp menuLoop` | Prompt for another action. |
| 164 | `quit:` | Enter the exit path. |
| 165 | `mov ax, 4c00h` | Select DOS termination in AH with success code 0 in AL. |
| 166 | `int 21h` | End the process. |
| 167 | `main endp` | End the main definition. |

### Line input

| Line | Source | Explanation |
| ---: | --- | --- |
| 169–171 | `;` comment | Read a DOS buffered line. The count excludes the final carriage return. Text starts at lineBuf+2. Reset the recall count on every attempt. Changes AX and DX. Keeps the caller's bounds and record indices. |
| 172 | `readLine proc` | Begin the readLine procedure. |
| 173 | `mov lineBuf[1], 0` | Clear the previous line length so DOS starts fresh. |
| 174 | `lea dx, lineBuf` | Pass the buffer address to DOS. |
| 175 | `mov ah, 0ah` | Select buffered keyboard input. |
| 176 | `int 21h` | Read through Enter. DOS fills the length and text bytes. |
| 177 | `say nl` | Move to the next line. |
| 178 | `ret` | Return to the caller. |
| 179 | `readLine endp` | End the readLine definition. |

### Number validation

| Line | Source | Explanation |
| ---: | --- | --- |
| 181–182 | `;` comment | DX = prompt, BX = minimum, CX = maximum. Return AX, preserve SI/DI. Reject non-digits and overflow before an invalid value can wrap. |
| 183 | `readNumber proc` | Begin the readNumber procedure. |
| 184 | `push si` | Save the caller's patient index. |
| 185 | `push di` | Save the caller's DI, which may hold a medicine index. |
| 186 | `mov di, dx` | Keep the prompt address safe while DX is reused. |
| 187 | `numberRetry:` | Restart here after invalid input. |
| 188 | `mov dx, di` | Recover the prompt address. |
| 189 | `mov ah, 09h` | Select string output. |
| 190 | `int 21h` | Display the prompt. |
| 191 | `call readLine` | Fill the shared line buffer. |
| 192 | `push cx` | Save the maximum because CX will count characters. |
| 193 | `xor cx, cx` | Clear both halves before loading a byte. |
| 194 | `mov cl, lineBuf[1]` | Load the number of typed characters. |
| 195 | `jcxz badDigits` | Reject an empty line before entering the loop. |
| 196 | `lea si, lineBuf[2]` | Point to the first character. |
| 197 | `xor ax, ax` | Start the accumulated value at zero. |
| 198 | `digitLoop:` | Process one decimal position. |
| 199 | `mov dx, 10` | Set the decimal multiplier. |
| 200 | `mul dx` | Multiply AX by ten into DX:AX. |
| 201 | `jc badDigits` | Reject a nonzero high word, which means the product exceeds 65535. |
| 202 | `mov dl, [si]` | Read the next byte into DL. DH is zero after a successful multiply. |
| 203 | `sub dl, '0'` | Convert an ASCII digit to its numeric value. |
| 204 | `cmp dl, 9` | Test against the largest decimal digit. |
| 205 | `ja badDigits` | Reject values above 9. Bytes below ASCII zero wrapped to large unsigned values. |
| 206 | `add ax, dx` | Add the new digit to the shifted decimal value. |
| 207 | `jc badDigits` | Reject a sum above 65535 even if multiplication succeeded. |
| 208 | `inc si` | Advance to the next byte. |
| 209 | `loop digitLoop` | Repeat for the remaining characters. |
| 210 | `pop cx` | Restore the upper bound once parsing finishes. |
| 211 | `cmp ax, bx` | Compare the result with the minimum. |
| 212 | `jb numberError` | Retry if too small. |
| 213 | `cmp ax, cx` | Compare the result with the maximum. |
| 214 | `ja numberError` | Retry if too large. |
| 215 | `pop di` | Restore the original DI. |
| 216 | `pop si` | Restore the original SI. |
| 217 | `ret` | Return the accepted value in AX. |
| 218 | `badDigits:` | Handle failures that occurred while CX was still saved. |
| 219 | `pop cx` | Balance the stack before displaying the error. |
| 220 | `numberError:` | Join the range-error path, where CX is already restored. |
| 221 | `say invalid` | Show the numeric input warning. |
| 222 | `jmp numberRetry` | Ask again with the same prompt and limits. |
| 223 | `readNumber endp` | End the readNumber definition. |

### Number output

| Line | Source | Explanation |
| ---: | --- | --- |
| 225 | `;` comment | Print unsigned AX by zero-extending it to DX:AX. Preserves BX, CX, SI, DI. |
| 226 | `printWord proc` | Begin the printWord procedure. |
| 227 | `xor dx, dx` | Extend AX to 32 bits by clearing the high half. |
| 228 | `call printWide` | Use the common decimal printer. |
| 229 | `ret` | Return to the caller. |
| 230 | `printWord endp` | End the printWord definition. |
| 232–234 | `;` comment | Print unsigned DX:AX. Divide the high word first, carrying its remainder into the low division. Stack up to ten digits for left-to-right output. Preserve BX, CX, SI and DI. A zero dividend still emits one digit. |
| 235 | `printWide proc` | Begin the printWide procedure. |
| 236 | `push bx` | Save the caller's BX. |
| 237 | `push cx` | Save the caller's loop counter. |
| 238 | `push di` | Save the caller's DI. |
| 239 | `xor cx, cx` | Start counting extracted digits at zero. |
| 240 | `mov bx, 10` | Use decimal base ten. |
| 241 | `divideNext:` | Run at least once so zero prints as 0. |
| 242 | `mov di, ax` | Keep the low word safe in DI. |
| 243 | `mov ax, dx` | Move the high word into AX. |
| 244 | `xor dx, dx` | Form a dividend with zero in its upper half. |
| 245 | `div bx` | Divide the high word by ten and leave the remainder in DX. |
| 246 | `xchg ax, di` | Save the high quotient in DI and restore the low word in AX. |
| 247 | `div bx` | Divide the combined remainder and low word. DX now holds the final decimal digit. |
| 248 | `push dx` | Stack the digit because the least significant one arrives first. |
| 249 | `inc cx` | Count this digit. |
| 250 | `mov dx, di` | Rebuild the quotient in DX:AX. |
| 251 | `or di, ax` | Test both halves together. The high half is already safe in DX. |
| 252 | `jnz divideNext` | Extract another digit while the quotient is nonzero. |
| 253 | `emitNext:` | Begin output with the most significant digit. |
| 254 | `pop dx` | Retrieve the next digit. |
| 255 | `add dl, '0'` | Convert it to an ASCII character. |
| 256 | `mov ah, 02h` | Select single-character output. |
| 257 | `int 21h` | Print DL. |
| 258 | `loop emitNext` | Print the remaining stacked digits. |
| 259 | `pop di` | Restore DI. |
| 260 | `pop cx` | Restore CX. |
| 261 | `pop bx` | Restore BX. |
| 262 | `ret` | Return to the caller. |
| 263 | `printWide endp` | End the printWide definition. |

### Output with a newline

| Line | Source | Explanation |
| ---: | --- | --- |
| 265 | `;` comment | Print unsigned AX and advance to the next line. Changes AX and DX. |
| 266 | `printLine proc` | Begin the printLine procedure. |
| 267 | `call printWord` | Print the number in AX. |
| 268 | `say nl` | Finish the line. |
| 269 | `ret` | Return to the caller. |
| 270 | `printLine endp` | End the printLine definition. |

### Three-column numbers

| Line | Source | Explanation |
| ---: | --- | --- |
| 272 | `;` comment | Right-align AX (0-999) in three columns. |
| 273 | `printThree proc` | Begin the printThree procedure. |
| 274 | `push ax` | Protect the number while DOS uses AX. |
| 275 | `mov dl, ' '` | Prepare a space character. |
| 276 | `cmp ax, 100` | Check for three digits. |
| 277 | `jae aligned` | Skip padding if all three columns are used. |
| 278 | `mov ah, 02h` | Select character output. |
| 279 | `int 21h` | Print the first leading space. |
| 280 | `pop ax` | Recover the original number for comparison. |
| 281 | `push ax` | Keep a copy for the final print. |
| 282 | `cmp ax, 10` | Check for two digits. |
| 283 | `jae aligned` | One space is enough for 10–99. |
| 284 | `mov ah, 02h` | Select character output again. |
| 285 | `int 21h` | Print a second space for 0–9. |
| 286 | `aligned:` | All padding paths meet here. |
| 287 | `pop ax` | Recover the number from the stack. |
| 288 | `call printWord` | Print its digits after the spaces. |
| 289 | `ret` | Return to the caller. |
| 290 | `printThree endp` | End the printThree definition. |

### Patient lookup

| Line | Source | Explanation |
| ---: | --- | --- |
| 292–293 | `;` comment | Scan registered IDs in arrival order. BX = 2*SI for each word comparison. Return AX = ID, SI = record index or patientCount if absent. |
| 294 | `findPatient proc` | Begin the findPatient procedure. |
| 295 | `lea dx, idPrompt` | Point to the ID prompt. |
| 296 | `mov bx, 1001` | Set the lowest valid ID. |
| 297 | `mov cx, 9999` | Set the highest valid ID. |
| 298 | `call readNumber` | Read and keep the ID in AX. |
| 299 | `xor si, si` | Start at patient zero. |
| 300 | `searchNext:` | Check the search boundary before reading memory. |
| 301 | `cmp si, patientCount` | Compare the index with the number registered. |
| 302 | `jae searchDone` | Stop at the first unused slot, including an empty list. |
| 303 | `mov bx, si` | Copy the index without changing SI. |
| 304 | `shl bx, 1` | Double it to address two-byte IDs. |
| 305 | `cmp pat_ids[bx], ax` | Compare this stored ID with the input. |
| 306 | `je searchDone` | Stop on a match. |
| 307 | `inc si` | Advance one patient. |
| 308 | `jmp searchNext` | Check the next slot. |
| 309 | `searchDone:` | Both results leave AX unchanged. |
| 310 | `ret` | Return SI equal to the matching index or patientCount if absent. |
| 311 | `findPatient endp` | End the findPatient definition. |

### Registration

| Line | Source | Explanation |
| ---: | --- | --- |
| 313–315 | `;` comment | Append a unique patient at SI = patientCount. Reject a full queue or duplicate before writing any fields. Increment the count only after all inputs pass validation. A new slot starts in the waiting state. |
| 316 | `registerPatient proc` | Begin the registerPatient procedure. |
| 317 | `cmp patientCount, MAX_PATIENTS` | Compare registrations with capacity. |
| 318 | `jb roomLeft` | Continue only if a slot remains. |
| 319 | `say fullMsg` | Explain that all ten slots are occupied. |
| 320 | `ret` | Return without prompting for an ID. |
| 321 | `roomLeft:` | Begin intake with space available. |
| 322 | `call findPatient` | Read an ID and search existing records. |
| 323 | `cmp si, patientCount` | Check whether the search reached the end. |
| 324 | `je newPatient` | Use the free slot when the ID was absent. |
| 325 | `say duplicate` | Report the duplicate ID. |
| 326 | `ret` | Return without overwriting a record. |
| 327 | `newPatient:` | SI now identifies the first free slot. |
| 328 | `mov bx, si` | Copy its index. |
| 329 | `shl bx, 1` | Convert the index to a word offset. |
| 330 | `mov pat_ids[bx], ax` | Store the new ID in the pending slot. |
| 331 | `call readName` | Validate and copy the name for this SI. |
| 333 | `lea dx, agePrompt` | Select the age prompt. |
| 334 | `mov bx, 1` | Require at least one year. |
| 335 | `mov cx, 120` | Allow up to 120 years. |
| 336 | `call readNumber` | Read the age while preserving SI. |
| 337 | `mov pat_age[si], al` | Store the age in one byte. |
| 338 | `lea dx, servicePrompt` | Select the service menu. |
| 339 | `mov bx, 1` | Start at service 1. |
| 340 | `mov cx, 4` | Allow through service 4. |
| 341 | `call readNumber` | Read a valid service code. |
| 342 | `mov pat_service[si], al` | Save the code in the same patient slot. |
| 344 | `cmp pat_age[si], SENIOR_AGE` | Check the age against 60. |
| 345 | `jae grantDiscount` | Grant the discount immediately to seniors. |
| 346 | `lea dx, pwdPrompt` | Ask younger patients about PWD eligibility. |
| 347 | `xor bx, bx` | Allow 0 for no. |
| 348 | `mov cx, 1` | Allow 1 for yes. |
| 349 | `call readNumber` | Read the flag. |
| 350 | `or ax, ax` | Set the zero flag if AX is zero without changing AX. |
| 351 | `jz finishIntake` | Keep the default zero discount flag for no. |
| 352 | `grantDiscount:` | Both eligibility routes meet here. |
| 353 | `mov pat_disc[si], 1` | Enable one discount for this slot. |
| 354 | `say eligible` | Display the eligibility confirmation. |
| 355 | `finishIntake:` | Finish either eligibility path. |
| 356 | `inc patientCount` | Make the completed record visible to searches and reports. |
| 357 | `say registered` | Confirm registration. |
| 358 | `ret` | Return to the caller. |
| 359 | `registerPatient endp` | End the registerPatient definition. |

### Name validation

| Line | Source | Explanation |
| ---: | --- | --- |
| 361–362 | `;` comment | Read a printable, nonblank name for patient SI. BX counts checked bytes. DI points into the destination field. Preserve SI across retries. |
| 363 | `readName proc` | Begin the readName procedure. |
| 364 | `askName:` | Restart name entry here. |
| 365 | `say namePrompt` | Display the name requirements. |
| 366 | `call readLine` | Read the proposed name. |
| 367 | `xor cx, cx` | Clear the high byte of the length counter along with the low byte. |
| 368 | `mov cl, lineBuf[1]` | Load the input length. |
| 369 | `jcxz nameError` | Reject zero characters. |
| 370 | `cmp cl, NAME_SIZE` | Compare with the 20-byte field size. |
| 371 | `ja nameError` | Reject long names before copying. |
| 372 | `xor bx, bx` | Start the character offset at zero. |
| 373 | `xor dl, dl` | Start with no non-space character seen. |
| 374 | `checkName:` | Inspect each character before storing anything. |
| 375 | `mov al, lineBuf[bx+2]` | Fetch a character past the two buffer header bytes. |
| 376 | `cmp al, 32` | Compare with ASCII space. |
| 377 | `jb nameError` | Reject control characters. |
| 378 | `cmp al, 126` | Compare with ASCII tilde. |
| 379 | `ja nameError` | Reject bytes above printable ASCII. |
| 380 | `cmp al, ' '` | Check specifically for a space. |
| 381 | `je nextChar` | Leave the flag unchanged for spaces. |
| 382 | `mov dl, 1` | Remember that at least one character is visible. |
| 383 | `nextChar:` | Advance after either kind of character. |
| 384 | `inc bx` | Count the checked byte. |
| 385 | `loop checkName` | Check the remaining bytes. |
| 386 | `or dl, dl` | Test the non-space flag. |
| 387 | `jnz saveName` | Accept a name containing a visible character. |
| 388 | `nameError:` | Empty, invalid and all-space names arrive here. |
| 389 | `say badName` | Explain the requirements. |
| 390 | `jmp askName` | Ask again for the same patient. |
| 391 | `saveName:` | Begin copying the accepted name. |
| 392 | `mov ax, NAME_SIZE` | Load the 20-byte stride. |
| 393 | `mul si` | Multiply by the patient index. |
| 394 | `mov di, ax` | Point DI at the start of this patient's field. |
| 395 | `mov cx, bx` | Use the number of checked bytes as the copy count. |
| 396 | `xor bx, bx` | Reset the input index. |
| 397 | `copyName:` | Copy one byte per iteration. |
| 398 | `mov al, lineBuf[bx+2]` | Read a validated character. |
| 399 | `mov pat_names[di], al` | Write it into the name field. |
| 400 | `inc bx` | Advance the input position. |
| 401 | `inc di` | Advance the destination position. |
| 402 | `loop copyName` | Stop after the typed bytes, preserving unused spaces. |
| 403 | `ret` | Return to the caller. |
| 404 | `readName endp` | End the readName definition. |

### Patient display

| Line | Source | Explanation |
| ---: | --- | --- |
| 406–407 | `;` comment | Render patient SI without status or newline. Preserve SI and medicine DI. Print exactly 20 bytes with DOS 02h so '$' is safe in a name. |
| 408 | `printPatient proc` | Begin the printPatient procedure. |
| 409 | `mov bx, si` | Copy the patient index. |
| 410 | `shl bx, 1` | Double it for word IDs. |
| 411 | `mov ax, pat_ids[bx]` | Fetch this patient's ID. |
| 412 | `call printWord` | Print the ID. |
| 413 | `say gap` | Separate ID and name. |
| 414 | `mov ax, NAME_SIZE` | Load the name field width. |
| 415 | `mul si` | Calculate the name's starting byte. |
| 416 | `mov bx, ax` | Use BX as the text cursor so DI stays available for medicine. |
| 417 | `mov cx, NAME_SIZE` | Print the entire fixed-width field. |
| 418 | `nameOut:` | Begin the character loop. |
| 419 | `mov dl, pat_names[bx]` | Load the next name byte, including any padding. |
| 420 | `mov ah, 02h` | Select character output so a dollar sign prints literally. |
| 421 | `int 21h` | Write DL. |
| 422 | `inc bx` | Advance through the name. |
| 423 | `loop nameOut` | Continue until all 20 columns are filled. |
| 424 | `say gap` | Separate name and age. |
| 425 | `xor ax, ax` | Clear AH before loading a byte. |
| 426 | `mov al, pat_age[si]` | Load the patient's age. |
| 427 | `call printThree` | Print age in three columns. |
| 428 | `say gap` | Add two spaces. |
| 429 | `say gap` | Add two more spaces before the service. |
| 430 | `call serviceOffset` | Find the word offset for this patient's service. |
| 431 | `mov dx, serviceNames[bx]` | Read the address stored in the label table. |
| 432 | `mov ah, 09h` | Select string output. |
| 433 | `int 21h` | Print the padded service name, leaving the cursor ready for status. |
| 434 | `ret` | Return to the caller. |
| 435 | `printPatient endp` | End the printPatient definition. |

### Service lookup

| Line | Source | Explanation |
| ---: | --- | --- |
| 437–438 | `;` comment | Input SI = patient index. Return BX = 2*(service code - 1) for either the service label or the matching fee. All other registers are preserved. |
| 439 | `serviceOffset proc` | Begin the serviceOffset procedure. |
| 440 | `xor bx, bx` | Clear BX so BH is zero. |
| 441 | `mov bl, pat_service[si]` | Load the one-based service code. |
| 442 | `dec bx` | Convert to a zero-based index. |
| 443 | `shl bx, 1` | Double it for a word fee or address. |
| 444 | `ret` | Return the byte offset in BX. |
| 445 | `serviceOffset endp` | End the serviceOffset definition. |

### Queue display

| Line | Source | Explanation |
| ---: | --- | --- |
| 447–448 | `;` comment | Visit each registered SI once, including billed patients. An empty queue returns before the first array access. Status zero selects WAITING. |
| 449 | `showQueue proc` | Begin the showQueue procedure. |
| 450 | `cmp patientCount, 0` | Test for an empty queue. |
| 451 | `jne queueStart` | Start the listing if anyone is registered. |
| 452 | `say emptyMsg` | Show the empty message. |
| 453 | `ret` | Leave before reading any slot. |
| 454 | `queueStart:` | Begin a nonempty listing. |
| 455 | `say queueHead` | Print the headings. |
| 456 | `xor si, si` | Start at the first patient. |
| 457 | `queueRow:` | Begin one row. |
| 458 | `call printPatient` | Print the fields through service. |
| 459 | `cmp pat_status[si], 0` | Check for waiting status. |
| 460 | `jne billedRow` | Select the served label for a nonzero flag. |
| 461 | `say waiting` | Complete the row with WAITING. |
| 462 | `jmp nextRow` | Skip the other status. |
| 463 | `billedRow:` | Handle a billed patient. |
| 464 | `say served` | Complete the row with SERVED. |
| 465 | `nextRow:` | Advance after either status. |
| 466 | `inc si` | Move to the next patient. |
| 467 | `cmp si, patientCount` | Compare with the registered count. |
| 468 | `jb queueRow` | Repeat only for occupied slots. |
| 469 | `ret` | Return to the caller. |
| 470 | `showQueue endp` | End the showQueue definition. |

### Inventory

| Line | Source | Explanation |
| ---: | --- | --- |
| 472–473 | `;` comment | List all medicines. Keep SI intact for checkout. DI ends at MED_COUNT. DI indexes byte stock, BX indexes word prices and name pointers. |
| 474 | `inventory proc` | Begin the inventory procedure. |
| 475 | `say inventoryHead` | Print inventory column headings. |
| 476 | `xor di, di` | Start at medicine index zero, leaving patient SI intact. |
| 477 | `medicineRow:` | Begin a medicine row. |
| 478 | `mov ax, di` | Copy the zero-based index. |
| 479 | `inc ax` | Convert to the displayed code 1–4. |
| 480 | `call printWord` | Print the code. |
| 481 | `say gap` | Add two spaces. |
| 482 | `say gap` | Complete the four-space gap. |
| 483 | `mov bx, di` | Copy the stock index. |
| 484 | `shl bx, 1` | Double it for word addresses and prices. |
| 485 | `mov dx, medNames[bx]` | Fetch the medicine label address. |
| 486 | `mov ah, 09h` | Select string output. |
| 487 | `int 21h` | Print the padded label. |
| 488 | `mov ax, med_prices[bx]` | Load the matching unit price. |
| 489 | `call printThree` | Align the price in three columns. |
| 490 | `say gap` | Add two spaces. |
| 491 | `say gap` | Finish the gap before quantity. |
| 492 | `xor ax, ax` | Clear the high byte before reading stock. |
| 493 | `mov al, med_stock[di]` | Load the current unit count. |
| 494 | `call printThree` | Align the quantity in three columns. |
| 495 | `cmp med_stock[di], LOW_LIMIT` | Compare remaining units with five. |
| 496 | `ja stockOK` | Only quantities above five are OK. |
| 497 | `say lowMsg` | Print the low-stock warning. |
| 498 | `jmp stockEnd` | Skip the OK label. |
| 499 | `stockOK:` | Handle sufficient stock. |
| 500 | `say okMsg` | Print OK. |
| 501 | `stockEnd:` | Finish either status path. |
| 502 | `say nl` | End the row. |
| 503 | `inc di` | Advance the medicine index. |
| 504 | `cmp di, MED_COUNT` | Test against the four-entry limit. |
| 505 | `jb medicineRow` | Repeat while another entry exists. |
| 506 | `ret` | Return with DI just past the last medicine. |
| 507 | `inventory endp` | End the inventory definition. |

### Restocking

| Line | Source | Explanation |
| ---: | --- | --- |
| 509–510 | `;` comment | Repeat until code zero. DI holds the selected stock index across input. Compute the proposed byte count in AL so overflow leaves stock unchanged. |
| 511 | `restock proc` | Begin the restock procedure. |
| 512 | `stockMenu:` | Restart the stock screen here. |
| 513 | `call inventory` | Show current quantities after any previous attempt. |
| 514 | `lea dx, restockPrompt` | Ask which item to replenish. |
| 515 | `xor bx, bx` | Allow zero to return. |
| 516 | `mov cx, MED_COUNT` | Limit codes to the medicine count. |
| 517 | `call readNumber` | Read the selection. |
| 518 | `or ax, ax` | Test for zero. |
| 519 | `jz stockDone` | Leave the screen on zero. |
| 520 | `dec ax` | Translate the code to an index. |
| 521 | `mov di, ax` | Keep the index in DI across the next input call. |
| 522 | `lea dx, addPrompt` | Ask how many units to add. |
| 523 | `mov bx, 1` | Require a positive amount. |
| 524 | `mov cx, MAX_STOCK` | Allow at most 255 units as input. |
| 525 | `call readNumber` | Read the increment. |
| 526 | `add al, med_stock[di]` | Calculate proposed stock in the low byte only. |
| 527 | `jc tooMany` | Reject a carry past 255 before writing memory. |
| 528 | `mov med_stock[di], al` | Save the accepted quantity. |
| 529 | `say restocked` | Introduce the new total. |
| 530 | `xor ax, ax` | Clear AX for an unsigned byte load. |
| 531 | `mov al, med_stock[di]` | Reload the new stock after message output. |
| 532 | `call printLine` | Print it with a newline. |
| 533 | `jmp stockMenu` | Refresh the list. |
| 534 | `tooMany:` | Handle an overflowing addition. |
| 535 | `say overflowMsg` | Explain why the old quantity remains. |
| 536 | `jmp stockMenu` | Redisplay inventory for another attempt. |
| 537 | `stockDone:` | Finish when the user enters zero. |
| 538 | `ret` | Return to the caller. |
| 539 | `restock endp` | End the restock definition. |

### Checkout

| Line | Source | Explanation |
| ---: | --- | --- |
| 541–543 | `;` comment | Bill a waiting patient exactly once. SI identifies the patient throughout. Reject unknown or served IDs before dispensing. DI = medicine code - 1 when a code is selected. A zero quantity incurs only the service fee. |
| 544 | `checkout proc` | Begin the checkout procedure. |
| 545 | `call findPatient` | Read the ID and locate its slot. |
| 546 | `cmp si, patientCount` | Check whether SI points inside the registered range. |
| 547 | `jb foundPatient` | Continue for a matching ID. |
| 548 | `say missing` | Report an unknown patient. |
| 549 | `ret` | Leave without changing inventory or revenue. |
| 550 | `foundPatient:` | Check the matched record. |
| 551 | `cmp pat_status[si], 0` | Test whether the status is still waiting. |
| 552 | `je startBill` | Allow only a waiting patient to proceed. |
| 553 | `say already` | Report a repeated checkout. |
| 554 | `ret` | Leave without charging twice. |
| 555 | `startBill:` | Begin a fresh transaction. |
| 556 | `call printPatient` | Show the selected patient's details. |
| 557 | `say nl` | End the patient row. |
| 558 | `call serviceOffset` | Translate the service code to a word offset. |
| 559 | `mov ax, service_fees[bx]` | Read the matching service fee. |
| 560 | `mov fee, ax` | Save it before other calls reuse AX. |
| 561 | `mov quantity, 0` | Clear the previous bill's quantity. |
| 562 | `mov subtotal, 0` | Clear the previous medicine charge. |
| 563 | `call inventory` | Show the available items. SI still selects the patient. |
| 564 | `chooseMed:` | Retry medicine selection here after a shortage. |
| 565 | `lea dx, medPrompt` | Ask for a medicine code. |
| 566 | `xor bx, bx` | Allow zero to skip medicine. |
| 567 | `mov cx, MED_COUNT` | Allow codes through 4. |
| 568 | `call readNumber` | Read the code. |
| 569 | `or ax, ax` | Test whether the user chose none. |
| 570 | `jz totals` | Go directly to the fee calculation for zero. |
| 571 | `dec ax` | Convert the code to a stock index. |
| 572 | `mov di, ax` | Keep the selected medicine in DI. |
| 573 | `lea dx, qtyPrompt` | Ask for the quantity. |
| 574 | `xor bx, bx` | Allow zero units. |
| 575 | `mov cx, MAX_STOCK` | Set the largest byte quantity. |
| 576 | `call readNumber` | Read the quantity while preserving SI and DI. |
| 577 | `cmp al, med_stock[di]` | Compare requested units with available stock. |
| 578 | `jbe dispense` | Accept any amount up to and including the full stock. |
| 579 | `say shortMsg` | Report insufficient units. |
| 580 | `jmp chooseMed` | Restart selection before changing stock. |
| 581 | `dispense:` | Handle an available quantity. |
| 582 | `mov quantity, ax` | Save the requested number of units. |
| 583 | `sub med_stock[di], al` | Deduct those units from this medicine. |
| 584 | `mov bx, di` | Copy the medicine index. |
| 585 | `shl bx, 1` | Double it to locate the word price. |
| 586 | `mul med_prices[bx]` | Multiply AX by the unit price. The largest product is 38,250. |
| 587 | `mov subtotal, ax` | Save the product as the medicine charge. |
| 588 | `totals:` | Join the medicine and fee-only paths. |
| 589 | `mov ax, fee` | Start with the service fee. |
| 590 | `add ax, subtotal` | Add the medicine cost. |
| 591 | `mov gross, ax` | Save the full amount before discount. |
| 592 | `mov discount, 0` | Reset the deduction for this patient. |
| 593 | `cmp pat_disc[si], 1` | Check the eligibility flag. |
| 594 | `jne collect` | Skip the deduction unless the flag equals one. |
| 595 | `shr ax, 1` | Divide the unsigned gross by two, discarding the low bit. |
| 596 | `shr ax, 1` | Divide again to obtain the whole-peso quarter. |
| 597 | `mov discount, ax` | Save the rounded-down discount. |
| 598 | `collect:` | Calculate the amount to record. |
| 599 | `mov ax, gross` | Reload the original gross. |
| 600 | `sub ax, discount` | Subtract the deduction. |
| 601 | `mov net, ax` | Store the final payment. |
| 602 | `;` comment | Commit once, after all input and stock checks have succeeded. |
| 603 | `add daily_revenue, ax` | Add the payment to the low revenue word. |
| 604 | `adc daily_revenue[2], 0` | Add any carry into the high word at byte offset 2. |
| 605 | `mov pat_status[si], 1` | Mark the patient served to prevent a second payment. |
| 606 | `inc servedCount` | Count one completed checkout, even for a zero bill. |
| 607 | `call printBill` | Print the recorded transaction. |
| 608 | `ret` | Return to the caller. |
| 609 | `checkout endp` | End the checkout definition. |

### Bill display

| Line | Source | Explanation |
| ---: | --- | --- |
| 611–612 | `;` comment | Print the committed bill for SI. Only use medicine index DI for a positive quantity. BX then selects both the name pointer and unit price. |
| 613 | `printBill proc` | Begin the printBill procedure. |
| 614 | `say billHead` | Print the bill heading and ID prefix. |
| 615 | `call printPatient` | Print the patient's details while preserving DI. |
| 616 | `say nl` | End the details line. |
| 617 | `say feeMsg` | Label the service charge. |
| 618 | `mov ax, fee` | Fetch the saved fee. |
| 619 | `call printLine` | Print the fee and a newline. |
| 620 | `cmp quantity, 0` | Check whether any medicine was dispensed. |
| 621 | `je billTotals` | Skip item details for zero units. DI can be outside the table after code zero. |
| 622 | `say medicineMsg` | Introduce the medicine name. |
| 623 | `mov bx, di` | Copy the selected medicine index. |
| 624 | `shl bx, 1` | Double it for both word tables. |
| 625 | `mov dx, medNames[bx]` | Fetch the selected label address. |
| 626 | `mov ah, 09h` | Select string output. |
| 627 | `int 21h` | Print the medicine name. |
| 628 | `say nl` | End the name line. |
| 629 | `say unitsMsg` | Introduce quantity times price. |
| 630 | `mov ax, quantity` | Load the billed units. |
| 631 | `call printWord` | Print the count on the current line. |
| 632 | `say timesMsg` | Print the multiplication separator. |
| 633 | `mov ax, med_prices[bx]` | Read the unit price using the preserved BX offset. |
| 634 | `call printLine` | Print the price and end the line. |
| 635 | `billTotals:` | Resume here for all bills. |
| 636 | `say subtotalMsg` | Label the medicine cost. |
| 637 | `mov ax, subtotal` | Load the subtotal, including zero. |
| 638 | `call printLine` | Print the subtotal. |
| 639 | `say grossMsg` | Label the amount before discount. |
| 640 | `mov ax, gross` | Load the gross charge. |
| 641 | `call printLine` | Print the gross. |
| 642 | `say discountMsg` | Label the deduction. |
| 643 | `mov ax, discount` | Load the saved discount. |
| 644 | `call printLine` | Print the deduction. |
| 645 | `say netMsg` | Label the amount payable. |
| 646 | `mov ax, net` | Load the recorded payment. |
| 647 | `call printLine` | Print the net amount. |
| 648 | `say paidMsg` | Confirm payment and the status change. |
| 649 | `ret` | Return to the caller. |
| 650 | `printBill endp` | End the printBill definition. |

### Daily summary

| Line | Source | Explanation |
| ---: | --- | --- |
| 652–654 | `;` comment | Recompute stock from the live inventory on each visit. DI indexes units and BX = 2*DI indexes prices. Sum DX:AX products into a two-word value. Waiting = registered - served. Reporting never changes revenue or stock. |
| 655 | `summary proc` | Begin the summary procedure. |
| 656 | `mov stockUnits, 0` | Reset the unit count for this report. |
| 657 | `mov stockValue, 0` | Clear the low inventory value word. |
| 658 | `mov stockValue[2], 0` | Clear the high word too. |
| 659 | `xor di, di` | Begin at the first medicine. |
| 660 | `sumStock:` | Accumulate one inventory entry. |
| 661 | `xor ax, ax` | Clear AX so a byte quantity becomes an unsigned word. |
| 662 | `mov al, med_stock[di]` | Read the live quantity. |
| 663 | `add stockUnits, ax` | Add the quantity to the unit count. |
| 664 | `mov bx, di` | Copy the item index. |
| 665 | `shl bx, 1` | Convert it to the price offset. |
| 666 | `mul med_prices[bx]` | Multiply units by price into DX:AX. |
| 667 | `add stockValue, ax` | Add the low product word to the running value. |
| 668 | `adc stockValue[2], dx` | Add the high word and carry from the low addition. |
| 669 | `inc di` | Advance to the next medicine. |
| 670 | `cmp di, MED_COUNT` | Compare the index with the table length. |
| 671 | `jb sumStock` | Repeat until every entry is included. |
| 672 | `say summaryHead` | Print the report heading and first label. |
| 673 | `mov ax, patientCount` | Load total registrations. |
| 674 | `call printLine` | Print the registration count. |
| 675 | `say servedMsg` | Label the served count. |
| 676 | `mov ax, servedCount` | Load completed checkouts. |
| 677 | `call printLine` | Print the served count. |
| 678 | `say waitingMsg` | Label the waiting count. |
| 679 | `mov ax, patientCount` | Start with all registrations. |
| 680 | `sub ax, servedCount` | Subtract completed checkouts in AX, leaving both counters unchanged. |
| 681 | `call printLine` | Print the difference. |
| 682 | `say stockMsg` | Label the remaining stock. |
| 683 | `mov ax, stockUnits` | Load the combined quantity. |
| 684 | `call printLine` | Print total units. |
| 685 | `say valueMsg` | Label inventory value. |
| 686 | `mov ax, stockValue` | Load the low half of the computed value. |
| 687 | `mov dx, stockValue[2]` | Load the high half. |
| 688 | `call printWide` | Print the full 32-bit value. |
| 689 | `say nl` | End the value line. |
| 690 | `say revenueMsg` | Label collected payments. |
| 691 | `mov ax, daily_revenue` | Load the low revenue word. |
| 692 | `mov dx, daily_revenue[2]` | Load the high revenue word. |
| 693 | `call printWide` | Print all digits even when revenue exceeds 65,535. |
| 694 | `say nl` | Finish the report. |
| 695 | `ret` | Return to the caller. |
| 696 | `summary endp` | End the summary definition. |
| 697 | `end main` | End the source and designate main as the entry point. |
