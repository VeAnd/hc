./hc tests/opaque.hc > /tmp/opaque.ssa
qbe -o /tmp/opaque.s /tmp/opaque.ssa
cc tests/wrap.c tests/opaque.c /tmp/opaque.s -o /tmp/opaque && /tmp/opaque; echo $?
