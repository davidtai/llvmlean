// SPDX-License-Identifier: Apache-2.0
//! Test-only driver of the LLVM 16 oracle (`test-oracle.sh`); not part of the translator.
//!
//!   oracle generate OUTDIR      writes the families as OUTDIR/GROUP__CASE.ll, one
//!                               GROUP__base.ll per group. Every family comes from the meaning
//!                               table in `module.zig`: each instruction row and its flags, each
//!                               primitive's declaration and call-site sets, the kernel's
//!                               attributes, each named metadata, attachment kind, builtin and
//!                               compile option, plus escaped spellings in every namespace and
//!                               rejoins of every admitted module. A case named `same-*` keeps
//!                               the program, so it must translate exactly as its group's base.
//!   oracle verdict FILE         prints `DIALECT VERDICT`: the dialect from `module.dialectOf`,
//!                               then `accept` (every defined function translates), `outside
//!                               ERROR` (valid IR outside the table: Unsupported, FastMathFlag,
//!                               UnknownCallee), `reject-translate ERROR` or `reject ERROR`.
//!   oracle compare A B          translates every defined function of A and of B and fails on
//!                               any difference, translation errors included. Numbered names
//!                               compare modulo LLVM's dense renumbering.
//!   oracle reprint-compare ORIG RE
//!                               RE is LLVM's re-print of ORIG: every function that translates
//!                               in ORIG must translate to the same term in RE, with LLVM 16's
//!                               `memory(...)` mapped back to the spelling Apple's compiler writes.
//!
//! A table row without a family does not compile: the instruction templates switch over every
//! `module.Rule` and `module.CastRule`, the attachment nodes over every `module.ATTACHMENTS`
//! kind, and the other families loop over their tables.

const std = @import("std");
const lex = @import("lex.zig");
const module = @import("module.zig");
const translate = @import("translate.zig");
const gate = @import("gate.zig");
const Allocator = std.mem.Allocator;
const S = []const u8;

fn read(io: std.Io, a: Allocator, path: S) !S {
    return std.Io.Dir.cwd().readFileAlloc(io, path, a, .limited(128 * 1024 * 1024));
}

fn out(io: std.Io, text: S) !void {
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    try w.interface.writeAll(text);
    try w.interface.flush();
}

/// Translator errors that mean "valid IR outside the table"; any other means "invalid IR".
const OUTSIDE = [_]S{ "Unsupported", "FastMathFlag", "UnknownCallee" };

fn term(a: Allocator, mod: *const module.Module, f: *const module.Function) !S {
    var w = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    translate.translate(a, mod, f.name.text[1..], "d", &w.writer, &fail) catch |err| return std.fmt.allocPrint(a, "error {s}", .{@errorName(err)});
    return w.written();
}

/// The reason a translation of `f` fails, for messages.
fn reason(a: Allocator, mod: *const module.Module, f: *const module.Function) !S {
    var w = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    translate.translate(a, mod, f.name.text[1..], "d", &w.writer, &fail) catch {};
    return std.fmt.allocPrint(a, "{s} at {d}:{d}", .{ fail.reason, fail.line, fail.col });
}

fn verdict(io: std.Io, a: Allocator, path: S) !void {
    const src = try read(io, a, path);
    var lf: lex.Failure = .{};
    const dialect: module.Dialect = if (lex.lex(a, src, &lf)) |toks| module.dialectOfTokens(a, toks) else |_| .unknown;
    const d = @tagName(dialect);
    var fail: module.Failure = .{};
    const mod = module.parse(a, src, &fail) catch |err| return out(io, try std.fmt.allocPrint(a, "{s} reject {s} ({s} at {d}:{d})\n", .{ d, @errorName(err), fail.reason, fail.line, fail.col }));
    var outside: ?S = null;
    for (mod.functions) |*f| {
        if (!f.defined) continue;
        const t = try term(a, &mod, f);
        if (!std.mem.startsWith(u8, t, "error ")) continue;
        const err = t[6..];
        for (OUTSIDE) |o| {
            if (std.mem.eql(u8, err, o)) break;
        } else return out(io, try std.fmt.allocPrint(a, "{s} reject-translate {s} in {s} ({s})\n", .{ d, err, f.name.text, try reason(a, &mod, f) }));
        if (outside == null) outside = try std.fmt.allocPrint(a, "{s} in {s} ({s})", .{ err, f.name.text, try reason(a, &mod, f) });
    }
    if (outside) |o| return out(io, try std.fmt.allocPrint(a, "{s} outside {s}\n", .{ d, o }));
    try out(io, try std.fmt.allocPrint(a, "{s} accept\n", .{d}));
}

/// `t` with every numbered name `"%N"` written as `"%#"`: LLVM's printer renumbers unnamed
/// values and blocks densely, and numbered names are display text (registers are indices).
fn unnumbered(a: Allocator, t: S) !S {
    var b: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < t.len) {
        if (std.mem.startsWith(u8, t[i..], "\"%") and i + 2 < t.len and std.ascii.isDigit(t[i + 2])) {
            var j = i + 2;
            while (j < t.len and std.ascii.isDigit(t[j])) j += 1;
            if (j < t.len and t[j] == '"') {
                try b.appendSlice(a, "\"%#\"");
                i = j + 1;
                continue;
            }
        }
        try b.append(a, t[i]);
        i += 1;
    }
    return b.items;
}

