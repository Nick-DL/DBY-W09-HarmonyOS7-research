.text
.global usleep
.type usleep, %function
usleep:
    stp x29, x30, [sp, #-16]!
    mov x1, x30
    mov x2, x20
    mov x3, x29
    mov x29, sp
    bl policy_usleep
    ldp x29, x30, [sp], #16
    ret
.size usleep, .-usleep
.section .note.GNU-stack,"",%progbits
