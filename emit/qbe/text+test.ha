use io;
use ir;
use memio;

@test fn answer() void = {
	let blocks = [ir::block {
		label = "start",
		insts = [],
		jump = ir::ret { value = 42u64 },
	}];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\tret 42\n}\n");
};

@test fn instruction() void = {
	let insts: [_]ir::inst = [ir::binary {
		dest = ir::temp { id = 0 },
		class = ir::class::W,
		op = ir::op::MUL,
		left = 6u64,
		right = 7u64,
	}];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = ir::temp { id = 0 } },
	}];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\t%t0 =w mul 6, 7\n\tret %t0\n}\n");
};

@test fn call() void = {
	let args: [_]ir::arg = [
		ir::arg { class = ir::class::W, value = 40u64 },
		ir::arg { class = ir::class::W, value = 2u64 },
	];
	let insts: [_]ir::inst = [ir::call {
		symbol = "add",
		args = args[..],
		result = ir::call_result {
			dest = ir::temp { id = 0 },
			class = ir::class::W,
		},
		fixed = void,
	}];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = ir::temp { id = 0 } },
	}];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\t%t0 =w call $add(w 40, w 2)\n\tret %t0\n}\n");
};

@test fn integer_widths() void = {
	let insts: [_]ir::inst = [
		ir::load {
			dest = ir::temp { id = 0 },
			class = ir::class::W,
			bytes = 1,
			signed = true,
			addr = ir::temp { id = 1 },
		},
		ir::extend {
			dest = ir::temp { id = 2 },
			class = ir::class::L,
			bytes = 4,
			signed = false,
			value = ir::temp { id = 0 },
		},
		ir::truncate {
			dest = ir::temp { id = 3 },
			value = ir::temp { id = 2 },
		},
		ir::store {
			class = ir::class::W,
			bytes = 2,
			value = ir::temp { id = 3 },
			addr = ir::temp { id = 1 },
		},
	];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = ir::temp { id = 3 } },
	}];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\t%t0 =w loadsb %t1\n\t%t2 =l extuw %t0\n\t%t3 =w copy %t2\n\tstoreh %t3, %t1\n\tret %t3\n}\n");
};

fn check_text(blocks: []ir::block, expected: str) void = {
	let funcs = [ir::func {
		symbol = "answer",
		exported = true,
		params = [],
		result = ir::class::W,
		variadic = false,
		blocks = blocks,
	}];
	let p = ir::program { data = [], funcs = funcs[..] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	assert(memio::string(&out)! == expected);
};

@test fn branches() void = {
	let insts: [_]ir::inst = [ir::compare {
		dest = ir::temp { id = 0 },
		operands = ir::class::W,
		rel = ir::relation::SLE,
		left = 1u64,
		right = 2u64,
	}];
	let blocks = [
		ir::block {
			label = "start",
			insts = insts[..],
			jump = ir::jnz {
				cond = ir::temp { id = 0 },
				if_true = "b1",
				if_false = "b2",
			},
		},
		ir::block {
			label = "b1",
			insts = [],
			jump = ir::jmp { target = "b2" },
		},
		ir::block {
			label = "b2",
			insts = [],
			jump = ir::ret { value = 1u64 },
		},
	];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\t%t0 =w cslew 1, 2\n\tjnz %t0, @b1, @b2\n@b1\n\tjmp @b2\n@b2\n\tret 1\n}\n");
};

@test fn global_data() void = {
	let data = [
		ir::data { symbol = "n", exported = true, bytes = 4, value = 42 },
		ir::data { symbol = "b", exported = false, bytes = 1, value = 1 },
	];
	let p = ir::program { data = data[..], funcs = [] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	assert(memio::string(&out)!
		== "export data $n = align 4 { w 42 }\ndata $b = align 1 { b 1 }\n");
};

@test fn string_data() void = {
	let data = [
		ir::data {
			symbol = "strdata.0",
			exported = false,
			bytes = 1,
			value = "a b\n\"\\c\0é": ir::text,
		},
		ir::data {
			symbol = "s",
			exported = true,
			bytes = 8,
			value = ir::string_header {
				symbol = "strdata.0",
				length = 10,
			},
		},
		ir::data {
			symbol = "e",
			exported = false,
			bytes = 8,
			value = ir::string_header { symbol = "", length = 0 },
		},
	];
	let p = ir::program { data = data[..], funcs = [] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	assert(memio::string(&out)!
		== "data $strdata.0 = align 1 { b \"a b\", b 10, b 34, b 92, b \"c\", b 0, b 195, b 169 }\n"
			"export data $s = align 8 { l $strdata.0, l 10, l 10 }\n"
			"data $e = align 8 { l 0, l 0, l 0 }\n");
};

@test fn symbol_address() void = {
	let insts: [_]ir::inst = [ir::symbol_addr {
		dest = ir::temp { id = 0 },
		symbol = "n",
	}];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = 0u64 },
	}];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\t%t0 =l copy $n\n\tret 0\n}\n");
};

@test fn aggregates() void = {
	const shape = ir::aggregate { bytes = 12, alignment = 4 };
	let params = [ir::param {
		temp = ir::temp { id = 0 },
		class = shape,
	}];
	let args: [_]ir::arg = [ir::arg {
		class = shape,
		value = ir::temp { id = 0 },
	}];
	let insts: [_]ir::inst = [ir::call {
		symbol = "g",
		args = args[..],
		result = ir::call_result {
			dest = ir::temp { id = 1 },
			class = shape,
		},
		fixed = void,
	}];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = ir::temp { id = 1 } },
	}];
	let funcs = [ir::func {
		symbol = "f",
		exported = false,
		params = params[..],
		result = shape,
		variadic = false,
		blocks = blocks[..],
	}];
	let p = ir::program { data = [], funcs = funcs[..] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	// typ se definuje jen jednou
	assert(memio::string(&out)!
		== "type :agg.4.12 = align 4 { w 3 }\nfunction :agg.4.12 $f(:agg.4.12 %t0) {\n@start\n\t%t1 =:agg.4.12 call $g(:agg.4.12 %t0)\n\tret %t1\n}\n");
};

@test fn variadic() void = {
	let args: [_]ir::arg = [
		ir::arg { class = ir::class::L, value = 1u64 },
		ir::arg { class = ir::class::W, value = 2u64 },
	];
	let insts: [_]ir::inst = [
		ir::call {
			symbol = "f",
			args = args[..],
			result = void,
			fixed = 1z,
		},
		ir::call {
			symbol = "f",
			args = args[..1],
			result = void,
			fixed = 1z,
		},
		ir::call {
			symbol = "g",
			args = [],
			result = void,
			fixed = 0z,
		},
		ir::call {
			symbol = "g",
			args = args[1..],
			result = void,
			fixed = 0z,
		},
	];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = void },
	}];
	let params: [_]ir::param = [ir::param {
		temp = ir::temp { id = 0 },
		class = ir::class::W,
	}];
	let funcs = [ir::func {
		symbol = "v",
		exported = false,
		params = params[..],
		result = void,
		variadic = true,
		blocks = blocks[..],
	}, ir::func {
		symbol = "w",
		exported = false,
		params = [],
		result = void,
		variadic = true,
		blocks = blocks[..0],
	}];
	let p = ir::program { data = [], funcs = funcs[..] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	assert(memio::string(&out)! == "function $v(w %t0, ...) {\n@start\n\tcall $f(l 1, ..., w 2)\n\tcall $f(l 1, ...)\n\tcall $g(...)\n\tcall $g(..., w 2)\n\tret\n}\nfunction $w(...) {\n}\n");
};
