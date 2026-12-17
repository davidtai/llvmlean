// SPDX-License-Identifier: Apache-2.0
//! Generic textual LLVM IR / Apple AIR (`.ll`) parser, fast-math auditor,
//! `!dbg` source-location resolver, and non-associative Lean expression-tree lowerer.

const std = @import("std");
const Allocator = std.mem.Allocator;
const S = []const u8;

pub const ExtractError = error{
    EmptyIr,
    FunctionNotFound,
    FastMathFlagForbidden,
    UnsafeFpAttrForbidden,
    CrossBlockSlotLoad,
    UnresolvedPhiMerge,
    TermNotFound,
    UnsupportedCall,
    LeafCountMismatch,
    OutOfMemory,
};

pub const Mode = enum { precise, fast };
pub const EmitFormat = enum { algebra, expr_tree };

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

pub const CastRule = struct {
    from_ty: S,
    to_ty: S,
    op: S = "",
    transparent: bool = false,
};

pub const CallRule = struct {
    callee: S,
    op: S,
    arity: usize = 1,
};

pub const Rule = struct {
    name: S,
    params: []const S,
    select_kind: S,
    select_match: S = "",
    select_require_operand_op: S = "",
    select_occurrence: i32 = -1,
    max_depth: usize = 8,
    leaf_first: bool = false,
    stop_patterns: []const S = &.{},
};

