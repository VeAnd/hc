.text
.globl answer
answer:
	pushq %rbp
	movq %rsp, %rbp
	movl $42, %eax
	leave
	ret
.type answer, @function
.size answer, .-answer
/* end function answer */

.section .note.GNU-stack,"",@progbits
