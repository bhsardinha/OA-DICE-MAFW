/* Our code, put into the driver's empty space at 0x500 by patch.py --wait-clock. It is called in place of ResetTransferParameters(device) in
   SetClockSourceSampleRate, right after the new clock is written: it waits until the unit says that it is locked at the rate it was asked for, twice in a row,
   50 ms apart, and for a second at most (an external clock may be missing), writes one line to the system log, and goes on to ResetTransferParameters.
   The registers, from the unit's global section: +0x4c clock select, +0x50 enable, +0x54 status; big-endian, the rate's number is in bits 8 to 15 of both. */
.intel_syntax noprefix
.set HERE, 0x500
.set ReadQuads, 0x145a2                 /* (device, offset from 0xe0000000, count, buffer) */
.set ResetTransferParameters, 0x14f60
.text
Lstart:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 0x20
    mov rbx, rdi
    xor eax, eax
    mov [rsp], rax
    mov [rsp + 8], rax
    xor r12d, r12d                      /* readings */
    xor r13d, r13d                      /* good ones in a row */
1:  mov edi, 50
    .byte 0xe8
.long 0                             /* _IOSleep, filled in by the kernel's linker */
    inc r12d
    mov esi, [rbx + 0x3e8]
    lea esi, [rsi * 4 + 0x4c]
    mov edx, 3
    mov rcx, rsp
    mov rdi, rbx
    .byte 0xe8
    .long ReadQuads - HERE - (. + 4 - Lstart)
    test eax, eax
    jne 2f
    mov al, [rsp + 2]
    cmp al, [rsp + 10]
    jne 2f
    test byte ptr [rsp + 11], 1
    je 2f
    inc r13d
    cmp r13d, 2
    jae 4f
    jmp 3f
2:  xor r13d, r13d
3:  cmp r12d, 20
    jb 1b
4:  .byte 0x48, 0x8d, 0x3d              /* lea rdi, [rip + Ltext]; written out, or the assembler leaves it to a linker */
    .long Ltext - (. + 4)
    mov esi, r12d
    mov edx, r13d
    mov ecx, [rsp]
    bswap ecx
    mov r8d, [rsp + 8]
    bswap r8d
    xor eax, eax
    .byte 0xe8
.long 0                        /* _IOLog */
    mov rdi, rbx
    add rsp, 0x20
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    .byte 0xe9
    .long ResetTransferParameters - HERE - (. + 4 - Lstart)
Ltext: .asciz "OADICE: clock after %d readings, good %d, select %08x, status %08x\n"
