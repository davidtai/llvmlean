// SPDX-License-Identifier: Apache-2.0
//! Generic textual LLVM IR / Apple AIR (`.ll`) module scanner, fast-math auditor and
//! `!dbg` source-location resolver. `translate.zig` translates one function to Lean.

const std = @import("std");
const Allocator = std.mem.Allocator;
const S = []const u8;

pub const ExtractError = error{
    EmptyIr,
    FunctionNotFound,
    FastMathFlagForbidden,
    UnsafeFpAttrForbidden,
    OutOfMemory,
};

pub const Mode = enum { precise, fast };

pub const SourceLoc = struct {
    file: S = "<unknown>",
    line: u32 = 0,
    column: u32 = 0,
};

pub const Diagnostic = struct {
    function: S = "",
    instruction: S = "",
    flag: S = "",
    loc: SourceLoc = .{},
};

pub const Instruction = struct {
    lhs: S,
    rhs: S,
    raw: S,
    opcode: S,
    block: u32,
    loc: SourceLoc,
    start: usize,
    stop: usize,
};

pub const BlockInfo = struct {
    id: u32,
    label: S,
};

pub const Function = struct {
    name: S,
    header: S,
    attr_group: S,
    insts: []const Instruction,
    blocks: []const BlockInfo,
    loc: SourceLoc,
    start: usize,
    stop: usize,
};

const FORBIDDEN_FMF = [_]S{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" };
const FORBIDDEN_FN_ATTRS = [_]S{
    "\"unsafe-fp-math\"=\"true\"",
    "\"approx-func-fp-math\"=\"true\"",
    "\"no-infs-fp-math\"=\"true\"",
    "\"no-nans-fp-math\"=\"true\"",
    "\"no-signed-zeros-fp-math\"=\"true\"",
};
const FP_OPCODES = [_]S{ "fadd", "fsub", "fmul", "fdiv", "frem", "fcmp", "fneg", "select" };
const FP_TYPES = [_]S{ " float", " bfloat", " half", " double" };

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn isIdentByte(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c >= '0' and c <= '9') or c == '_' or c == '.';
}

fn hasWordToken(haystack: S, word: S) bool {
    var pos: usize = 0;
    while (std.mem.indexOfPos(u8, haystack, pos, word)) |idx| {
        const before_ok = idx == 0 or !isIdentByte(haystack[idx - 1]);
        const end = idx + word.len;
        const after_ok = end == haystack.len or !isIdentByte(haystack[end]);
        if (before_ok and after_ok) return true;
        pos = idx + 1;
    }
    return false;
}

pub fn stripCallPrefix(rhs: S) S {
    if (std.mem.startsWith(u8, rhs, "tail ")) return rhs["tail ".len..];
    if (std.mem.startsWith(u8, rhs, "musttail ")) return rhs["musttail ".len..];
    if (std.mem.startsWith(u8, rhs, "notail ")) return rhs["notail ".len..];
    return rhs;
}

fn stripLineComment(line: S) S {
    var in_quotes = false;
    for (line, 0..) |ch, i| {
        if (ch == '"') in_quotes = !in_quotes;
        if (ch == ';' and !in_quotes) return std.mem.trim(u8, line[0..i], " \t");
    }
    return line;
}

fn parseBlockLabel(line: S) ?S {
    const code = stripLineComment(line);
    if (code.len < 2 or code[code.len - 1] != ':') return null;
    if (std.mem.indexOfAny(u8, code[0 .. code.len - 1], " \t=") != null) return null;
    return code[0 .. code.len - 1];
}

fn firstToken(s: S) S {
    const t = std.mem.trim(u8, s, " \t");
    const sp = std.mem.indexOfAny(u8, t, " \t,(") orelse return t;
    return t[0..sp];
}

fn parseFieldU32(text: S, field: S) u32 {
    const idx = std.mem.indexOf(u8, text, field) orelse return 0;
    const rest = text[idx + field.len ..];
    var end: usize = 0;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return std.fmt.parseInt(u32, rest[0..end], 10) catch 0;
}

fn parseMetaRef(text: S, field: S) ?S {
    const idx = std.mem.indexOf(u8, text, field) orelse return null;
    const rest = text[idx + field.len ..];
    if (rest.len < 2 or rest[0] != '!') return null;
    var end: usize = 1;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return rest[0..end];
}

fn parseQuoted(text: S, field: S) ?S {
    const idx = std.mem.indexOf(u8, text, field) orelse return null;
    const rest = text[idx + field.len ..];
    const close = std.mem.indexOfScalar(u8, rest, '"') orelse return null;
    return rest[0..close];
}

fn extractDbgRef(line: S) ?S {
    const idx = std.mem.indexOf(u8, line, "!dbg !") orelse return null;
    const rest = line[idx + 5 ..];
    var end: usize = 1;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return rest[0..end];
}

