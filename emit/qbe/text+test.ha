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

fn check_text(blocks: []ir::block, expected: str) void = {
	let funcs = [ir::func {
		symbol = "answer",
		exported = true,
		result = ir::class::W,
		blocks = blocks,
	}];
	let p = ir::program { funcs = funcs[..] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	assert(memio::string(&out)! == expected);
};
