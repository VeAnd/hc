use io;
use ir;
use memio;

@test fn answer() void = {
	let blocks = [ir::block {
		label = "start",
		jump = ir::ret { value = 42u64 },
	}];
	let funcs = [ir::func {
		symbol = "answer",
		exported = true,
		result = ir::class::W,
		blocks = blocks[..],
	}];
	let p = ir::program { funcs = funcs[..] };

	let out = memio::dynamic();
	defer io::close(&out)!;
	emit(&out, &p)!;
	assert(memio::string(&out)!
		== "export function w $answer() {\n@start\n\tret 42\n}\n");
};