pub const DebugTable = struct {
    entries: std.StringHashMapUnmanaged(S) = .empty,

    pub fn parse(self: *DebugTable, a: Allocator, ir: S) Allocator.Error!void {
        var it = std.mem.splitScalar(u8, ir, '\n');
        while (it.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \t\r");
            if (!std.mem.startsWith(u8, line, "!")) continue;
            const eq_idx = std.mem.indexOf(u8, line, " = ") orelse continue;
            const key = std.mem.trim(u8, line[0..eq_idx], " \t");
            if (key.len < 2 or key[1] < '0' or key[1] > '9') continue;
            try self.entries.put(a, key, line[eq_idx + 3 ..]);
        }
    }

    pub fn resolveLoc(self: *const DebugTable, dbg_ref: S) SourceLoc {
        const loc_md = self.entries.get(dbg_ref) orelse return .{};
        var out: SourceLoc = .{
            .line = parseFieldU32(loc_md, "line: "),
            .column = parseFieldU32(loc_md, "column: "),
        };
        var cur_md: ?S = loc_md;
        var hops: usize = 0;
        while (cur_md != null and hops < 12) : (hops += 1) {
            const smd = cur_md.?;
            if (parseMetaRef(smd, "file: ")) |file_ref| {
                if (self.entries.get(file_ref)) |fmd| {
                    if (parseQuoted(fmd, "filename: \"")) |fname| {
                        out.file = fname;
                        break;
                    }
                }
            }
            const next_ref = parseMetaRef(smd, "scope: ") orelse break;
            cur_md = self.entries.get(next_ref);
        }
        return out;
    }
};

fn parseDefinedFnName(line: S) ?S {
    const at = std.mem.indexOfScalar(u8, line, '@') orelse return null;
    const rest = line[at + 1 ..];
    if (rest.len == 0) return null;
    if (rest[0] == '"') {
        const close = std.mem.indexOfScalarPos(u8, rest, 1, '"') orelse return null;
        return rest[1..close];
    }
    const lp = std.mem.indexOfScalar(u8, rest, '(') orelse return null;
    return rest[0..lp];
}

fn parseAttrGroupRef(line: S) S {
    const hash_idx = std.mem.lastIndexOf(u8, line, " #") orelse return "";
    const rest = line[hash_idx + 1 ..];
    var end: usize = 1;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return if (end > 1) rest[0..end] else "";
}

pub const Module = struct {
    ir: S,
    dbg: DebugTable = .{},
    attr_groups: std.StringHashMapUnmanaged(S) = .empty,
    functions: []const Function = &.{},

    pub fn parse(a: Allocator, ir: S) ExtractError!Module {
        if (std.mem.trim(u8, ir, " \t\r\n").len == 0) return ExtractError.EmptyIr;
        var mod: Module = .{ .ir = ir };
        try mod.dbg.parse(a, ir);

        var fns: std.ArrayList(Function) = .empty;
        var cur_insts: std.ArrayList(Instruction) = .empty;
        var cur_blocks: std.ArrayList(BlockInfo) = .empty;
        var in_fn = false;
        var cur_name: S = "";
        var cur_header: S = "";
        var cur_attr: S = "";
        var cur_loc: SourceLoc = .{};
        var cur_start: usize = 0;
        var cur_block: u32 = 0;
        var block_has_insts = false;

        var offset: usize = 0;
        var it = std.mem.splitScalar(u8, ir, '\n');
        while (it.next()) |raw| {
            const line_start = offset;
            const line_stop = offset + raw.len;
            offset = line_stop + 1;

            const line = std.mem.trim(u8, raw, " \t\r");
            if (line.len == 0 or line[0] == ';') continue;

            if (!in_fn) {
                if (std.mem.startsWith(u8, line, "attributes #")) {
                    if (std.mem.indexOf(u8, line, " = ")) |eq_idx| {
                        const key = std.mem.trim(u8, line["attributes ".len..eq_idx], " \t");
                        try mod.attr_groups.put(a, key, line[eq_idx + 3 ..]);
                    }
                    continue;
                }
                if (std.mem.startsWith(u8, line, "define ")) {
                    if (parseDefinedFnName(line)) |fname| {
                        in_fn = true;
                        cur_name = fname;
                        cur_header = line;
                        cur_attr = parseAttrGroupRef(line);
                        cur_loc = if (extractDbgRef(line)) |r| mod.dbg.resolveLoc(r) else .{};
                        cur_start = line_start;
                        cur_insts = .empty;
                        cur_blocks = .empty;
                        cur_block = 0;
                        block_has_insts = false;
                    }
                }
                continue;
            }

            if (eq(line, "}")) {
                try fns.append(a, .{
                    .name = cur_name,
                    .header = cur_header,
                    .attr_group = cur_attr,
                    .insts = try cur_insts.toOwnedSlice(a),
                    .blocks = try cur_blocks.toOwnedSlice(a),
                    .loc = cur_loc,
                    .start = cur_start,
                    .stop = line_stop,
                });
                in_fn = false;
                continue;
            }

            if (parseBlockLabel(line)) |lbl| {
                if (block_has_insts or cur_blocks.items.len > 0) cur_block += 1;
                try cur_blocks.append(a, .{ .id = cur_block, .label = lbl });
                block_has_insts = false;
                continue;
            }

            var lhs: S = "";
            var rhs: S = line;
            if (line[0] == '%') {
                if (std.mem.indexOf(u8, line, " = ")) |eq_idx| {
                    lhs = std.mem.trim(u8, line[0..eq_idx], " \t");
                    rhs = std.mem.trim(u8, line[eq_idx + 3 ..], " \t");
                }
            }
            const opcode = firstToken(stripCallPrefix(rhs));
            const loc = if (extractDbgRef(line)) |r| mod.dbg.resolveLoc(r) else SourceLoc{};
            try cur_insts.append(a, .{
                .lhs = lhs,
                .rhs = rhs,
                .raw = line,
                .opcode = opcode,
                .block = cur_block,
                .loc = loc,
                .start = line_start,
                .stop = line_stop,
            });
            block_has_insts = true;
        }

        mod.functions = try fns.toOwnedSlice(a);
        return mod;
    }

    /// Exact name match only.
    pub fn findFunction(self: *const Module, name: S) ?*const Function {
        for (self.functions) |*f| {
            if (eq(f.name, name)) return f;
        }
        return null;
    }
};

