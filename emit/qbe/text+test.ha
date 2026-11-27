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
	}];
	let blocks = [ir::block {
		label = "start",
		insts = insts[..],
		jump = ir::ret { value = ir::temp { id = 0 } },
	}];
	check_text(blocks[..],
		"export function w $answer() {\n@start\n\t%t0 =w call $add(w 40, w 2)\n\tret %t0\n}\n");
};

fn check_text(blocks: []ir::block, expected: str) void = {
	let funcs = [ir::func {
		symbol = "answer",
		exported = true,
		params = [],
		result = ir::class::W,
		blocks = blocks,
	}];
	let p = ir::program { funcs = funcs[..] };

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
