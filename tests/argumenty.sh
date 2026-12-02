./hc tests/argumenty.hc > /tmp/argumenty.ssa
qbe -o /tmp/argumenty.s /tmp/argumenty.ssa
cc tests/wrap.c /tmp/argumenty.s -o /tmp/argumenty && /tmp/argumenty; echo $?