fn findFirstFpType(rhs: S) ?usize {
    var best: ?usize = null;
    for (FP_TYPES) |ty| {
        if (std.mem.indexOf(u8, rhs, ty)) |idx| {
            if (best == null or idx < best.?) best = idx;
        }
    }
    return best;
}

pub fn auditFunctionFastMath(
    mod: *const Module,
    func: *const Function,
    mode: Mode,
    out_diag: ?*Diagnostic,
) ExtractError!void {
    if (mode == .fast) return;

    const attr_sources = [_]S{
        func.header,
        if (func.attr_group.len > 0) (mod.attr_groups.get(func.attr_group) orelse "") else "",
    };
    for (attr_sources) |attrs| {
        for (FORBIDDEN_FN_ATTRS) |bad| {
            if (std.mem.indexOf(u8, attrs, bad) != null) {
                if (out_diag) |d| {
                    d.* = .{
                        .function = func.name,
                        .instruction = func.header,
                        .flag = bad,
                        .loc = func.loc,
                    };
                }
                return ExtractError.UnsafeFpAttrForbidden;
            }
        }
    }

    for (func.insts) |inst| {
        const rhs = stripCallPrefix(inst.rhs);
        var is_fp = false;
        for (FP_OPCODES) |op| {
            if (eq(inst.opcode, op)) {
                is_fp = true;
                break;
            }
        }
        const fp_ty_idx = findFirstFpType(rhs);
        if (!is_fp and (eq(inst.opcode, "call") or eq(inst.opcode, "invoke"))) {
            is_fp = fp_ty_idx != null;
        }
        if (!is_fp) continue;

        var cut = fp_ty_idx orelse rhs.len;
        if (std.mem.indexOfScalar(u8, rhs, '@')) |at_idx| {
            if (at_idx < cut) cut = at_idx;
        }
        const flag_region = rhs[0..cut];
        for (FORBIDDEN_FMF) |fmf| {
            if (hasWordToken(flag_region, fmf)) {
                if (out_diag) |d| {
                    d.* = .{
                        .function = func.name,
                        .instruction = inst.raw,
                        .flag = fmf,
                        .loc = inst.loc,
                    };
                }
                return ExtractError.FastMathFlagForbidden;
            }
        }
    }
}

pub fn auditModuleFastMath(
    mod: *const Module,
    fn_filter: ?S,
    mode: Mode,
    out_diag: ?*Diagnostic,
) ExtractError!void {
    if (fn_filter) |name| {
        const func = mod.findFunction(name) orelse return ExtractError.FunctionNotFound;
        return auditFunctionFastMath(mod, func, mode, out_diag);
    }
    for (mod.functions) |*f| {
        try auditFunctionFastMath(mod, f, mode, out_diag);
    }
}

pub fn emitInventory(w: *std.Io.Writer, path: S, mod: *const Module) !void {
    for (mod.functions) |f| {
        for (f.insts) |inst| {
            try w.print("{s}\t{d}\t{d}\t{s}\t{s}\t{s}\n", .{
                path,
                inst.start,
                inst.stop,
                inst.opcode,
                inst.opcode,
                inst.raw,
            });
        }
    }
}
