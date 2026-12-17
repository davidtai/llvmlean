// SPDX-License-Identifier: Apache-2.0
//! Whole-function translator: one LLVM IR function to one Lean `Llvmlean.Func` value.
//!
//! Each accepted construct prints as one Lean constructor that carries the same operands,
//! types and flags. The translator has no fallback: an instruction, flag, attribute, metadata
//! kind, callee or constant outside the accepted subset is an error, so nothing is dropped,
//! rewritten or approximated. The semantics live in Lean (`lean/Llvmlean/Sem.lean`).

const std = @import("std");
const root = @import("root.zig");
const Allocator = std.mem.Allocator;
const S = []const u8;

pub const Error = error{
    FunctionNotFound,
    DuplicateFunction,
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
    text: S = "",
    reason: S = "",
    /// Source location from the instruction's `!dbg`, if any.
    loc: root.SourceLoc = .{},
};

const FAST_MATH_FLAGS = [_]S{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" };

/// Function attributes with no effect on the modelled semantics. Any other attribute fails.
const FN_ATTR_WORDS = [_]S{ "mustprogress", "nounwind", "uwtable", "willreturn", "norecurse", "nosync", "nofree", "convergent" };
const FN_ATTR_KEYS = [_]S{ "frame-pointer", "stack-protector-buffer-size", "target-cpu", "target-features", "min-legal-vector-width" };

/// Metadata kinds that do not change the value of any instruction in the accepted subset:
/// `dbg` (locations), `tbaa` (every memory cell already has one exact LLVM type, and a load of
/// another type fails), `llvm.loop` (loop hints; a non-terminating run fails on fuel).
const MD_KINDS = [_]S{ "!dbg", "!tbaa", "!llvm.loop" };

const LINKAGE = [_]S{ "internal", "private", "linkonce_odr", "weak_odr", "dso_local", "hidden", "protected", "external" };

/// The only callees: exact names, with their Lean primitive and signature.
const Callee = struct { name: S, prim: S, ret: S, args: []const S };
const CALLEES = [_]Callee{
    .{ .name = "@\"\\01air.simd_sum.f32\"", .prim = "(.simdSum .f32)", .ret = ".f32", .args = &.{".f32"} },
    .{ .name = "@\"\\01air.simd_broadcast.f32\"", .prim = "(.simdBroadcast .f32)", .ret = ".f32", .args = &.{ ".f32", "(.int 16)" } },
    .{ .name = "@\"\\01air.rsqrt.f32\"", .prim = "(.rsqrt .f32)", .ret = ".f32", .args = &.{".f32"} },
    .{ .name = "@\"\\01air.wg.barrier\"", .prim = ".wgBarrier", .ret = "void", .args = &.{"(.int 32)"} },
    .{ .name = "@llvm.fmuladd.f32", .prim = "(.fmuladd .f32)", .ret = ".f32", .args = &.{ ".f32", ".f32", ".f32" } },
};

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn inList(w: S, list: []const S) bool {
    for (list) |x| if (eq(w, x)) return true;
    return false;
}

fn isDelim(c: u8) bool {
    return switch (c) {
        ' ', '\t', ',', '(', ')', '[', ']', '<', '>', '{', '}', '=', '*', '"' => true,
        else => false,
    };
}

const Lex = struct {
    s: S,
    i: usize = 0,

    fn skipWs(self: *Lex) void {
        while (self.i < self.s.len and (self.s[self.i] == ' ' or self.s[self.i] == '\t')) self.i += 1;
    }

    fn atEnd(self: *Lex) bool {
        self.skipWs();
        return self.i >= self.s.len;
    }

    fn eat(self: *Lex, c: u8) bool {
        self.skipWs();
        if (self.i < self.s.len and self.s[self.i] == c) {
            self.i += 1;
            return true;
        }
        return false;
    }

    fn expect(self: *Lex, c: u8) Error!void {
        if (!self.eat(c)) return error.Malformed;
    }

    /// One token: a quoted `%"..."`/`@"..."` name, or a run of non-delimiter bytes.
    fn word(self: *Lex) Error!S {
        self.skipWs();
        const start = self.i;
        if (self.i + 1 < self.s.len and (self.s[self.i] == '%' or self.s[self.i] == '@') and self.s[self.i + 1] == '"') {
            const close = std.mem.indexOfScalarPos(u8, self.s, self.i + 2, '"') orelse return error.Malformed;
            self.i = close + 1;
            return self.s[start..self.i];
        }
        while (self.i < self.s.len and !isDelim(self.s[self.i])) self.i += 1;
        if (self.i == start) return error.Malformed;
        return self.s[start..self.i];
    }

    fn peekWord(self: *Lex) ?S {
        const save = self.i;
        defer self.i = save;
        return self.word() catch null;
    }

    fn eatWord(self: *Lex, w: S) bool {
        const save = self.i;
        const got = self.word() catch {
            self.i = save;
            return false;
        };
        if (eq(got, w)) return true;
        self.i = save;
        return false;
    }

    fn expectWord(self: *Lex, w: S) Error!void {
        if (!self.eatWord(w)) return error.Malformed;
    }

    fn number(self: *Lex) Error!u64 {
        return std.fmt.parseInt(u64, try self.word(), 10) catch error.Malformed;
    }
};

const Kind = enum { int, bf16, f32, ptr, vec, arr, void_ };

const Ty = struct {
    kind: Kind,
    /// Integer width or pointer address space.
    width: u32 = 0,
    /// Vector element kind and width.
    elem: Kind = .void_,
    elem_width: u32 = 0,
    lean: S,
};

const GlobalRef = struct { name: S, lean: S };

pub const Translator = struct {
    a: Allocator,
    mod: *const root.Module,
    func: *const root.Function,
    fail: *Failure,
    regs: std.StringHashMapUnmanaged(u32) = .empty,
    reg_names: std.ArrayList(S) = .empty,
    labels: std.StringHashMapUnmanaged(u32) = .empty,
    globals: std.ArrayList(GlobalRef) = .empty,

    fn reject(self: *Translator, err: Error, reason: S) Error {
        if (self.fail.reason.len == 0) self.fail.reason = reason;
        return err;
    }

    fn print(self: *Translator, comptime fmt: S, args: anytype) Error!S {
        return std.fmt.allocPrint(self.a, fmt, args);
    }

    fn parseTy(self: *Translator, lx: *Lex) Error!Ty {
        if (lx.eat('<')) {
            const n = try lx.number();
            try lx.expectWord("x");
            const e = try self.parseTy(lx);
            try lx.expect('>');
            if (e.kind != .int and e.kind != .bf16 and e.kind != .f32) return self.reject(error.Unsupported, "vector of non-scalar type");
            return .{ .kind = .vec, .elem = e.kind, .elem_width = e.width, .width = @intCast(n), .lean = try self.print("(.vec {d} {s})", .{ n, e.lean }) };
        }
        if (lx.eat('[')) {
            const n = try lx.number();
            try lx.expectWord("x");
            const e = try self.parseTy(lx);
            try lx.expect(']');
            if (e.kind == .void_) return error.Malformed;
            return .{ .kind = .arr, .lean = try self.print("(.arr {d} {s})", .{ n, e.lean }) };
        }
        const w = try lx.word();
        if (eq(w, "bfloat")) return .{ .kind = .bf16, .lean = ".bf16" };
        if (eq(w, "float")) return .{ .kind = .f32, .lean = ".f32" };
        if (eq(w, "void")) return .{ .kind = .void_, .lean = "void" };
        if (eq(w, "ptr")) {
            var space: u32 = 0;
            if (lx.eatWord("addrspace")) {
                try lx.expect('(');
                space = @intCast(try lx.number());
                try lx.expect(')');
            }
            if (space > 3) return self.reject(error.Unsupported, "address space other than 0-3");
            return .{ .kind = .ptr, .width = space, .lean = try self.print("(.ptr {d})", .{space}) };
        }
        if (w.len > 1 and w[0] == 'i') {
            const bits = std.fmt.parseInt(u32, w[1..], 10) catch return self.reject(error.Unsupported, "unknown type");
            if (bits == 0 or bits > 64) return self.reject(error.Unsupported, "integer wider than 64 bits");
            return .{ .kind = .int, .width = bits, .lean = try self.print("(.int {d})", .{bits}) };
        }
        return self.reject(error.Unsupported, "unknown type");
    }

    fn parseValue(self: *Translator, lx: *Lex, ty: Ty) Error!S {
        const w = try lx.word();
        if (w[0] == '%') {
            const idx = self.regs.get(w) orelse return self.reject(error.UnknownValue, "undefined value");
            return self.print("(.reg {d})", .{idx});
        }
        if (w[0] == '@') return self.print("(.glob {d})", .{try self.globalIndex(w)});
        if (eq(w, "zeroinitializer")) return self.print("(.zero {s})", .{ty.lean});
        if (eq(w, "poison")) return self.print("(.poison {s})", .{ty.lean});
        switch (ty.kind) {
            .int => {
                if (ty.width == 1 and eq(w, "true")) return "(.int 1 1)";
                if (ty.width == 1 and eq(w, "false")) return "(.int 1 0)";
                const v = std.fmt.parseInt(i128, w, 10) catch return self.reject(error.BadLiteral, "bad integer constant");
                const modulus = @as(i128, 1) << @intCast(ty.width);
                if (v >= modulus or v < -@divExact(modulus, 2)) return self.reject(error.BadLiteral, "integer constant out of range");
                const u: i128 = if (v < 0) v + modulus else v;
                return self.print("(.int {d} {d})", .{ ty.width, u });
            },
            .f32 => return self.print("(.flt .f32 {d})", .{try self.f32Bits(w)}),
            .bf16 => return self.print("(.flt .bf16 {d})", .{try self.bf16Bits(w)}),
            else => return self.reject(error.Unsupported, "constant of this type"),
        }
    }

    fn f32Bits(self: *Translator, w: S) Error!u32 {
        const d: f64 = if (std.mem.startsWith(u8, w, "0x")) blk: {
            if (w.len != 18) return self.reject(error.BadLiteral, "float hex constant must be 16 hex digits");
            const raw = std.fmt.parseInt(u64, w[2..], 16) catch return self.reject(error.BadLiteral, "bad float hex constant");
            break :blk @bitCast(raw);
        } else std.fmt.parseFloat(f64, w) catch return self.reject(error.BadLiteral, "bad float constant");
        if (std.math.isNan(d)) return self.reject(error.BadLiteral, "NaN constant");
        const f: f32 = @floatCast(d);
        if (@as(f64, f) != d) return self.reject(error.BadLiteral, "float constant not exact in binary32");
        return @bitCast(f);
    }

    fn bf16Bits(self: *Translator, w: S) Error!u16 {
        if (!std.mem.startsWith(u8, w, "0xR") or w.len != 7) return self.reject(error.BadLiteral, "bfloat constant must be 0xRhhhh");
        return std.fmt.parseInt(u16, w[3..], 16) catch return self.reject(error.BadLiteral, "bad bfloat constant");
    }

    fn globalIndex(self: *Translator, name: S) Error!usize {
        for (self.globals.items, 0..) |g, i| if (eq(g.name, name)) return i;
        const lean = try self.translateGlobal(name);
        try self.globals.append(self.a, .{ .name = name, .lean = lean });
        return self.globals.items.len - 1;
    }

    /// A referenced global must be a threadgroup (`addrspace(3)`) variable. Its initializer is not
    /// modelled: threadgroup memory starts uninitialized, so a read before a write fails in Lean.
    fn translateGlobal(self: *Translator, name: S) Error!S {
        var it = std.mem.splitScalar(u8, self.mod.ir, '\n');
        while (it.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \t\r");
            if (!std.mem.startsWith(u8, line, name) or !std.mem.startsWith(u8, line[name.len..], " = ")) continue;
            var lx: Lex = .{ .s = line[name.len + 3 ..] };
            while (lx.peekWord()) |w| {
                if (!inList(w, &LINKAGE) and !eq(w, "unnamed_addr") and !eq(w, "local_unnamed_addr")) break;
                _ = try lx.word();
            }
            if (!lx.eatWord("addrspace")) return self.reject(error.Unsupported, "global outside threadgroup memory");
            try lx.expect('(');
            if (try lx.number() != 3) return self.reject(error.Unsupported, "global outside threadgroup memory");
            try lx.expect(')');
            if (!lx.eatWord("global")) return self.reject(error.Unsupported, "constant global");
            const ty = try self.parseTy(&lx);
            const comma = std.mem.lastIndexOf(u8, lx.s, ", align ") orelse return self.reject(error.Unsupported, "global without align");
            // Metal does not initialize threadgroup memory; accept only initializers that say nothing.
            const init = std.mem.trim(u8, lx.s[lx.i..comma], " \t");
            if (!inList(init, &.{ "", "zeroinitializer", "undef", "poison" }) and !isZeroLiteral(init))
                return self.reject(error.Unsupported, "threadgroup global with an initializer");
            var tail: Lex = .{ .s = lx.s[comma + ", align ".len ..] };
            const al = try tail.number();
            if (!tail.atEnd()) return self.reject(error.Unsupported, "global attribute after align");
            return self.print("{{ name := {f}, ty := {s}, space := 3, align := {d} }}", .{ leanStr(name), ty.lean, al });
        }
        return self.reject(error.UnknownValue, "undefined global");
    }

    fn label(self: *Translator, lx: *Lex) Error!u32 {
        try lx.expectWord("label");
        const w = try lx.word();
        return self.labels.get(w) orelse return self.reject(error.UnknownLabel, "unknown label");
    }

    fn rejectFastMath(self: *Translator, lx: *Lex) Error!void {
        if (lx.peekWord()) |w| if (inList(w, &FAST_MATH_FLAGS)) return self.reject(error.FastMathFlag, w);
    }

    /// Splits `body, !kind !N, ...` and checks every metadata kind against MD_KINDS.
    fn stripMetadata(self: *Translator, rhs: S) Error!S {
        const cut = std.mem.indexOf(u8, rhs, ", !") orelse return rhs;
        var it = std.mem.splitSequence(u8, rhs[cut + 2 ..], ", ");
        while (it.next()) |att| {
            const sp = std.mem.indexOfScalar(u8, att, ' ') orelse return error.Malformed;
            if (!inList(att[0..sp], &MD_KINDS)) return self.reject(error.Unsupported, "metadata kind");
        }
        return rhs[0..cut];
    }

    fn checkAttrGroup(self: *Translator, ref: S) Error!void {
        const text = self.mod.attr_groups.get(ref) orelse return self.reject(error.Malformed, "missing attribute group");
        var i: usize = 0;
        while (i < text.len) {
            const c = text[i];
            if (c == ' ' or c == '{' or c == '}') {
                i += 1;
                continue;
            }
            if (c == '"') {
                const close = std.mem.indexOfScalarPos(u8, text, i + 1, '"') orelse return error.Malformed;
                const key = text[i + 1 .. close];
                i = close + 1;
                var value: S = "";
                if (i < text.len and text[i] == '=') {
                    const vclose = std.mem.indexOfScalarPos(u8, text, i + 2, '"') orelse return error.Malformed;
                    value = text[i + 2 .. vclose];
                    i = vclose + 1;
                }
                const ok = inList(key, &FN_ATTR_KEYS) or (eq(key, "no-trapping-math") and eq(value, "true"));
                if (!ok) return self.reject(error.Unsupported, "function attribute");
                continue;
            }
            const end = std.mem.indexOfAnyPos(u8, text, i, " }") orelse text.len;
            if (!inList(text[i..end], &FN_ATTR_WORDS)) return self.reject(error.Unsupported, "function attribute");
            i = end;
        }
    }

    fn lhsReg(self: *Translator, lhs: S) Error!S {
        if (lhs.len == 0) return "none";
        return self.print("some {d}", .{self.regs.get(lhs).?});
    }

    fn intFlags(self: *Translator, lx: *Lex, allowed: []const S) Error!S {
        var out: std.ArrayList(u8) = .empty;
        while (lx.peekWord()) |w| {
            if (!inList(w, &.{ "nuw", "nsw", "exact", "disjoint", "nneg", "samesign" })) break;
            if (!inList(w, allowed)) return self.reject(error.Unsupported, "integer flag");
            _ = try lx.word();
            if (out.items.len > 0) try out.appendSlice(self.a, ", ");
            try out.appendSlice(self.a, try self.print("{s} := true", .{w}));
        }
        if (out.items.len == 0) return "{}";
        return self.print("{{ {s} }}", .{out.items});
    }

    fn scalarInt(self: *Translator, ty: Ty) Error!void {
        if (ty.kind != .int) return self.reject(error.Unsupported, "integer operation on non-integer type");
    }

    fn scalarFloat(self: *Translator, ty: Ty) Error!void {
        if (ty.kind != .bf16 and ty.kind != .f32) return self.reject(error.Unsupported, "float operation on non-float type");
    }

    fn twoOperands(self: *Translator, lx: *Lex, ty: Ty) Error![2]S {
        const x = try self.parseValue(lx, ty);
        try lx.expect(',');
        return .{ x, try self.parseValue(lx, ty) };
    }

    /// Translates one non-terminator instruction to `(dest, Inst)` Lean text.
    fn translateInst(self: *Translator, lhs: S, rhs_full: S) Error!S {
        const rhs = try self.stripMetadata(rhs_full);
        var lx: Lex = .{ .s = rhs };
        const dest = try self.lhsReg(lhs);
        var op = try lx.word();
        if (eq(op, "tail")) op = try lx.word();
        const body: S = if (inList(op, &.{ "add", "sub", "mul", "shl", "lshr", "ashr", "and", "or", "xor", "udiv", "urem", "sdiv", "srem" })) blk: {
            const allowed: []const S = if (inList(op, &.{ "add", "sub", "mul", "shl" }))
                &.{ "nuw", "nsw" }
            else if (inList(op, &.{ "udiv", "sdiv", "lshr", "ashr" }))
                &.{"exact"}
            else if (eq(op, "or")) &.{"disjoint"} else &.{};
            const fl = try self.intFlags(&lx, allowed);
            const ty = try self.parseTy(&lx);
            try self.scalarInt(ty);
            const xy = try self.twoOperands(&lx, ty);
            break :blk try self.print(".ibin .{s} {s} {d} {s} {s}", .{ op, fl, ty.width, xy[0], xy[1] });
        } else if (eq(op, "icmp")) blk: {
            const fl = try self.intFlags(&lx, &.{"samesign"});
            const pred = try lx.word();
            if (!inList(pred, &.{ "eq", "ne", "ugt", "uge", "ult", "ule", "sgt", "sge", "slt", "sle" })) return self.reject(error.Malformed, "icmp predicate");
            const ty = try self.parseTy(&lx);
            try self.scalarInt(ty);
            const xy = try self.twoOperands(&lx, ty);
            break :blk try self.print(".icmp .{s} {s} {s} {s} {s}", .{ pred, fl, ty.lean, xy[0], xy[1] });
        } else if (inList(op, &.{ "fadd", "fsub", "fmul", "fdiv" })) blk: {
            try self.rejectFastMath(&lx);
            const ty = try self.parseTy(&lx);
            try self.scalarFloat(ty);
            const xy = try self.twoOperands(&lx, ty);
            break :blk try self.print(".fbin .{s} {s} {s} {s}", .{ op, ty.lean, xy[0], xy[1] });
        } else if (eq(op, "fneg")) blk: {
            try self.rejectFastMath(&lx);
            const ty = try self.parseTy(&lx);
            try self.scalarFloat(ty);
            break :blk try self.print(".fneg {s} {s}", .{ ty.lean, try self.parseValue(&lx, ty) });
        } else if (inList(op, &.{ "zext", "sext", "trunc", "fpext", "fptrunc", "uitofp", "sitofp", "ptrtoint" })) blk: {
            try self.rejectFastMath(&lx);
            const allowed: []const S = if (eq(op, "zext") or eq(op, "uitofp")) &.{"nneg"} else if (eq(op, "trunc")) &.{ "nuw", "nsw" } else &.{};
            const fl = try self.intFlags(&lx, allowed);
            const src = try self.parseTy(&lx);
            const v = try self.parseValue(&lx, src);
            try lx.expectWord("to");
            const dst = try self.parseTy(&lx);
            if (src.kind == .vec or dst.kind == .vec) return self.reject(error.Unsupported, "vector cast");
            break :blk try self.print(".cast .{s} {s} {s} {s} {s}", .{ op, fl, src.lean, dst.lean, v });
        } else if (eq(op, "select")) blk: {
            try self.rejectFastMath(&lx);
            const cty = try self.parseTy(&lx);
            if (cty.kind != .int or cty.width != 1) return self.reject(error.Unsupported, "select on a non-i1 condition");
            const c = try self.parseValue(&lx, cty);
            try lx.expect(',');
            const ty = try self.parseTy(&lx);
            const x = try self.parseValue(&lx, ty);
            try lx.expect(',');
            const ty2 = try self.parseTy(&lx);
            if (!eq(ty.lean, ty2.lean)) return error.Malformed;
            break :blk try self.print(".select {s} {s} {s} {s}", .{ ty.lean, c, x, try self.parseValue(&lx, ty) });
        } else if (eq(op, "phi")) blk: {
            try self.rejectFastMath(&lx);
            const ty = try self.parseTy(&lx);
            var inc: std.ArrayList(u8) = .empty;
            while (true) {
                try lx.expect('[');
                const v = try self.parseValue(&lx, ty);
                try lx.expect(',');
                const lbl = try lx.word();
                const b = self.labels.get(lbl) orelse return self.reject(error.UnknownLabel, "unknown label");
                try lx.expect(']');
                if (inc.items.len > 0) try inc.appendSlice(self.a, ", ");
                try inc.appendSlice(self.a, try self.print("({s}, {d})", .{ v, b }));
                if (!lx.eat(',')) break;
            }
            break :blk try self.print(".phi {s} [{s}]", .{ ty.lean, inc.items });
        } else if (eq(op, "load")) blk: {
            if (lx.peekWord()) |w| if (eq(w, "volatile") or eq(w, "atomic")) return self.reject(error.Unsupported, "volatile or atomic load");
            const ty = try self.parseTy(&lx);
            try lx.expect(',');
            const pty = try self.parseTy(&lx);
            if (pty.kind != .ptr) return error.Malformed;
            const p = try self.parseValue(&lx, pty);
            try lx.expect(',');
            try lx.expectWord("align");
            break :blk try self.print(".load {s} {s} {d}", .{ ty.lean, p, try lx.number() });
        } else if (eq(op, "store")) blk: {
            if (lx.peekWord()) |w| if (eq(w, "volatile") or eq(w, "atomic")) return self.reject(error.Unsupported, "volatile or atomic store");
            const ty = try self.parseTy(&lx);
            if (ty.kind == .ptr) return self.reject(error.Unsupported, "store of a pointer");
            const v = try self.parseValue(&lx, ty);
            try lx.expect(',');
            const pty = try self.parseTy(&lx);
            if (pty.kind != .ptr) return error.Malformed;
            const p = try self.parseValue(&lx, pty);
            try lx.expect(',');
            try lx.expectWord("align");
            break :blk try self.print(".store {s} {s} {s} {d}", .{ ty.lean, v, p, try lx.number() });
        } else if (eq(op, "getelementptr")) blk: {
            var inbounds = false;
            var nuw = false;
            while (lx.peekWord()) |w| {
                if (eq(w, "inbounds")) inbounds = true else if (eq(w, "nuw")) nuw = true else if (eq(w, "nusw") or eq(w, "inrange")) return self.reject(error.Unsupported, "getelementptr flag") else break;
                _ = try lx.word();
            }
            const src = try self.parseTy(&lx);
            try lx.expect(',');
            const pty = try self.parseTy(&lx);
            if (pty.kind != .ptr) return self.reject(error.Unsupported, "vector getelementptr");
            const base = try self.parseValue(&lx, pty);
            var idx: std.ArrayList(u8) = .empty;
            while (lx.eat(',')) {
                const ity = try self.parseTy(&lx);
                try self.scalarInt(ity);
                const v = try self.parseValue(&lx, ity);
                if (idx.items.len > 0) try idx.appendSlice(self.a, ", ");
                try idx.appendSlice(self.a, try self.print("({s}, {s})", .{ ity.lean, v }));
            }
            break :blk try self.print(".gep {s} {s} {s} {s} [{s}]", .{ leanBool(inbounds), leanBool(nuw), src.lean, base, idx.items });
        } else if (eq(op, "extractelement")) blk: {
            const vty = try self.parseTy(&lx);
            if (vty.kind != .vec) return error.Malformed;
            const v = try self.parseValue(&lx, vty);
            try lx.expect(',');
            const ity = try self.parseTy(&lx);
            try self.scalarInt(ity);
            break :blk try self.print(".extract {s} {s} {s}", .{ vty.lean, v, try self.parseValue(&lx, ity) });
        } else if (eq(op, "insertelement")) blk: {
            const vty = try self.parseTy(&lx);
            if (vty.kind != .vec) return error.Malformed;
            const v = try self.parseValue(&lx, vty);
            try lx.expect(',');
            const ety = try self.parseTy(&lx);
            const x = try self.parseValue(&lx, ety);
            try lx.expect(',');
            const ity = try self.parseTy(&lx);
            try self.scalarInt(ity);
            break :blk try self.print(".insert {s} {s} {s} {s}", .{ vty.lean, v, x, try self.parseValue(&lx, ity) });
        } else if (eq(op, "call")) blk: {
            break :blk try self.translateCall(&lx);
        } else return self.reject(error.Unsupported, "instruction");
        if (!lx.atEnd()) return self.reject(error.Unsupported, "trailing operands");
        return self.print("({s}, {s})", .{ dest, body });
    }

    fn translateCall(self: *Translator, lx: *Lex) Error!S {
        try self.rejectFastMath(lx);
        while (lx.eatWord("noundef")) {}
        const ret = try self.parseTy(lx);
        const name = try lx.word();
        const callee = for (CALLEES) |c| {
            if (eq(c.name, name)) break c;
        } else return self.reject(error.UnknownCallee, name);
        if (!eq(ret.lean, callee.ret)) return self.reject(error.Malformed, "callee return type");
        try lx.expect('(');
        var args: std.ArrayList(u8) = .empty;
        var n: usize = 0;
        if (!lx.eat(')')) {
            while (true) : (n += 1) {
                const ty = try self.parseTy(lx);
                if (n >= callee.args.len or !eq(ty.lean, callee.args[n])) return self.reject(error.Malformed, "callee argument type");
                while (lx.peekWord()) |w| {
                    if (!eq(w, "noundef") and !eq(w, "zeroext") and !eq(w, "signext")) break;
                    _ = try lx.word();
                }
                if (args.items.len > 0) try args.appendSlice(self.a, ", ");
                try args.appendSlice(self.a, try self.parseValue(lx, ty));
                if (lx.eat(')')) {
                    n += 1;
                    break;
                }
                try lx.expect(',');
            }
        }
        if (n != callee.args.len) return self.reject(error.Malformed, "callee argument count");
        if (!lx.atEnd()) {
            const grp = try lx.word();
            if (grp[0] != '#') return self.reject(error.Unsupported, "call attribute");
            try self.checkAttrGroup(grp);
        }
        return self.print(".call {s} [{s}]", .{ callee.prim, args.items });
    }

    fn translateTerm(self: *Translator, rhs_full: S) Error!S {
        const rhs = try self.stripMetadata(rhs_full);
        var lx: Lex = .{ .s = rhs };
        const op = try lx.word();
        const out: S = if (eq(op, "br")) blk: {
            if (lx.peekWord()) |w| if (eq(w, "label")) break :blk try self.print(".br {d}", .{try self.label(&lx)});
            const cty = try self.parseTy(&lx);
            if (cty.kind != .int or cty.width != 1) return error.Malformed;
            const c = try self.parseValue(&lx, cty);
            try lx.expect(',');
            const t = try self.label(&lx);
            try lx.expect(',');
            break :blk try self.print(".condbr {s} {d} {d}", .{ c, t, try self.label(&lx) });
        } else if (eq(op, "ret")) blk: {
            try lx.expectWord("void");
            break :blk ".retVoid";
        } else if (eq(op, "unreachable")) ".unreachable" else return self.reject(error.Unsupported, "terminator");
        if (!lx.atEnd()) return self.reject(error.Unsupported, "trailing operands");
        return out;
    }

    fn translateParams(self: *Translator, out: *std.ArrayList(u8)) Error!void {
        const header = self.func.header;
        const at = std.mem.indexOf(u8, header, self.func.name) orelse return error.Malformed;
        var lx: Lex = .{ .s = header[0..at] };
        try lx.expectWord("define");
        while (lx.peekWord()) |w| {
            if (!inList(w, &LINKAGE)) break;
            _ = try lx.word();
        }
        const ret = try self.parseTy(&lx);
        if (ret.kind != .void_) return self.reject(error.Unsupported, "kernel with a return value");

        const open = std.mem.indexOfScalarPos(u8, header, at + self.func.name.len, '(') orelse return error.Malformed;
        lx = .{ .s = header, .i = open + 1 };
        var unnamed: u32 = 0;
        var more = !lx.eat(')');
        while (more) {
            const ty = try self.parseTy(&lx);
            var attrs: std.ArrayList(u8) = .empty;
            while (true) {
                const w = lx.peekWord() orelse return error.Malformed;
                if (w[0] == '%') break;
                _ = try lx.word();
                if (eq(w, "align")) {
                    try attrs.appendSlice(self.a, try self.print(", align := some {d}", .{try lx.number()}));
                } else if (eq(w, "dereferenceable")) {
                    try lx.expect('(');
                    try attrs.appendSlice(self.a, try self.print(", deref := some {d}", .{try lx.number()}));
                    try lx.expect(')');
                } else if (eq(w, "captures")) {
                    try lx.expect('(');
                    try lx.expectWord("none");
                    try lx.expect(')');
                    try attrs.appendSlice(self.a, ", nocapture := true");
                } else if (eq(w, "readonly")) {
                    try attrs.appendSlice(self.a, ", readonly := true");
                } else if (!eq(w, "noundef")) return self.reject(error.Unsupported, "parameter attribute");
            }
            const name = try lx.word();
            if (std.fmt.parseInt(u32, name[1..], 10)) |_| {
                unnamed += 1;
            } else |_| {}
            try self.addReg(name);
            if (out.items.len > 0) try out.appendSlice(self.a, ",\n    ");
            try out.appendSlice(self.a, try self.print("{{ ty := {s}{s} }}", .{ ty.lean, attrs.items }));
            more = !lx.eat(')');
            if (more) try lx.expect(',');
        }
        while (!lx.atEnd()) {
            if (lx.eat('{')) break;
            const w = try lx.word();
            if (eq(w, "local_unnamed_addr") or eq(w, "unnamed_addr")) continue;
            if (w[0] == '#') {
                try self.checkAttrGroup(w);
                continue;
            }
            if (eq(w, "!dbg")) {
                _ = try lx.word();
                continue;
            }
            return self.reject(error.Unsupported, "function attribute");
        }
        if (!lx.atEnd()) return error.Malformed;

        // An unlabelled entry block takes the next unnamed number after the parameters.
        const has_entry_label = for (self.func.blocks) |b| {
            if (b.id == 0) break true;
        } else false;
        if (!has_entry_label) try self.labels.put(self.a, try self.print("%{d}", .{unnamed}), 0);
    }

    fn addReg(self: *Translator, name: S) Error!void {
        if (self.regs.contains(name)) return self.reject(error.Malformed, "value defined twice");
        try self.regs.put(self.a, name, @intCast(self.reg_names.items.len));
        try self.reg_names.append(self.a, name);
    }

    fn isTerminator(opcode: S) bool {
        return inList(opcode, &.{ "br", "ret", "unreachable", "switch", "indirectbr", "invoke", "resume", "callbr" });
    }

    pub fn run(self: *Translator, w: *std.Io.Writer, def_name: S) Error!void {
        var params: std.ArrayList(u8) = .empty;
        for (self.func.blocks) |b| try self.labels.put(self.a, try self.print("%{s}", .{b.label}), b.id);
        try self.translateParams(&params);
        for (self.func.insts) |inst| if (inst.lhs.len > 0) try self.addReg(inst.lhs);

        var blocks: std.ArrayList(u8) = .empty;
        var block: u32 = 0;
        var insts: std.ArrayList(u8) = .empty;
        var closed = false;
        for (self.func.insts) |inst| {
            self.fail.line = lineOf(self.mod.ir, inst.start);
            self.fail.text = inst.raw;
            self.fail.loc = inst.loc;
            if (inst.block != block) {
                if (!closed) return self.reject(error.Malformed, "block without terminator");
                // Branch targets are block ids; the Lean array index must be the same number.
                if (inst.block != block + 1) return self.reject(error.Malformed, "block ids are not consecutive");
                block = inst.block;
                closed = false;
            }
            if (closed) return self.reject(error.Malformed, "instruction after terminator");
            if (isTerminator(inst.opcode)) {
                if (inst.lhs.len > 0) return self.reject(error.Unsupported, "terminator with a result");
                const term = try self.translateTerm(inst.rhs);
                if (blocks.items.len > 0) try blocks.appendSlice(self.a, ",\n    ");
                try blocks.appendSlice(self.a, try self.print("{{ label := {f}, insts := #[{s}], term := {s} }}", .{ leanStr(self.blockLabel(block)), insts.items, term }));
                insts = .empty;
                closed = true;
            } else {
                if (insts.items.len > 0) try insts.appendSlice(self.a, ",\n        ");
                try insts.appendSlice(self.a, try self.translateInst(inst.lhs, inst.rhs));
            }
        }
        if (!closed) return self.reject(error.Malformed, "block without terminator");
        var lit = self.labels.valueIterator();
        while (lit.next()) |id| if (id.* > block) return self.reject(error.Malformed, "label of an empty block");
        self.fail.* = .{};

        var globals: std.ArrayList(u8) = .empty;
        for (self.globals.items) |g| {
            if (globals.items.len > 0) try globals.appendSlice(self.a, ",\n    ");
            try globals.appendSlice(self.a, g.lean);
        }
        var names: std.ArrayList(u8) = .empty;
        for (self.reg_names.items) |n| {
            if (names.items.len > 0) try names.appendSlice(self.a, ", ");
            try names.appendSlice(self.a, try self.print("{f}", .{leanStr(n)}));
        }
        self.fail.* = .{};
        const layout = try self.translateLayout();
        self.fail.* = .{};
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
        , .{ def_name, leanStr(self.func.name), layout, params.items, globals.items, names.items, blocks.items }) catch return error.OutOfMemory;
    }

    /// The module's single `target datalayout`, as LLVM's default tables overridden by its spec.
    /// A missing or repeated layout, big-endian, and any spec this model does not know fail.
    fn translateLayout(self: *Translator) Error!S {
        var spec: ?S = null;
        var it = std.mem.splitScalar(u8, self.mod.ir, '\n');
        while (it.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \t\r");
            const prefix = "target datalayout = \"";
            if (!std.mem.startsWith(u8, line, prefix)) continue;
            if (spec != null) return self.reject(error.Malformed, "two target datalayout lines");
            if (line.len < prefix.len + 1 or line[line.len - 1] != '"') return self.reject(error.Malformed, "target datalayout");
            spec = line[prefix.len .. line.len - 1];
        }
        const s = spec orelse return self.reject(error.Unsupported, "no target datalayout");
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
            if (tok.len == 0) return self.reject(error.Malformed, "target datalayout");
            var parts = std.mem.splitScalar(u8, tok, ':');
            const head = parts.next().?;
            if (head.len == 0) return self.reject(error.Malformed, "target datalayout");
            // e: little-endian. m, n, S, Fi/Fn, a: mangling, native widths, stack, function and
            // aggregate alignment, which no accepted instruction depends on.
            if (eq(tok, "e") or std.mem.startsWith(u8, tok, "m:") or head[0] == 'n' or head[0] == 'S' or head[0] == 'F' or eq(head, "a")) continue;
            if (head[0] == 'p') {
                const space = if (head.len == 1) 0 else std.fmt.parseInt(u32, head[1..], 10) catch return self.reject(error.Unsupported, "target datalayout spec");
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
                else => return self.reject(error.Unsupported, "target datalayout spec"),
            };
            const width = std.fmt.parseInt(u32, head[1..], 10) catch return self.reject(error.Unsupported, "target datalayout spec");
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
        const f = field orelse return self.reject(error.Malformed, "target datalayout");
        const bits = std.fmt.parseInt(u32, f, 10) catch return self.reject(error.Malformed, "target datalayout");
        if (bits == 0 or bits % 8 != 0) return self.reject(error.Unsupported, "target datalayout spec");
        return bits / 8;
    }

    fn blockLabel(self: *Translator, id: u32) S {
        var it = self.labels.iterator();
        while (it.next()) |e| if (e.value_ptr.* == id) return e.key_ptr.*;
        return "";
    }
};

/// `0`, `0.000000e+00`, `0x0000000000000000` or `0xR0000`: a zero that the hardware would not write.
fn isZeroLiteral(w: S) bool {
    if (w.len == 0) return false;
    const digits = if (std.mem.startsWith(u8, w, "0xR")) w[3..] else if (std.mem.startsWith(u8, w, "0x")) w[2..] else w;
    for (digits) |c| if (c != '0' and c != '.' and c != 'e' and c != '+') return false;
    return true;
}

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

fn lineOf(ir: S, offset: usize) u32 {
    return @intCast(std.mem.count(u8, ir[0..offset], "\n") + 1);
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

/// Translates the function named exactly `fn_name` (no substring match) to a Lean definition.
pub fn translate(a: Allocator, mod: *const root.Module, fn_name: S, def_name: S, w: *std.Io.Writer, fail: *Failure) Error!void {
    var found: ?*const root.Function = null;
    for (mod.functions) |*f| {
        if (!eq(f.name, fn_name)) continue;
        if (found != null) return error.DuplicateFunction;
        found = f;
    }
    var t: Translator = .{ .a = a, .mod = mod, .func = found orelse return error.FunctionNotFound, .fail = fail };
    try t.run(w, def_name);
}