pub const LowerConfig = struct {
    format: EmitFormat = .algebra,
    alg_type: S = "Arithmetic α",
    casts: []const CastRule = &.{},
    calls: []const CallRule = &.{},
    opaque_leaf_calls: []const S = &.{},
    div_one_sqrt_op: ?S = null,
    strict_calls: bool = true,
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

pub const CfgEdge = struct {
    from: u32,
    to_label: S,
};

pub const Function = struct {
    name: S,
    header: S,
    attr_group: S,
    insts: []const Instruction,
    blocks: []const BlockInfo,
    edges: []const CfgEdge,
    loc: SourceLoc,
    start: usize,
    stop: usize,

    pub fn blockIdByLabel(self: *const Function, label: S) ?u32 {
        const clean = if (std.mem.startsWith(u8, label, "%")) label[1..] else label;
        for (self.blocks) |b| {
            if (eq(b.label, clean)) return b.id;
        }
        return null;
    }

    pub fn hasBackEdgeCovering(self: *const Function, target_block: u32, from_min_block: u32) bool {
        for (self.edges) |e| {
            if (e.from >= from_min_block) {
                if (self.blockIdByLabel(e.to_label)) |to_id| {
                    if (to_id <= target_block) return true;
                }
            }
        }
        return false;
    }
};

pub const LoweredTerm = struct {
    name: S,
    lean_expr: S,
    lean_def: S,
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

fn lastSpaceToken(s: S) S {
    const t = std.mem.trim(u8, s, " \t");
    if (std.mem.lastIndexOfScalar(u8, t, ' ')) |sp| return t[sp + 1 ..];
    return t;
}

fn stripTrailingMetadata(s: S) S {
    var out = std.mem.trim(u8, s, " \t");
    if (std.mem.indexOf(u8, out, ", !")) |idx| {
        out = std.mem.trim(u8, out[0..idx], " \t");
    }
    return out;
}

fn splitTwoArgs(args_text: S) struct { a: S, b: S } {
    const clean = stripTrailingMetadata(args_text);
    const comma = std.mem.indexOfScalar(u8, clean, ',') orelse return .{ .a = clean, .b = "" };
    return .{
        .a = std.mem.trim(u8, clean[0..comma], " \t"),
        .b = std.mem.trim(u8, clean[comma + 1 ..], " \t"),
    };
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

fn collectBranchTargets(a: Allocator, edges: *std.ArrayList(CfgEdge), block_id: u32, rhs: S) Allocator.Error!void {
    const clean = stripTrailingMetadata(rhs);
    var pos: usize = 0;
    while (std.mem.indexOfPos(u8, clean, pos, "label %")) |idx| {
        const rest = clean[idx + "label %".len ..];
        var end: usize = 0;
        while (end < rest.len and (isIdentByte(rest[end]) or rest[end] == '-')) : (end += 1) {}
        if (end > 0) {
            try edges.append(a, .{ .from = block_id, .to_label = rest[0..end] });
        }
        pos = idx + "label %".len + end;
    }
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
        var cur_edges: std.ArrayList(CfgEdge) = .empty;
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
                        cur_edges = .empty;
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
                    .edges = try cur_edges.toOwnedSlice(a),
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
            if (eq(opcode, "br") or eq(opcode, "switch")) {
                try collectBranchTargets(a, &cur_edges, cur_block, rhs);
            }
        }

        mod.functions = try fns.toOwnedSlice(a);
        return mod;
    }

    pub fn findFunction(self: *const Module, name: S, match_contains: bool) ?*const Function {
        for (self.functions) |*f| {
            if (if (match_contains) std.mem.indexOf(u8, f.name, name) != null else eq(f.name, name)) {
                return f;
            }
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
        const func = mod.findFunction(name, false) orelse return ExtractError.FunctionNotFound;
        return auditFunctionFastMath(mod, func, mode, out_diag);
    }
    for (mod.functions) |*f| {
        try auditFunctionFastMath(mod, f, mode, out_diag);
    }
}

fn parseStore(rhs: S) ?struct { val: S, slot: S } {
    const clean = stripTrailingMetadata(rhs);
    if (!std.mem.startsWith(u8, clean, "store ")) return null;
    const comma = std.mem.indexOfScalar(u8, clean, ',') orelse return null;
    const val = lastSpaceToken(clean["store ".len..comma]);
    var rest = std.mem.trim(u8, clean[comma + 1 ..], " \t");
    if (std.mem.indexOfScalar(u8, rest, ',')) |c2| {
        rest = std.mem.trim(u8, rest[0..c2], " \t");
    }
    const slot = lastSpaceToken(rest);
    if (val.len == 0 or slot.len == 0) return null;
    return .{ .val = val, .slot = slot };
}

fn parseLoadSlot(rhs: S) ?S {
    const clean = stripTrailingMetadata(rhs);
    if (!std.mem.startsWith(u8, clean, "load ")) return null;
    const comma = std.mem.indexOfScalar(u8, clean, ',') orelse return null;
    var rest = std.mem.trim(u8, clean[comma + 1 ..], " \t");
    if (std.mem.indexOfScalar(u8, rest, ',')) |c2| {
        rest = std.mem.trim(u8, rest[0..c2], " \t");
    }
    const slot = lastSpaceToken(rest);
    return if (slot.len > 0) slot else null;
}

const PhiIncoming = struct {
    val: S,
    pred_label: S,
};

fn parsePhiIncomings(a: Allocator, rhs: S) Allocator.Error![]const PhiIncoming {
    var out: std.ArrayList(PhiIncoming) = .empty;
    var pos: usize = 0;
    while (std.mem.indexOfScalarPos(u8, rhs, pos, '[')) |lb| {
        const rb = std.mem.indexOfScalarPos(u8, rhs, lb + 1, ']') orelse break;
        const inner = std.mem.trim(u8, rhs[lb + 1 .. rb], " \t");
        if (std.mem.indexOfScalar(u8, inner, ',')) |c| {
            const val = std.mem.trim(u8, inner[0..c], " \t");
            const pred = std.mem.trim(u8, inner[c + 1 ..], " \t");
            try out.append(a, .{ .val = val, .pred_label = pred });
        }
        pos = rb + 1;
    }
    return out.toOwnedSlice(a);
}

fn parseSelect(rhs: S) ?struct { cond: S, a: S, b: S } {
    const clean = stripTrailingMetadata(rhs);
    if (!std.mem.startsWith(u8, clean, "select ")) return null;
    const c1 = std.mem.indexOfScalar(u8, clean, ',') orelse return null;
    const c2 = std.mem.indexOfScalarPos(u8, clean, c1 + 1, ',') orelse return null;
    const cond = lastSpaceToken(clean["select ".len..c1]);
    const a_val = lastSpaceToken(clean[c1 + 1 .. c2]);
    const b_val = lastSpaceToken(clean[c2 + 1 ..]);
    if (cond.len == 0 or a_val.len == 0 or b_val.len == 0) return null;
    return .{ .cond = cond, .a = a_val, .b = b_val };
}

const SsaView = struct {
    func: *const Function,
    defs: std.StringHashMapUnmanaged(Instruction) = .empty,
    aliases: std.StringHashMapUnmanaged(S) = .empty,
    allocas: std.StringHashMapUnmanaged(void) = .empty,
    /// Load SSA -> alloca slot when the load was NOT intra-block forwarded and
    /// the alloca slot has at least one store in a different basic block.
    cross_block_loads: std.StringHashMapUnmanaged(S) = .empty,

    fn build(a: Allocator, func: *const Function) Allocator.Error!SsaView {
        var view: SsaView = .{ .func = func };

        // Pass 1: collect alloca slots, detect address escapes, and track which blocks store to each slot.
        var store_block_mask: std.StringHashMapUnmanaged(u32) = .empty;
        var multi_block_slots: std.StringHashMapUnmanaged(void) = .empty;
        var escaped: std.StringHashMapUnmanaged(void) = .empty;

        for (func.insts) |inst| {
            if (inst.lhs.len > 0) try view.defs.put(a, inst.lhs, inst);
            if (eq(inst.opcode, "alloca") and inst.lhs.len > 0) {
                try view.allocas.put(a, inst.lhs, {});
            }
        }

        for (func.insts) |inst| {
            if (eq(inst.opcode, "store")) {
                if (parseStore(inst.rhs)) |st| {
                    if (view.allocas.contains(st.val)) try escaped.put(a, st.val, {});
                    if (view.allocas.contains(st.slot)) {
                        if (store_block_mask.get(st.slot)) |prev_blk| {
                            if (prev_blk != inst.block) try multi_block_slots.put(a, st.slot, {});
                        } else {
                            try store_block_mask.put(a, st.slot, inst.block);
                        }
                    }
                }
            } else if (!eq(inst.opcode, "load") and !eq(inst.opcode, "alloca")) {
                // Any non-load/non-store use of an alloca pointer marks it escaped.
                var it = view.allocas.keyIterator();
                while (it.next()) |slot_ptr| {
                    if (hasWordToken(inst.rhs, slot_ptr.*)) {
                        try escaped.put(a, slot_ptr.*, {});
                    }
                }
            }
        }

        // Pass 2: strictly intra-block store-to-load forwarding.
        // Invalidate on every block boundary, call/invoke, unknown store, atomic, or fence.
        var slot_vals: std.StringHashMapUnmanaged(S) = .empty;
        var cur_block: ?u32 = null;

        for (func.insts) |inst| {
            if (cur_block == null or cur_block.? != inst.block) {
                slot_vals.clearRetainingCapacity();
                cur_block = inst.block;
            }

            if (eq(inst.opcode, "call") or eq(inst.opcode, "invoke") or
                eq(inst.opcode, "atomicrmw") or eq(inst.opcode, "cmpxchg") or eq(inst.opcode, "fence"))
            {
                slot_vals.clearRetainingCapacity();
            } else if (eq(inst.opcode, "store")) {
                if (parseStore(inst.rhs)) |st| {
                    if (view.allocas.contains(st.slot) and !escaped.contains(st.slot)) {
                        try slot_vals.put(a, st.slot, st.val);
                    } else {
                        // Unknown write invalidates all pending intra-block forwards.
                        slot_vals.clearRetainingCapacity();
                    }
                } else {
                    slot_vals.clearRetainingCapacity();
                }
            } else if (eq(inst.opcode, "load") and inst.lhs.len > 0) {
                if (parseLoadSlot(inst.rhs)) |slot| {
                    if (view.allocas.contains(slot)) {
                        if (!escaped.contains(slot)) {
                            if (slot_vals.get(slot)) |stored| {
                                try view.aliases.put(a, inst.lhs, stored);
                                continue;
                            }
                        }
                        // Record if this unforwarded alloca load depends on stores in other blocks.
                        const has_other_blk_store = multi_block_slots.contains(slot) or
                            (if (store_block_mask.get(slot)) |sb| sb != inst.block else false);
                        if (has_other_blk_store) {
                            try view.cross_block_loads.put(a, inst.lhs, slot);
                        }
                    }
                }
            }
        }
        return view;
    }

    fn resolve(self: *const SsaView, val: S) S {
        var cur = val;
        var hops: usize = 0;
        while (hops < 16) : (hops += 1) {
            const next = self.aliases.get(cur) orelse break;
            cur = next;
        }
        return cur;
    }

    fn valDependsOn(self: *const SsaView, start_val: S, target_ssa: S, depth: usize) bool {
        if (eq(start_val, target_ssa)) return true;
        if (depth == 0) return false;
        const resolved = self.resolve(start_val);
        if (eq(resolved, target_ssa)) return true;
        const inst = self.defs.get(resolved) orelse return false;
        if (hasWordToken(inst.rhs, target_ssa)) return true;
        // Walk SSA tokens `%...` referenced in rhs.
        var pos: usize = 0;
        while (std.mem.indexOfScalarPos(u8, inst.rhs, pos, '%')) |idx| {
            var end = idx + 1;
            while (end < inst.rhs.len and (isIdentByte(inst.rhs[end]) or inst.rhs[end] == '-')) : (end += 1) {}
            const tok = inst.rhs[idx..end];
            if (!eq(tok, resolved) and self.valDependsOn(tok, target_ssa, depth - 1)) return true;
            pos = end;
        }
        return false;
    }

    fn isLoopCarriedPhi(self: *const SsaView, a: Allocator, phi_inst: Instruction) Allocator.Error!bool {
        const incomings = try parsePhiIncomings(a, phi_inst.rhs);
        for (incomings) |inc| {
            if (self.func.blockIdByLabel(inc.pred_label)) |pred_id| {
                if (pred_id >= phi_inst.block and self.valDependsOn(inc.val, phi_inst.lhs, 12)) {
                    return true;
                }
            }
        }
        return false;
    }

    fn isLoopCarriedSlotLoad(self: *const SsaView, load_inst: Instruction, slot: S, root_val: S, root_block: u32) bool {
        // Only valid for a loop-body step that stores `root_val` back into `slot`
        // AND has a CFG back-edge from >= root_block back to <= load_inst.block.
        if (!self.func.hasBackEdgeCovering(load_inst.block, root_block)) return false;
        for (self.func.insts) |inst| {
            if (inst.block == root_block and eq(inst.opcode, "store")) {
                if (parseStore(inst.rhs)) |st| {
                    if (eq(st.slot, slot) and eq(self.resolve(st.val), self.resolve(root_val))) {
                        return true;
                    }
                }
            }
        }
        return false;
    }
};

fn parseCall(a: Allocator, rhs: S) Allocator.Error!?struct { callee: S, args: []const S } {
    const clean = stripCallPrefix(rhs);
    if (!std.mem.startsWith(u8, clean, "call ")) return null;
    const at = std.mem.indexOfScalar(u8, clean, '@') orelse return null;
    const lp = std.mem.indexOfScalarPos(u8, clean, at, '(') orelse return null;
    const rp = std.mem.indexOfScalarPos(u8, clean, lp + 1, ')') orelse return null;
    const callee = clean[at..lp];
    const inner = std.mem.trim(u8, clean[lp + 1 .. rp], " \t");
    var args: std.ArrayList(S) = .empty;
    if (inner.len > 0) {
        var it = std.mem.splitScalar(u8, inner, ',');
        while (it.next()) |raw_arg| {
            const tok = lastSpaceToken(raw_arg);
            if (tok.len > 0) try args.append(a, tok);
        }
    }
    return .{ .callee = callee, .args = try args.toOwnedSlice(a) };
}

fn parseCast(rhs: S, prefix: S) ?struct { from_ty: S, val: S, to_ty: S } {
    const clean = stripTrailingMetadata(rhs);
    if (!std.mem.startsWith(u8, clean, prefix)) return null;
    const body = std.mem.trim(u8, clean[prefix.len..], " \t");
    const to_idx = std.mem.indexOf(u8, body, " to ") orelse return null;
    const left = std.mem.trim(u8, body[0..to_idx], " \t");
    const to_ty = std.mem.trim(u8, body[to_idx + " to ".len ..], " \t");
    const sp = std.mem.lastIndexOfScalar(u8, left, ' ') orelse return null;
    return .{
        .from_ty = std.mem.trim(u8, left[0..sp], " \t"),
        .val = std.mem.trim(u8, left[sp + 1 ..], " \t"),
        .to_ty = to_ty,
    };
}

fn findCastRule(cfg: LowerConfig, from_ty: S, to_ty: S, is_trunc: bool) ?CastRule {
    for (cfg.casts) |c| {
        if (eq(c.from_ty, from_ty) and eq(c.to_ty, to_ty)) return c;
    }
    if (is_trunc and eq(from_ty, "float") and eq(to_ty, "bfloat")) {
        return .{
            .from_ty = from_ty,
            .to_ty = to_ty,
            .op = if (cfg.format == .algebra) "op.T" else "ExprTree.f32ToBf16",
            .transparent = false,
        };
    }
    if (!is_trunc and eq(from_ty, "bfloat") and eq(to_ty, "float")) {
        return .{
            .from_ty = from_ty,
            .to_ty = to_ty,
            .op = if (cfg.format == .algebra) "" else "ExprTree.bf16ToF32",
            .transparent = cfg.format == .algebra,
        };
    }
    return null;
}

fn findCallRule(cfg: LowerConfig, callee: S) ?CallRule {
    for (cfg.calls) |c| {
        if (eq(c.callee, callee)) return c;
    }
    return null;
}

fn isOpaqueLeafCall(cfg: LowerConfig, callee: S) bool {
    for (cfg.opaque_leaf_calls) |c| {
        if (eq(c, callee)) return true;
    }
    return false;
}

fn defaultBinOp(format: EmitFormat, opcode: S) ?S {
    return switch (format) {
        .algebra => if (eq(opcode, "fadd"))
            "op.add"
        else if (eq(opcode, "fsub"))
            "op.sub"
        else if (eq(opcode, "fmul"))
            "op.mul"
        else if (eq(opcode, "fdiv"))
            "op.div"
        else
            null,
        .expr_tree => if (eq(opcode, "fadd"))
            "ExprTree.f32Add"
        else if (eq(opcode, "fsub"))
            "ExprTree.f32Sub"
        else if (eq(opcode, "fmul"))
            "ExprTree.f32Mul"
        else if (eq(opcode, "fdiv"))
            "ExprTree.f32Div"
        else
            null,
    };
}

const ExprNode = union(enum) {
    leaf: S,
    app: struct { op: S, args: []const *ExprNode },
};

fn matchesAnyPattern(text: S, patterns: []const S) bool {
    for (patterns) |p| {
        if (p.len > 0 and std.mem.indexOf(u8, text, p) != null) return true;
    }
    return false;
}

const BuildCtx = struct {
    view: *const SsaView,
    cfg: LowerConfig,
    leaf_first: bool,
    stop_patterns: []const S,
    root_val: S,
    root_block: u32,
};

fn buildTree(
    a: Allocator,
    ctx: *const BuildCtx,
    raw_val: S,
    depth: usize,
    is_root: bool,
) ExtractError!*ExprNode {
    const val = ctx.view.resolve(raw_val);
    if (depth == 0) {
        const n = try a.create(ExprNode);
        n.* = .{ .leaf = val };
        return n;
    }
    const inst = ctx.view.defs.get(val) orelse {
        const n = try a.create(ExprNode);
        n.* = .{ .leaf = val };
        return n;
    };

    // Never collapse a phi node to one incoming value:
    // loop-carried header phis become loop-carried parameters; branch-merge phis fail closed.
    if (eq(inst.opcode, "phi")) {
        if (!is_root and try ctx.view.isLoopCarriedPhi(a, inst)) {
            const n = try a.create(ExprNode);
            n.* = .{ .leaf = val };
            return n;
        }
        return ExtractError.UnresolvedPhiMerge;
    }

    // Never silently forward or collapse cross-block alloca loads:
    // allow only verified loop-carried accumulator loads when lowering the loop body step.
    if (ctx.view.cross_block_loads.get(val)) |slot| {
        if (!is_root and ctx.view.isLoopCarriedSlotLoad(inst, slot, ctx.root_val, ctx.root_block)) {
            const n = try a.create(ExprNode);
            n.* = .{ .leaf = val };
            return n;
        }
        return ExtractError.CrossBlockSlotLoad;
    }

    if (!is_root and matchesAnyPattern(inst.rhs, ctx.stop_patterns)) {
        const n = try a.create(ExprNode);
        n.* = .{ .leaf = val };
        return n;
    }

    if (defaultBinOp(ctx.cfg.format, inst.opcode)) |op_name| {
        if (findFirstFpType(inst.rhs)) |ty_idx| {
            const after_ty = inst.rhs[ty_idx + 1 ..];
            const sp = std.mem.indexOfScalar(u8, after_ty, ' ') orelse return ExtractError.TermNotFound;
            const args = splitTwoArgs(after_ty[sp + 1 ..]);

            if (eq(inst.opcode, "fdiv") and ctx.cfg.div_one_sqrt_op != null and
                (eq(args.a, "1.000000e+00") or eq(args.a, "1.0")))
            {
                const rhs_val = ctx.view.resolve(args.b);
                if (ctx.view.defs.get(rhs_val)) |bdef| {
                    if (try parseCall(a, bdef.rhs)) |call_info| {
                        if (std.mem.startsWith(u8, call_info.callee, "@llvm.sqrt.") and call_info.args.len == 1) {
                            const inner = try buildTree(a, ctx, call_info.args[0], depth - 1, false);
                            const slice = try a.alloc(*ExprNode, 1);
                            slice[0] = inner;
                            const n = try a.create(ExprNode);
                            n.* = .{ .app = .{ .op = ctx.cfg.div_one_sqrt_op.?, .args = slice } };
                            return n;
                        }
                    }
                }
            }

            var lhs_node = try buildTree(a, ctx, args.a, depth - 1, false);
            var rhs_node = try buildTree(a, ctx, args.b, depth - 1, false);
            if (ctx.leaf_first and (eq(inst.opcode, "fmul") or eq(inst.opcode, "fadd"))) {
                if (lhs_node.* == .app and rhs_node.* == .leaf) {
                    const tmp = lhs_node;
                    lhs_node = rhs_node;
                    rhs_node = tmp;
                }
            }
            const slice = try a.alloc(*ExprNode, 2);
            slice[0] = lhs_node;
            slice[1] = rhs_node;
            const n = try a.create(ExprNode);
            n.* = .{ .app = .{ .op = op_name, .args = slice } };
            return n;
        }
    }

    if (eq(inst.opcode, "select")) {
        if (parseSelect(inst.rhs)) |sel| {
            const c_node = try buildTree(a, ctx, sel.cond, depth - 1, false);
            const a_node = try buildTree(a, ctx, sel.a, depth - 1, false);
            const b_node = try buildTree(a, ctx, sel.b, depth - 1, false);
            const slice = try a.alloc(*ExprNode, 3);
            slice[0] = c_node;
            slice[1] = a_node;
            slice[2] = b_node;
            const n = try a.create(ExprNode);
            n.* = .{ .app = .{
                .op = if (ctx.cfg.format == .algebra) "op.select" else "ExprTree.select",
                .args = slice,
            } };
            return n;
        }
    }

    if (eq(inst.opcode, "fneg")) {
        if (findFirstFpType(inst.rhs)) |ty_idx| {
            const after_ty = inst.rhs[ty_idx + 1 ..];
            const sp = std.mem.indexOfScalar(u8, after_ty, ' ') orelse return ExtractError.TermNotFound;
            const operand = stripTrailingMetadata(after_ty[sp + 1 ..]);
            const inner = try buildTree(a, ctx, operand, depth - 1, false);
            const slice = try a.alloc(*ExprNode, 1);
            slice[0] = inner;
            const n = try a.create(ExprNode);
            n.* = .{ .app = .{
                .op = if (ctx.cfg.format == .algebra) "op.neg" else "ExprTree.f32Neg",
                .args = slice,
            } };
            return n;
        }
    }

    if (eq(inst.opcode, "fptrunc")) {
        if (parseCast(inst.rhs, "fptrunc ")) |c| {
            if (findCastRule(ctx.cfg, c.from_ty, c.to_ty, true)) |rule| {
                const inner = try buildTree(a, ctx, c.val, depth - 1, false);
                if (rule.transparent) return inner;
                const slice = try a.alloc(*ExprNode, 1);
                slice[0] = inner;
                const n = try a.create(ExprNode);
                n.* = .{ .app = .{ .op = rule.op, .args = slice } };
                return n;
            }
        }
    }

    if (eq(inst.opcode, "fpext")) {
        if (parseCast(inst.rhs, "fpext ")) |c| {
            if (findCastRule(ctx.cfg, c.from_ty, c.to_ty, false)) |rule| {
                const inner = try buildTree(a, ctx, c.val, depth - 1, false);
                if (rule.transparent) return inner;
                const slice = try a.alloc(*ExprNode, 1);
                slice[0] = inner;
                const n = try a.create(ExprNode);
                n.* = .{ .app = .{ .op = rule.op, .args = slice } };
                return n;
            }
        }
    }

    if (eq(inst.opcode, "call")) {
        if (try parseCall(a, inst.rhs)) |call_info| {
            if (findCallRule(ctx.cfg, call_info.callee)) |crule| {
                if (call_info.args.len != crule.arity) return ExtractError.UnsupportedCall;
                const slice = try a.alloc(*ExprNode, call_info.args.len);
                for (call_info.args, 0..) |arg, i| {
                    slice[i] = try buildTree(a, ctx, arg, depth - 1, false);
                }
                const n = try a.create(ExprNode);
                n.* = .{ .app = .{ .op = crule.op, .args = slice } };
                return n;
            }
            if (isOpaqueLeafCall(ctx.cfg, call_info.callee)) {
                const n = try a.create(ExprNode);
                n.* = .{ .leaf = val };
                return n;
            }
            if (ctx.cfg.strict_calls) return ExtractError.UnsupportedCall;
        }
    }

    const n = try a.create(ExprNode);
    n.* = .{ .leaf = val };
    return n;
}

fn collectLeaves(a: Allocator, node: *const ExprNode, seen: *std.StringHashMapUnmanaged(usize), order: *std.ArrayList(S)) Allocator.Error!void {
    switch (node.*) {
        .leaf => |sym| {
            if (std.mem.startsWith(u8, sym, "%")) {
                if (!seen.contains(sym)) {
                    try seen.put(a, sym, order.items.len);
                    try order.append(a, sym);
                }
            }
        },
        .app => |app| {
            for (app.args) |arg| try collectLeaves(a, arg, seen, order);
        },
    }
}

fn renderNode(w: *std.Io.Writer, node: *const ExprNode, leaf_map: *const std.StringHashMapUnmanaged(S)) !void {
    switch (node.*) {
        .leaf => |sym| try w.writeAll(leaf_map.get(sym) orelse sym),
        .app => |app| {
            try w.writeByte('(');
            try w.writeAll(app.op);
            for (app.args) |arg| {
                try w.writeByte(' ');
                try renderNode(w, arg, leaf_map);
            }
            try w.writeByte(')');
        },
    }
}

fn operandMatches(view: *const SsaView, val: S, needle: S) bool {
    const resolved = view.resolve(val);
    if (std.mem.indexOf(u8, resolved, needle) != null) return true;
    const def = view.defs.get(resolved) orelse return false;
    return std.mem.indexOf(u8, def.rhs, needle) != null;
}

const Selected = struct {
    inst: Instruction,
    root_val: S,
};

fn selectInstruction(view: *const SsaView, func: *const Function, rule: Rule) ?Selected {
    var match_count: i32 = 0;
    var selected: ?Selected = null;

    for (func.insts) |inst| {
        var ok = false;
        var root_val: S = inst.lhs;

        if (eq(rule.select_kind, "call")) {
            const clean = stripCallPrefix(inst.rhs);
            ok = eq(inst.opcode, "call") and std.mem.indexOf(u8, clean, rule.select_match) != null;
        } else if (eq(rule.select_kind, "opcode")) {
            ok = eq(inst.opcode, rule.select_match);
            if (ok and rule.select_require_operand_op.len > 0) {
                ok = false;
                if (findFirstFpType(inst.rhs)) |ty_idx| {
                    const after_ty = inst.rhs[ty_idx + 1 ..];
                    if (std.mem.indexOfScalar(u8, after_ty, ' ')) |sp| {
                        const args = splitTwoArgs(after_ty[sp + 1 ..]);
                        ok = operandMatches(view, args.a, rule.select_require_operand_op) or
                            operandMatches(view, args.b, rule.select_require_operand_op);
                    }
                }
            }
        } else if (eq(rule.select_kind, "ret")) {
            if (eq(inst.opcode, "ret")) {
                const clean = stripTrailingMetadata(inst.rhs);
                const tok = lastSpaceToken(clean);
                if (!eq(tok, "void")) {
                    ok = true;
                    root_val = tok;
                }
            }
        } else if (eq(rule.select_kind, "store")) {
            if (parseStore(inst.rhs)) |st| {
                ok = true;
                root_val = st.val;
            }
        } else if (eq(rule.select_kind, "ssa")) {
            ok = eq(inst.lhs, rule.select_match);
        }

        if (ok) {
            selected = .{ .inst = inst, .root_val = root_val };
            if (rule.select_occurrence >= 0 and match_count == rule.select_occurrence) {
                return selected;
            }
            match_count += 1;
        }
    }
    return if (rule.select_occurrence < 0) selected else null;
}

pub fn lowerRule(
    a: Allocator,
    func: *const Function,
    cfg: LowerConfig,
    rule: Rule,
) ExtractError!LoweredTerm {
    const view = try SsaView.build(a, func);
    const chosen = selectInstruction(&view, func, rule) orelse return ExtractError.TermNotFound;
    const ctx: BuildCtx = .{
        .view = &view,
        .cfg = cfg,
        .leaf_first = rule.leaf_first,
        .stop_patterns = rule.stop_patterns,
        .root_val = chosen.root_val,
        .root_block = chosen.inst.block,
    };
    const tree = try buildTree(a, &ctx, chosen.root_val, rule.max_depth, true);

    var seen: std.StringHashMapUnmanaged(usize) = .empty;
    var order: std.ArrayList(S) = .empty;
    try collectLeaves(a, tree, &seen, &order);
    if (order.items.len != rule.params.len) return ExtractError.LeafCountMismatch;

    var leaf_map: std.StringHashMapUnmanaged(S) = .empty;
    for (order.items, rule.params) |ssa, pname| {
        try leaf_map.put(a, ssa, pname);
    }

    var expr_buf = std.Io.Writer.Allocating.init(a);
    renderNode(&expr_buf.writer, tree, &leaf_map) catch return ExtractError.OutOfMemory;
    const lean_expr = expr_buf.written();

    var def_buf = std.Io.Writer.Allocating.init(a);
    const w = &def_buf.writer;
    (switch (cfg.format) {
        .algebra => blk: {
            w.print("def {s} {{α : Type}} (op : {s}) (", .{ rule.name, cfg.alg_type }) catch break :blk error.OutOfMemory;
            for (rule.params, 0..) |p, idx| {
                if (idx > 0) w.writeByte(' ') catch break :blk error.OutOfMemory;
                w.writeAll(p) catch break :blk error.OutOfMemory;
            }
            w.print(" : α) := {s}\n", .{lean_expr}) catch break :blk error.OutOfMemory;
            break :blk @as(ExtractError!void, {});
        },
        .expr_tree => blk: {
            w.print("def {s} (", .{rule.name}) catch break :blk error.OutOfMemory;
            for (rule.params, 0..) |p, idx| {
                if (idx > 0) w.writeByte(' ') catch break :blk error.OutOfMemory;
                w.writeAll(p) catch break :blk error.OutOfMemory;
            }
            w.print(" : ExprTree) := {s}\n", .{lean_expr}) catch break :blk error.OutOfMemory;
            break :blk @as(ExtractError!void, {});
        },
    }) catch return ExtractError.OutOfMemory;

    return .{
        .name = rule.name,
        .lean_expr = lean_expr,
        .lean_def = def_buf.written(),
        .loc = chosen.inst.loc,
        .start = chosen.inst.start,
        .stop = chosen.inst.stop,
    };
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
