// SPDX-License-Identifier: Apache-2.0
//! Whole-function translator: one function of a parsed AIR module to one Lean `Llvmlean.Func`.
//!
//! Each translated construct prints as one Lean constructor that carries the same operands,
//! types and flags. What a construct means comes from one place, the meaning table in
//! `module.zig`: an instruction, flag, attribute, metadata form or callee that the table does not
//! list is `Unsupported`, so nothing is dropped, rewritten or approximated. Validity is LLVM's:
//! every input is admitted by LLVM 16.0.4 before it reaches llvmlean (`admission/`). The
//! translator reads only tokens and the module's symbol tables, never IR text. The semantics
//! live in Lean (`lean/Llvmlean/Sem.lean`).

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
    /// A front-end guarantee did not hold (a bug in llvmlean, not in the input).
    Internal,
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

/// Every word that is a flag of some LLVM instruction. A flag that the instruction's row does
/// not list is `Unsupported`.
const ALL_FLAGS = [_]S{ "nuw", "nsw", "exact", "inbounds", "disjoint", "nneg", "samesign", "inrange", "nusw" };

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn inList(w: S, list: []const S) bool {
    for (list) |x| if (eq(w, x)) return true;
    return false;
}

const Kind = enum { int, bf16, f32, ptr, vec, arr, strct, void_ };

/// A type of the subset: the front end's parsed type, its Lean text and its identity.
const Ty = struct {
    kind: Kind,
    /// Integer width or pointer address space.
    width: u32 = 0,
    lean: S,
    /// The exact type (`module.typeKey`): two operands agree only if their keys are equal, so a
    /// typed pointer's pointee type counts.
    key: S = "",
    /// The parsed type, for walking `getelementptr` indices and pointees.
    mty: module.Type = .{ .other = "void" },
};

const GlobalRef = struct { index: u32, lean: S };

/// A register used as an operand of type `ty`.
const Use = struct { reg: u32, ty: S, at: Tok };

