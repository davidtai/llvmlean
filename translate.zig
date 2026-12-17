// SPDX-License-Identifier: Apache-2.0
//! Whole-function translator: one function of a parsed module to one Lean `Llvmlean.Func` value.
//!
//! Each accepted construct prints as one Lean constructor that carries the same operands,
//! types and flags. The translator has no fallback: an instruction, flag, attribute, metadata
//! kind, callee or constant outside the accepted subset is an error, so nothing is dropped,
//! rewritten or approximated. It reads only tokens and the module's symbol tables, never IR
//! text (`module.zig` owns the text). The semantics live in Lean (`lean/Llvmlean/Sem.lean`).

const std = @import("std");
const lex = @import("lex.zig");
const module = @import("module.zig");
const Allocator = std.mem.Allocator;
const S = []const u8;
const Tok = module.Tok;
const Cur = module.Cur;

pub const Error = error{
    FunctionNotFound,
    Unsupported,
    FastMathFlag,
    UnknownValue,
    UnknownLabel,
    UnknownCallee,
    BadLiteral,
    Malformed,
    OutOfMemory,
};

/// Where and why a translation failed.
pub const Failure = struct {
    line: u32 = 0,
    col: u32 = 0,
    reason: S = "",
    /// Source location from the instruction's `!dbg`, if any.
    loc: module.SourceLoc = .{},
};

