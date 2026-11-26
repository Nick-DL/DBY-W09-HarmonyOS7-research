.text
.global StartTrace
.type StartTrace, %function
StartTrace:
 stp x29, x30, [sp, #-48]!
 stp x0, x1, [sp, #16]
 str s0, [sp, #32]
 mov x2, x30
 mov x3, x19
 mov x4, x29
 mov x29, sp
 bl trace_start_observer
 mov x16, x0
 ldp x0, x1, [sp, #16]
 ldr s0, [sp, #32]
 ldp x29, x30, [sp], #48
 cbz x16, 1f
 br x16
1: ret
.size StartTrace, .-StartTrace
.global FinishTrace
.type FinishTrace, %function
FinishTrace:
 stp x29, x30, [sp, #-32]!
 str x0, [sp, #16]
 mov x1, x30
 mov x2, x19
 mov x3, x29
 mov x29, sp
 bl trace_finish_observer
 mov x16, x0
 ldr x0, [sp, #16]
 ldp x29, x30, [sp], #32
 cbz x16, 2f
 br x16
2: ret
.size FinishTrace, .-FinishTrace
.section .note.GNU-stack,"",%progbits