fn compare(io: std.Io, a: Allocator, a_path: S, b_path: S) !void {
    var fail: module.Failure = .{};
    const ma = try module.parse(a, try read(io, a, a_path), &fail);
    const mb = try module.parse(a, try read(io, a, b_path), &fail);
    var n: usize = 0;
    for (ma.functions) |*f| {
        if (!f.defined) continue;
        const sym = (try mb.symbol(a, f.name)) orelse {
            std.debug.print("oracle: {s} is missing from {s}\n", .{ f.name.text, b_path });
            std.process.exit(1);
        };
        const t1 = try unnumbered(a, try term(a, &ma, f));
        const t2 = try unnumbered(a, try term(a, &mb, &mb.functions[sym.function]));
        if (!std.mem.eql(u8, t1, t2)) {
            std.debug.print("oracle: {s}: the terms differ\n--- {s}\n{s}\n--- {s}\n{s}\n", .{ f.name.text, a_path, t1, b_path, t2 });
            std.process.exit(1);
        }
        n += 1;
    }
    try out(io, try std.fmt.allocPrint(a, "same terms: {d}\n", .{n}));
}

/// LLVM 16 reads the older memory attributes and prints `memory(...)` (its upgrade rule). Each
/// form of that rule maps back to the older spelling, which Apple's compiler writes and the table
/// lists. Any other `memory(...)` stays, and the comparison then fails.
const MEMORY_SPELLINGS = [_][2]S{
    .{ "memory(none)", "readnone" },
    .{ "memory(read)", "readonly" },
    .{ "memory(write)", "writeonly" },
    .{ "memory(argmem: readwrite)", "argmemonly" },
    .{ "memory(argmem: read)", "argmemonly readonly" },
    .{ "memory(argmem: write)", "argmemonly writeonly" },
    .{ "memory(inaccessiblemem: readwrite)", "inaccessiblememonly" },
    .{ "memory(argmem: readwrite, inaccessiblemem: readwrite)", "inaccessiblemem_or_argmemonly" },
};

/// LLVM gives an intrinsic (`llvm.*`) the attributes of its own definition, not those of the
/// declaration's text (it drops the `mustprogress` that Apple's compiler writes), so its
/// re-printed declaration says nothing about how LLVM read the text. In `re`, the declaration of
/// each intrinsic is replaced by `orig`'s, with `orig`'s attribute groups under new ids. Every
/// other declaration stays as LLVM printed it.
fn keepIntrinsicDeclarations(a: Allocator, orig: *const module.Module, re: *module.Module) !void {
    const offset: u32 = 1_000_000;
    const fns = try a.dupe(module.Function, re.functions);
    for (fns) |*g| {
        if (g.defined or g.ident.numbered or !std.mem.startsWith(u8, g.ident.bytes, "llvm.")) continue;
        const sym = (try orig.symbol(a, g.name)) orelse continue;
        if (sym != .function) continue;
        var f = orig.functions[sym.function];
        var post: std.ArrayList(module.Tok) = .empty;
        for (f.post) |t| {
            if (t.kind != .attr) {
                try post.append(a, t);
                continue;
            }
            const id = try std.fmt.parseInt(u32, t.text[1..], 10);
            try re.attr_groups.put(a, id + offset, orig.attr_groups.get(id).?);
            try post.append(a, .{ .kind = .attr, .text = try std.fmt.allocPrint(a, "#{d}", .{id + offset}), .line = t.line, .col = t.col });
        }
        f.post = post.items;
        g.* = f;
    }
    re.functions = fns;
}

/// LLVM's re-print RE of ORIG must read as ORIG does: every defined function that translates in
/// ORIG translates to the same term in RE (its `memory(...)` attributes mapped back by
/// `MEMORY_SPELLINGS`). Any other result, a translation error included, is a disagreement.
/// Prints `compared N:` and the names compared.
fn reprintCompare(io: std.Io, a: Allocator, orig_path: S, re_path: S) !void {
    var fail: module.Failure = .{};
    const orig = try module.parse(a, try read(io, a, orig_path), &fail);
    var text = try read(io, a, re_path);
    for (MEMORY_SPELLINGS) |m| text = try std.mem.replaceOwned(u8, a, text, m[0], m[1]);
    var re = module.parse(a, text, &fail) catch |err| {
        std.debug.print("oracle: llvmlean rejects LLVM's re-print: {s} ({s} at {d}:{d})\n", .{ @errorName(err), fail.reason, fail.line, fail.col });
        std.process.exit(1);
    };
    try keepIntrinsicDeclarations(a, &orig, &re);
    var names: std.ArrayList(u8) = .empty;
    var n: usize = 0;
    for (orig.functions) |*f| {
        if (!f.defined) continue;
        const t1 = try term(a, &orig, f);
        if (std.mem.startsWith(u8, t1, "error ")) continue;
        const sym = (try re.symbol(a, f.name)) orelse {
            std.debug.print("oracle: {s} is missing from the re-print\n", .{f.name.text});
            std.process.exit(1);
        };
        const g = &re.functions[sym.function];
        const t2 = try term(a, &re, g);
        if (!std.mem.eql(u8, try unnumbered(a, t1), try unnumbered(a, t2))) {
            std.debug.print("oracle: {s}: the re-print translates differently ({s})\n--- original\n{s}\n--- re-print\n{s}\n", .{ f.name.text, try reason(a, &re, g), t1, t2 });
            std.process.exit(1);
        }
        n += 1;
        try names.print(a, " {s}", .{f.ident.bytes});
    }
    try out(io, try std.fmt.allocPrint(a, "compared {d}:{s}\n", .{ n, names.items }));
}

// THE FAMILIES

const AIR_HEAD =
    \\target datalayout = "e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32"
    \\target triple = "air64_v29-apple-macosx27.2.0"
    \\
;