const FAST_MATH_FLAGS = [_]S{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" };

/// Function attributes with no effect on the modelled semantics. Any other attribute fails.
const FN_ATTR_WORDS = [_]S{ "mustprogress", "nounwind", "uwtable", "willreturn", "norecurse", "nosync", "nofree", "convergent" };
const FN_ATTR_KEYS = [_]S{ "frame-pointer", "stack-protector-buffer-size", "target-cpu", "target-features", "min-legal-vector-width" };

/// A primitive callee's declaration may also carry these: facts about the declared function
/// that LLVM uses for optimization. The primitive's meaning comes from its name and type only.
const DECL_ATTR_WORDS = [_]S{ "nocallback", "nocreateundeforpoison", "speculatable" };

/// Where an attribute group is used: on the translated function or a call site, or on the
/// declaration of a primitive callee.
const AttrUse = enum { function, declaration };

/// Metadata kinds that do not change the value of any instruction in the accepted subset:
/// `dbg` (locations), `tbaa` (every memory cell already has one exact LLVM type, and a load of
/// another type fails), `llvm.loop` (loop hints; a non-terminating run fails on fuel).
const MD_KINDS = [_]S{ "!dbg", "!tbaa", "!llvm.loop" };

const LINKAGE = [_]S{ "internal", "private", "linkonce_odr", "weak_odr", "dso_local", "hidden", "protected", "external" };

/// The only callees, by their unescaped names, with their Lean primitive and signature. A call
/// becomes the primitive only if the module declares the name (no definition) with this type.
const Callee = struct { name: S, prim: S, ret: S, args: []const S };
const CALLEES = [_]Callee{
    .{ .name = "\x01air.simd_sum.f32", .prim = "(.simdSum .f32)", .ret = ".f32", .args = &.{".f32"} },
    .{ .name = "\x01air.simd_broadcast.f32", .prim = "(.simdBroadcast .f32)", .ret = ".f32", .args = &.{ ".f32", "(.int 16)" } },
    .{ .name = "\x01air.rsqrt.f32", .prim = "(.rsqrt .f32)", .ret = ".f32", .args = &.{".f32"} },
    .{ .name = "\x01air.wg.barrier", .prim = ".wgBarrier", .ret = "void", .args = &.{"(.int 32)"} },
    .{ .name = "llvm.fmuladd.f32", .prim = "(.fmuladd .f32)", .ret = ".f32", .args = &.{ ".f32", ".f32", ".f32" } },
};

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn inList(w: S, list: []const S) bool {
    for (list) |x| if (eq(w, x)) return true;
    return false;
}

fn isWord(t: ?Tok, w: S) bool {
    const x = t orelse return false;
    return x.is(.word, w);
}

const Kind = enum { int, bf16, f32, ptr, vec, arr, void_ };

const Ty = struct {
    kind: Kind,
    /// Integer width or pointer address space.
    width: u32 = 0,
    lean: S,
    /// For a vector, the element type's Lean text.
    elem: S = "",
};

const GlobalRef = struct { index: u32, lean: S };

/// A register used as an operand of type `ty`.
const Use = struct { reg: u32, ty: S, at: Tok };

pub const Translator = struct {
    a: Allocator,
    mod: *const module.Module,
    func: *const module.Function,
    fail: *Failure,
    /// Referenced globals, in first-use order: module global index and Lean text.
    globals: std.ArrayList(GlobalRef) = .empty,
    /// The type of each register at its definition (a parameter or an instruction result).
    def_tys: std.AutoHashMapUnmanaged(u32, S) = .empty,
    /// Every register operand with the type its use states; checked against `def_tys` after the
    /// whole function, so forward references (phi) are checked too.
    uses: std.ArrayList(Use) = .empty,

    fn reject(self: *Translator, err: Error, at: ?Tok, reason: S) Error {
        if (self.fail.reason.len == 0) {
            self.fail.reason = reason;
            if (at) |t| {
                self.fail.line = t.line;
                self.fail.col = t.col;
            }
        }
        return err;
    }

    fn print(self: *Translator, comptime fmt: S, args: anytype) Error!S {
        return std.fmt.allocPrint(self.a, fmt, args);
    }

    fn next(self: *Translator, c: *Cur) Error!Tok {
        return c.next() catch self.reject(error.Malformed, if (c.toks.len > 0) c.toks[c.toks.len - 1] else null, "unexpected end of instruction");
    }

    fn expectPunct(self: *Translator, c: *Cur, ch: u8) Error!void {
        if (!c.eatPunct(ch)) return self.reject(error.Malformed, c.peek(), "unexpected token");
    }

    fn expectWord(self: *Translator, c: *Cur, w: S) Error!void {
        if (!c.eatWord(w)) return self.reject(error.Malformed, c.peek(), "unexpected token");
    }

    fn uint(self: *Translator, c: *Cur) Error!u64 {
        const t = c.peek();
        return c.uint() catch self.reject(error.Malformed, t, "expected an integer");
    }

    fn parseTy(self: *Translator, c: *Cur) Error!Ty {
        if (c.eatPunct('<')) {
            const n = try self.uint(c);
            try self.expectWord(c, "x");
            const e = try self.parseTy(c);
            try self.expectPunct(c, '>');
            if (e.kind != .int and e.kind != .bf16 and e.kind != .f32) return self.reject(error.Unsupported, c.peek(), "vector of non-scalar type");
            return .{ .kind = .vec, .width = @intCast(n), .lean = try self.print("(.vec {d} {s})", .{ n, e.lean }), .elem = e.lean };
        }
        if (c.eatPunct('[')) {
            const n = try self.uint(c);
            try self.expectWord(c, "x");
            const e = try self.parseTy(c);
            try self.expectPunct(c, ']');
            if (e.kind == .void_) return self.reject(error.Malformed, c.peek(), "array of void");
            return .{ .kind = .arr, .lean = try self.print("(.arr {d} {s})", .{ n, e.lean }) };
        }
        const t = try self.next(c);
        if (t.kind != .word) return self.reject(error.Malformed, t, "expected a type");
        if (eq(t.text, "bfloat")) return .{ .kind = .bf16, .lean = ".bf16" };
        if (eq(t.text, "float")) return .{ .kind = .f32, .lean = ".f32" };
        if (eq(t.text, "void")) return .{ .kind = .void_, .lean = "void" };
        if (eq(t.text, "ptr")) {
            var space: u32 = 0;
            if (c.eatWord("addrspace")) {
                try self.expectPunct(c, '(');
                space = @intCast(try self.uint(c));
                try self.expectPunct(c, ')');
            }
            if (space > 3) return self.reject(error.Unsupported, t, "address space other than 0-3");
            return .{ .kind = .ptr, .width = space, .lean = try self.print("(.ptr {d})", .{space}) };
        }
        // `iN`: digits only after the `i`.
        if (t.text.len > 1 and t.text[0] == 'i') {
            for (t.text[1..]) |ch| if (!std.ascii.isDigit(ch)) return self.reject(error.Unsupported, t, "unknown type");
            const bits = std.fmt.parseInt(u32, t.text[1..], 10) catch return self.reject(error.Unsupported, t, "unknown type");
            if (bits == 0 or bits > 64) return self.reject(error.Unsupported, t, "integer wider than 64 bits");
            return .{ .kind = .int, .width = bits, .lean = try self.print("(.int {d})", .{bits}) };
        }
        return self.reject(error.Unsupported, t, "unknown type");
    }

    /// What a local name in the body denotes. The front end owns name resolution: `module.parse`
    /// fails on any local name that its function does not define, so the lookup cannot miss.
    fn local(self: *Translator, t: Tok) Error!module.Local {
        return (self.func.local(self.a, t) catch |e| if (e == error.OutOfMemory) return error.OutOfMemory else unreachable) orelse unreachable;
    }

    /// The function or global a `@name` denotes; `module.parse` fails on an undefined one.
    fn symbol(self: *Translator, t: Tok) Error!module.Symbol {
        return (self.mod.symbol(self.a, t) catch |e| if (e == error.OutOfMemory) return error.OutOfMemory else unreachable) orelse unreachable;
    }

    /// The register a local value denotes; a label fails.
    fn register(self: *Translator, t: Tok) Error!u32 {
        return switch (try self.local(t)) {
            .param => |i| i,
            .value => |r| r,
            .block => self.reject(error.UnknownValue, t, "a label used as a value"),
        };
    }

    fn parseValue(self: *Translator, c: *Cur, ty: Ty) Error!S {
        const t = try self.next(c);
        switch (t.kind) {
            .local => {
                const r = try self.register(t);
                try self.uses.append(self.a, .{ .reg = r, .ty = ty.lean, .at = t });
                return self.print("(.reg {d})", .{r});
            },
            .global => return self.print("(.glob {d})", .{try self.globalIndex(t)}),
            .word => {
                if (eq(t.text, "zeroinitializer")) return self.print("(.zero {s})", .{ty.lean});
                if (eq(t.text, "poison")) return self.print("(.poison {s})", .{ty.lean});
                if (ty.kind == .int and ty.width == 1 and eq(t.text, "true")) return "(.int 1 1)";
                if (ty.kind == .int and ty.width == 1 and eq(t.text, "false")) return "(.int 1 0)";
                return self.reject(error.BadLiteral, t, "bad constant");
            },
            .int => {
                if (ty.kind != .int) return self.reject(error.BadLiteral, t, "integer constant for a non-integer type");
                const v = std.fmt.parseInt(i128, t.text, 10) catch return self.reject(error.BadLiteral, t, "bad integer constant");
                const modulus = @as(i128, 1) << @intCast(ty.width);
                if (v >= modulus or v < -@divExact(modulus, 2)) return self.reject(error.BadLiteral, t, "integer constant out of range");
                return self.print("(.int {d} {d})", .{ ty.width, if (v < 0) v + modulus else v });
            },
            .float => switch (ty.kind) {
                .f32 => return self.print("(.flt .f32 {d})", .{try self.f32Bits(t)}),
                .bf16 => return self.print("(.flt .bf16 {d})", .{try self.bf16Bits(t)}),
                else => return self.reject(error.BadLiteral, t, "float constant for a non-float type"),
            },
            else => return self.reject(error.BadLiteral, t, "bad operand"),
        }
    }

    fn f32Bits(self: *Translator, t: Tok) Error!u32 {
        const w = t.text;
        const d: f64 = if (std.mem.startsWith(u8, w, "0x")) blk: {
            if (w.len != 18) return self.reject(error.BadLiteral, t, "float hex constant must be 16 hex digits");
            const raw = std.fmt.parseInt(u64, w[2..], 16) catch return self.reject(error.BadLiteral, t, "bad float hex constant");
            break :blk @bitCast(raw);
        } else std.fmt.parseFloat(f64, w) catch return self.reject(error.BadLiteral, t, "bad float constant");
        if (std.math.isNan(d)) return self.reject(error.BadLiteral, t, "NaN constant");
        const f: f32 = @floatCast(d);
        if (@as(f64, f) != d) return self.reject(error.BadLiteral, t, "float constant not exact in binary32");
        return @bitCast(f);
    }

    fn bf16Bits(self: *Translator, t: Tok) Error!u16 {
        if (!std.mem.startsWith(u8, t.text, "0xR") or t.text.len != 7) return self.reject(error.BadLiteral, t, "bfloat constant must be 0xRhhhh");
        return std.fmt.parseInt(u16, t.text[3..], 16) catch return self.reject(error.BadLiteral, t, "bad bfloat constant");
    }

    fn globalIndex(self: *Translator, t: Tok) Error!usize {
        const gi = switch (try self.symbol(t)) {
            .global => |i| i,
            .function => return self.reject(error.Unsupported, t, "function used as a value"),
        };
        for (self.globals.items, 0..) |g, i| if (g.index == gi) return i;
        try self.globals.append(self.a, .{ .index = gi, .lean = try self.translateGlobal(&self.mod.globals[gi]) });
        return self.globals.items.len - 1;
    }

    /// A referenced global must be a threadgroup (`addrspace(3)`) variable without an
    /// initializing value: threadgroup memory starts uninitialized, so a read before a write fails
    /// in Lean. The module parsed the global's grammar; this checks the subset: internal-style
    /// linkage, `addrspace(3)`, `global`, a zero-like initializer, `align N` and nothing else.
    fn translateGlobal(self: *Translator, g: *const module.GlobalVar) Error!S {
        for (g.prefix) |t| if (!(inList(t.text, &LINKAGE) or eq(t.text, "unnamed_addr") or eq(t.text, "local_unnamed_addr"))) return self.reject(error.Unsupported, t, "global linkage");
        if (g.space != 3) return self.reject(error.Unsupported, g.name, "global outside threadgroup memory");
        if (g.constant) return self.reject(error.Unsupported, g.name, "constant global");
        var c: Cur = .{ .toks = g.ty };
        const ty = try self.parseTy(&c);
        if (!c.atEnd()) return self.reject(error.Unsupported, c.peek(), "global type");
        if (g.init.len != 1) return self.reject(error.Unsupported, g.name, "threadgroup global with an initializer");
        const init = g.init[0];
        const zero = switch (init.kind) {
            .word => inList(init.text, &.{ "zeroinitializer", "undef", "poison" }),
            .int => eq(init.text, "0"),
            .float => blk: {
                if (ty.kind == .f32) break :blk (self.f32Bits(init) catch break :blk false) == 0;
                if (ty.kind == .bf16) break :blk (self.bf16Bits(init) catch break :blk false) == 0;
                break :blk false;
            },
            else => false,
        };
        if (!zero) return self.reject(error.Unsupported, init, "threadgroup global with an initializer");
        if (g.extra.len != 0) return self.reject(error.Unsupported, g.extra[0], "global attribute");
        const al = g.alignment orelse return self.reject(error.Unsupported, g.name, "global without align");
        return self.print("{{ name := {f}, ty := {s}, space := 3, align := {d} }}", .{ leanStr(try self.displayName('@', g.name)), ty.lean, al });
    }

    /// `label %name` (branch operands) to a block id. The entry block has no predecessors
    /// (an LLVM verifier rule), so a branch to it fails.
    fn label(self: *Translator, c: *Cur) Error!u32 {
        try self.expectWord(c, "label");
        const at = c.peek();
        const b = try self.labelName(c);
        if (b == 0) return self.reject(error.Malformed, at, "branch to the entry block");
        return b;
    }

    /// `%name` that must denote a block, to its block id.
    fn labelName(self: *Translator, c: *Cur) Error!u32 {
        const t = try self.next(c);
        if (t.kind != .local) return self.reject(error.Malformed, t, "expected a label");
        return switch (try self.local(t)) {
            .block => |b| b,
            else => self.reject(error.UnknownLabel, t, "a value used as a label"),
        };
    }

    fn rejectFastMath(self: *Translator, c: *Cur) Error!void {
        if (c.peek()) |t| if (t.kind == .word and inList(t.text, &FAST_MATH_FLAGS)) return self.reject(error.FastMathFlag, t, t.text);
    }

    fn checkAttachments(self: *Translator, attach: []const module.Attach) Error!void {
        for (attach) |at| if (!inList(at.kind, &MD_KINDS)) return self.reject(error.Unsupported, at.node, "metadata kind");
    }

    /// Checks attribute group `#N` (all of its lines, merged) against the allowlists. `module.parse`
    /// fails on a reference to an undefined group, so the lookup cannot miss.
    fn checkAttrGroup(self: *Translator, t: Tok, use: AttrUse) Error!void {
        const attrs = self.mod.attr_groups.get(std.fmt.parseInt(u32, t.text[1..], 10) catch unreachable) orelse unreachable;
        for (attrs) |at| {
            const ok = if (at.is_string)
                inList(at.key, &FN_ATTR_KEYS) or (eq(at.key, "no-trapping-math") and at.value != null and eq(at.value.?, "true"))
            else if (at.args.len == 0)
                inList(at.key, &FN_ATTR_WORDS) or (use == .declaration and inList(at.key, &DECL_ATTR_WORDS))
            else
                use == .declaration and eq(at.key, "memory") and at.args.len == 1 and at.args[0].is(.word, "none");
            if (!ok) return self.reject(error.Unsupported, t, if (use == .declaration) "callee declaration attribute" else "function attribute");
        }
    }

    fn intFlags(self: *Translator, c: *Cur, allowed: []const S) Error!S {
        var out: std.ArrayList(u8) = .empty;
        while (c.peek()) |t| {
            if (t.kind != .word or !inList(t.text, &.{ "nuw", "nsw", "exact", "disjoint", "nneg", "samesign" })) break;
            if (!inList(t.text, allowed)) return self.reject(error.Unsupported, t, "integer flag");
            c.i += 1;
            if (out.items.len > 0) try out.appendSlice(self.a, ", ");
            try out.appendSlice(self.a, try self.print("{s} := true", .{t.text}));
        }
        if (out.items.len == 0) return "{}";
        return self.print("{{ {s} }}", .{out.items});
    }

    fn scalarInt(self: *Translator, c: *Cur, ty: Ty) Error!void {
        if (ty.kind != .int) return self.reject(error.Unsupported, c.peek(), "integer operation on non-integer type");
    }

    fn scalarFloat(self: *Translator, c: *Cur, ty: Ty) Error!void {
        if (ty.kind != .bf16 and ty.kind != .f32) return self.reject(error.Unsupported, c.peek(), "float operation on non-float type");
    }

    fn twoOperands(self: *Translator, c: *Cur, ty: Ty) Error![2]S {
        const x = try self.parseValue(c, ty);
        try self.expectPunct(c, ',');
        return .{ x, try self.parseValue(c, ty) };
    }

    /// Translates one non-terminator instruction to `(dest, Inst)` Lean text.
    fn translateInst(self: *Translator, inst: module.Inst) Error!S {
        try self.checkAttachments(inst.attach);
        var c: Cur = .{ .toks = inst.toks };
        const dest = if (inst.result) |r| try self.print("some {d}", .{try self.register(r)}) else "none";
        const op_tok = try self.next(&c);
        var op = op_tok.text;
        // `tail` is allowed only before `call`.
        if (eq(op, "tail")) {
            if (!c.isWord("call")) return self.reject(error.Malformed, op_tok, "tail before an instruction other than call");
            op = (try self.next(&c)).text;
        }
        // The result type; empty for an instruction without a value.
        var res_ty: S = "";
        const body: S = if (inList(op, &.{ "add", "sub", "mul", "shl", "lshr", "ashr", "and", "or", "xor", "udiv", "urem", "sdiv", "srem" })) blk: {
            const allowed: []const S = if (inList(op, &.{ "add", "sub", "mul", "shl" }))
                &.{ "nuw", "nsw" }
            else if (inList(op, &.{ "udiv", "sdiv", "lshr", "ashr" }))
                &.{"exact"}
            else if (eq(op, "or")) &.{"disjoint"} else &.{};
            const fl = try self.intFlags(&c, allowed);
            const ty = try self.parseTy(&c);
            try self.scalarInt(&c, ty);
            const xy = try self.twoOperands(&c, ty);
            res_ty = ty.lean;
            break :blk try self.print(".ibin .{s} {s} {d} {s} {s}", .{ op, fl, ty.width, xy[0], xy[1] });
        } else if (eq(op, "icmp")) blk: {
            const fl = try self.intFlags(&c, &.{"samesign"});
            const pred = try self.next(&c);
            if (pred.kind != .word or !inList(pred.text, &.{ "eq", "ne", "ugt", "uge", "ult", "ule", "sgt", "sge", "slt", "sle" })) return self.reject(error.Malformed, pred, "icmp predicate");
            const ty = try self.parseTy(&c);
            try self.scalarInt(&c, ty);
            const xy = try self.twoOperands(&c, ty);
            res_ty = "(.int 1)";
            break :blk try self.print(".icmp .{s} {s} {s} {s} {s}", .{ pred.text, fl, ty.lean, xy[0], xy[1] });
        } else if (inList(op, &.{ "fadd", "fsub", "fmul", "fdiv" })) blk: {
            try self.rejectFastMath(&c);
            const ty = try self.parseTy(&c);
            try self.scalarFloat(&c, ty);
            const xy = try self.twoOperands(&c, ty);
            res_ty = ty.lean;
            break :blk try self.print(".fbin .{s} {s} {s} {s}", .{ op, ty.lean, xy[0], xy[1] });
        } else if (eq(op, "fneg")) blk: {
            try self.rejectFastMath(&c);
            const ty = try self.parseTy(&c);
            try self.scalarFloat(&c, ty);
            res_ty = ty.lean;
            break :blk try self.print(".fneg {s} {s}", .{ ty.lean, try self.parseValue(&c, ty) });
        } else if (inList(op, &.{ "zext", "sext", "trunc", "fpext", "fptrunc", "uitofp", "sitofp", "ptrtoint" })) blk: {
            try self.rejectFastMath(&c);
            const allowed: []const S = if (eq(op, "zext") or eq(op, "uitofp")) &.{"nneg"} else if (eq(op, "trunc")) &.{ "nuw", "nsw" } else &.{};
            const fl = try self.intFlags(&c, allowed);
            const src = try self.parseTy(&c);
            const v = try self.parseValue(&c, src);
            try self.expectWord(&c, "to");
            const dst = try self.parseTy(&c);
            if (src.kind == .vec or dst.kind == .vec) return self.reject(error.Unsupported, op_tok, "vector cast");
            res_ty = dst.lean;
            break :blk try self.print(".cast .{s} {s} {s} {s} {s}", .{ op, fl, src.lean, dst.lean, v });
        } else if (eq(op, "select")) blk: {
            try self.rejectFastMath(&c);
            const cty = try self.parseTy(&c);
            if (cty.kind != .int or cty.width != 1) return self.reject(error.Unsupported, op_tok, "select on a non-i1 condition");
            const cond = try self.parseValue(&c, cty);
            try self.expectPunct(&c, ',');
            const ty = try self.parseTy(&c);
            const x = try self.parseValue(&c, ty);
            try self.expectPunct(&c, ',');
            const ty2 = try self.parseTy(&c);
            if (!eq(ty.lean, ty2.lean)) return self.reject(error.Malformed, op_tok, "select arms of different types");
            res_ty = ty.lean;
            break :blk try self.print(".select {s} {s} {s} {s}", .{ ty.lean, cond, x, try self.parseValue(&c, ty) });
        } else if (eq(op, "phi")) blk: {
            try self.rejectFastMath(&c);
            const ty = try self.parseTy(&c);
            var inc: std.ArrayList(u8) = .empty;
            while (true) {
                try self.expectPunct(&c, '[');
                const v = try self.parseValue(&c, ty);
                try self.expectPunct(&c, ',');
                const b = try self.labelName(&c);
                try self.expectPunct(&c, ']');
                if (inc.items.len > 0) try inc.appendSlice(self.a, ", ");
                try inc.appendSlice(self.a, try self.print("({s}, {d})", .{ v, b }));
                if (!c.eatPunct(',')) break;
            }
            res_ty = ty.lean;
            break :blk try self.print(".phi {s} [{s}]", .{ ty.lean, inc.items });
        } else if (eq(op, "load")) blk: {
            if (c.isWord("volatile") or c.isWord("atomic")) return self.reject(error.Unsupported, op_tok, "volatile or atomic load");
            const ty = try self.parseTy(&c);
            try self.expectPunct(&c, ',');
            const pty = try self.parseTy(&c);
            if (pty.kind != .ptr) return self.reject(error.Malformed, op_tok, "load through a non-pointer");
            const p = try self.parseValue(&c, pty);
            try self.expectPunct(&c, ',');
            try self.expectWord(&c, "align");
            res_ty = ty.lean;
            break :blk try self.print(".load {s} {s} {d}", .{ ty.lean, p, try self.uint(&c) });
        } else if (eq(op, "store")) blk: {
            if (c.isWord("volatile") or c.isWord("atomic")) return self.reject(error.Unsupported, op_tok, "volatile or atomic store");
            const ty = try self.parseTy(&c);
            if (ty.kind == .ptr) return self.reject(error.Unsupported, op_tok, "store of a pointer");
            const v = try self.parseValue(&c, ty);
            try self.expectPunct(&c, ',');
            const pty = try self.parseTy(&c);
            if (pty.kind != .ptr) return self.reject(error.Malformed, op_tok, "store through a non-pointer");
            const p = try self.parseValue(&c, pty);
            try self.expectPunct(&c, ',');
            try self.expectWord(&c, "align");
            break :blk try self.print(".store {s} {s} {s} {d}", .{ ty.lean, v, p, try self.uint(&c) });
        } else if (eq(op, "getelementptr")) blk: {
            var inbounds = false;
            var nuw = false;
            while (c.peek()) |t| {
                if (t.is(.word, "inbounds")) inbounds = true else if (t.is(.word, "nuw")) nuw = true else if (t.is(.word, "nusw") or t.is(.word, "inrange")) return self.reject(error.Unsupported, t, "getelementptr flag") else break;
                c.i += 1;
            }
            const src = try self.parseTy(&c);
            try self.expectPunct(&c, ',');
            const pty = try self.parseTy(&c);
            if (pty.kind != .ptr) return self.reject(error.Unsupported, op_tok, "vector getelementptr");
            const base = try self.parseValue(&c, pty);
            var idx: std.ArrayList(u8) = .empty;
            while (c.eatPunct(',')) {
                const ity = try self.parseTy(&c);
                try self.scalarInt(&c, ity);
                const v = try self.parseValue(&c, ity);
                if (idx.items.len > 0) try idx.appendSlice(self.a, ", ");
                try idx.appendSlice(self.a, try self.print("({s}, {s})", .{ ity.lean, v }));
            }
            res_ty = pty.lean;
            break :blk try self.print(".gep {s} {s} {s} {s} [{s}]", .{ leanBool(inbounds), leanBool(nuw), src.lean, base, idx.items });
        } else if (eq(op, "extractelement")) blk: {
            const vty = try self.parseTy(&c);
            if (vty.kind != .vec) return self.reject(error.Malformed, op_tok, "extractelement from a non-vector");
            const v = try self.parseValue(&c, vty);
            try self.expectPunct(&c, ',');
            const ity = try self.parseTy(&c);
            try self.scalarInt(&c, ity);
            res_ty = vty.elem;
            break :blk try self.print(".extract {s} {s} {s}", .{ vty.lean, v, try self.parseValue(&c, ity) });
        } else if (eq(op, "insertelement")) blk: {
            const vty = try self.parseTy(&c);
            if (vty.kind != .vec) return self.reject(error.Malformed, op_tok, "insertelement into a non-vector");
            const v = try self.parseValue(&c, vty);
            try self.expectPunct(&c, ',');
            const ety = try self.parseTy(&c);
            if (!eq(ety.lean, vty.elem)) return self.reject(error.Malformed, op_tok, "inserted element of another type");
            const x = try self.parseValue(&c, ety);
            try self.expectPunct(&c, ',');
            const ity = try self.parseTy(&c);
            try self.scalarInt(&c, ity);
            res_ty = vty.lean;
            break :blk try self.print(".insert {s} {s} {s} {s}", .{ vty.lean, v, x, try self.parseValue(&c, ity) });
        } else if (eq(op, "call")) blk: {
            break :blk try self.translateCall(&c, &res_ty);
        } else return self.reject(error.Unsupported, op_tok, "instruction");
        if (!c.atEnd()) return self.reject(error.Unsupported, c.peek(), "trailing operands");
        if (inst.result) |r| {
            if (res_ty.len == 0 or eq(res_ty, "void")) return self.reject(error.Malformed, r, "a result name on an instruction without a value");
            try self.def_tys.put(self.a, try self.register(r), res_ty);
        }
        return self.print("({s}, {s})", .{ dest, body });
    }

    /// The type text of a declaration's parameter (its type, without attributes or name).
    fn declParamTy(self: *Translator, p: module.Param) Error!S {
        var c: Cur = .{ .toks = p.ty };
        const ty = try self.parseTy(&c);
        while (c.peek()) |t| {
            if (t.kind != .word or !inList(t.text, &.{ "noundef", "zeroext", "signext", "nocapture", "readnone", "readonly" })) return self.reject(error.Unsupported, t, "declaration parameter attribute");
            c.i += 1;
        }
        return ty.lean;
    }

    /// A call is a primitive only for a direct `@name` that the module declares, not defines,
    /// with the primitive's exact type, the default calling convention and no varargs.
    fn translateCall(self: *Translator, c: *Cur, res_ty: *S) Error!S {
        try self.rejectFastMath(c);
        while (c.eatWord("noundef")) {}
        const ret = try self.parseTy(c);
        const name = try self.next(c);
        if (name.kind != .global) return self.reject(error.UnknownCallee, name, "indirect call");
        const decl = switch (try self.symbol(name)) {
            .function => |i| &self.mod.functions[i],
            .global => return self.reject(error.UnknownCallee, name, "call through a global variable"),
        };
        const callee = for (CALLEES) |k| {
            if (eq(k.name, decl.ident.bytes) and !decl.ident.numbered) break k;
        } else return self.reject(error.UnknownCallee, name, name.text);
        if (decl.defined) return self.reject(error.UnknownCallee, name, "callee is defined in the module, not a primitive");
        if (decl.varargs or decl.prefix.len != 0) return self.reject(error.UnknownCallee, name, "callee declaration is not a plain declaration");
        // The declaration must have the primitive's type.
        var rc: Cur = .{ .toks = decl.ret };
        while (rc.eatWord("noundef")) {}
        const dret = try self.parseTy(&rc);
        if (!rc.atEnd() or !eq(dret.lean, callee.ret) or decl.params.len != callee.args.len) return self.reject(error.Malformed, name, "callee declaration type");
        for (decl.params, callee.args) |p, want| if (!eq(try self.declParamTy(p), want)) return self.reject(error.Malformed, name, "callee declaration type");
        for (decl.post) |t| if (t.kind == .attr) try self.checkAttrGroup(t, .declaration) else if (!t.is(.word, "local_unnamed_addr") and !t.is(.word, "unnamed_addr")) return self.reject(error.Unsupported, t, "callee declaration attribute");
        if (!eq(ret.lean, callee.ret)) return self.reject(error.Malformed, name, "callee return type");
        try self.expectPunct(c, '(');
        var args: std.ArrayList(u8) = .empty;
        var n: usize = 0;
        if (!c.eatPunct(')')) {
            while (true) : (n += 1) {
                const ty = try self.parseTy(c);
                if (n >= callee.args.len or !eq(ty.lean, callee.args[n])) return self.reject(error.Malformed, name, "callee argument type");
                while (c.peek()) |t| {
                    if (!t.is(.word, "noundef") and !t.is(.word, "zeroext") and !t.is(.word, "signext")) break;
                    c.i += 1;
                }
                if (args.items.len > 0) try args.appendSlice(self.a, ", ");
                try args.appendSlice(self.a, try self.parseValue(c, ty));
                if (c.eatPunct(')')) {
                    n += 1;
                    break;
                }
                try self.expectPunct(c, ',');
            }
        }
        if (n != callee.args.len) return self.reject(error.Malformed, name, "callee argument count");
        if (c.peek()) |grp| {
            if (grp.kind != .attr) return self.reject(error.Unsupported, grp, "call attribute");
            c.i += 1;
            try self.checkAttrGroup(grp, .function);
        }
        res_ty.* = callee.ret;
        return self.print(".call {s} [{s}]", .{ callee.prim, args.items });
    }

    fn translateTerm(self: *Translator, inst: module.Inst) Error!S {
        try self.checkAttachments(inst.attach);
        if (inst.result) |r| return self.reject(error.Unsupported, r, "terminator with a result");
        var c: Cur = .{ .toks = inst.toks };
        const op = try self.next(&c);
        const out: S = if (op.is(.word, "br")) blk: {
            if (c.isWord("label")) break :blk try self.print(".br {d}", .{try self.label(&c)});
            const cty = try self.parseTy(&c);
            if (cty.kind != .int or cty.width != 1) return self.reject(error.Malformed, op, "branch on a non-i1 value");
            const cond = try self.parseValue(&c, cty);
            try self.expectPunct(&c, ',');
            const t = try self.label(&c);
            try self.expectPunct(&c, ',');
            break :blk try self.print(".condbr {s} {d} {d}", .{ cond, t, try self.label(&c) });
        } else if (op.is(.word, "ret")) blk: {
            try self.expectWord(&c, "void");
            break :blk ".retVoid";
        } else if (op.is(.word, "unreachable")) ".unreachable" else return self.reject(error.Unsupported, op, "terminator");
        if (!c.atEnd()) return self.reject(error.Unsupported, c.peek(), "trailing operands");
        return out;
    }

    fn translateParams(self: *Translator, out: *std.ArrayList(u8)) Error!void {
        const f = self.func;
        for (f.prefix) |t| if (!inList(t.text, &LINKAGE)) return self.reject(error.Unsupported, t, "linkage or visibility");
        var rc: Cur = .{ .toks = f.ret };
        const ret = try self.parseTy(&rc);
        if (ret.kind != .void_ or !rc.atEnd()) return self.reject(error.Unsupported, f.name, "kernel with a return value");
        if (f.varargs) return self.reject(error.Unsupported, f.name, "varargs kernel");
        for (f.params, 0..) |p, i| {
            var c: Cur = .{ .toks = p.ty };
            const ty = try self.parseTy(&c);
            if (ty.kind == .void_) return self.reject(error.Malformed, p.ty[0], "void parameter");
            try self.def_tys.put(self.a, @intCast(i), ty.lean);
            var attrs: std.ArrayList(u8) = .empty;
            while (c.peek()) |t| {
                c.i += 1;
                if (t.is(.word, "align")) {
                    try attrs.appendSlice(self.a, try self.print(", align := some {d}", .{try self.uint(&c)}));
                } else if (t.is(.word, "dereferenceable")) {
                    try self.expectPunct(&c, '(');
                    try attrs.appendSlice(self.a, try self.print(", deref := some {d}", .{try self.uint(&c)}));
                    try self.expectPunct(&c, ')');
                } else if (t.is(.word, "captures")) {
                    try self.expectPunct(&c, '(');
                    try self.expectWord(&c, "none");
                    try self.expectPunct(&c, ')');
                    try attrs.appendSlice(self.a, ", nocapture := true");
                } else if (t.is(.word, "readonly")) {
                    try attrs.appendSlice(self.a, ", readonly := true");
                } else if (!t.is(.word, "noundef")) return self.reject(error.Unsupported, t, "parameter attribute");
            }
            if (out.items.len > 0) try out.appendSlice(self.a, ",\n    ");
            try out.appendSlice(self.a, try self.print("{{ ty := {s}{s} }}", .{ ty.lean, attrs.items }));
        }
        for (f.post) |t| {
            if (t.kind == .attr) {
                try self.checkAttrGroup(t, .function);
            } else if (!t.is(.word, "local_unnamed_addr") and !t.is(.word, "unnamed_addr")) return self.reject(error.Unsupported, t, "function attribute");
        }
        try self.checkAttachments(f.attach);
    }

    fn isTerminator(inst: module.Inst) bool {
        return inst.toks.len > 0 and inList(inst.toks[0].text, &.{ "br", "ret", "unreachable", "switch", "indirectbr", "invoke", "resume", "callbr" });
    }

    /// The one spelling of a name in messages and `regNames`: `%5`, `%x`, or `%"..."` with
    /// LLVM escapes, so `%x` and `%"x"` print alike.
    fn displayName(self: *Translator, sigil: u8, t: Tok) Error!S {
        const n = lex.name(self.a, t) catch return self.reject(error.Malformed, t, "bad name");
        var plain = n.numbered;
        if (!plain and n.bytes.len > 0 and !std.ascii.isDigit(n.bytes[0])) {
            plain = true;
            for (n.bytes) |ch| if (!(std.ascii.isAlphanumeric(ch) or ch == '-' or ch == '$' or ch == '.' or ch == '_')) {
                plain = false;
            };
        }
        if (plain) return self.print("{c}{s}", .{ sigil, n.bytes });
        var out: std.ArrayList(u8) = .empty;
        try out.append(self.a, sigil);
        try out.append(self.a, '"');
        for (n.bytes) |ch| {
            if (ch == '"' or ch == '\\' or ch < 0x20 or ch >= 0x7f) try out.appendSlice(self.a, try self.print("\\{X:0>2}", .{ch})) else try out.append(self.a, ch);
        }
        try out.append(self.a, '"');
        return out.items;
    }

    pub fn run(self: *Translator, w: *std.Io.Writer, def_name: S) Error!void {
        const f = self.func;
        var params: std.ArrayList(u8) = .empty;
        try self.translateParams(&params);

        var names: std.ArrayList(u8) = .empty;
        for (f.params) |p| {
            if (names.items.len > 0) try names.appendSlice(self.a, ", ");
            try names.appendSlice(self.a, try self.print("{f}", .{leanStr(try self.displayName('%', p.name.?))}));
        }
        var blocks: std.ArrayList(u8) = .empty;
        for (f.blocks) |b| {
            var insts: std.ArrayList(u8) = .empty;
            const lbl = if (b.label) |l| try self.displayName('%', l) else try self.print("%{d}", .{f.entry_number.?});
            for (b.insts, 0..) |inst, ii| {
                self.fail.loc = inst.loc;
                if (inst.result) |r| {
                    if (names.items.len > 0) try names.appendSlice(self.a, ", ");
                    try names.appendSlice(self.a, try self.print("{f}", .{leanStr(try self.displayName('%', r))}));
                }
                if (ii + 1 == b.insts.len) {
                    if (!isTerminator(inst)) return self.reject(error.Malformed, inst.first, "block without terminator");
                    const term = try self.translateTerm(inst);
                    if (blocks.items.len > 0) try blocks.appendSlice(self.a, ",\n    ");
                    try blocks.appendSlice(self.a, try self.print("{{ label := {f}, insts := #[{s}], term := {s} }}", .{ leanStr(lbl), insts.items, term }));
                } else {
                    if (isTerminator(inst)) return self.reject(error.Malformed, inst.first, "terminator before the end of a block");
                    if (insts.items.len > 0) try insts.appendSlice(self.a, ",\n        ");
                    try insts.appendSlice(self.a, try self.translateInst(inst));
                }
            }
        }
        self.fail.loc = .{};
        // Every register operand has the type of its definition (an LLVM verifier rule).
        for (self.uses.items) |u| {
            if (!eq(self.def_tys.get(u.reg).?, u.ty)) return self.reject(error.Malformed, u.at, "operand type differs from its definition");
        }
        const layout = try self.translateLayout();

        var globals: std.ArrayList(u8) = .empty;
        for (self.globals.items) |g| {
            if (globals.items.len > 0) try globals.appendSlice(self.a, ",\n    ");
            try globals.appendSlice(self.a, g.lean);
        }
        w.print(
            \\def {s} : Llvmlean.Func where
            \\  name := {f}
            \\  layout := {s}
            \\  params := #[
            \\    {s}]
            \\  globals := #[{s}]
            \\  regNames := #[{s}]
            \\  blocks := #[
            \\    {s}]
            \\
        , .{ def_name, leanStr(f.ident.bytes), layout, params.items, globals.items, names.items, blocks.items }) catch return error.OutOfMemory;
    }

    /// The module's `target datalayout` (the front end allows one), as LLVM's default tables
    /// overridden by its spec. A missing layout, big-endian, and any unknown spec fail.
    fn translateLayout(self: *Translator) Error!S {
        const s = self.mod.datalayout orelse return self.reject(error.Unsupported, self.func.name, "no target datalayout");
        var ints: Table = .{ .a = self.a };
        var floats: Table = .{ .a = self.a };
        var vecs: Table = .{ .a = self.a };
        for ([_][2]u32{ .{ 1, 1 }, .{ 8, 1 }, .{ 16, 2 }, .{ 32, 4 }, .{ 64, 4 } }) |e| try ints.set(e[0], e[1]);
        for ([_][2]u32{ .{ 16, 2 }, .{ 32, 4 }, .{ 64, 8 }, .{ 128, 16 } }) |e| try floats.set(e[0], e[1]);
        for ([_][2]u32{ .{ 64, 8 }, .{ 128, 16 } }) |e| try vecs.set(e[0], e[1]);
        var ptrs: std.ArrayList([3]u32) = .empty;
        try ptrs.append(self.a, .{ 0, 8, 8 });
        var toks = std.mem.splitScalar(u8, s, '-');
        while (toks.next()) |tok| {
            if (tok.len == 0) return self.reject(error.Malformed, self.func.name, "target datalayout");
            var parts = std.mem.splitScalar(u8, tok, ':');
            const head = parts.next().?;
            if (head.len == 0) return self.reject(error.Malformed, self.func.name, "target datalayout");
            // e: little-endian. m, n, S, Fi/Fn, a: mangling, native widths, stack, function and
            // aggregate alignment, which no accepted instruction depends on.
            if (eq(tok, "e") or std.mem.startsWith(u8, tok, "m:") or head[0] == 'n' or head[0] == 'S' or head[0] == 'F' or eq(head, "a")) continue;
            if (head[0] == 'p') {
                const space = if (head.len == 1) 0 else std.fmt.parseInt(u32, head[1..], 10) catch return self.reject(error.Unsupported, self.func.name, "target datalayout spec");
                const size = try self.layoutBits(parts.next());
                const abi = try self.layoutBits(parts.next());
                var found = false;
                for (ptrs.items) |*p| {
                    if (p[0] != space) continue;
                    p.* = .{ space, size, abi };
                    found = true;
                }
                if (!found) try ptrs.append(self.a, .{ space, size, abi });
                continue;
            }
            const table: *Table = switch (head[0]) {
                'i' => &ints,
                'f' => &floats,
                'v' => &vecs,
                else => return self.reject(error.Unsupported, self.func.name, "target datalayout spec"),
            };
            const width = std.fmt.parseInt(u32, head[1..], 10) catch return self.reject(error.Unsupported, self.func.name, "target datalayout spec");
            try table.set(width, try self.layoutBits(parts.next()));
        }
        var p_text: std.ArrayList(u8) = .empty;
        for (ptrs.items) |p| {
            if (p_text.items.len > 0) try p_text.appendSlice(self.a, ", ");
            try p_text.appendSlice(self.a, try self.print("({d}, {d}, {d})", .{ p[0], p[1], p[2] }));
        }
        return self.print("{{ ints := [{s}], floats := [{s}], vecs := [{s}], ptrs := [{s}] }}", .{
            try ints.lean(), try floats.lean(), try vecs.lean(), p_text.items,
        });
    }

    /// A datalayout size or alignment in bits, as whole bytes.
    fn layoutBits(self: *Translator, field: ?S) Error!u32 {
        const f = field orelse return self.reject(error.Malformed, self.func.name, "target datalayout");
        for (f) |ch| if (!std.ascii.isDigit(ch)) return self.reject(error.Malformed, self.func.name, "target datalayout");
        const bits = std.fmt.parseInt(u32, f, 10) catch return self.reject(error.Malformed, self.func.name, "target datalayout");
        if (bits == 0 or bits % 8 != 0) return self.reject(error.Unsupported, self.func.name, "target datalayout spec");
        return bits / 8;
    }
};

