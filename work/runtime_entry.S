.global _start
.text
_start:
 mov x29, #0
 mov x30, #0
 mov x0, sp
 b runtime_start