/// The kernel every instruction family probes: named values, a buffer and a builtin bound by
/// `!air.kernel`, a `!tbaa` attachment. The kernel's attributes and the compile options come
/// from the table.
const KERNEL =
    \\define void @k(float addrspace(1)* noundef "air-buffer-no-alias" %buf, i32 noundef %tid) local_unnamed_addr #0 {
    \\entry:
    \\  %idx = zext i32 %tid to i64
    \\  %p = getelementptr inbounds float, float addrspace(1)* %buf, i64 %idx
    \\  %v = load float, float addrspace(1)* %p, align 4, !tbaa !8
    \\  %s = fadd float %v, %v
    \\  store float %s, float addrspace(1)* %p, align 4
    \\  ret void
    \\}
    \\
;
const KERNEL_MD =
    \\!air.kernel = !{!0}
    \\!0 = !{void (float addrspace(1)*, i32)* @k, !1, !2}
    \\!1 = !{}
    \\!2 = !{!3, !7}
    \\!3 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"x"}
    \\!7 = !{i32 1, !"air.thread_position_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"tid"}
    \\!8 = !{!9, !9, i64 0}
    \\!9 = !{!"float", !10, i64 0}
    \\!10 = !{!"omnipotent char", !11, i64 0}
    \\!11 = !{!"Simple C++ TBAA"}
    \\
;
const RET = "  ret void\n}\n";
/// `RET` inside a format string.
const RET_FMT = "  ret void\n}}\n";

/// Flags of any instruction: each row's listed flags, given once and twice, and the others.
const ALL_FLAGS = [_]S{ "nuw", "nsw", "exact", "inbounds" };
/// Attributes that change what LLVM reads of a call, or repeat a listed one.
const FOREIGN_ATTRS = [_]S{ "nosync", "memory(none)", "speculatable", "readnone", "readonly", "convergent", "nounwind", "willreturn", "nofree" };
const FOREIGN_KERNEL_ATTRS = [_]S{ "nosync", "memory(none)", "willreturn", "\"denormal-fp-math\"=\"preserve-sign\"", "\"unsafe-fp-math\"=\"true\"" };

const Gen = struct {
    a: Allocator,
    io: std.Io,
    dir: S,
    count: usize = 0,

    /// The table's spelling of an attribute set, as one group body.
    fn join(self: *Gen, attrs: []const S) !S {
        return std.mem.join(self.a, " ", attrs);
    }

    /// The kernel's attribute group and the compile options, from the table.
    fn tail(self: *Gen) !S {
        var b: std.ArrayList(u8) = .empty;
        try b.print(self.a, "attributes #0 = {{ {s} }}\n!air.compile_options = !{{", .{try self.join(&module.KERNEL_ATTRS)});
        for (module.AIR_COMPILE_OPTIONS, 0..) |_, i| try b.print(self.a, "{s}!{d}", .{ if (i > 0) ", " else "", 40 + i });
        try b.appendSlice(self.a, "}\n");
        for (module.AIR_COMPILE_OPTIONS, 0..) |o, i| try b.print(self.a, "!{d} = !{{!\"{s}\"}}\n", .{ 40 + i, o });
        return b.items;
    }

    fn base(self: *Gen) !S {
        return std.mem.concat(self.a, u8, &.{ AIR_HEAD, KERNEL, try self.tail(), KERNEL_MD });
    }

    fn write(self: *Gen, group: S, case: S, text: S) !void {
        var name: std.ArrayList(u8) = .empty;
        for (case) |c| try name.append(self.a, if (std.ascii.isAlphanumeric(c) or c == '-' or c == '.') c else '_');
        const path = try std.fmt.allocPrint(self.a, "{s}/{s}__{s}.ll", .{ self.dir, group, name.items });
        try std.Io.Dir.cwd().writeFile(self.io, .{ .sub_path = path, .data = text });
        self.count += 1;
    }

    fn sub(self: *Gen, text: S, from: S, to: S) !S {
        if (std.mem.indexOf(u8, text, from) == null) {
            std.debug.print("oracle: `{s}` is not in the template\n", .{from});
            return error.TemplateMismatch;
        }
        return std.mem.replaceOwned(u8, self.a, text, from, to);
    }

    /// An instance of instruction row `row` with flags `fl` (each followed by a space), as the
    /// replacement of the kernel's `ret void`, and the declarations it needs.
    fn instance(self: *Gen, row: module.OpRow, fl: S) !struct { S, S } {
        const p = self.a;
        const op = row.op;
        const v = switch (row.rule) {
            .int_binary => try std.fmt.allocPrint(p, "  %__x = {s} {s}i32 %tid, 3\n" ++ RET_FMT, .{ op, fl }),
            .icmp => try std.fmt.allocPrint(p, "  %__x = icmp {s}ult i32 %tid, 3\n" ++ RET_FMT, .{fl}),
            .float_binary => try std.fmt.allocPrint(p, "  %__x = {s} {s}float %v, %s\n" ++ RET_FMT, .{ op, fl }),
            .float_neg => try std.fmt.allocPrint(p, "  %__x = fneg {s}float %v\n" ++ RET_FMT, .{fl}),
            .cast => switch (row.cast) {
                .int_ext => try std.fmt.allocPrint(p, "  %__x = {s} {s}i32 %tid to i64\n" ++ RET_FMT, .{ op, fl }),
                .int_trunc => try std.fmt.allocPrint(p, "  %__x = {s} {s}i32 %tid to i16\n" ++ RET_FMT, .{ op, fl }),
                .bf16_to_f32 => try std.fmt.allocPrint(p, "  %__x = {s} {s}bfloat 0xR3F80 to float\n" ++ RET_FMT, .{ op, fl }),
                .f32_to_bf16 => try std.fmt.allocPrint(p, "  %__x = {s} {s}float %v to bfloat\n" ++ RET_FMT, .{ op, fl }),
                .int_to_float => try std.fmt.allocPrint(p, "  %__x = {s} {s}i32 %tid to float\n" ++ RET_FMT, .{ op, fl }),
                .ptr_to_int => try std.fmt.allocPrint(p, "  %__x = {s} {s}float addrspace(1)* %p to i64\n" ++ RET_FMT, .{ op, fl }),
                .ptr_to_ptr => try std.fmt.allocPrint(p, "  %__x = {s} {s}float addrspace(1)* %p to i8 addrspace(1)*\n" ++ RET_FMT, .{ op, fl }),
                .none => return error.CastRowWithoutRelation,
            },
            .select => try std.fmt.allocPrint(p, "  %__x = select {s}i1 true, float %v, float %s\n" ++ RET_FMT, .{fl}),
            .freeze => try std.fmt.allocPrint(p, "  %__x = freeze {s}i32 %tid\n" ++ RET_FMT, .{fl}),
            .alloca => try std.fmt.allocPrint(p, "  %__x = alloca {s}float, align 4\n" ++ RET_FMT, .{fl}),
            .phi => try std.fmt.allocPrint(p, "  br label %__b\n__b:\n  %__x = phi {s}i32 [ %tid, %entry ]\n" ++ RET_FMT, .{fl}),
            .load => try std.fmt.allocPrint(p, "  %__x = load {s}float, float addrspace(1)* %p, align 4\n" ++ RET_FMT, .{fl}),
            .store => try std.fmt.allocPrint(p, "  store {s}float %v, float addrspace(1)* %p, align 4\n" ++ RET_FMT, .{fl}),
            .gep => try std.fmt.allocPrint(p, "  %__x = getelementptr {s}float, float addrspace(1)* %buf, i64 %idx\n" ++ RET_FMT, .{fl}),
            .extractelement => try std.fmt.allocPrint(p, "  %__x = extractelement {s}<2 x float> zeroinitializer, i32 0\n" ++ RET_FMT, .{fl}),
            .insertelement => try std.fmt.allocPrint(p, "  %__x = insertelement {s}<2 x float> poison, float %v, i32 0\n" ++ RET_FMT, .{fl}),
            .call => {
                const prim = PRIM_RSQRT;
                return .{
                    try std.fmt.allocPrint(p, "  %__x = tail call {s}float @{s}(float %v) #2\n" ++ RET_FMT, .{ fl, prim.name }),
                    try std.fmt.allocPrint(p, "declare float @{s}(float) {s} #1\nattributes #1 = {{ {s} }}\nattributes #2 = {{ {s} }}\n", .{ prim.name, prim.unnamed_addr, try self.join(prim.decl), try self.join(prim.call) }),
                };
            },
            .br => try std.fmt.allocPrint(p, "  br {s}label %__b\n__b:\n" ++ RET_FMT, .{fl}),
            .ret => try std.fmt.allocPrint(p, "  ret {s}void\n}}\n", .{fl}),
            .unreachable_ => try std.fmt.allocPrint(p, "  unreachable {s}\n}}\n", .{fl}),
        };
        return .{ v, "" };
    }

    /// One group per instruction row: the row's form, each listed flag once and twice, each
    /// other flag, and each fast-math flag.
    fn instructions(self: *Gen) !void {
        const b = try self.base();
        for (module.OPS) |row| {
            const group = try std.fmt.allocPrint(self.a, "op-{s}", .{row.op});
            const plain = try self.instance(row, "");
            try self.write(group, "base", try std.mem.concat(self.a, u8, &.{ try self.sub(b, RET, plain[0]), plain[1] }));
            for (ALL_FLAGS ++ module.FAST_MATH_FLAGS) |f| {
                const listed = for (row.flags) |x| {
                    if (std.mem.eql(u8, x, f)) break true;
                } else false;
                const once = try self.instance(row, try std.fmt.allocPrint(self.a, "{s} ", .{f}));
                try self.write(group, try std.fmt.allocPrint(self.a, "{s}-{s}", .{ if (listed) "flag" else "foreign", f }), try std.mem.concat(self.a, u8, &.{ try self.sub(b, RET, once[0]), once[1] }));
                if (listed) {
                    const twice = try self.instance(row, try std.fmt.allocPrint(self.a, "{s} {s} ", .{ f, f }));
                    try self.write(group, try std.fmt.allocPrint(self.a, "flag-{s}-twice", .{f}), try std.mem.concat(self.a, u8, &.{ try self.sub(b, RET, twice[0]), twice[1] }));
                }
            }
        }
    }

    /// A kernel that calls `prim`, in the given form. The declaration and the call site each
    /// take a group (#21, #20) and inline attributes.
    fn primitiveModule(self: *Gen, prim: module.Primitive, form: PrimForm) !S {
        const p = self.a;
        var params: std.ArrayList(u8) = .empty;
        var args: std.ArrayList(u8) = .empty;
        var kparams: std.ArrayList(u8) = .empty;
        var types: std.ArrayList(u8) = .empty;
        for (prim.params, 0..) |pp, i| {
            const sep = if (i > 0) ", " else "";
            try params.print(p, "{s}{s}", .{ sep, pp.ty });
            for (pp.decl) |w| try params.print(p, " {s}", .{w});
            try args.print(p, "{s}{s}", .{ sep, pp.ty });
            for (pp.call) |w| try args.print(p, " {s}", .{w});
            // An `immarg` parameter takes a constant; the others take kernel parameters.
            const immarg = for (pp.decl) |w| {
                if (std.mem.eql(u8, w, "immarg")) break true;
            } else false;
            if (immarg) try args.appendSlice(p, " 1") else {
                try args.print(p, " %a{d}", .{i});
                try kparams.print(p, "{s}{s} %a{d}", .{ if (kparams.items.len > 0) ", " else "", pp.ty, i });
            }
            try types.print(p, "{s}{s}", .{ sep, pp.ty });
        }
        const name = if (form.quoted) try std.fmt.allocPrint(p, "\"{s}\"", .{prim.name}) else prim.name;
        const callee = if (form.fn_type) try std.fmt.allocPrint(p, "{s} ({s}) @{s}", .{ prim.ret, types.items, name }) else try std.fmt.allocPrint(p, "{s} @{s}", .{ prim.ret, name });
        const result: S = if (std.mem.eql(u8, prim.ret, "void")) "" else "%r = ";
        // LLVM rejects an empty group: an empty set has no group at all.
        var groups: std.ArrayList(u8) = .empty;
        if (form.split_decl and form.decl.len > 1) {
            try groups.print(p, "attributes #21 = {{ {s} }}\nattributes #21 = {{ {s} }}\n", .{ form.decl[0], try self.join(form.decl[1..]) });
        } else if (form.decl.len > 0) try groups.print(p, "attributes #21 = {{ {s} }}\n", .{try self.join(form.decl)});
        if (form.call.len > 0) try groups.print(p, "attributes #20 = {{ {s} }}\n", .{try self.join(form.call)});
        return std.mem.concat(p, u8, &.{ AIR_HEAD, try std.fmt.allocPrint(p,
            \\define void @k({s}) local_unnamed_addr #0 {{
            \\  {s}{s}call {s}{s}({s}) {s}{s}
            \\  ret void
            \\}}
            \\declare {s} @{s}({s}) {s} {s}{s}
            \\
        , .{
            kparams.items, result,                                       if (form.tail) "tail " else "", form.cc,                                    callee, args.items, form.call_inline,
            if (form.call.len > 0) "#20" else "", prim.ret, name, params.items, form.unnamed_addr, form.decl_inline,
            if (form.decl.len > 0) "#21" else "",
        }), groups.items, try self.tail() });
    }

    const PrimForm = struct {
        decl: []const S,
        call: []const S,
        tail: bool,
        unnamed_addr: S,
        decl_inline: S = "",
        call_inline: S = "",
        cc: S = "",
        quoted: bool = false,
        fn_type: bool = false,
        split_decl: bool = false,
    };

    fn without(self: *Gen, list: []const S, i: usize) ![]const S {
        return std.mem.concat(self.a, S, &.{ list[0..i], list[i + 1 ..] });
    }

    fn with(self: *Gen, list: []const S, x: S) ![]const S {
        return std.mem.concat(self.a, S, &.{ list, &.{x} });
    }

    /// One group per primitive: its exact form; each attribute dropped, added or repeated at
    /// the declaration and at the call site; each attribute moved from its group to an inline
    /// attribute (`same-`); the declaration's group split over two lines (`same-`); the other
    /// `tail` marker, a calling convention, the `unnamed_addr` word dropped; the name quoted and
    /// the call's function type spelled out (`same-`).
    fn primitives(self: *Gen) !void {
        for (module.PRIMITIVES) |prim| {
            const g = try std.fmt.allocPrint(self.a, "prim-{s}", .{prim.name});
            const exact: PrimForm = .{ .decl = prim.decl, .call = prim.call, .tail = prim.tail, .unnamed_addr = prim.unnamed_addr };
            try self.write(g, "base", try self.primitiveModule(prim, exact));
            for (prim.decl, 0..) |at, i| {
                var f = exact;
                f.decl = try self.without(prim.decl, i);
                try self.write(g, try std.fmt.allocPrint(self.a, "drop-decl-{s}", .{at}), try self.primitiveModule(prim, f));
                f.decl_inline = try std.fmt.allocPrint(self.a, "{s} ", .{at});
                try self.write(g, try std.fmt.allocPrint(self.a, "same-decl-inline-{s}", .{at}), try self.primitiveModule(prim, f));
            }
            for (prim.call, 0..) |at, i| {
                var f = exact;
                f.call = try self.without(prim.call, i);
                try self.write(g, try std.fmt.allocPrint(self.a, "drop-call-{s}", .{at}), try self.primitiveModule(prim, f));
                f.call_inline = try std.fmt.allocPrint(self.a, "{s} ", .{at});
                try self.write(g, try std.fmt.allocPrint(self.a, "same-call-inline-{s}", .{at}), try self.primitiveModule(prim, f));
            }
            for (FOREIGN_ATTRS) |at| {
                var f = exact;
                f.decl = try self.with(prim.decl, at);
                try self.write(g, try std.fmt.allocPrint(self.a, "add-decl-{s}", .{at}), try self.primitiveModule(prim, f));
                f = exact;
                f.decl_inline = try std.fmt.allocPrint(self.a, "{s} ", .{at});
                try self.write(g, try std.fmt.allocPrint(self.a, "add-decl-inline-{s}", .{at}), try self.primitiveModule(prim, f));
                f = exact;
                f.call = try self.with(prim.call, at);
                try self.write(g, try std.fmt.allocPrint(self.a, "add-call-{s}", .{at}), try self.primitiveModule(prim, f));
                f = exact;
                f.call_inline = try std.fmt.allocPrint(self.a, "{s} ", .{at});
                try self.write(g, try std.fmt.allocPrint(self.a, "add-call-inline-{s}", .{at}), try self.primitiveModule(prim, f));
            }
            var f = exact;
            f.split_decl = true;
            try self.write(g, "same-decl-split", try self.primitiveModule(prim, f));
            f = exact;
            f.quoted = true;
            try self.write(g, "same-quoted-name", try self.primitiveModule(prim, f));
            f = exact;
            f.fn_type = true;
            try self.write(g, "same-function-type", try self.primitiveModule(prim, f));
            f = exact;
            f.tail = !prim.tail;
            try self.write(g, "tail-toggled", try self.primitiveModule(prim, f));
            f = exact;
            f.cc = "fastcc ";
            try self.write(g, "call-fastcc", try self.primitiveModule(prim, f));
            f = exact;
            f.unnamed_addr = if (prim.unnamed_addr.len == 0) "local_unnamed_addr" else "";
            try self.write(g, "unnamed-addr-toggled", try self.primitiveModule(prim, f));
        }
    }

    /// The kernel's header: each attribute of the table dropped, repeated, or moved inline
    /// (`same-`); other attributes added; each parameter attribute of the table added once and
    /// twice; the group split over two lines (`same-`).
    fn kernel(self: *Gen) !void {
        const b = try self.base();
        const group_line = try std.fmt.allocPrint(self.a, "attributes #0 = {{ {s} }}", .{try self.join(&module.KERNEL_ATTRS)});
        try self.write("kernel", "base", b);
        for (module.KERNEL_ATTRS, 0..) |at, i| {
            const rest = try std.fmt.allocPrint(self.a, "attributes #0 = {{ {s} }}", .{try self.join(try self.without(&module.KERNEL_ATTRS, i))});
            try self.write("kernel", try std.fmt.allocPrint(self.a, "drop-{s}", .{at}), try self.sub(b, group_line, rest));
            try self.write("kernel", try std.fmt.allocPrint(self.a, "same-inline-{s}", .{at}), try self.sub(try self.sub(b, group_line, rest), "local_unnamed_addr #0", try std.fmt.allocPrint(self.a, "local_unnamed_addr {s} #0", .{at})));
            try self.write("kernel", try std.fmt.allocPrint(self.a, "repeat-{s}", .{at}), try self.sub(b, "local_unnamed_addr #0", try std.fmt.allocPrint(self.a, "local_unnamed_addr {s} #0", .{at})));
        }
        const split = try std.fmt.allocPrint(self.a, "attributes #0 = {{ {s} }}\nattributes #0 = {{ {s} }}", .{ module.KERNEL_ATTRS[0], try self.join(module.KERNEL_ATTRS[1..]) });
        try self.write("kernel", "same-split-group", try self.sub(b, group_line, split));
        for (FOREIGN_KERNEL_ATTRS) |at| try self.write("kernel", try std.fmt.allocPrint(self.a, "add-{s}", .{at}), try self.sub(b, "local_unnamed_addr #0", try std.fmt.allocPrint(self.a, "local_unnamed_addr {s} #0", .{at})));
        const buf = "float addrspace(1)* noundef \"air-buffer-no-alias\" %buf";
        for (module.KERNEL_PTR_PARAM_ATTRS) |at| {
            const spelled = if (std.mem.eql(u8, at, "align")) "align 4" else if (std.mem.eql(u8, at, "dereferenceable")) "dereferenceable(4)" else at;
            // An attribute the base already has: only its repeat is a new case.
            if (std.mem.indexOf(u8, buf, at) == null) {
                const once = try std.fmt.allocPrint(self.a, "float addrspace(1)* {s} %buf", .{spelled});
                try self.write("kernel", try std.fmt.allocPrint(self.a, "ptr-param-{s}", .{at}), try self.sub(b, buf, once));
            }
            const twice = try std.fmt.allocPrint(self.a, "float addrspace(1)* {s} {s} %buf", .{ spelled, spelled });
            try self.write("kernel", try std.fmt.allocPrint(self.a, "ptr-param-{s}-twice", .{at}), try self.sub(b, buf, twice));
        }
        for (module.KERNEL_INT_PARAM_ATTRS ++ [_]S{ "align 4", "readonly", "zeroext" }) |at| {
            if (!std.mem.eql(u8, at, "noundef")) try self.write("kernel", try std.fmt.allocPrint(self.a, "int-param-{s}", .{at}), try self.sub(b, "i32 noundef %tid", try std.fmt.allocPrint(self.a, "i32 {s} %tid", .{at})));
            try self.write("kernel", try std.fmt.allocPrint(self.a, "int-param-{s}-twice", .{at}), try self.sub(b, "i32 noundef %tid", try std.fmt.allocPrint(self.a, "i32 {s} {s} %tid", .{ at, at })));
        }
        try self.write("kernel", "linkage-internal", try self.sub(b, "define void @k", "define internal void @k"));
        try self.write("kernel", "fastcc", try self.sub(b, "define void @k", "define fastcc void @k"));
    }

    /// The node an attachment kind takes, for the attachment families. A kind of the table
    /// without a node here does not compile.
    fn attachment(comptime kind: S) struct { S, S } {
        if (comptime std.mem.eql(u8, kind, "dbg")) return .{ "!30", "!llvm.module.flags = !{!33}\n!33 = !{i32 2, !\"Debug Info Version\", i32 3}\n!30 = !DILocation(line: 1, scope: !31)\n!31 = distinct !DISubprogram(name: \"k\", file: !32, line: 1, spFlags: DISPFlagDefinition)\n!32 = !DIFile(filename: \"k.metal\", directory: \"\")\n" };
        if (comptime std.mem.eql(u8, kind, "tbaa")) return .{ "!8", "" };
        if (comptime std.mem.eql(u8, kind, "llvm.loop")) return .{ "!30", "!30 = distinct !{!30}\n" };
        if (comptime std.mem.eql(u8, kind, "alias.scope") or std.mem.eql(u8, kind, "noalias")) return .{ "!30", "!30 = !{!31}\n!31 = distinct !{!31, !32}\n!32 = distinct !{!32}\n" };
        @compileError("no oracle family for the attachment kind " ++ kind);
    }

    /// Escaped spelling of a name: its first byte as `\XX`.
    fn escaped(self: *Gen, name: S) !S {
        return std.fmt.allocPrint(self.a, "\\{X:0>2}{s}", .{ name[0], name[1..] });
    }

    /// One group per attachment kind, with its escaped spelling (`same-`); one per named
    /// metadata, by its escaped spelling, an empty line of it (`same-`) and an unknown name; one
    /// per builtin; the compile options each dropped and one added.
    fn metadata(self: *Gen) !void {
        const b = try self.base();
        // The load carries the attachment; `tbaa` is the base's own.
        const load = "%v = load float, float addrspace(1)* %p, align 4, !tbaa !8";
        inline for (module.ATTACHMENTS) |kind| {
            const node = comptime attachment(kind);
            const g = "attach-" ++ kind;
            const with_kind = try std.mem.concat(self.a, u8, &.{ try self.sub(b, load, "%v = load float, float addrspace(1)* %p, align 4, !" ++ kind ++ " " ++ node[0]), node[1] });
            try self.write(g, "base", with_kind);
            try self.write(g, "same-escaped-kind", try self.sub(with_kind, "!" ++ kind ++ " ", try std.fmt.allocPrint(self.a, "!{s} ", .{try self.escaped(kind)})));
        }
        for (module.NAMED_METADATA) |name| {
            const g = try std.fmt.allocPrint(self.a, "named-{s}", .{name});
            try self.write(g, "base", b);
            try self.write(g, "same-empty-escaped-line", try std.fmt.allocPrint(self.a, "{s}!{s} = !{{}}\n", .{ b, try self.escaped(name) }));
            try self.write(g, "same-empty-line", try std.fmt.allocPrint(self.a, "{s}!{s} = !{{}}\n", .{ b, name }));
            try self.write(g, "unknown-name", try std.fmt.allocPrint(self.a, "{s}!{s}.llvmlean = !{{}}\n", .{ b, name }));
        }
        const builtin = "!\"air.thread_position_in_threadgroup\"";
        for (module.AIR_BUILTINS) |bi| {
            const g = try std.fmt.allocPrint(self.a, "builtin-{s}", .{bi[0]});
            const with_bi = try self.sub(b, builtin, try std.fmt.allocPrint(self.a, "!\"{s}\"", .{bi[0]}));
            try self.write(g, "base", with_bi);
            try self.write(g, "same-escaped-string", try self.sub(b, builtin, try std.fmt.allocPrint(self.a, "!\"{s}\"", .{try self.escaped(bi[0])})));
            try self.write(g, "arg-type-ushort", try self.sub(with_bi, "!\"uint\"", "!\"ushort\""));
        }
        for (module.AIR_COMPILE_OPTIONS, 0..) |o, i| {
            try self.write("compile-options", try std.fmt.allocPrint(self.a, "drop-{s}", .{o}), try self.sub(b, try std.fmt.allocPrint(self.a, "!{d} = !{{!\"{s}\"}}", .{ 40 + i, o }), try std.fmt.allocPrint(self.a, "!{d} = !{{!\"air.compile.llvmlean\"}}", .{40 + i})));
        }
        try self.write("compile-options", "base", b);
        try self.write("compile-options", "same-escaped-option", try self.sub(b, try std.fmt.allocPrint(self.a, "!\"{s}\"", .{module.AIR_COMPILE_OPTIONS[0]}), try std.fmt.allocPrint(self.a, "!\"{s}\"", .{try self.escaped(module.AIR_COMPILE_OPTIONS[0])})));
    }

    /// The source rebuilt from its tokens with `sep` between them (comments dropped).
    fn rejoin(self: *Gen, src: S, sep: S) !S {
        var lf: lex.Failure = .{};
        const toks = try lex.lex(self.a, src, &lf);
        var b: std.ArrayList(u8) = .empty;
        for (toks, 0..) |t, i| {
            if (i > 0) try b.appendSlice(self.a, sep);
            try b.appendSlice(self.a, t.text);
            if (t.kind == .label) try b.append(self.a, ':');
        }
        try b.append(self.a, '\n');
        return b.items;
    }

    /// Spellings that keep the program: quoted and escaped names in every namespace, line
    /// layout, comments with decoy text. The triple: missing or not AIR.
    fn names(self: *Gen) !void {
        const b = try self.base();
        try self.write("names", "base", b);
        const same = [_]struct { S, []const [2]S }{
            .{ "local-quoted", &.{.{ "%v", "%\"v\"" }} },
            .{ "local-escaped", &.{.{ "%v", "%\"\\76\"" }} },
            .{ "label-quoted", &.{.{ "entry:", "\"\\65ntry\":" }} },
            .{ "global-escaped", &.{.{ "@k", "@\"\\6B\"" }} },
            .{ "named-escaped", &.{.{ "!air.kernel", "!\\61ir.kernel" }} },
            .{ "attachment-escaped", &.{.{ "!tbaa", "!\\74baa" }} },
            .{ "string-attribute-escaped", &.{.{ "\"no-builtins\"", "\"no\\2Dbuiltins\"" }} },
            .{ "parameter-attribute-escaped", &.{.{ "\"air-buffer-no-alias\"", "\"air\\2Dbuffer-no-alias\"" }} },
            .{ "metadata-string-escaped", &.{.{ "!\"air.buffer\"", "!\"\\61ir.buffer\"" }} },
            .{ "comments", &.{.{ "\n", " ; %v = fadd fast float %v, %v !dbg !99 define void @k() \"\n" }} },
        };
        for (same) |s| {
            var t = b;
            for (s[1]) |r| t = try self.sub(t, r[0], r[1]);
            try self.write("names", try std.fmt.allocPrint(self.a, "same-{s}", .{s[0]}), t);
        }
        try self.write("names", "same-rejoin-space", try self.rejoin(b, " "));
        try self.write("names", "same-rejoin-lines", try self.rejoin(b, "\n\t "));
        try self.write("names", "triple-missing", try self.sub(b, "target triple = \"air64_v29-apple-macosx27.2.0\"\n", ""));
        try self.write("names", "triple-other", try self.sub(b, "air64_v29-apple-macosx27.2.0", "arm64-apple-macosx15.0.0"));
    }

    /// Repeated definitions, where LLVM merges, appends, replaces or rejects: a second non-empty
    /// line of a named metadata, a repeated string key in one group, a repeated `!N` id and a
    /// repeated named type. A `same-` case is the same program only if LLVM reads the repeat as
    /// llvmlean does.
    fn repeats(self: *Gen) !void {
        const b = try self.base();
        // Two kernels, both bound in `!air.kernel`, on one line (base) or two.
        const two = try std.mem.concat(self.a, u8, &.{ try self.sub(b, "!air.kernel = !{!0}", "!air.kernel = !{!0, !20}\n!20 = !{void (float addrspace(1)*, i32)* @k2, !1, !2}"), try self.sub(KERNEL, "@k(", "@k2(") });
        try self.write("dup-named-kernel", "base", two);
        try self.write("dup-named-kernel", "same-second-line", try self.sub(two, "!air.kernel = !{!0, !20}", "!air.kernel = !{!0}\n!air.kernel = !{!20}"));
        // The compile options, on one line (base) or two.
        var ids: std.ArrayList(u8) = .empty;
        for (0..module.AIR_COMPILE_OPTIONS.len - 1) |i| try ids.print(self.a, "{s}!{d}", .{ if (i > 0) ", " else "", 40 + i });
        const last = 40 + module.AIR_COMPILE_OPTIONS.len - 1;
        try self.write("dup-named-options", "base", b);
        try self.write("dup-named-options", "same-second-line", try self.sub(b, try std.fmt.allocPrint(self.a, "!air.compile_options = !{{{s}, !{d}}}", .{ ids.items, last }), try std.fmt.allocPrint(self.a, "!air.compile_options = !{{{s}}}\n!air.compile_options = !{{!{d}}}", .{ ids.items, last })));
        // A string key twice in one group: the table's value last, or another value last.
        try self.write("dup-key", "base", b);
        try self.write("dup-key", "same-table-value-last", try self.sub(b, "\"frame-pointer\"=\"all\"", "\"frame-pointer\"=\"none\" \"frame-pointer\"=\"all\""));
        try self.write("dup-key", "other-value-last", try self.sub(b, "\"frame-pointer\"=\"all\"", "\"frame-pointer\"=\"all\" \"frame-pointer\"=\"none\""));
        // A metadata id defined twice with the same node, and a named type defined twice.
        try self.write("dup-node", "base", b);
        try self.write("dup-node", "same-node-twice", try std.fmt.allocPrint(self.a, "{s}!8 = !{{!9, !9, i64 0}}\n", .{b}));
        const typed = try self.sub(b, AIR_HEAD, AIR_HEAD ++ "%struct.T = type { i32 }\n");
        try self.write("dup-type", "base", typed);
        try self.write("dup-type", "same-type-twice", try self.sub(typed, "%struct.T = type { i32 }\n", "%struct.T = type { i32 }\n%struct.T = type { i32 }\n"));
    }

    /// Every admitted module (a `pass` row of the manifest), rejoined on one line and one token
    /// per line (`same-`).
    fn admitted(self: *Gen) !void {
        var lines = std.mem.splitScalar(u8, gate.MANIFEST, '\n');
        while (lines.next()) |line| {
            if (line.len == 0 or line[0] == '#') continue;
            var cols = std.mem.splitScalar(u8, line, '\t');
            _ = cols.next();
            if (!std.mem.eql(u8, cols.next().?, "pass")) continue;
            const path = cols.next().?;
            const src = try read(self.io, self.a, path);
            const g = try std.fmt.allocPrint(self.a, "full-{s}", .{std.fs.path.stem(path)});
            try self.write(g, "base", src);
            try self.write(g, "same-rejoin-space", try self.rejoin(src, " "));
            try self.write(g, "same-rejoin-lines", try self.rejoin(src, "\n\t "));
        }
    }
};

const PRIM_RSQRT = module.primitive(.{ .numbered = false, .bytes = "air.rsqrt.f32" }).?;

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len == 3 and std.mem.eql(u8, args[1], "verdict")) return verdict(init.io, a, args[2]);
    if (args.len == 4 and std.mem.eql(u8, args[1], "compare")) return compare(init.io, a, args[2], args[3]);
    if (args.len == 4 and std.mem.eql(u8, args[1], "reprint-compare")) return reprintCompare(init.io, a, args[2], args[3]);
    if (args.len == 3 and std.mem.eql(u8, args[1], "generate")) {
        var g: Gen = .{ .a = a, .io = init.io, .dir = args[2] };
        try g.instructions();
        try g.primitives();
        try g.kernel();
        try g.metadata();
        try g.names();
        try g.repeats();
        try g.admitted();
        return out(init.io, try std.fmt.allocPrint(a, "cases: {d}\n", .{g.count}));
    }
    std.debug.print("usage: oracle generate OUTDIR | verdict FILE | compare A B | reprint-compare ORIG RE\n", .{});
    std.process.exit(2);
}