/// A datalayout table: bit width to ABI alignment in bytes, in insertion order.
const Table = struct {
    a: Allocator,
    rows: std.ArrayList([2]u32) = .empty,

    fn set(self: *Table, width: u32, abi: u32) Error!void {
        for (self.rows.items) |*r| if (r[0] == width) {
            r[1] = abi;
            return;
        };
        try self.rows.append(self.a, .{ width, abi });
    }

    fn lean(self: *Table) Error!S {
        var out: std.ArrayList(u8) = .empty;
        for (self.rows.items) |r| {
            if (out.items.len > 0) try out.appendSlice(self.a, ", ");
            try out.appendSlice(self.a, try std.fmt.allocPrint(self.a, "({d}, {d})", .{ r[0], r[1] }));
        }
        return out.items;
    }
};

fn leanBool(b: bool) S {
    return if (b) "true" else "false";
}

const LeanStr = struct {
    s: S,
    pub fn format(self: LeanStr, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try w.writeByte('"');
        for (self.s) |c| switch (c) {
            '"', '\\' => {
                try w.writeByte('\\');
                try w.writeByte(c);
            },
            else => if (c < 0x20 or c >= 0x7f) try w.print("\\x{x:0>2}", .{c}) else try w.writeByte(c),
        };
        try w.writeByte('"');
    }
};