/// One incoming entry of a phi: the value's Lean text and the predecessor block.
const PhiEntry = struct { value: S, block: u32 };
const Phi = struct { block: u32, at: Tok, entries: []const PhiEntry };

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
    /// The block being translated, the CFG edges (from, to) of its terminators, and its phis,
    /// for the phi rules checked after the whole function.
    cur_block: u32 = 0,
    edges: std.ArrayList([2]u32) = .empty,
    phis: std.ArrayList(Phi) = .empty,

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

    /// The operand of `align`, under the front end's alignment rule (`module.alignValue`).
    fn alignment(self: *Translator, c: *Cur) Error!u64 {
        const t = try self.next(c);
        return module.alignValue(t) orelse self.reject(error.Malformed, t, "alignment must be a power of two up to 2^32");
    }

    /// A type, parsed by the front end (`module.parseTypeAt`: one type grammar) and mapped to
    /// the subset.
    fn parseTy(self: *Translator, c: *Cur) Error!Ty {
        const at = c.peek();
        return self.tyOf(try self.parseType(c), at);
    }

    /// A type as the front end parses it, before mapping it to the subset.
    fn parseType(self: *Translator, c: *Cur) Error!module.Type {
        const at = c.peek();
        var mf: module.Failure = .{};
        return module.parseTypeAt(self.a, self.mod, c, &mf) catch |e| switch (e) {
            error.OutOfMemory => error.OutOfMemory,
            error.Unsupported => self.reject(error.Unsupported, at, mf.reason),
            else => self.reject(error.Malformed, at, if (mf.reason.len > 0) mf.reason else "expected a type"),
        };
    }

    /// The subset's view of a parsed type: integers up to 64 bits, `bfloat`, `float`, typed
    /// pointers in address spaces 0-3, vectors of scalars, arrays, structs (literal or named),
    /// `void`. Anything else is outside the subset.
    fn tyOf(self: *Translator, t: module.Type, at: ?Tok) Error!Ty {
        const key = try module.typeKey(self.a, t);
        switch (t) {
            .int => |w| {
                if (w > 64) return self.reject(error.Unsupported, at, "integer wider than 64 bits");
                return .{ .kind = .int, .width = w, .lean = try self.print("(.int {d})", .{w}), .key = key, .mty = t };
            },
            .float => |k| {
                if (eq(k, "bfloat")) return .{ .kind = .bf16, .lean = ".bf16", .key = key, .mty = t };
                if (eq(k, "float")) return .{ .kind = .f32, .lean = ".f32", .key = key, .mty = t };
                return self.reject(error.Unsupported, at, "float type other than bfloat and float");
            },
            .typed_ptr => |p| {
                if (p.space > 3) return self.reject(error.Unsupported, at, "address space other than 0-3");
                return .{ .kind = .ptr, .width = p.space, .lean = try self.print("(.ptr {d})", .{p.space}), .key = key, .mty = t };
            },
            .vector => |g| {
                const e = try self.tyOf(g.elem.*, at);
                if (e.kind != .int and e.kind != .bf16 and e.kind != .f32) return self.reject(error.Unsupported, at, "vector of non-scalar type");
                const n = std.math.cast(u32, g.n) orelse return self.reject(error.Unsupported, at, "vector longer than 2^32 elements");
                return .{ .kind = .vec, .width = n, .lean = try self.print("(.vec {d} {s})", .{ n, e.lean }), .key = key, .mty = t };
            },
            .array => |g| {
                const e = try self.tyOf(g.elem.*, at);
                if (e.kind == .void_) return self.reject(error.Unsupported, at, "array of void");
                return .{ .kind = .arr, .lean = try self.print("(.arr {d} {s})", .{ g.n, e.lean }), .key = key, .mty = t };
            },
            .structure => |s| {
                if (s.packed_) return self.reject(error.Unsupported, at, "packed struct");
                var b: std.ArrayList(u8) = .empty;
                for (s.fields, 0..) |f, i| {
                    if (i > 0) try b.appendSlice(self.a, ", ");
                    const ft = try self.tyOf(f, at);
                    if (ft.kind == .void_) return self.reject(error.Unsupported, at, "struct field of void");
                    try b.appendSlice(self.a, ft.lean);
                }
                return .{ .kind = .strct, .lean = try self.print("(.struct [{s}])", .{b.items}), .key = key, .mty = t };
            },
            .named => |n| {
                const body = self.mod.types.get(n) orelse return self.internal(at.?);
                if (body != .structure) return self.reject(error.Unsupported, at, "named type that is not a struct");
                var ty = try self.tyOf(body, at);
                // Named types are nominal: the key is the name.
                ty.key = key;
                ty.mty = t;
                return ty;
            },
            .other => |o| {
                if (eq(o, "void")) return .{ .kind = .void_, .lean = "void", .key = key, .mty = t };
                return self.reject(error.Unsupported, at, "type outside the subset");
            },
            .function => return self.reject(error.Unsupported, at, "function type"),
        }
    }

    /// A value type: a type of the subset other than `void`.
    fn valueTy(self: *Translator, c: *Cur) Error!Ty {
        const at = c.peek();
        const ty = try self.parseTy(c);
        if (ty.kind == .void_) return self.reject(error.Unsupported, at, "void value");
        return ty;
    }

    /// What a local name in the body denotes. The front end owns name resolution: `module.parse`
    /// fails on any local name that its function does not define, so the lookup cannot miss.
    fn local(self: *Translator, t: Tok) Error!module.Local {
        const found = self.func.local(self.a, t) catch |e| return if (e == error.OutOfMemory) error.OutOfMemory else self.internal(t);
        return found orelse self.internal(t);
    }

    /// The function or global a `@name` denotes; `module.parse` fails on an undefined one.
    fn symbol(self: *Translator, t: Tok) Error!module.Symbol {
        const found = self.mod.symbol(self.a, t) catch |e| return if (e == error.OutOfMemory) error.OutOfMemory else self.internal(t);
        return found orelse self.internal(t);
    }

    /// A front-end guarantee did not hold at `t`.
    fn internal(self: *Translator, t: Tok) Error {
        return self.reject(error.Internal, t, "unresolved name (front-end invariant)");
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
                try self.uses.append(self.a, .{ .reg = r, .ty = ty.key, .at = t });
                return self.print("(.reg {d})", .{r});
            },
            .global => {
                // A global variable is a pointer to its value type in its own address space.
                const gi = switch (try self.symbol(t)) {
                    .global => |gi| gi,
                    .function => return self.reject(error.Unsupported, t, "function used as a value"),
                };
                const g = &self.mod.globals[gi];
                if (ty.kind != .ptr or ty.width != g.space or !try module.sameType(self.a, ty.mty.typed_ptr.pointee.*, g.vtype))
                    return self.reject(error.Malformed, t, "global operand type differs from its definition");
                return self.print("(.glob {d})", .{try self.globalIndex(gi)});
            },
            .word => {
                // A scalar `zeroinitializer` is the scalar zero, as LLVM prints it.
                if (eq(t.text, "zeroinitializer")) return switch (ty.kind) {
                    .int => self.print("(.int {d} 0)", .{ty.width}),
                    .f32, .bf16 => self.print("(.flt {s} 0)", .{ty.lean}),
                    .ptr => self.reject(error.Unsupported, t, "null pointer constant"),
                    else => self.print("(.zero {s})", .{ty.lean}),
                };
                if (eq(t.text, "poison")) return self.print("(.poison {s})", .{ty.lean});
                if (ty.kind == .int and ty.width == 1 and eq(t.text, "true")) return "(.int 1 1)";
                if (ty.kind == .int and ty.width == 1 and eq(t.text, "false")) return "(.int 1 0)";
                // `undef`: the interpreter refines it to poison, which fails wherever observed.
                if (eq(t.text, "undef")) return self.print("(.undef {s})", .{ty.lean});
                return self.reject(error.Unsupported, t, "constant outside the subset");
            },
            .int => {
                if (ty.kind != .int) return self.reject(error.BadLiteral, t, "integer constant for a non-integer type");
                const v = std.fmt.parseInt(i128, t.text, 10) catch return self.reject(error.Unsupported, t, "integer constant out of the type's range");
                const modulus = @as(i128, 1) << @intCast(ty.width);
                // LLVM truncates an out-of-range literal; llvmlean does not model that.
                if (v >= modulus or v < -@divExact(modulus, 2)) return self.reject(error.Unsupported, t, "integer constant out of the type's range");
                return self.print("(.int {d} {d})", .{ ty.width, if (v < 0) v + modulus else v });
            },
            .float => switch (ty.kind) {
                .f32 => return self.print("(.flt .f32 {d})", .{try self.floatBits(t, "float")}),
                .bf16 => return self.print("(.flt .bf16 {d})", .{try self.floatBits(t, "bfloat")}),
                else => return self.reject(error.BadLiteral, t, "float constant for a non-float type"),
            },
            else => return self.reject(error.BadLiteral, t, "bad operand"),
        }
    }

    /// A float literal's bits under the front end's literal rule (`module.floatLiteral`). NaN
    /// and over-wide hex literals are valid IR (LLVM mangles the latter) but outside the subset.
    fn floatBits(self: *Translator, t: Tok, kind: S) Error!u64 {
        return switch (module.floatLiteral(t, kind)) {
            .bits => |b| b,
            .nan => self.reject(error.Unsupported, t, "NaN constant"),
            .wide => self.reject(error.Unsupported, t, "hex float constant wider than its form"),
            .invalid => self.reject(error.BadLiteral, t, "float constant invalid for its type"),
        };
    }

    /// The Lean index of module global `gi`, translating it on first use.
    fn globalIndex(self: *Translator, gi: u32) Error!usize {
        for (self.globals.items, 0..) |g, i| if (g.index == gi) return i;
        try self.globals.append(self.a, .{ .index = gi, .lean = try self.translateGlobal(&self.mod.globals[gi]) });
        return self.globals.items.len - 1;
    }

    /// A referenced global must have the table's threadgroup form
    /// (`module.THREADGROUP_GLOBAL_PREFIX`): `internal unnamed_addr addrspace(3) global T undef,
    /// align N`. Lean starts threadgroup memory uninitialized and fails on a read before a write.
    fn translateGlobal(self: *Translator, g: *const module.GlobalVar) Error!S {
        if (g.prefix.len != module.THREADGROUP_GLOBAL_PREFIX.len) return self.reject(error.Unsupported, g.name, "global linkage");
        for (g.prefix, module.THREADGROUP_GLOBAL_PREFIX) |t, want| if (!t.is(.word, want)) return self.reject(error.Unsupported, t, "global linkage");
        if (g.space != 3) return self.reject(error.Unsupported, g.name, "global outside threadgroup memory");
        if (g.constant or g.externally_initialized) return self.reject(error.Unsupported, g.name, "constant or externally initialized global");
        var c: Cur = .{ .toks = g.ty };
        const ty = try self.valueTy(&c);
        if (g.init.len != 1 or !g.init[0].is(.word, "undef")) return self.reject(error.Unsupported, if (g.init.len > 0) g.init[0] else g.name, "threadgroup global with an initializer other than undef");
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
        if (c.peek()) |t| if (t.kind == .word and inList(t.text, &module.FAST_MATH_FLAGS)) return self.reject(error.FastMathFlag, t, t.text);
    }

    fn checkAttachments(self: *Translator, attach: []const module.Attach) Error!void {
        for (attach) |at| if (!inList(at.kind, &module.ATTACHMENTS)) return self.reject(error.Unsupported, at.node, "metadata kind");
    }

    /// The flags after an opcode: each must be in the row (`allowed`) and given once. Returns
    /// the Lean `IntFlags` text.
    fn flags(self: *Translator, c: *Cur, allowed: []const S) Error!S {
        var out: std.ArrayList(u8) = .empty;
        var seen: std.ArrayList(S) = .empty;
        while (c.peek()) |t| {
            if (t.kind != .word) break;
            if (inList(t.text, &module.FAST_MATH_FLAGS)) return self.reject(error.FastMathFlag, t, t.text);
            if (!inList(t.text, &ALL_FLAGS)) break;
            if (!inList(t.text, allowed)) return self.reject(error.Unsupported, t, "flag");
            if (inList(t.text, seen.items)) return self.reject(error.Unsupported, t, "flag given twice");
            try seen.append(self.a, t.text);
            c.i += 1;
            if (eq(t.text, "inbounds")) continue;
            if (out.items.len > 0) try out.appendSlice(self.a, ", ");
            try out.appendSlice(self.a, try self.print("{s} := true", .{t.text}));
        }
        if (out.items.len == 0) return "{}";
        return self.print("{{ {s} }}", .{out.items});
    }

    fn scalarInt(self: *Translator, at: ?Tok, ty: Ty) Error!void {
        if (ty.kind != .int) return self.reject(error.Unsupported, at, "integer operation on non-integer type");
    }

    fn scalarFloat(self: *Translator, at: ?Tok, ty: Ty) Error!void {
        if (ty.kind != .bf16 and ty.kind != .f32) return self.reject(error.Unsupported, at, "float operation on non-float type");
    }

    /// Through a typed pointer, the accessed type is the pointee (an LLVM 16 rule).
    fn checkPointee(self: *Translator, pty: Ty, accessed: Ty, at: Tok) Error!void {
        if (!try module.sameType(self.a, pty.mty.typed_ptr.pointee.*, accessed.mty)) return self.reject(error.Malformed, at, "accessed type differs from the pointer's pointee type");
    }

    fn twoOperands(self: *Translator, c: *Cur, ty: Ty) Error![2]S {
        const x = try self.parseValue(c, ty);
        try self.expectPunct(c, ',');
        return .{ x, try self.parseValue(c, ty) };
    }

    /// True if a cast from `src` to `dst` has the row's type relation.
    fn castFits(rule: module.CastRule, src: Ty, dst: Ty) bool {
        return switch (rule) {
            .int_ext => src.kind == .int and dst.kind == .int and dst.width > src.width,
            .int_trunc => src.kind == .int and dst.kind == .int and dst.width < src.width,
            .bf16_to_f32 => src.kind == .bf16 and dst.kind == .f32,
            .f32_to_bf16 => src.kind == .f32 and dst.kind == .bf16,
            .int_to_float => src.kind == .int and (dst.kind == .bf16 or dst.kind == .f32),
            .ptr_to_int => src.kind == .ptr and dst.kind == .int,
            .ptr_to_ptr => src.kind == .ptr and dst.kind == .ptr and src.width == dst.width,
            .none => false,
        };
    }

    /// Translates one non-terminator instruction to `(dest, Inst)` Lean text, by its row in
    /// `module.OPS`.
    fn translateInst(self: *Translator, inst: module.Inst) Error!S {
        try self.checkAttachments(inst.attach);
        var c: Cur = .{ .toks = inst.toks };
        const dest = if (inst.result) |r| try self.print("some {d}", .{try self.register(r)}) else "none";
        const uses_start = self.uses.items.len;
        var op_tok = try self.next(&c);
        // `tail call`: the marker belongs to the call's row (`module.Primitive.tail`).
        const tail = op_tok.is(.word, "tail");
        if (tail) {
            if (!c.isWord("call")) return self.reject(error.Unsupported, op_tok, "tail before an instruction other than call");
            op_tok = try self.next(&c);
        }
        const op = op_tok.text;
        const row = module.opRow(op) orelse return self.reject(error.Unsupported, op_tok, "instruction");
        // The result type; empty for an instruction without a value.
        var res_ty: S = "";
        const body: S = switch (row.rule) {
            .int_binary => blk: {
                const fl = try self.flags(&c, row.flags);
                const ty = try self.parseTy(&c);
                try self.scalarInt(op_tok, ty);
                const xy = try self.twoOperands(&c, ty);
                res_ty = ty.key;
                break :blk try self.print(".ibin .{s} {s} {d} {s} {s}", .{ op, fl, ty.width, xy[0], xy[1] });
            },
            .icmp => blk: {
                _ = try self.flags(&c, row.flags);
                const pred = try self.next(&c);
                if (pred.kind != .word or !inList(pred.text, &module.ICMP_PREDICATES)) return self.reject(error.Malformed, pred, "icmp predicate");
                const ty = try self.parseTy(&c);
                try self.scalarInt(op_tok, ty);
                const xy = try self.twoOperands(&c, ty);
                res_ty = "i1";
                break :blk try self.print(".icmp .{s} {s} {s} {s}", .{ pred.text, ty.lean, xy[0], xy[1] });
            },
            .float_binary => blk: {
                _ = try self.flags(&c, row.flags);
                const ty = try self.parseTy(&c);
                try self.scalarFloat(op_tok, ty);
                const xy = try self.twoOperands(&c, ty);
                res_ty = ty.key;
                break :blk try self.print(".fbin .{s} {s} {s} {s}", .{ op, ty.lean, xy[0], xy[1] });
            },
            .float_neg => blk: {
                _ = try self.flags(&c, row.flags);
                const ty = try self.parseTy(&c);
                try self.scalarFloat(op_tok, ty);
                res_ty = ty.key;
                break :blk try self.print(".fneg {s} {s}", .{ ty.lean, try self.parseValue(&c, ty) });
            },
            .cast => blk: {
                _ = try self.flags(&c, row.flags);
                const src = try self.valueTy(&c);
                const v = try self.parseValue(&c, src);
                try self.expectWord(&c, "to");
                const dst = try self.valueTy(&c);
                if (!castFits(row.cast, src, dst)) return self.reject(error.Unsupported, op_tok, "cast between types its row does not list");
                res_ty = dst.key;
                break :blk try self.print(".cast .{s} {s} {s} {s}", .{ op, src.lean, dst.lean, v });
            },
            .select => blk: {
                _ = try self.flags(&c, row.flags);
                const cty = try self.parseTy(&c);
                if (cty.kind != .int or cty.width != 1) return self.reject(error.Unsupported, op_tok, "select on a non-i1 condition");
                const cond = try self.parseValue(&c, cty);
                try self.expectPunct(&c, ',');
                const ty = try self.valueTy(&c);
                const x = try self.parseValue(&c, ty);
                try self.expectPunct(&c, ',');
                const ty2 = try self.parseTy(&c);
                if (!eq(ty.key, ty2.key)) return self.reject(error.Malformed, op_tok, "select arms of different types");
                res_ty = ty.key;
                break :blk try self.print(".select {s} {s} {s} {s}", .{ ty.lean, cond, x, try self.parseValue(&c, ty) });
            },
            .freeze => blk: {
                const ty = try self.valueTy(&c);
                res_ty = ty.key;
                break :blk try self.print(".freeze {s} {s}", .{ ty.lean, try self.parseValue(&c, ty) });
            },
            .alloca => blk: {
                const ty = try self.valueTy(&c);
                // `alloca T, align N`; an element count, an address space or no alignment is
                // outside the subset.
                if (!c.eatPunct(',') or !c.eatWord("align")) return self.reject(error.Unsupported, op_tok, "alloca without align, or with an element count");
                const al = try self.alignment(&c);
                // The result is a pointer to `T` in address space 0.
                const pointee = try self.a.create(module.Type);
                pointee.* = ty.mty;
                res_ty = try module.typeKey(self.a, .{ .typed_ptr = .{ .space = 0, .pointee = pointee } });
                break :blk try self.print(".alloca {s} {d}", .{ ty.lean, al });
            },
            .phi => blk: {
                _ = try self.flags(&c, row.flags);
                const ty = try self.valueTy(&c);
                var inc: std.ArrayList(u8) = .empty;
                var entries: std.ArrayList(PhiEntry) = .empty;
                while (true) {
                    try self.expectPunct(&c, '[');
                    const v = try self.parseValue(&c, ty);
                    try self.expectPunct(&c, ',');
                    const b = try self.labelName(&c);
                    try self.expectPunct(&c, ']');
                    if (inc.items.len > 0) try inc.appendSlice(self.a, ", ");
                    try inc.appendSlice(self.a, try self.print("({s}, {d})", .{ v, b }));
                    try entries.append(self.a, .{ .value = v, .block = b });
                    if (!c.eatPunct(',')) break;
                }
                try self.phis.append(self.a, .{ .block = self.cur_block, .at = op_tok, .entries = entries.items });
                res_ty = ty.key;
                break :blk try self.print(".phi {s} [{s}]", .{ ty.lean, inc.items });
            },
            .load => blk: {
                if (c.isWord("volatile") or c.isWord("atomic")) return self.reject(error.Unsupported, op_tok, "volatile or atomic load");
                const ty = try self.valueTy(&c);
                try self.expectPunct(&c, ',');
                const pty = try self.parseTy(&c);
                if (pty.kind != .ptr) return self.reject(error.Malformed, op_tok, "load through a non-pointer");
                try self.checkPointee(pty, ty, op_tok);
                const p = try self.parseValue(&c, pty);
                if (!c.eatPunct(',') or !c.eatWord("align")) return self.reject(error.Unsupported, op_tok, "load without align");
                res_ty = ty.key;
                break :blk try self.print(".load {s} {s} {d}", .{ ty.lean, p, try self.alignment(&c) });
            },
            .store => blk: {
                if (c.isWord("volatile") or c.isWord("atomic")) return self.reject(error.Unsupported, op_tok, "volatile or atomic store");
                const ty = try self.valueTy(&c);
                if (ty.kind == .ptr) return self.reject(error.Unsupported, op_tok, "store of a pointer");
                const v = try self.parseValue(&c, ty);
                try self.expectPunct(&c, ',');
                const pty = try self.parseTy(&c);
                if (pty.kind != .ptr) return self.reject(error.Malformed, op_tok, "store through a non-pointer");
                try self.checkPointee(pty, ty, op_tok);
                const p = try self.parseValue(&c, pty);
                if (!c.eatPunct(',') or !c.eatWord("align")) return self.reject(error.Unsupported, op_tok, "store without align");
                break :blk try self.print(".store {s} {s} {s} {d}", .{ ty.lean, v, p, try self.alignment(&c) });
            },
            .gep => blk: {
                const inbounds = c.isWord("inbounds");
                _ = try self.flags(&c, row.flags);
                const src = try self.valueTy(&c);
                try self.expectPunct(&c, ',');
                const pty = try self.parseTy(&c);
                if (pty.kind != .ptr) return self.reject(error.Unsupported, op_tok, "vector getelementptr");
                try self.checkPointee(pty, src, op_tok);
                const base = try self.parseValue(&c, pty);
                // The indexed type: the first index keeps `src`; each later one steps into an
                // element, or into a struct field given by an `i32` constant.
                var cur: module.Type = src.mty;
                var first = true;
                var idx: std.ArrayList(u8) = .empty;
                while (c.eatPunct(',')) {
                    const ity = try self.parseTy(&c);
                    try self.scalarInt(op_tok, ity);
                    const itok = c.peek();
                    const v = try self.parseValue(&c, ity);
                    if (!first) {
                        const agg: module.Type = if (cur == .named) self.mod.types.get(cur.named) orelse return self.internal(op_tok) else cur;
                        cur = switch (agg) {
                            .array => |g| g.elem.*,
                            .vector => |g| g.elem.*,
                            .structure => |s| field: {
                                const k = if (itok != null and itok.?.kind == .int and ity.width == 32) std.fmt.parseInt(u32, itok.?.text, 10) catch null else null;
                                const fi = k orelse return self.reject(error.Malformed, itok, "struct index that is not an i32 constant");
                                if (fi >= s.fields.len) return self.reject(error.Malformed, itok, "struct index out of range");
                                break :field s.fields[fi];
                            },
                            else => return self.reject(error.Malformed, itok, "getelementptr index into a non-aggregate"),
                        };
                    }
                    first = false;
                    if (idx.items.len > 0) try idx.appendSlice(self.a, ", ");
                    try idx.appendSlice(self.a, try self.print("({s}, {s})", .{ ity.lean, v }));
                }
                // The result points to the indexed type, in the base's address space.
                const pointee = try self.a.create(module.Type);
                pointee.* = cur;
                res_ty = try module.typeKey(self.a, .{ .typed_ptr = .{ .space = pty.width, .pointee = pointee } });
                break :blk try self.print(".gep {s} {s} {s} [{s}]", .{ leanBool(inbounds), src.lean, base, idx.items });
            },
            .extractelement => blk: {
                const vty = try self.parseTy(&c);
                if (vty.kind != .vec) return self.reject(error.Malformed, op_tok, "extractelement from a non-vector");
                const v = try self.parseValue(&c, vty);
                try self.expectPunct(&c, ',');
                const ity = try self.parseTy(&c);
                try self.scalarInt(op_tok, ity);
                res_ty = try module.typeKey(self.a, vty.mty.vector.elem.*);
                break :blk try self.print(".extract {s} {s} {s}", .{ vty.lean, v, try self.parseValue(&c, ity) });
            },
            .insertelement => blk: {
                const vty = try self.parseTy(&c);
                if (vty.kind != .vec) return self.reject(error.Malformed, op_tok, "insertelement into a non-vector");
                const v = try self.parseValue(&c, vty);
                try self.expectPunct(&c, ',');
                const ety = try self.parseTy(&c);
                if (!try module.sameType(self.a, ety.mty, vty.mty.vector.elem.*)) return self.reject(error.Malformed, op_tok, "inserted element of another type");
                const x = try self.parseValue(&c, ety);
                try self.expectPunct(&c, ',');
                const ity = try self.parseTy(&c);
                try self.scalarInt(op_tok, ity);
                res_ty = vty.key;
                break :blk try self.print(".insert {s} {s} {s} {s}", .{ vty.lean, v, x, try self.parseValue(&c, ity) });
            },
            .call => try self.translateCall(&c, tail, &res_ty),
            .br, .ret, .unreachable_ => return self.reject(error.Malformed, op_tok, "terminator before the end of a block"),
        };
        if (!c.atEnd()) return self.reject(error.Unsupported, c.peek(), "trailing operands");
        if (inst.result) |r| {
            if (res_ty.len == 0 or eq(res_ty, "void")) return self.reject(error.Malformed, r, "a result name on an instruction without a value");
            const reg = try self.register(r);
            try self.def_tys.put(self.a, reg, res_ty);
            // Only a phi may use its own result (LLVM verifier).
            if (row.rule != .phi) for (self.uses.items[uses_start..]) |u| {
                if (u.reg == reg) return self.reject(error.Malformed, u.at, "an instruction other than phi uses its own result");
            };
        }
        return self.print("({s}, {s})", .{ dest, body });
    }

    /// The attribute set of `toks` (`module.attrSet`); a repeated attribute is `Unsupported`.
    fn attrSet(self: *Translator, toks: []const Tok, at: Tok) Error!module.AttrSet {
        return module.attrSet(self.a, self.mod, toks) catch |e| switch (e) {
            error.OutOfMemory => error.OutOfMemory,
            else => self.reject(error.Unsupported, at, "attribute list outside the table (repeated or unknown form)"),
        };
    }

    /// True if `toks` is exactly the attribute words `want`, in any order.
    fn exactAttrs(self: *Translator, toks: []const Tok, want: []const S, at: Tok) Error!bool {
        const set = try self.attrSet(toks, at);
        return set.words.len == 0 and try module.sameSet(self.a, set.attrs, want);
    }

    /// A call is a primitive (`module.PRIMITIVES`) only for a direct `@name` that the module
    /// declares, not defines, with the row's exact form at the declaration and at the call site.
    fn translateCall(self: *Translator, c: *Cur, tail: bool, res_ty: *S) Error!S {
        try self.rejectFastMath(c);
        if (c.peek()) |t| if (t.kind == .word and !module.isTypeWord(t.text)) return self.reject(error.Unsupported, t, "call with a calling convention or return attribute");
        // The return type, or an explicit function type `R (P, ...)`.
        const at = c.peek();
        const cty = try self.parseType(c);
        var fn_params: ?[]const module.Type = null;
        var ret_m = cty;
        if (cty == .function) {
            if (cty.function.varargs) return self.reject(error.UnknownCallee, at, "varargs call");
            fn_params = cty.function.params;
            ret_m = cty.function.ret.*;
        }
        const ret = try self.tyOf(ret_m, at);
        const name = try self.next(c);
        if (name.kind != .global) return self.reject(error.UnknownCallee, name, "indirect call or constant-expression callee");
        const decl = switch (try self.symbol(name)) {
            .function => |i| &self.mod.functions[i],
            .global => return self.reject(error.UnknownCallee, name, "call through a global variable"),
        };
        const prim = module.primitive(decl.ident) orelse return self.reject(error.UnknownCallee, name, name.text);
        if (decl.defined) return self.reject(error.UnknownCallee, name, "callee is defined in the module, not a primitive");
        try self.checkDeclaration(decl, prim, name);
        if (tail != prim.tail) return self.reject(error.Unsupported, name, "tail marker not the primitive's");
        if (!eq(ret.key, prim.ret)) return self.reject(error.Unsupported, name, "call return type is not the primitive's");
        if (fn_params) |ps| if (ps.len != prim.params.len or for (ps, prim.params) |p, want| {
            if (!eq(try module.typeKey(self.a, p), want.ty)) break true;
        } else false) return self.reject(error.Unsupported, name, "call function type is not the primitive's");
        try self.expectPunct(c, '(');
        var args: std.ArrayList(u8) = .empty;
        var n: usize = 0;
        if (!c.eatPunct(')')) while (true) : (n += 1) {
            const ty = try self.parseTy(c);
            if (n >= prim.params.len or !eq(ty.key, prim.params[n].ty)) return self.reject(error.Unsupported, name, "call argument type is not the primitive's");
            // The argument's attributes: exactly the row's.
            const attr_start = c.i;
            while (c.peek()) |t| {
                if (t.kind != .word) break;
                c.i += 1;
            }
            if (!try self.exactAttrs(c.toks[attr_start..c.i], prim.params[n].call, name)) return self.reject(error.Unsupported, name, "call argument attributes are not the primitive's");
            if (args.items.len > 0) try args.appendSlice(self.a, ", ");
            try args.appendSlice(self.a, try self.parseValue(c, ty));
            if (c.eatPunct(')')) {
                n += 1;
                break;
            }
            try self.expectPunct(c, ',');
        };
        if (n != prim.params.len) return self.reject(error.Unsupported, name, "call argument count is not the primitive's");
        // The call site's attributes: everything after the arguments.
        const site = c.toks[c.i..];
        c.i = c.toks.len;
        if (!try self.exactAttrs(site, prim.call, name)) return self.reject(error.Unsupported, name, "call site attributes are not the primitive's");
        res_ty.* = prim.ret;
        return self.print(".call {s} [{s}]", .{ prim.lean, args.items });
    }

    /// The declaration of a primitive: no linkage, return attribute or calling convention, no
    /// varargs, and exactly the row's parameters, `unnamed_addr` word and attributes.
    fn checkDeclaration(self: *Translator, decl: *const module.Function, prim: module.Primitive, name: Tok) Error!void {
        if (decl.prefix.len != 0 or decl.varargs) return self.reject(error.Unsupported, name, "callee declaration is not a plain declaration");
        if (decl.ret.len != 1 or !eq(decl.ret[0].text, prim.ret)) return self.reject(error.Unsupported, name, "callee declaration return is not the primitive's");
        if (decl.params.len != prim.params.len) return self.reject(error.Unsupported, name, "callee declaration type is not the primitive's");
        for (decl.params, prim.params) |p, want| {
            var c: Cur = .{ .toks = p.ty };
            const ty = try self.parseTy(&c);
            if (!eq(ty.key, want.ty) or !try self.exactAttrs(p.ty[c.i..], want.decl, name)) return self.reject(error.Unsupported, name, "callee declaration parameter is not the primitive's");
        }
        const set = try self.attrSet(decl.post, name);
        const words_ok = if (prim.unnamed_addr.len == 0) set.words.len == 0 else set.words.len == 1 and eq(set.words[0], prim.unnamed_addr);
        if (!words_ok or !try module.sameSet(self.a, set.attrs, prim.decl)) return self.reject(error.Unsupported, name, "callee declaration attributes are not the primitive's");
        if (decl.attach.len != 0) return self.reject(error.Unsupported, name, "callee declaration with metadata");
    }

    fn translateTerm(self: *Translator, inst: module.Inst) Error!S {
        try self.checkAttachments(inst.attach);
        if (inst.result) |r| return self.reject(error.Unsupported, r, "terminator with a result");
        var c: Cur = .{ .toks = inst.toks };
        const op = try self.next(&c);
        const row = module.opRow(op.text) orelse return self.reject(error.Unsupported, op, "terminator");
        const out: S = switch (row.rule) {
            .br => blk: {
                if (c.isWord("label")) {
                    const t = try self.label(&c);
                    try self.edges.append(self.a, .{ self.cur_block, t });
                    break :blk try self.print(".br {d}", .{t});
                }
                const cty = try self.parseTy(&c);
                if (cty.kind != .int or cty.width != 1) return self.reject(error.Malformed, op, "branch on a non-i1 value");
                const cond = try self.parseValue(&c, cty);
                try self.expectPunct(&c, ',');
                const t = try self.label(&c);
                try self.expectPunct(&c, ',');
                const e = try self.label(&c);
                try self.edges.appendSlice(self.a, &.{ .{ self.cur_block, t }, .{ self.cur_block, e } });
                break :blk try self.print(".condbr {s} {d} {d}", .{ cond, t, e });
            },
            .ret => blk: {
                if (!c.eatWord("void")) return self.reject(error.Unsupported, op, "ret with a value");
                break :blk ".retVoid";
            },
            .unreachable_ => ".unreachable",
            else => return self.reject(error.Unsupported, op, "terminator"),
        };
        if (!c.atEnd()) return self.reject(error.Unsupported, c.peek(), "trailing operands");
        return out;
    }

    /// The kernel header: no linkage, `void`, one attribute of each row of `module.KERNEL_ATTRS`
    /// (or of `module.KERNEL_ATTRS_STORE_ONLY`, see `checkStoreOnly`), and the table's parameter
    /// attributes, each once.
    fn translateParams(self: *Translator, out: *std.ArrayList(u8)) Error!void {
        const f = self.func;
        if (f.prefix.len != 0) return self.reject(error.Unsupported, f.prefix[0], "linkage or visibility");
        if (f.ret.len != 1 or !f.ret[0].is(.word, "void")) return self.reject(error.Unsupported, f.name, "kernel with a return value or return attribute");
        if (f.varargs) return self.reject(error.Unsupported, f.name, "varargs kernel");
        for (f.params, 0..) |p, i| {
            var c: Cur = .{ .toks = p.ty };
            const ty = try self.valueTy(&c);
            try self.def_tys.put(self.a, @intCast(i), ty.key);
            const allowed: []const S = switch (ty.kind) {
                .ptr => &module.KERNEL_PTR_PARAM_ATTRS,
                .int => &module.KERNEL_INT_PARAM_ATTRS,
                else => &.{},
            };
            var seen: std.ArrayList(S) = .empty;
            var attrs: std.ArrayList(u8) = .empty;
            while (c.peek()) |t| {
                c.i += 1;
                const key = switch (t.kind) {
                    .word => t.text,
                    .string => try self.print("\"{s}\"", .{lex.unescape(self.a, t.text) catch return self.reject(error.Malformed, t, "bad string")}),
                    else => return self.reject(error.Unsupported, t, "parameter attribute"),
                };
                if (!inList(key, allowed)) return self.reject(error.Unsupported, t, "parameter attribute");
                if (inList(key, seen.items)) return self.reject(error.Unsupported, t, "parameter attribute given twice");
                try seen.append(self.a, key);
                if (eq(key, "align")) {
                    try attrs.appendSlice(self.a, try self.print(", align := some {d}", .{try self.alignment(&c)}));
                } else if (eq(key, "dereferenceable")) {
                    try self.expectPunct(&c, '(');
                    const n = c.uint() catch return self.reject(error.Malformed, t, "dereferenceable size");
                    try attrs.appendSlice(self.a, try self.print(", deref := some {d}", .{n}));
                    try self.expectPunct(&c, ')');
                } else if (eq(key, "readonly") or eq(key, "writeonly") or eq(key, "nocapture")) {
                    try attrs.appendSlice(self.a, try self.print(", {s} := true", .{key}));
                }
            }
            if (out.items.len > 0) try out.appendSlice(self.a, ",\n    ");
            try out.appendSlice(self.a, try self.print("{{ ty := {s}{s} }}", .{ ty.lean, attrs.items }));
        }
        const set = try self.attrSet(f.post, f.name);
        if (set.words.len != 1 or !eq(set.words[0], module.KERNEL_UNNAMED_ADDR))
            return self.reject(error.Unsupported, f.name, "kernel attributes are not the table's");
        if (!try module.matchesRows(self.a, set.attrs, &module.KERNEL_ATTRS)) {
            if (!try module.matchesRows(self.a, set.attrs, &module.KERNEL_ATTRS_STORE_ONLY))
                return self.reject(error.Unsupported, f.name, "kernel attributes are not the table's");
            try self.checkStoreOnly();
        }
        try self.checkAttachments(f.attach);
    }

    /// The body of a kernel with the store-only attribute set (`module.KERNEL_ATTRS_STORE_ONLY`)
    /// has no `load`, `call`, `alloca` or global operand, so each attribute is true by form.
    /// Every call the translator accepts names a global callee (indirect calls are refused), so
    /// the global-operand condition already covers calls; the `call` condition is defense in
    /// depth.
    fn checkStoreOnly(self: *Translator) Error!void {
        for (self.func.blocks) |b| for (b.insts) |inst| for (inst.toks) |t| {
            if (t.kind == .global or t.is(.word, "load") or t.is(.word, "call") or t.is(.word, "alloca"))
                return self.reject(error.Unsupported, t, "store-only kernel attributes on a body that loads, calls, allocates or names a global");
        };
    }

    /// Every named metadata of the module is one the table lists (`module.NAMED_METADATA`), and
    /// `air.compile_options` is exactly the table's set.
    fn checkNamedMetadata(self: *Translator) Error!void {
        var it = self.mod.named_md.iterator();
        while (it.next()) |e| if (!inList(e.key_ptr.*, &module.NAMED_METADATA)) return self.reject(error.Unsupported, self.func.name, "named metadata outside the table");
        var opts: std.ArrayList(S) = .empty;
        for (self.mod.named_md.get("air.compile_options") orelse &.{}) |r| {
            const n = try self.mdNode(&.{r});
            if (n.elems.len != 1) return self.reject(error.Unsupported, r, "air.compile_options entry");
            try opts.append(self.a, mdString(self.a, n.elems[0]) orelse return self.reject(error.Unsupported, r, "air.compile_options entry"));
        }
        std.mem.sort(S, opts.items, {}, struct {
            fn f(_: void, x: S, y: S) bool {
                return std.mem.lessThan(u8, x, y);
            }
        }.f);
        if (!try module.sameSet(self.a, opts.items, &module.AIR_COMPILE_OPTIONS)) return self.reject(error.Unsupported, self.func.name, "air.compile_options other than the table's");
    }

    /// The Lean lists of the kernel binding: `binds`, `argNames`, `argTypes`, `argFields`, and
    /// `maxThreads` (`air.max_work_group_size`, `none` when the entry declares none).
    const Binds = struct { binds: S = "", names: S = "", types: S = "", fields: S = "", max_threads: S = "none" };

    /// One argument's binding and description: its `Bind`, `air.arg_name`, `air.arg_type_name`,
    /// and its `air.struct_type_info` members (`[]` for a non-struct argument).
    const ArgOut = struct { bind: S = "", name: S = "", ty: S = "", fields: S = "[]" };

    /// The kernel binding of the translated function, from `!air.kernel` (all its lines merged
    /// by the front end): one `Bind` per parameter, with the argument's name, type name and
    /// struct members. Field 0 of an entry names its function through the symbol table. A
    /// function without an entry has no binding (`#[]`), and a launch of it fails. Two entries,
    /// a missing or repeated parameter, or a form the table does not list fails.
    fn translateBinds(self: *Translator) Error!Binds {
        const refs = self.mod.named_md.get("air.kernel") orelse return .{};
        var entry: ?module.MdNode = null;
        for (refs) |r| {
            const node = self.mod.node(r) orelse return self.internal(r);
            if (node.elems.len < 3) return self.reject(error.Malformed, r, "!air.kernel entry with fewer than 3 fields");
            const f0 = node.elems[0];
            const callee = f0[f0.len - 1];
            if (callee.kind != .global) return self.reject(error.Malformed, r, "!air.kernel entry that does not start with a function");
            const fi = switch (try self.symbol(callee)) {
                .function => |i| i,
                .global => return self.reject(error.Malformed, callee, "!air.kernel entry that names a global variable"),
            };
            if (&self.mod.functions[fi] != self.func) continue;
            try self.checkKernelRef(f0[0 .. f0.len - 1], callee);
            if (entry != null) return self.reject(error.Unsupported, r, "two !air.kernel entries for one function");
            entry = node;
        }
        const node = entry orelse return .{};
        const outs = try self.mdNode(node.elems[1]);
        if (outs.elems.len != 0) return self.reject(error.Unsupported, node.elems[1][0], "kernel with outputs or attributes");
        var max_threads: ?usize = null;
        for (node.elems[3..]) |extra| {
            const e = try self.mdNode(extra);
            const key = if (e.elems.len == 2) mdString(self.a, e.elems[0]) else null;
            if (key == null or !inList(key.?, &module.AIR_KERNEL_FIELDS)) return self.reject(error.Unsupported, extra[0], "kernel metadata field");
            // The only listed field: `air.max_work_group_size`, once, a positive `i32`.
            if (max_threads != null) return self.reject(error.Malformed, extra[0], "kernel metadata field repeated");
            const v = try self.mdInt(e.elems[1]);
            if (v == 0) return self.reject(error.Malformed, extra[0], "air.max_work_group_size of zero");
            max_threads = v;
        }
        const args = try self.mdNode(node.elems[2]);
        const n = self.func.params.len;
        if (args.elems.len != n) return self.reject(error.Malformed, node.elems[2][0], "!air.kernel argument count");
        const out = try self.a.alloc(ArgOut, n);
        @memset(out, .{});
        for (args.elems) |ref| {
            const f = try self.mdNode(ref);
            if (f.elems.len < 2) return self.reject(error.Malformed, ref[0], "argument node");
            const idx = try self.mdInt(f.elems[0]);
            if (idx >= n or out[idx].bind.len != 0) return self.reject(error.Malformed, ref[0], "argument index missing or repeated");
            var pc: Cur = .{ .toks = self.func.params[idx].ty };
            out[idx] = try self.translateBind(f.elems[1..], try self.parseTy(&pc), ref[0]);
        }
        var res: [4]std.ArrayList(u8) = .{ .empty, .empty, .empty, .empty };
        for (out, 0..) |o, i| {
            const parts = [4]S{ o.bind, try self.print("{f}", .{leanStr(o.name)}), try self.print("{f}", .{leanStr(o.ty)}), o.fields };
            for (&res, parts) |*r, p| {
                if (i > 0) try r.appendSlice(self.a, ", ");
                try r.appendSlice(self.a, p);
            }
        }
        const mt = if (max_threads) |m| try self.print("(some {d})", .{m}) else "none";
        return .{ .binds = res[0].items, .names = res[1].items, .types = res[2].items, .fields = res[3].items, .max_threads = mt };
    }

    /// The members of an `air.struct_type_info` node: groups of `i32 offset, i32 size, i32 count,
    /// !"type", !"name"` (`count` 0 for a scalar member, else an array of `count` elements of
    /// `size` bytes), in increasing offset order, not overlapping, and inside `air.arg_type_size`
    /// when given. Any other form is malformed.
    fn structFields(self: *Translator, node: module.MdNode, type_size: ?usize, at: Tok) Error!S {
        const e = node.elems;
        if (e.len == 0 or e.len % 5 != 0) return self.reject(error.Malformed, at, "air.struct_type_info is not groups of five fields");
        var text: std.ArrayList(u8) = .empty;
        var end: usize = 0;
        var k: usize = 0;
        while (k < e.len) : (k += 5) {
            const off = try self.mdInt(e[k]);
            const size = try self.mdInt(e[k + 1]);
            const count = try self.mdInt(e[k + 2]);
            const ty = mdString(self.a, e[k + 3]) orelse return self.reject(error.Malformed, at, "struct member type name is not a string");
            const name = mdString(self.a, e[k + 4]) orelse return self.reject(error.Malformed, at, "struct member name is not a string");
            if (size == 0 or off < end) return self.reject(error.Malformed, at, "struct members overlap, are out of order or have no size");
            end = off + size * @max(count, 1);
            if (text.items.len > 0) try text.appendSlice(self.a, ", ");
            try text.appendSlice(self.a, try self.print("{{ offset := {d}, size := {d}, count := {d}, ty := {f}, name := {f} }}", .{ off, size, count, leanStr(ty), leanStr(name) }));
        }
        if (type_size) |ts| if (end > ts) return self.reject(error.Malformed, at, "struct members extend past air.arg_type_size");
        return self.print("[{s}]", .{text.items});
    }

    /// Field 0's type: a pointer to the kernel's own function type, `void (P, ...)*`.
    fn checkKernelRef(self: *Translator, ty: []const Tok, at: Tok) Error!void {
        var c: Cur = .{ .toks = ty };
        const got = try module.typeKey(self.a, try self.parseType(&c));
        var want: std.ArrayList(u8) = .empty;
        try want.appendSlice(self.a, "void (");
        for (0..self.func.params.len) |i| {
            if (i > 0) try want.appendSlice(self.a, ", ");
            try want.appendSlice(self.a, self.def_tys.get(@intCast(i)).?);
        }
        try want.appendSlice(self.a, ")*");
        if (!c.atEnd() or !eq(got, want.items)) return self.reject(error.Malformed, at, "!air.kernel function type differs from the kernel's");
    }

    /// The node an element `!N` refers to.
    fn mdNode(self: *Translator, elem: []const Tok) Error!module.MdNode {
        if (elem.len != 1) return self.reject(error.Malformed, elem[0], "expected a metadata reference");
        return self.mod.node(elem[0]) orelse self.reject(error.Malformed, elem[0], "expected a metadata reference");
    }

    /// The value of an element `i32 N`.
    fn mdInt(self: *Translator, elem: []const Tok) Error!usize {
        if (elem.len != 2 or !elem[0].is(.word, "i32") or elem[1].kind != .int or elem[1].text[0] == '-') return self.reject(error.Malformed, elem[0], "expected an i32 metadata value");
        return std.fmt.parseInt(usize, elem[1].text, 10) catch self.reject(error.Malformed, elem[1], "expected an i32 metadata value");
    }

    /// The number of values key `k` takes in `keys`, or null for a key the table does not list.
    fn keyArity(keys: anytype, k: S) ?u8 {
        for (keys) |e| if (eq(e[0], k)) return e[1];
        return null;
    }

    /// Sets a name-like value (`air.arg_name`, `air.arg_type_name`) once; a repeat is malformed.
    fn once(self: *Translator, slot: *?S, v: S, at: Tok) Error!void {
        if (slot.* != null) return self.reject(error.Malformed, at, "argument metadata key repeated");
        slot.* = v;
    }

    /// One parameter's binding from its argument node fields (after the index), by the table's
    /// builtin and buffer forms (`module.AIR_BUILTINS`, `AIR_BUILTIN_KEYS`, `AIR_BUFFER_KEYS`).
    /// Every argument has exactly one `air.arg_name` and one `air.arg_type_name`.
    fn translateBind(self: *Translator, f: []const []const Tok, ty: Ty, at: Tok) Error!ArgOut {
        const kind = mdString(self.a, f[0]) orelse return self.reject(error.Malformed, at, "argument kind is not a string");
        var name: ?S = null;
        var type_name: ?S = null;
        for (module.AIR_BUILTINS) |b| {
            if (!eq(kind, b[0])) continue;
            if (ty.kind != .int or ty.width != 32) return self.reject(error.Unsupported, at, "builtin that is not a scalar uint");
            var i: usize = 1;
            while (i < f.len) {
                const k = mdString(self.a, f[i]) orelse return self.reject(error.Malformed, at, "argument metadata key is not a string");
                const arity = keyArity(module.AIR_BUILTIN_KEYS, k) orelse return self.reject(error.Unsupported, at, "argument metadata key");
                if (i + arity >= f.len) return self.reject(error.Malformed, at, "argument metadata key without its value");
                if (arity == 1 and mdString(self.a, f[i + 1]) == null) return self.reject(error.Malformed, at, "argument metadata value is not a string");
                if (eq(k, "air.arg_type_name")) {
                    if (!eq(mdString(self.a, f[i + 1]).?, "uint")) return self.reject(error.Unsupported, at, "builtin that is not a scalar uint");
                    try self.once(&type_name, "uint", at);
                } else if (eq(k, "air.arg_name")) try self.once(&name, mdString(self.a, f[i + 1]).?, at);
                i += 1 + arity;
            }
            if (type_name == null) return self.reject(error.Malformed, at, "builtin without air.arg_type_name");
            const n = name orelse return self.reject(error.Malformed, at, "argument without air.arg_name");
            return .{ .bind = b[1], .name = n, .ty = "uint" };
        }
        if (!eq(kind, "air.buffer")) return self.reject(error.Unsupported, at, "argument kind");
        if (ty.kind != .ptr) return self.reject(error.Malformed, at, "buffer metadata on a non-pointer parameter");
        var slot: ?usize = null;
        var space: ?usize = null;
        var access: ?S = null;
        var type_size: ?usize = null;
        var info: ?module.MdNode = null;
        var i: usize = 1;
        while (i < f.len) {
            const k = mdString(self.a, f[i]) orelse return self.reject(error.Malformed, at, "argument metadata key is not a string");
            const arity = keyArity(module.AIR_BUFFER_KEYS, k) orelse return self.reject(error.Unsupported, at, "argument metadata key");
            if (i + arity >= f.len) return self.reject(error.Malformed, at, "argument metadata key without its value");
            const vals = f[i + 1 .. i + 1 + arity];
            if (eq(k, "air.location_index")) {
                slot = try self.mdInt(vals[0]);
                if (try self.mdInt(vals[1]) != 1) return self.reject(error.Unsupported, at, "buffer array");
            } else if (eq(k, "air.address_space")) {
                space = try self.mdInt(vals[0]);
            } else if (arity == 0) {
                if (access != null) return self.reject(error.Malformed, at, "two buffer access modes");
                access = if (eq(k, "air.read")) ".read" else if (eq(k, "air.write")) ".write" else ".readWrite";
            } else if (eq(k, "air.arg_type_name") or eq(k, "air.arg_name")) {
                const v = mdString(self.a, vals[0]) orelse return self.reject(error.Malformed, at, "argument name is not a string");
                try self.once(if (eq(k, "air.arg_name")) &name else &type_name, v, at);
            } else if (eq(k, "air.struct_type_info")) {
                if (info != null) return self.reject(error.Malformed, at, "argument metadata key repeated");
                info = try self.mdNode(vals[0]);
            } else if (eq(k, "air.arg_type_size")) {
                if (type_size != null) return self.reject(error.Malformed, at, "argument metadata key repeated");
                type_size = try self.mdInt(vals[0]);
            } else _ = try self.mdInt(vals[0]);
            i += 1 + arity;
        }
        const s = slot orelse return self.reject(error.Malformed, at, "buffer without air.location_index");
        const as = space orelse return self.reject(error.Malformed, at, "buffer without air.address_space");
        const acc = access orelse return self.reject(error.Malformed, at, "buffer without an access mode");
        if (as != ty.width) return self.reject(error.Malformed, at, "buffer address space differs from the parameter type");
        const n = name orelse return self.reject(error.Malformed, at, "argument without air.arg_name");
        const tn = type_name orelse return self.reject(error.Malformed, at, "buffer without air.arg_type_name");
        const fields = if (info) |nd| try self.structFields(nd, type_size, at) else "[]";
        return .{ .bind = try self.print("(.buffer {d} {d} {s})", .{ s, as, acc }), .name = n, .ty = tn, .fields = fields };
    }

    /// LLVM's phi rules: the incoming blocks of each phi are its block's predecessor edges, as a
    /// multiset (a conditional branch with both targets equal is two edges), and entries for one
    /// predecessor carry one value.
    fn checkPhis(self: *Translator) Error!void {
        for (self.phis.items) |phi| {
            var preds: std.ArrayList(u32) = .empty;
            for (self.edges.items) |e| if (e[1] == phi.block) try preds.append(self.a, e[0]);
            var incoming: std.ArrayList(u32) = .empty;
            for (phi.entries) |e| try incoming.append(self.a, e.block);
            std.mem.sort(u32, preds.items, {}, std.sort.asc(u32));
            std.mem.sort(u32, incoming.items, {}, std.sort.asc(u32));
            if (!std.mem.eql(u32, preds.items, incoming.items)) return self.reject(error.Malformed, phi.at, "phi entries do not match the block's predecessors");
            for (phi.entries, 0..) |x, i| for (phi.entries[i + 1 ..]) |y| {
                if (x.block == y.block and !eq(x.value, y.value)) return self.reject(error.Malformed, phi.at, "phi has different values for one predecessor");
            };
        }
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
        try self.checkNamedMetadata();
        var params: std.ArrayList(u8) = .empty;
        try self.translateParams(&params);

        var names: std.ArrayList(u8) = .empty;
        for (f.params) |p| {
            if (names.items.len > 0) try names.appendSlice(self.a, ", ");
            try names.appendSlice(self.a, try self.print("{f}", .{leanStr(try self.displayName('%', p.name.?))}));
        }
        var blocks: std.ArrayList(u8) = .empty;
        for (f.blocks, 0..) |b, bi| {
            self.cur_block = @intCast(bi);
            var insts: std.ArrayList(u8) = .empty;
            const lbl = if (b.label) |l| try self.displayName('%', l) else try self.print("%{d}", .{f.entry_number.?});
            // The front end ends every block with its only terminator.
            var past_phis = false;
            for (b.insts, 0..) |inst, ii| {
                self.fail.loc = inst.loc;
                if (inst.result) |r| {
                    if (names.items.len > 0) try names.appendSlice(self.a, ", ");
                    try names.appendSlice(self.a, try self.print("{f}", .{leanStr(try self.displayName('%', r))}));
                }
                // Phis come first in a block (LLVM verifier).
                if (inst.toks[0].is(.word, "phi")) {
                    if (past_phis) return self.reject(error.Malformed, inst.toks[0], "phi after a non-phi instruction");
                } else past_phis = true;
                if (ii + 1 == b.insts.len) {
                    const term = try self.translateTerm(inst);
                    if (blocks.items.len > 0) try blocks.appendSlice(self.a, ",\n    ");
                    try blocks.appendSlice(self.a, try self.print("{{ label := {f}, insts := #[{s}], term := {s} }}", .{ leanStr(lbl), insts.items, term }));
                } else {
                    if (insts.items.len > 0) try insts.appendSlice(self.a, ",\n        ");
                    try insts.appendSlice(self.a, try self.translateInst(inst));
                }
            }
        }
        self.fail.loc = .{};
        try self.checkPhis();
        // Every register operand has the type of its definition (an LLVM verifier rule).
        for (self.uses.items) |u| {
            const def = self.def_tys.get(u.reg) orelse return self.reject(error.Internal, u.at, "register without a definition (front-end invariant)");
            if (!eq(def, u.ty)) return self.reject(error.Malformed, u.at, "operand type differs from its definition");
        }
        const layout = try self.translateLayout();
        const binds = try self.translateBinds();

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
            \\  binds := #[{s}]
            \\  argNames := #[{s}]
            \\  argTypes := #[{s}]
            \\  argFields := #[{s}]
            \\  maxThreads := {s}
            \\  globals := #[{s}]
            \\  regNames := #[{s}]
            \\  blocks := #[
            \\    {s}]
            \\
        , .{ def_name, leanStr(f.ident.bytes), layout, params.items, binds.binds, binds.names, binds.types, binds.fields, binds.max_threads, globals.items, names.items, blocks.items }) catch return error.OutOfMemory;
    }

    /// The module's parsed `target datalayout` as LLVM's default tables overridden by its specs.
    /// A missing layout, big-endian, specs beyond sizes and alignments (`A`, `P`, `G`, `ni`),
    /// and a pointer index size other than the pointer size are outside the subset (Lean
    /// computes offsets without wrapping to an index width). The specs' grammar is the front
    /// end's.
    fn translateLayout(self: *Translator) Error!S {
        const dl = self.mod.layout orelse return self.reject(error.Unsupported, self.func.name, "no target datalayout");
        if (dl.big_endian) return self.reject(error.Unsupported, self.func.name, "big-endian target datalayout");
        if (dl.other != null) return self.reject(error.Unsupported, self.func.name, "target datalayout spec");
        var ints: Table = .{ .a = self.a };
        var floats: Table = .{ .a = self.a };
        var vecs: Table = .{ .a = self.a };
        for ([_][2]u32{ .{ 1, 1 }, .{ 8, 1 }, .{ 16, 2 }, .{ 32, 4 }, .{ 64, 4 } }) |e| try ints.set(e[0], e[1]);
        for ([_][2]u32{ .{ 16, 2 }, .{ 32, 4 }, .{ 64, 8 }, .{ 128, 16 } }) |e| try floats.set(e[0], e[1]);
        for ([_][2]u32{ .{ 64, 8 }, .{ 128, 16 } }) |e| try vecs.set(e[0], e[1]);
        for (dl.ints) |e| try ints.set(e[0], e[1]);
        for (dl.floats) |e| try floats.set(e[0], e[1]);
        for (dl.vecs) |e| try vecs.set(e[0], e[1]);
        var ptrs: std.ArrayList([3]u32) = .empty;
        try ptrs.append(self.a, .{ 0, 8, 8 });
        for (dl.ptrs) |p| {
            if (p[3] != p[1]) return self.reject(error.Unsupported, self.func.name, "pointer index size other than the pointer size");
            for (ptrs.items) |*q| {
                if (q[0] == p[0]) {
                    q.* = p[0..3].*;
                    break;
                }
            } else try ptrs.append(self.a, p[0..3].*);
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

/// The string of a metadata element `!"..."`, unescaped.
fn mdString(a: Allocator, elem: []const Tok) ?S {
    if (elem.len != 2 or elem[0].kind != .exclaim or elem[1].kind != .string) return null;
    return lex.unescape(a, elem[1].text) catch null;
}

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

/// Translates the function named `fn_name` (an LLVM name; no substring match) to a Lean
/// definition. Only an AIR module is translated.
pub fn translate(a: Allocator, mod: *const module.Module, fn_name: S, def_name: S, w: *std.Io.Writer, fail: *Failure) Error!void {
    fail.* = .{};
    var t: Translator = .{ .a = a, .mod = mod, .func = try findFunction(a, mod, fn_name), .fail = fail };
    if (mod.dialect != .air) return t.reject(error.Unsupported, t.func.name, "module that is not AIR (target triple air64*)");
    try t.run(w, def_name);
}
