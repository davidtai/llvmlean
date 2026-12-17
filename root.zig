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
    loc: SourceLoc,
    start: usize,
    stop: usize,
};

pub const Function = struct {
    name: S,
    header: S,
    attr_group: S,
    insts: []const Instruction,
    loc: SourceLoc,
    start: usize,
    stop: usize,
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
        var in_fn = false;
        var cur_name: S = "";
        var cur_header: S = "";
        var cur_attr: S = "";
        var cur_loc: SourceLoc = .{};
        var cur_start: usize = 0;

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
                    .loc = cur_loc,
                    .start = cur_start,
                    .stop = line_stop,
                });
                in_fn = false;
                continue;
            }

            if (line[line.len - 1] == ':') continue;
            var lhs: S = "";
            var rhs: S = line;
            if (line[0] == '%') {
                if (std.mem.indexOf(u8, line, " = ")) |eq_idx| {
                    lhs = std.mem.trim(u8, line[0..eq_idx], " \t");
                    rhs = std.mem.trim(u8, line[eq_idx + 3 ..], " \t");
                }
            }
            const loc = if (extractDbgRef(line)) |r| mod.dbg.resolveLoc(r) else SourceLoc{};
            try cur_insts.append(a, .{
                .lhs = lhs,
                .rhs = rhs,
                .raw = line,
                .opcode = firstToken(stripCallPrefix(rhs)),
                .loc = loc,
                .start = line_start,
                .stop = line_stop,
            });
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

    // 1. Check inline attributes on `define` and attached `#N` attribute group.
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

    // 2. Check every FP instruction and FP call/invoke for instruction-level fast-math flags.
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

/// Parse `store <ty> <val>, ptr <slot>` -> `{ val, slot }`.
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

/// Parse `load <ty>, ptr <slot>` -> `<slot>`.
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