fn leanStr(s: S) LeanStr {
    return .{ .s = s };
}

/// The function named by `fn_name`, parsed as an LLVM global name (`k`, `"k k"`, `12`).
pub fn findFunction(a: Allocator, mod: *const module.Module, fn_name: S) Error!*const module.Function {
    var lf: lex.Failure = .{};
    const text = try std.fmt.allocPrint(a, "@{s}", .{fn_name});
    const toks = lex.lex(a, text, &lf) catch return error.FunctionNotFound;
    if (toks.len != 1 or toks[0].kind != .global) return error.FunctionNotFound;
    const sym = (mod.symbol(a, toks[0]) catch return error.FunctionNotFound) orelse return error.FunctionNotFound;
    return switch (sym) {
        .function => |i| if (mod.functions[i].defined) &mod.functions[i] else error.FunctionNotFound,
        .global => error.FunctionNotFound,
    };
}

/// Translates the function named `fn_name` (an LLVM name; no substring match) to a Lean definition.
pub fn translate(a: Allocator, mod: *const module.Module, fn_name: S, def_name: S, w: *std.Io.Writer, fail: *Failure) Error!void {
    fail.* = .{};
    var t: Translator = .{ .a = a, .mod = mod, .func = try findFunction(a, mod, fn_name), .fail = fail };
    try t.run(w, def_name);
}
