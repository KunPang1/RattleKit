// Open Rattle arm64-macos uses function descriptors and reserves x26..x28
// for TLS, image base and stack limit. AppKit may repurpose those registers
// before calling us. Capture them on the UI thread during registration and
// restore the caller's registers on return. No generated executable memory.
//
// One window class and one Carbon handler per process. Each slot is 32 bytes.
// Slot 0 is reused when the hot key is installed again.
.zerofill __DATA,__bss,_rk_slots,1024,5
.zerofill __DATA,__bss,_rk_count,8,3
.text
.p2align 2
.globl _rk_addMethod
_rk_addMethod:
    adrp x9, _rk_count@PAGE
    add x9, x9, _rk_count@PAGEOFF
    ldr x10, [x9]
    add x10, x10, #1
    cmp x10, #32
    b.hs Lfull
    str x10, [x9]
    // The foreign adapter passes a pointer to the descriptor value.
    // The code pointer occupies the word immediately before the descriptor.
    ldr x11, [x2]
    ldur x11, [x11, #-8]
    adrp x12, _rk_slots@PAGE
    add x12, x12, _rk_slots@PAGEOFF
    add x12, x12, x10, lsl #5
    stp x11, x26, [x12]
    stp x27, x28, [x12, #16]
    adr x2, Lentries
    add x2, x2, x10, lsl #3
    b _class_addMethod
Lfull:
    mov x0, #0
    ret

.globl _rk_InstallEventHandler
_rk_InstallEventHandler:
    ldr x11, [x1]
    ldur x11, [x11, #-8]
    adrp x12, _rk_slots@PAGE
    add x12, x12, _rk_slots@PAGEOFF
    stp x11, x26, [x12]
    stp x27, x28, [x12, #16]
    adr x1, Lentries
    b _InstallEventHandler

// Each entry passes its own address in x9. Only word arguments x0..x3
// are consumed. The unused CGRect and CGPoint arrive separately in d0..d3.
Lentries:
.rept 32
    adr x9, .
    b Lcall
.endr
Lcall:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x26, x27, [sp, #16]
    str x28, [sp, #32]
    adr x10, Lentries
    sub x9, x9, x10
    adrp x10, _rk_slots@PAGE
    add x10, x10, _rk_slots@PAGEOFF
    add x10, x10, x9, lsl #2
    ldp x11, x26, [x10]
    ldp x27, x28, [x10, #16]
    blr x11
    ldp x26, x27, [sp, #16]
    ldr x28, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