const SsaView = struct {
    defs: std.StringHashMapUnmanaged(Instruction) = .empty,
    aliases: std.StringHashMapUnmanaged(S) = .empty,

    fn build(a: Allocator, func: *const Function) Allocator.Error!SsaView {
        var view: SsaView = .{};
        var allocas: std.StringHashMapUnmanaged(void) = .empty;
        var slot_vals: std.StringHashMapUnmanaged(S) = .empty;

        for (func.insts) |inst| {
            if (inst.lhs.len > 0) {
                try view.defs.put(a, inst.lhs, inst);
            }
            // Pre-InstCombine -O0 forwarding: track stack `alloca` slots and forward `store` -> `load`.
            if (eq(inst.opcode, "alloca") and inst.lhs.len > 0) {
                try allocas.put(a, inst.lhs, {});
            } else if (eq(inst.opcode, "store")) {
                if (parseStore(inst.rhs)) |st| {
                    if (allocas.contains(st.slot)) {
                        try slot_vals.put(a, st.slot, st.val);
                    }
                }
            } else if (eq(inst.opcode, "load") and inst.lhs.len > 0) {
                if (parseLoadSlot(inst.rhs)) |slot| {
                    if (slot_vals.get(slot)) |stored| {
                        try view.aliases.put(a, inst.lhs, stored);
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

fn buildTree(
    a: Allocator,
    view: *const SsaView,
    cfg: LowerConfig,
    raw_val: S,
    depth: usize,
    leaf_first: bool,
    stop_patterns: []const S,
    is_root: bool,
) ExtractError!*ExprNode {
    const val = view.resolve(raw_val);
    if (depth == 0) {
        const n = try a.create(ExprNode);
        n.* = .{ .leaf = val };
        return n;
    }
    const inst = view.defs.get(val) orelse {
        const n = try a.create(ExprNode);
        n.* = .{ .leaf = val };
        return n;
    };
    if (!is_root and matchesAnyPattern(inst.rhs, stop_patterns)) {
        const n = try a.create(ExprNode);
        n.* = .{ .leaf = val };
        return n;
    }

    if (defaultBinOp(cfg.format, inst.opcode)) |op_name| {
        if (findFirstFpType(inst.rhs)) |ty_idx| {
            const after_ty = inst.rhs[ty_idx + 1 ..];
            const sp = std.mem.indexOfScalar(u8, after_ty, ' ') orelse return ExtractError.TermNotFound;
            const args = splitTwoArgs(after_ty[sp + 1 ..]);

            // Optional `1.0 / sqrt(x)` -> `div_one_sqrt_op`.
            if (eq(inst.opcode, "fdiv") and cfg.div_one_sqrt_op != null and
                (eq(args.a, "1.000000e+00") or eq(args.a, "1.0")))
            {
                const rhs_val = view.resolve(args.b);
                if (view.defs.get(rhs_val)) |bdef| {
                    if (try parseCall(a, bdef.rhs)) |call_info| {
                        if (std.mem.startsWith(u8, call_info.callee, "@llvm.sqrt.") and call_info.args.len == 1) {
                            const inner = try buildTree(a, view, cfg, call_info.args[0], depth - 1, leaf_first, stop_patterns, false);
                            const slice = try a.alloc(*ExprNode, 1);
                            slice[0] = inner;
                            const n = try a.create(ExprNode);
                            n.* = .{ .app = .{ .op = cfg.div_one_sqrt_op.?, .args = slice } };
                            return n;
                        }
                    }
                }
            }

            var lhs_node = try buildTree(a, view, cfg, args.a, depth - 1, leaf_first, stop_patterns, false);
            var rhs_node = try buildTree(a, view, cfg, args.b, depth - 1, leaf_first, stop_patterns, false);
            // Only when explicitly requested for -O1/AIR InstCombine output:
            // reverse `complex * leaf` back to `leaf * complex` on commutative ops without reassociating.
            if (leaf_first and (eq(inst.opcode, "fmul") or eq(inst.opcode, "fadd"))) {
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

    if (eq(inst.opcode, "fneg")) {
        if (findFirstFpType(inst.rhs)) |ty_idx| {
            const after_ty = inst.rhs[ty_idx + 1 ..];
            const sp = std.mem.indexOfScalar(u8, after_ty, ' ') orelse return ExtractError.TermNotFound;
            const operand = stripTrailingMetadata(after_ty[sp + 1 ..]);
            const inner = try buildTree(a, view, cfg, operand, depth - 1, leaf_first, stop_patterns, false);
            const slice = try a.alloc(*ExprNode, 1);
            slice[0] = inner;
            const n = try a.create(ExprNode);
            n.* = .{ .app = .{
                .op = if (cfg.format == .algebra) "op.neg" else "ExprTree.f32Neg",
                .args = slice,
            } };
            return n;
        }
    }

    if (eq(inst.opcode, "fptrunc")) {
        if (parseCast(inst.rhs, "fptrunc ")) |c| {
            if (findCastRule(cfg, c.from_ty, c.to_ty, true)) |rule| {
                const inner = try buildTree(a, view, cfg, c.val, depth - 1, leaf_first, stop_patterns, false);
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
            if (findCastRule(cfg, c.from_ty, c.to_ty, false)) |rule| {
                const inner = try buildTree(a, view, cfg, c.val, depth - 1, leaf_first, stop_patterns, false);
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
            if (findCallRule(cfg, call_info.callee)) |crule| {
                if (call_info.args.len != crule.arity) return ExtractError.UnsupportedCall;
                const slice = try a.alloc(*ExprNode, call_info.args.len);
                for (call_info.args, 0..) |arg, i| {
                    slice[i] = try buildTree(a, view, cfg, arg, depth - 1, leaf_first, stop_patterns, false);
                }
                const n = try a.create(ExprNode);
                n.* = .{ .app = .{ .op = crule.op, .args = slice } };
                return n;
            }
            if (isOpaqueLeafCall(cfg, call_info.callee)) {
                const n = try a.create(ExprNode);
                n.* = .{ .leaf = val };
                return n;
            }
            if (cfg.strict_calls) return ExtractError.UnsupportedCall;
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
    const tree = try buildTree(a, &view, cfg, chosen.root_val, rule.max_depth, rule.leaf_first, rule.stop_patterns, true);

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
