#!/bin/sh
# Porovná hc a harec na několika ukázkách.
# Spuštění: sh porovnej.sh [adresář s hc], výchozí je ~/Hare/src/hc
HCDIR=${1:-$HOME/Hare/src/hc}
QBE=${QBE:-qbe}
CC=${CC:-cc}

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
(cd "$HCDIR" && hare build -o "$tmp/hc" .) || exit 1

# Návratový kód programu přeloženého hc; $2 je případný soubor v C.
result_hc() {
	if ! "$tmp/hc" "$tmp/$1.hc" >"$tmp/$1.ssa" 2>/dev/null; then
		echo odmítl
	elif ! "$QBE" -o "$tmp/$1.s" "$tmp/$1.ssa" >&2 ||
			! "$CC" -o "$tmp/$1.bin" "$tmp/$1.s" $2 >&2; then
		echo chyba-sestavení
	else
		"$tmp/$1.bin" >&2
		echo $?
	fi
}

# Totéž pro harec.
result_harec() {
	if ! hare build -o "$tmp/$1.ref" "$tmp/$1" 2>"$tmp/$1.log"; then
		echo odmítl
	else
		"$tmp/$1.ref" >&2
		echo $?
	fi
}

report() {
	a=$(result_hc "$1" "$2" 2>/dev/null)
	b=$(result_harec "$1" 2>/dev/null)
	if [ "$a" = "$b" ]; then
		mark=shoda
	else
		mark=ROZDÍL
	fi
	printf '%-10s hc: %-8s harec: %-8s %s\n' "$1" "$a" "$b" "$mark"
}

# program jméno: celý program s funkcí "main" ze standardního vstupu
program() {
	cat >"$tmp/$1.hc"
	mkdir "$tmp/$1"
	cp "$tmp/$1.hc" "$tmp/$1/main.ha"
	report "$1" ""
}

# answer jméno: program s funkcí "answer", její výsledek je návratový kód
answer() {
	cat >"$tmp/$1.hc"
	mkdir "$tmp/$1"
	{
		echo 'use os;'
		cat "$tmp/$1.hc"
		echo 'export fn main() void = os::exit(answer());'
	} >"$tmp/$1/main.ha"
	report "$1" "$HCDIR/tests/wrap.c"
}

program main <<'END'
fn g() int = 42;
export fn main() void = {
	let x: int = g();
};
END

answer memcmp <<'END'
fn memcmp(x: int) int = 0;
export fn answer() int = {
	let a: str = "a";
	if (a == "b") {
		return 1;
	};
	return 0;
};
END

answer memmove <<'END'
fn memmove(x: int) void = void;
export fn answer() int = {
	let a: [40]int = [
		1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
		1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
	];
	let b: [40]int = a;
	return b[39];
};
END

answer promenna <<'END'
export fn answer() int = {
	let size: int = 1;
	return size;
};
END

answer typ <<'END'
type u8 = int;
export fn answer() int = 0;
END

answer pole <<'END'
type t = struct { align: int };
export fn answer() int = 0;
END

answer nula <<'END'
export fn answer() int = 010;
END

# známý rozdíl, tato oprava ho nemění
answer argumenty <<'END'
type pt = struct { x: int };
fn pick(a: pt, b: pt) int = a.x * 10 + b.x;
fn change(p: *pt) pt = {
	let old: pt = *p;
	p.x = 2;
	return old;
};
export fn answer() int = {
	let v: pt = pt { x = 1 };
	return pick(v, change(&v));
};
END
