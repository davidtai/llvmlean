// SPDX-License-Identifier: Apache-2.0
//! Test-only driver for the LLVM oracle (`test-oracle.sh`); not part of the translator.
//!
//!   oracle verdict FILE          prints one of
//!                                  `accept`                 every defined function translates;
//!                                  `outside-subset ERROR`   the module parses and a function is
//!                                                           outside the subset (Unsupported,
//!                                                           FastMathFlag, UnknownCallee);
//!                                  `reject-translate ERROR` the translator calls the IR invalid;
//!                                  `reject ERROR`           the front end rejects the module.
//!   oracle compare ORIG REPRINT  translates every defined function of both modules and fails on
//!                                any difference; REPRINT is LLVM's re-print of ORIG
//!   oracle mutate FILE OUTDIR [datalayout]
//!                                writes mutations of FILE as OUTDIR/<family>.ll; with
//!                                `datalayout`, also the datalayout family
//!   oracle split ROWS OUTDIR     writes each `;; ==== name` section of ROWS as OUTDIR/name.ll
//!
//! A mutation is any rewrite; `test-oracle.sh` lets LLVM decide which are valid. There is one
//! mutation family (or more) per grammar production the front end accepts; `MUTATION FAMILIES`
//! below lists them by production.

const std = @import("std");
const lex = @import("lex.zig");
const module = @import("module.zig");
const translate = @import("translate.zig");
const Allocator = std.mem.Allocator;
const S = []const u8;
const Tok = lex.Tok;

fn read(io: std.Io, a: Allocator, path: S) !S {
    return std.Io.Dir.cwd().readFileAlloc(io, path, a, .limited(128 * 1024 * 1024));
}

fn out(io: std.Io, text: S) !void {
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    try w.interface.writeAll(text);
    try w.interface.flush();
}

/// The translation of `f`, or the error name after `error `.
fn term(a: Allocator, mod: *const module.Module, f: *const module.Function) !S {
    var w = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    translate.translate(a, mod, f.name.text[1..], "d", &w.writer, &fail) catch |err| return std.fmt.allocPrint(a, "error {s}", .{@errorName(err)});
    return w.written();
}

/// Translator errors that mean "valid IR outside the subset"; any other means "invalid IR".
const OUTSIDE_SUBSET = [_]S{ "Unsupported", "FastMathFlag", "UnknownCallee" };

