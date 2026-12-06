#!/bin/sh
# Přeloží ukázky, spustí je a porovná návratové kódy.
# Spuštění: sh tests/run.sh
# Jinou cestu k nástrojům lze zadat proměnnými QBE a CC.
cd "$(dirname "$0")/.." || exit 1

QBE=${QBE:-qbe}
CC=${CC:-cc}

hare build -o hc . || exit 1
hc=$PWD/hc
export QBE CC

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

failed=0

ok() {
	echo "ok     $1"
}

fail() {
	echo "CHYBA  $1: $2"
	failed=$((failed + 1))
}

# run jméno kód: program se přeloží a skončí s daným návratovým kódem.
# Pokud existuje tests/jméno.c, přilinkuje se k programu.
run() {
	extra=
	if [ -f "tests/$1.c" ]; then
		extra="tests/$1.c"
	fi
	if ! ./hc "tests/$1.hc" >"$tmp/$1.ssa"; then
		fail "$1" "selhal hc"
	elif ! "$QBE" -o "$tmp/$1.s" "$tmp/$1.ssa"; then
		fail "$1" "selhalo qbe"
	elif ! "$CC" -o "$tmp/$1" tests/wrap.c "$tmp/$1.s" $extra; then
		fail "$1" "selhalo cc"
	else
		"$tmp/$1"
		status=$?
		if [ "$status" -eq "$2" ]; then
			ok "$1"
		else
			fail "$1" "návratový kód $status, očekáván $2"
		fi
	fi
}

# program jméno kód: totéž pro program s vlastní funkcí "main", bez wrap.c.
program() {
	if ! ./hc "tests/$1.hc" >"$tmp/$1.ssa"; then
		fail "$1" "selhal hc"
	elif ! "$QBE" -o "$tmp/$1.s" "$tmp/$1.ssa"; then
		fail "$1" "selhalo qbe"
	elif ! "$CC" -o "$tmp/$1" "$tmp/$1.s"; then
		fail "$1" "selhalo cc"
	else
		"$tmp/$1"
		status=$?
		if [ "$status" -eq "$2" ]; then
			ok "$1"
		else
			fail "$1" "návratový kód $status, očekáván $2"
		fi
	fi
}

# modules jméno kód: program z modulů v tests/use-path. Každý modul se přeloží
# zvlášť s "-N" a všechny se spojí s hlavním programem.
modules() {
	mods="$tmp/$1.util.s $tmp/$1.vec.s"
	if ! ./hc -N geom::util tests/use-path/geom/util/util.ha >"$tmp/$1.util.ssa" ||
			! HAREPATH=tests/use-path ./hc -N geom::vec \
				tests/use-path/geom/vec/vec.ha \
				tests/use-path/geom/vec/platform+linux.ha \
				>"$tmp/$1.vec.ssa" ||
			! HAREPATH=tests/use-path ./hc "tests/$1.hc" >"$tmp/$1.ssa"; then
		fail "$1" "selhal hc"
	elif ! "$QBE" -o "$tmp/$1.util.s" "$tmp/$1.util.ssa" ||
			! "$QBE" -o "$tmp/$1.vec.s" "$tmp/$1.vec.ssa" ||
			! "$QBE" -o "$tmp/$1.s" "$tmp/$1.ssa"; then
		fail "$1" "selhalo qbe"
	elif ! "$CC" -o "$tmp/$1" tests/wrap.c "$tmp/$1.s" $mods; then
		fail "$1" "selhalo cc"
	else
		"$tmp/$1"
		status=$?
		if [ "$status" -eq "$2" ]; then
			ok "$1"
		else
			fail "$1" "návratový kód $status, očekáván $2"
		fi
	fi
}

# built jméno kód argumenty...: program sestaví "hc build"
built() {
	name=$1
	code=$2
	shift 2
	if ! HAREPATH=tests/use-path ./hc build -o "$tmp/$name" "$@"; then
		fail "$name" "selhal hc build"
	else
		"$tmp/$name"
		status=$?
		if [ "$status" -eq "$code" ]; then
			ok "$name"
		else
			fail "$name" "návratový kód $status, očekáván $code"
		fi
	fi
}

# directory jméno kód: totéž pro program, který tvoří adresář tests/jméno
directory() {
	if ! (cd "tests/$1" && "$hc" build -o "$tmp/$1"); then
		fail "$1" "selhal hc build"
	else
		"$tmp/$1"
		status=$?
		if [ "$status" -eq "$2" ]; then
			ok "$1"
		else
			fail "$1" "návratový kód $status, očekáván $2"
		fi
	fi
}

# reject jméno: hc musí ohlásit chyby a skončit s kódem 1
reject() {
	HAREPATH=tests/use-path ./hc "tests/$1.hc" >/dev/null 2>&1
	status=$?
	if [ "$status" -eq 1 ]; then
		ok "$1"
	else
		fail "$1" "hc skončil s kódem $status, očekáván 1"
	fi
}

run answer 42
run answer1 42
run answer2 42
run answer3 42
run answer4 6
run answer5 42
run call 42
run fact 120
run loop 120
run primes 25
run logic 21
run swap 42
run pointers 42
run globals 42
run integers 42
run points 42
run arrays 42
# program ukončí abort(), shell hlásí 128 + číslo signálu
run bounds 134
run slices 42
run slicebounds 134
run values 42
run abi 42
run strings 42
run names 42
run variadic 42
run opaque 42
run bits 42
run yields 42
run unions 42
run matches 42
run errors 42
run funcptr 42
run memory 42
run dynslices 42
run defers 42
run promote 42
run expand 42
run labels 42
run nullable 42
run tuples 42
run foreach 42
run iterator 42
modules modules 42
modules wildcard 42
built build-modules 42 tests/modules.hc tests/wrap.c
built enum 42 tests/enum.hc tests/wrap.c
built defaults 42 tests/defaults.hc tests/wrap.c
run sizes 42
run autofill 42
run statics 42
built never 42 tests/never.hc tests/never.c tests/wrap.c
built iflet 42 tests/iflet.hc tests/wrap.c
built hooks 42 tests/hooks.hc tests/wrap.c
built floats 42 tests/floats.hc tests/wrap.c
run unbounded 42
run overlay 42
built build-c 42 tests/names.hc tests/names.c tests/wrap.c
directory build-dir 42
run clib 42
program exitcode 0

reject unionserr
reject matcherr
reject errorserr
reject funcptrerr
reject memoryerr
reject sliceserr
reject answer6
reject answer7
reject answer8
reject answer9
reject answer10
reject answer11
reject answer12
reject division
reject priklad
reject structs
reject indices
reject slicing
reject stringerrors
reject reserved
reject hidden
reject nomodule
reject variadicerr
reject bitserr
reject yieldserr
reject defererr
reject labelerr
reject promoteerr
reject expanderr
reject labelserr
reject nullableerr
reject tupleserr

if [ "$failed" -ne 0 ]; then
	echo "neprošlo: $failed"
	exit 1
fi
echo "vše prošlo"