fn verdict(io: std.Io, a: Allocator, path: S) !void {
    var fail: module.Failure = .{};
    const mod = module.parse(a, try read(io, a, path), &fail) catch |err| {
        return out(io, try std.fmt.allocPrint(a, "reject {s} ({s} at {d}:{d})\n", .{ @errorName(err), fail.reason, fail.line, fail.col }));
    };
    var outside: ?S = null;
    for (mod.functions) |*f| {
        if (!f.defined) continue;
        const t = try term(a, &mod, f);
        if (!std.mem.startsWith(u8, t, "error ")) continue;
        const err = t[6..];
        for (OUTSIDE_SUBSET) |o| {
            if (std.mem.eql(u8, err, o)) break;
        } else return out(io, try std.fmt.allocPrint(a, "reject-translate {s} in {s}\n", .{ err, f.name.text }));
        if (outside == null) outside = try std.fmt.allocPrint(a, "{s} in {s}", .{ err, f.name.text });
    }
    if (outside) |o| return out(io, try std.fmt.allocPrint(a, "outside-subset {s}\n", .{o}));
    try out(io, "accept\n");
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

fn compare(io: std.Io, a: Allocator, orig_path: S, re_path: S) !void {
    var fail: module.Failure = .{};
    const orig = try module.parse(a, try read(io, a, orig_path), &fail);
    var re = try module.parse(a, try read(io, a, re_path), &fail);
    // Clang re-prints with its own target's datalayout; the term must not depend on that.
    re.layout = orig.layout;
    var n: usize = 0;
    for (orig.functions) |*f| {
        if (!f.defined) continue;
        const sym = (try re.symbol(a, f.name)) orelse {
            std.debug.print("oracle: {s} missing from the re-print\n", .{f.name.text});
            std.process.exit(1);
        };
        const g = &re.functions[sym.function];
        const t1 = try unnumbered(a, try term(a, &orig, f));
        const t2 = try unnumbered(a, try term(a, &re, g));
        if (!std.mem.eql(u8, t1, t2)) {
            std.debug.print("oracle: {s}: the term of the re-print differs\n--- original\n{s}\n--- re-print\n{s}\n", .{ f.name.text, t1, t2 });
            std.process.exit(1);
        }
        n += 1;
    }
    try out(io, try std.fmt.allocPrint(a, "same terms: {d}\n", .{n}));
}

const Mutator = struct {
    a: Allocator,
    io: std.Io,
    src: S,
    toks: []const Tok,
    dir: S,
    count: usize = 0,

    fn write(self: *Mutator, name: S, text: S) !void {
        const path = try std.fmt.allocPrint(self.a, "{s}/{s}.ll", .{ self.dir, name });
        try std.Io.Dir.cwd().writeFile(self.io, .{ .sub_path = path, .data = text });
        self.count += 1;
    }

    /// True if `t` is text of the source (not a name the parser made up).
    fn inSrc(self: *const Mutator, t: Tok) bool {
        const p = @intFromPtr(t.text.ptr);
        return p >= @intFromPtr(self.src.ptr) and p < @intFromPtr(self.src.ptr) + self.src.len;
    }

    fn off(self: *const Mutator, t: Tok) usize {
        return @intFromPtr(t.text.ptr) - @intFromPtr(self.src.ptr);
    }

    fn end(self: *const Mutator, t: Tok) usize {
        return self.off(t) + t.text.len;
    }

    /// `src` with bytes `[from, to)` replaced by `with`.
    fn splice(self: *Mutator, from: usize, to: usize, with: S) !S {
        return std.mem.concat(self.a, u8, &.{ self.src[0..from], with, self.src[to..] });
    }

    fn replaceTok(self: *Mutator, t: Tok, with: S) !S {
        return self.splice(self.off(t), self.end(t), with);
    }

    /// Writes one mutation per alternative: `t` replaced by each.
    fn alternatives(self: *Mutator, family: S, t: Tok, alts: []const S) !void {
        for (alts, 0..) |alt, i| try self.write(try std.fmt.allocPrint(self.a, "{s}-{d}", .{ family, i }), try self.replaceTok(t, alt));
    }

    /// The source rebuilt from its tokens with `sep` between them (comments dropped).
    fn rejoin(self: *Mutator, sep: S) !S {
        var b: std.ArrayList(u8) = .empty;
        for (self.toks, 0..) |t, i| {
            if (i > 0) try b.appendSlice(self.a, sep);
            try b.appendSlice(self.a, t.text);
            if (t.kind == .label) try b.append(self.a, ':');
        }
        try b.append(self.a, '\n');
        return b.items;
    }

    fn quoted(self: *Mutator, sigil: u8, n: lex.Name, escape_first: bool) !S {
        var b: std.ArrayList(u8) = .empty;
        try b.append(self.a, sigil);
        try b.append(self.a, '"');
        for (n.bytes, 0..) |c, i| {
            if (c == '"' or c == '\\' or c < 0x20 or c >= 0x7f or (escape_first and i == 0)) {
                try b.appendSlice(self.a, try std.fmt.allocPrint(self.a, "\\{X:0>2}", .{c}));
            } else try b.append(self.a, c);
        }
        try b.append(self.a, '"');
        return b.items;
    }

    /// Every named `%`/`@` name and label re-quoted, optionally with its first byte escaped.
    fn requote(self: *Mutator, escape_first: bool) !S {
        var b: std.ArrayList(u8) = .empty;
        var last: usize = 0;
        for (self.toks) |t| {
            if (t.kind != .local and t.kind != .global and t.kind != .label) continue;
            const n = lex.name(self.a, t) catch continue;
            if (n.numbered) continue;
            try b.appendSlice(self.a, self.src[last..self.off(t)]);
            const q = try self.quoted(if (t.kind == .global) '@' else '%', n, escape_first);
            try b.appendSlice(self.a, if (t.kind == .label) q[1..] else q);
            last = self.end(t);
        }
        try b.appendSlice(self.a, self.src[last..]);
        return b.items;
    }

    // MUTATION FAMILIES, by the production of the front end (or translator subset) they cover.

    /// Tokens, whitespace, comments, statement boundaries; quoted and escaped names.
    fn tokens(self: *Mutator) !void {
        try self.write("rejoin-space", try self.rejoin(" "));
        try self.write("rejoin-lines", try self.rejoin("\n\t "));
        try self.write("rejoin-comments", try self.rejoin(" ; decoy %x = fadd fast float @k !dbg !9 define \"\n "));
        try self.write("requote", try self.requote(false));
        try self.write("requote-escaped", try self.requote(true));
    }

    /// Repeated top-level definitions; attribute groups and named metadata merge.
    fn topLevel(self: *Mutator) !void {
        var line_it = std.mem.splitScalar(u8, self.src, '\n');
        var seen: [5]bool = @splat(false);
        while (line_it.next()) |line| {
            const dup = try std.mem.concat(self.a, u8, &.{ self.src, "\n", line, "\n" });
            const kind: ?usize = if (line.len > 0 and line[0] == '@')
                0
            else if (std.mem.startsWith(u8, line, "declare "))
                1
            else if (line.len > 1 and line[0] == '!' and std.ascii.isDigit(line[1]))
                2
            else if (std.mem.startsWith(u8, line, "attributes #"))
                3
            else if (line.len > 1 and line[0] == '!' and !std.mem.startsWith(u8, line, "!llvm.module.flags"))
                // (Repeating `!llvm.module.flags` breaks a verifier rule on unique flags, which
                // the front end does not model; no term depends on module flags.)
                4
            else
                null;
            if (kind) |k| if (!seen[k]) {
                seen[k] = true;
                try self.write(([_]S{ "dup-global", "dup-declare", "dup-metadata", "dup-attributes", "dup-named-metadata" })[k], dup);
            };
        }
    }

    /// References: undefined metadata, attribute group and global names.
    fn references(self: *Mutator) !void {
        for (self.toks) |t| if (t.kind == .meta and std.ascii.isDigit(t.text[1])) {
            try self.write("metadata-undefined", try self.replaceTok(t, "!987654"));
            break;
        };
        for (self.toks, 0..) |t, i| if (t.kind == .attr and i > 0 and !self.toks[i - 1].is(.word, "attributes")) {
            try self.write("attributes-undefined", try self.replaceTok(t, "#98765"));
            break;
        };
        for (self.toks, 0..) |t, i| if (t.kind == .global and !(i + 1 < self.toks.len and self.toks[i + 1].is(.punct, "(")) and !(i > 0 and (self.toks[i - 1].is(.word, "define") or self.toks[i - 1].is(.word, "declare")))) {
            if (i + 1 < self.toks.len and self.toks[i + 1].is(.punct, "=")) continue;
            try self.write("global-undefined", try self.replaceTok(t, "@__llvmlean_undefined"));
            break;
        };
    }

    /// Attribute groups: items and string values.
    fn attributeGroups(self: *Mutator) !void {
        for (self.toks, 0..) |t, i| {
            if (!t.is(.word, "attributes") or i + 4 >= self.toks.len) continue;
            const first = self.toks[i + 4];
            if (first.kind == .word) try self.write("attr-word-bogus", try self.replaceTok(first, "llvmlean_bogus"));
            for (self.toks[i + 4 ..], i + 4..) |x, j| {
                if (x.is(.punct, "}")) break;
                if (x.is(.punct, "=") and j + 1 < self.toks.len and self.toks[j + 1].kind == .string) {
                    const v = self.toks[j + 1];
                    try self.write("attr-value-unquoted", try self.replaceTok(v, v.text[1 .. v.text.len - 1]));
                    break;
                }
            }
            break;
        }
    }

    /// Metadata: debug-info field values and repeated fields; tuple elements.
    fn metadata(self: *Mutator) !void {
        for (self.toks, 0..) |t, i| if (t.is(.label, "line") and i + 1 < self.toks.len and self.toks[i + 1].kind == .int) {
            try self.write("di-field-word", try self.replaceTok(self.toks[i + 1], "llvmlean"));
            try self.write("di-field-repeat", try self.splice(self.end(self.toks[i + 1]), self.end(self.toks[i + 1]), try std.fmt.allocPrint(self.a, ", line: {s}", .{self.toks[i + 1].text})));
            break;
        };
        for (self.toks, 0..) |t, i| if (t.kind == .meta and std.mem.startsWith(u8, t.text, "!DI") and i + 1 < self.toks.len and self.toks[i + 1].is(.punct, "(")) {
            try self.write("di-field-unknown", try self.splice(self.end(self.toks[i + 1]), self.end(self.toks[i + 1]), "llvmlean: 1, "));
            break;
        };
        for (self.toks, 0..) |t, i| if (t.is(.label, "scope") and i + 1 < self.toks.len and self.toks[i + 1].kind == .meta) {
            try self.write("di-inline-node", try self.replaceTok(self.toks[i + 1], "!DILocation(line: 1)"));
            break;
        };
        for (self.toks, 0..) |t, i| if (t.is(.meta, "!DILocation")) {
            var k = i + 2;
            while (k + 1 < self.toks.len and !self.toks[k].is(.punct, ")")) : (k += 1) {
                if (self.toks[k].is(.label, "scope") and self.toks[k - 1].is(.punct, ",")) {
                    try self.write("di-required-missing", try self.splice(self.off(self.toks[k - 1]), self.end(self.toks[k + 1]), ""));
                    break;
                }
            }
            break;
        };
        for (self.toks, 0..) |t, i| if (t.kind == .exclaim and i + 2 < self.toks.len and self.toks[i + 1].is(.punct, "{") and self.toks[i + 2].kind == .word) {
            try self.write("md-element-type", try self.replaceTok(self.toks[i + 2], "i3_2"));
            break;
        };
    }

    /// Global variables: initializer, alignment and keyword order.
    fn globals(self: *Mutator, mod: *const module.Module) !void {
        if (mod.globals.len == 0) return;
        const g = mod.globals[0];
        if (g.init.len > 0) {
            try self.alternatives("global-init", g.init[0], &.{ "e", "1.0", "0x3FF", "c\"x\"", "@__llvmlean_undefined", "bitcast (ptr null to ptr)", "undef", "poison", "zeroinitializer" });
        }
        // `, align N`: the token after the initializer and comma.
        var i: usize = 0;
        while (i < self.toks.len) : (i += 1) {
            if (self.toks[i].text.ptr == g.name.text.ptr) break;
        }
        while (i + 1 < self.toks.len and !self.toks[i].is(.word, "align")) i += 1;
        if (i + 1 < self.toks.len and self.toks[i].is(.word, "align")) {
            try self.alternatives("global-align", self.toks[i + 1], &.{ "0", "3", "8589934592" });
            if (i > 0 and self.toks[i - 1].is(.punct, ",")) try self.write("global-no-align", try self.splice(self.off(self.toks[i - 1]), self.end(self.toks[i + 1]), ""));
        }
        if (g.prefix.len > 0 and g.space != 0) {
            // `addrspace(N)` moved before the linkage words.
            var j: usize = 0;
            while (j < self.toks.len and !(self.toks[j].is(.word, "addrspace") and self.off(self.toks[j]) > self.off(g.name))) j += 1;
            if (j + 3 < self.toks.len) {
                const as_text = self.src[self.off(self.toks[j])..self.end(self.toks[j + 3])];
                const without = try self.splice(self.off(self.toks[j]), self.end(self.toks[j + 3]), "");
                const at = self.off(g.prefix[0]);
                try self.write("global-order", try std.mem.concat(self.a, u8, &.{ without[0..at], as_text, " ", without[at..] }));
            }
        }
    }

    /// Function headers: return type, parameter types, attributes and names, varargs.
    fn headers(self: *Mutator, mod: *const module.Module) !void {
        for (mod.functions) |f| {
            if (!f.defined) continue;
            try self.alternatives("fn-ret", f.ret[f.ret.len - 1], &.{ "float", "i3_2", "llvmlean_bogus" });
            if (f.params.len > 0) {
                const p = f.params[0];
                try self.alternatives("fn-param-type", p.ty[0], &.{ "i3_2", "half", "llvmlean_bogus" });
                try self.write("fn-param-attr", try self.splice(self.end(p.ty[0]), self.end(p.ty[0]), " llvmlean_bogus"));
                try self.write("fn-param-unnamed", try self.replaceTok(p.name.?, ""));
                try self.write("fn-varargs", try self.splice(self.end(p.name.?), self.end(p.name.?), ", ..."));
            }
            break;
        }
    }

    /// Local names, labels and numbering (one counter).
    fn locals(self: *Mutator, f: *const module.Function) !void {
        var results: std.ArrayList(Tok) = .empty;
        var insts: std.ArrayList(module.Inst) = .empty;
        for (f.blocks) |b| for (b.insts) |i| if (i.result) |r| if (!i.implicit) {
            try results.append(self.a, r);
            try insts.append(self.a, i);
        };
        if (results.items.len < 2) return;
        const r0 = results.items[0];
        const r1 = results.items[1];
        try self.write("local-redefined", try self.replaceTok(r1, r0.text));
        if (!(try lex.name(self.a, r0)).numbered)
            try self.write("local-redefined-quoted", try self.replaceTok(r1, try self.quoted('%', try lex.name(self.a, r0), false)));
        try self.write("local-undefined", try self.replaceTok(r0, "%__llvmlean_undefined"));
        if (f.blocks.len > 1) if (f.blocks[1].label) |l| try self.write("label-redefined", try self.replaceTok(l, r0.text[1..]));
        // An unnamed instruction takes the next number; numbers increase.
        try self.write("unnamed-value", try self.splice(self.off(r0), self.off(insts.items[0].toks[0]), ""));
        for (results.items) |r| {
            const n = try lex.name(self.a, r);
            if (!n.numbered) continue;
            const v = try std.fmt.parseInt(u32, n.bytes, 10);
            if (v > 0) try self.write("number-backward", try self.replaceTok(r, try std.fmt.allocPrint(self.a, "%{d}", .{v - 1})));
            try self.write("number-gap", try self.replaceTok(r, try std.fmt.allocPrint(self.a, "%{d}", .{v + 7})));
            break;
        }
    }

    /// Operands: each operand kind and another register in place of a register operand; the
    /// type of the first instruction; alignment; literals.
    fn operands(self: *Mutator, mod: *const module.Module, f: *const module.Function) !void {
        // The first register operand of a non-phi instruction with a result.
        const other_reg: S = if (f.params.len > 0) f.params[0].name.?.text else "%0";
        const glob: S = if (mod.globals.len > 0) mod.globals[0].name.text else "@__llvmlean_undefined";
        outer: for (f.blocks) |b| for (b.insts) |inst| {
            if (inst.toks[0].is(.word, "phi")) continue;
            for (inst.toks, 0..) |t, k| {
                if (t.kind != .local or (k > 0 and inst.toks[k - 1].is(.word, "label"))) continue;
                try self.alternatives("operand", t, &.{ glob, "0", "1.0", "0x0", "0xR0", "true", "null", "poison", "undef", "zeroinitializer", other_reg });
                if (inst.result) |r| if (!inst.implicit) try self.write("self-reference", try self.replaceTok(t, r.text));
                break :outer;
            }
        };
        // The first type word of an instruction.
        outer: for (f.blocks) |b| for (b.insts) |inst| for (inst.toks) |t| {
            if (t.kind != .word or !isTypeName(t.text)) continue;
            try self.alternatives("type", t, &.{ "i1", "i64", "float", "bfloat", "ptr", "ptr addrspace(3)", "<2 x float>", "i+32", "i3_2" });
            break :outer;
        };
        // Alignment, literals and fast-math flags in instructions.
        var did: [4]bool = @splat(false);
        for (f.blocks) |b| for (b.insts) |inst| for (inst.toks, 0..) |t, k| {
            if (!did[0] and t.is(.word, "align") and k + 1 < inst.toks.len) {
                did[0] = true;
                try self.alternatives("align", inst.toks[k + 1], &.{ "0", "3", "8589934592", "4294967296", "+4", "1_6" });
            }
            if (!did[1] and t.kind == .int and k > 0 and !inst.toks[k - 1].is(.word, "align")) {
                did[1] = true;
                try self.alternatives("int", t, &.{ try std.fmt.allocPrint(self.a, "{s}_0", .{t.text}), try std.fmt.allocPrint(self.a, "+{s}", .{t.text}), "18446744073709551616", "1.0" });
            }
            if (!did[2] and t.kind == .float) {
                did[2] = true;
                try self.alternatives("float", t, &.{ "0.1", "0x3FF", "0x10000000000000000", "0xR3F80", "0x7FF8000000000000", "1.0e", "1" });
            }
            if (!did[3] and (t.is(.word, "fadd") or t.is(.word, "fmul"))) {
                did[3] = true;
                try self.write("fast-math", try self.splice(self.end(t), self.end(t), " fast"));
                try self.write("operand-type", try self.splice(self.off(t), self.end(inst.toks[k + 1]), "add i32"));
            }
        };
    }

    /// Phi structure: position, entries against predecessors, one value per predecessor.
    fn phis(self: *Mutator, f: *const module.Function) !void {
        for (f.blocks) |b| for (b.insts, 0..) |inst, ii| {
            if (!inst.toks[0].is(.word, "phi")) continue;
            const r = inst.result.?;
            const last = inst.toks[inst.toks.len - 1];
            // The phi moved below the next instruction of its block.
            if (ii + 1 < b.insts.len) {
                const next = b.insts[ii + 1];
                const next_start = if (next.result) |nr| (if (next.implicit) self.off(next.toks[0]) else self.off(nr)) else self.off(next.toks[0]);
                const next_end = self.end(next.toks[next.toks.len - 1]);
                const phi_text = self.src[self.off(r)..self.end(last)];
                const next_text = self.src[next_start..next_end];
                try self.write("phi-not-first", try std.mem.concat(self.a, u8, &.{ self.src[0..self.off(r)], next_text, "\n  ", phi_text, self.src[next_end..] }));
            }
            // Entries: drop the last, repeat the first with another value, add one.
            var open: usize = inst.toks.len;
            var first_label: ?Tok = null;
            for (inst.toks, 0..) |t, k| {
                if (t.is(.punct, "[")) open = k;
                if (first_label == null and t.is(.punct, "]") and k > 0) first_label = inst.toks[k - 1];
            }
            if (open > 0 and inst.toks[open - 1].is(.punct, ","))
                try self.write("phi-drop-entry", try self.splice(self.off(inst.toks[open - 1]), self.end(last), ""));
            if (first_label) |l| {
                try self.write("phi-dup-entry", try self.splice(self.end(last), self.end(last), try std.fmt.allocPrint(self.a, ", [ undef, {s} ]", .{l.text})));
            }
            const own = if (b.label) |l| try std.fmt.allocPrint(self.a, "%{s}", .{l.text}) else "%0";
            try self.write("phi-extra-entry", try self.splice(self.end(last), self.end(last), try std.fmt.allocPrint(self.a, ", [ undef, {s} ]", .{own})));
            return;
        };
    }

    /// Terminators: a branch to the entry block; a branch condition of another type.
    fn terminators(self: *Mutator, f: *const module.Function) !void {
        const entry: S = if (f.blocks[0].label) |l| try std.fmt.allocPrint(self.a, "%{s}", .{l.text}) else try std.fmt.allocPrint(self.a, "%{d}", .{f.entry_number.?});
        var did: [2]bool = @splat(false);
        for (f.blocks) |b| {
            const t = b.insts[b.insts.len - 1].toks;
            if (!t[0].is(.word, "br")) continue;
            if (!did[0]) for (t, 0..) |x, k| if (x.is(.word, "label") and k + 1 < t.len) {
                did[0] = true;
                try self.write("br-to-entry", try self.replaceTok(t[k + 1], entry));
                break;
            };
            if (!did[1] and t.len > 1 and t[1].is(.word, "i1")) {
                did[1] = true;
                try self.write("br-cond-type", try self.replaceTok(t[1], "i32"));
            }
        }
    }

    /// Calls: callee forms, calling convention, `tail` placement, a named void call; a callee
    /// also defined in the module.
    fn calls(self: *Mutator, mod: *const module.Module, f: *const module.Function) !void {
        outer: for (f.blocks) |b| for (b.insts) |inst| {
            for (inst.toks, 0..) |t, k| {
                if (!t.is(.word, "call")) continue;
                try self.write("call-fastcc", try self.splice(self.end(t), self.end(t), " fastcc"));
                for (inst.toks[k + 1 ..]) |x| if (x.kind == .global) {
                    try self.write("call-constexpr-callee", try self.replaceTok(x, try std.fmt.allocPrint(self.a, "bitcast (ptr {s} to ptr)", .{x.text})));
                    try self.write("call-musttail", try self.replaceTok(inst.toks[0], if (inst.toks[0].is(.word, "tail")) "musttail" else "musttail call"));
                    break;
                };
                break :outer;
            }
        };
        // `tail` before an opcode other than `call`.
        outer: for (f.blocks) |b| for (b.insts) |inst| {
            if (inst.result != null and !inst.implicit and !inst.toks[0].is(.word, "tail") and !inst.toks[0].is(.word, "call") and !inst.toks[0].is(.word, "phi")) {
                try self.write("tail-non-call", try self.replaceTok(inst.toks[0], try std.fmt.allocPrint(self.a, "tail {s}", .{inst.toks[0].text})));
                break :outer;
            }
        };
        for (mod.functions) |g| {
            if (g.defined) continue;
            try self.write("callee-defined", try std.mem.concat(self.a, u8, &.{ self.src, "\ndefine void ", g.name.text, "() {\n  ret void\n}\n" }));
            break;
        }
    }

    /// Instruction attachments: unknown kinds and malformed attachments.
    fn attachments(self: *Mutator, f: *const module.Function) !void {
        for (f.blocks) |b| for (b.insts) |inst| {
            const last = inst.toks[inst.toks.len - 1];
            try self.write("attach-kind", try self.splice(self.end(last), self.end(last), ", !llvmlean !{}"));
            try self.write("attach-malformed", try self.splice(self.end(last), self.end(last), ", !dbg"));
            return;
        };
    }

    /// The datalayout: each spec dropped, repeated, and with a bad number; an empty spec;
    /// big-endian; an unknown specifier.
    fn datalayout(self: *Mutator) !void {
        var dl: ?Tok = null;
        for (self.toks, 0..) |t, i| if (t.is(.word, "datalayout") and i + 2 < self.toks.len) {
            dl = self.toks[i + 2];
            break;
        };
        const tok = dl orelse return;
        const body = tok.text[1 .. tok.text.len - 1];
        var specs: std.ArrayList(S) = .empty;
        var it = std.mem.splitScalar(u8, body, '-');
        while (it.next()) |s| try specs.append(self.a, s);
        for (specs.items, 0..) |s, i| {
            try self.layoutVariant(specs.items, i, null, try std.fmt.allocPrint(self.a, "dl-drop-{d}", .{i}));
            try self.layoutVariant(specs.items, i, try std.fmt.allocPrint(self.a, "{s}-{s}", .{ s, s }), try std.fmt.allocPrint(self.a, "dl-dup-{d}", .{i}));
            // The last number of the spec, made non-power-of-two, signed and underscored.
            var j = s.len;
            while (j > 0 and std.ascii.isDigit(s[j - 1])) j -= 1;
            if (j < s.len) {
                const head = s[0..j];
                const num = s[j..];
                try self.layoutVariant(specs.items, i, try std.fmt.allocPrint(self.a, "{s}24", .{head}), try std.fmt.allocPrint(self.a, "dl-odd-{d}", .{i}));
                try self.layoutVariant(specs.items, i, try std.fmt.allocPrint(self.a, "{s}+{s}", .{ head, num }), try std.fmt.allocPrint(self.a, "dl-plus-{d}", .{i}));
                try self.layoutVariant(specs.items, i, try std.fmt.allocPrint(self.a, "{s}{s}_0", .{ head, num }), try std.fmt.allocPrint(self.a, "dl-underscore-{d}", .{i}));
                try self.layoutVariant(specs.items, i, try std.fmt.allocPrint(self.a, "{s}0", .{head}), try std.fmt.allocPrint(self.a, "dl-zero-{d}", .{i}));
            }
        }
        try self.write("dl-empty-spec", try self.replaceTok(tok, try std.fmt.allocPrint(self.a, "\"{s}--n32\"", .{body})));
        try self.write("dl-big-endian", try self.replaceTok(tok, try std.fmt.allocPrint(self.a, "\"{s}-E\"", .{body})));
        try self.write("dl-unknown", try self.replaceTok(tok, try std.fmt.allocPrint(self.a, "\"{s}-z1\"", .{body})));
    }

    fn layoutVariant(self: *Mutator, specs: []const S, i: usize, with: ?S, name: S) !void {
        var b: std.ArrayList(u8) = .empty;
        try b.append(self.a, '"');
        var first = true;
        for (specs, 0..) |s, k| {
            const v = if (k == i) (with orelse continue) else s;
            if (!first) try b.append(self.a, '-');
            try b.appendSlice(self.a, v);
            first = false;
        }
        try b.append(self.a, '"');
        var dl: ?Tok = null;
        for (self.toks, 0..) |t, k| if (t.is(.word, "datalayout") and k + 2 < self.toks.len) {
            dl = self.toks[k + 2];
            break;
        };
        try self.write(name, try self.replaceTok(dl.?, b.items));
    }

    fn run(self: *Mutator, with_datalayout: bool) !void {
        try self.tokens();
        try self.topLevel();
        try self.references();
        try self.attributeGroups();
        try self.metadata();
        if (with_datalayout) try self.datalayout();
        var fail: module.Failure = .{};
        // The remaining families need a parsed module.
        const mod = module.parse(self.a, self.src, &fail) catch return;
        try self.globals(&mod);
        try self.headers(&mod);
        for (mod.functions) |*f| {
            if (!f.defined) continue;
            try self.locals(f);
            try self.operands(&mod, f);
            try self.phis(f);
            try self.terminators(f);
            try self.calls(&mod, f);
            try self.attachments(f);
            break;
        }
    }
};

fn isTypeName(w: S) bool {
    if (w.len > 1 and w[0] == 'i') {
        for (w[1..]) |c| if (!std.ascii.isDigit(c)) return false;
        return true;
    }
    for ([_]S{ "float", "bfloat", "half", "double", "ptr" }) |x| if (std.mem.eql(u8, w, x)) return true;
    return false;
}

const AIR_LAYOUT = "target datalayout = \"e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32\"\n";

/// Writes each `;; ==== name` section of ROWS as OUTDIR/name.ll, after the AIR datalayout.
fn split(io: std.Io, a: Allocator, rows_path: S, dir: S) !void {
    const rows = try read(io, a, rows_path);
    var it = std.mem.splitSequence(u8, rows, ";; ==== ");
    _ = it.next();
    var n: usize = 0;
    while (it.next()) |section| {
        const nl = std.mem.indexOfScalar(u8, section, '\n') orelse continue;
        const path = try std.fmt.allocPrint(a, "{s}/{s}.ll", .{ dir, section[0..nl] });
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = try std.mem.concat(a, u8, &.{ AIR_LAYOUT, section[nl + 1 ..] }) });
        n += 1;
    }
    try out(io, try std.fmt.allocPrint(a, "rows: {d}\n", .{n}));
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len == 3 and std.mem.eql(u8, args[1], "verdict")) return verdict(init.io, a, args[2]);
    if (args.len == 4 and std.mem.eql(u8, args[1], "compare")) return compare(init.io, a, args[2], args[3]);
    if ((args.len == 4 or args.len == 5) and std.mem.eql(u8, args[1], "mutate")) {
        const src = try read(init.io, a, args[2]);
        var lf: lex.Failure = .{};
        // An input that does not lex has no token-level mutations.
        const toks = lex.lex(a, src, &lf) catch return out(init.io, "mutations: 0\n");
        var m: Mutator = .{ .a = a, .io = init.io, .src = src, .toks = toks, .dir = args[3] };
        try m.run(args.len == 5 and std.mem.eql(u8, args[4], "datalayout"));
        return out(init.io, try std.fmt.allocPrint(a, "mutations: {d}\n", .{m.count}));
    }
    if (args.len == 4 and std.mem.eql(u8, args[1], "split")) return split(init.io, a, args[2], args[3]);
    std.debug.print("usage: oracle verdict FILE | compare ORIG REPRINT | mutate FILE OUTDIR [datalayout] | split ROWS OUTDIR\n", .{});
    std.process.exit(2);
}
