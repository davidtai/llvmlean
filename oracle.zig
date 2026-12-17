// SPDX-License-Identifier: Apache-2.0
//! Test-only driver for the LLVM oracle (`test-oracle.sh`); not part of the translator.
//!
//!   oracle verdict FILE          prints `accept`, `outside-subset ERROR` (the front end accepts
//!                                and the translator rejects a function) or `reject ERROR`
//!   oracle compare ORIG REPRINT  translates every defined function of both modules and fails on
//!                                any difference; REPRINT is LLVM's re-print of ORIG
//!   oracle mutate FILE OUTDIR    writes mutations of FILE as OUTDIR/<name>.ll
//!
//! A mutation is any rewrite; `test-oracle.sh` lets LLVM decide which are valid.

const std = @import("std");
const lex = @import("lex.zig");
const module = @import("module.zig");
const translate = @import("translate.zig");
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

/// The translation of `f` (or the error name), as text.
fn term(a: Allocator, mod: *const module.Module, f: *const module.Function) !S {
    var w = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    translate.translate(a, mod, f.name.text[1..], "d", &w.writer, &fail) catch |err| return std.fmt.allocPrint(a, "error {s}", .{@errorName(err)});
    return w.written();
}

fn verdict(io: std.Io, a: Allocator, path: S) !void {
    var fail: module.Failure = .{};
    const mod = module.parse(a, try read(io, a, path), &fail) catch |err| {
        return out(io, try std.fmt.allocPrint(a, "reject {s} ({s} at {d}:{d})\n", .{ @errorName(err), fail.reason, fail.line, fail.col }));
    };
    for (mod.functions) |*f| {
        if (!f.defined) continue;
        const t = try term(a, &mod, f);
        if (std.mem.startsWith(u8, t, "error ")) return out(io, try std.fmt.allocPrint(a, "outside-subset {s} in {s}\n", .{ t[6..], f.name.text }));
    }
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
    re.datalayout = orig.datalayout;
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

/// Byte offset of a token in `src`.
fn off(src: S, t: lex.Tok) usize {
    return @intFromPtr(t.text.ptr) - @intFromPtr(src.ptr);
}

const Mutator = struct {
    a: Allocator,
    io: std.Io,
    src: S,
    toks: []const lex.Tok,
    dir: S,
    count: usize = 0,

    fn write(self: *Mutator, name: S, text: S) !void {
        const path = try std.fmt.allocPrint(self.a, "{s}/{s}.ll", .{ self.dir, name });
        try std.Io.Dir.cwd().writeFile(self.io, .{ .sub_path = path, .data = text });
        self.count += 1;
    }

    /// `src` with the bytes of `t` replaced by `with`.
    fn replaceTok(self: *Mutator, t: lex.Tok, with: S) !S {
        const o = off(self.src, t);
        return std.mem.concat(self.a, u8, &.{ self.src[0..o], with, self.src[o + t.text.len ..] });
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
            const o = off(self.src, t);
            try b.appendSlice(self.a, self.src[last..o]);
            const q = try self.quoted(if (t.kind == .global) '@' else '%', n, escape_first);
            try b.appendSlice(self.a, if (t.kind == .label) q[1..] else q);
            last = o + t.text.len;
        }
        try b.appendSlice(self.a, self.src[last..]);
        return b.items;
    }

    fn run(self: *Mutator) !void {
        try self.write("rejoin-space", try self.rejoin(" "));
        try self.write("rejoin-lines", try self.rejoin("\n\t "));
        try self.write("rejoin-comments", try self.rejoin(" ; decoy %x = fadd fast float @k !dbg !9 define \"\n "));
        try self.write("requote", try self.requote(false));
        try self.write("requote-escaped", try self.requote(true));

        var mod_fail: module.Failure = .{};
        // The remaining mutations need a parsed module.
        const mod = module.parse(self.a, self.src, &mod_fail) catch return;
        // Repeated top-level definitions; repeated attribute groups and named metadata merge.
        var line_it = std.mem.splitScalar(u8, self.src, '\n');
        var seen_global = false;
        var seen_declare = false;
        var seen_md = false;
        var seen_attr = false;
        var seen_named = false;
        while (line_it.next()) |line| {
            const dup = try std.mem.concat(self.a, u8, &.{ self.src, "\n", line, "\n" });
            if (!seen_global and line.len > 0 and line[0] == '@') {
                seen_global = true;
                try self.write("dup-global", dup);
            } else if (!seen_declare and std.mem.startsWith(u8, line, "declare ")) {
                seen_declare = true;
                try self.write("dup-declare", dup);
            } else if (!seen_md and line.len > 1 and line[0] == '!' and std.ascii.isDigit(line[1])) {
                seen_md = true;
                try self.write("dup-metadata", dup);
            } else if (!seen_attr and std.mem.startsWith(u8, line, "attributes #")) {
                seen_attr = true;
                try self.write("dup-attributes", dup);
            } else if (!seen_named and line.len > 1 and line[0] == '!' and !std.ascii.isDigit(line[1]) and !std.mem.startsWith(u8, line, "!llvm.module.flags")) {
                // (Repeating `!llvm.module.flags` breaks a verifier rule on unique flags, which
                // the front end does not model; no term depends on module flags.)
                seen_named = true;
                try self.write("dup-named-metadata", dup);
            }
        }

        // Local names, in the first defined function with two results.
        for (mod.functions) |f| {
            if (!f.defined) continue;
            var results: std.ArrayList(lex.Tok) = .empty;
            for (f.blocks) |b| for (b.insts) |i| if (i.result) |r| try results.append(self.a, r);
            if (results.items.len < 2) continue;
            const r0 = results.items[0];
            const r1 = results.items[1];
            try self.write("local-redefined", try self.replaceTok(r1, r0.text));
            // Named results only: `%x` and `%"x"` are one name.
            if (!(try lex.name(self.a, r0)).numbered)
                try self.write("local-redefined-quoted", try self.replaceTok(r1, try self.quoted('%', try lex.name(self.a, r0), false)));
            try self.write("local-undefined", try self.replaceTok(r0, "%__llvmlean_undefined"));
            if (f.blocks.len > 1) if (f.blocks[1].label) |l| {
                try self.write("label-redefined", try self.replaceTok(l, if (r0.text[1] == '"') r0.text[1..] else r0.text[1..]));
            };
            // An opcode after `tail` other than `call`.
            for (f.blocks) |b| for (b.insts) |i| {
                if (i.result != null and i.toks[0].kind == .word and !std.mem.eql(u8, i.toks[0].text, "tail") and !std.mem.eql(u8, i.toks[0].text, "call")) {
                    try self.write("tail-non-call", try self.replaceTok(i.toks[0], try std.fmt.allocPrint(self.a, "tail {s}", .{i.toks[0].text})));
                    break;
                }
            };
            break;
        }
        // References to undefined globals, metadata and attribute groups.
        for (self.toks) |t| {
            if (t.kind == .meta and std.ascii.isDigit(t.text[1])) {
                try self.write("metadata-undefined", try self.replaceTok(t, "!987654"));
                break;
            }
        }
        for (self.toks, 0..) |t, i| {
            if (t.kind == .attr and i > 0 and !self.toks[i - 1].is(.word, "attributes")) {
                try self.write("attributes-undefined", try self.replaceTok(t, "#98765"));
                break;
            }
        }
        // A function also defined under a declared callee's name.
        for (mod.functions) |f| {
            if (f.defined) continue;
            try self.write("callee-defined", try std.mem.concat(self.a, u8, &.{ self.src, "\ndefine void ", f.name.text, "() {\n  ret void\n}\n" }));
            break;
        }
        // A float operation rewritten as an integer one: its operands keep their float types.
        for (self.toks, 0..) |t, i| {
            if (t.is(.word, "fadd") and i + 1 < self.toks.len and self.toks[i + 1].is(.word, "float")) {
                const o = off(self.src, t);
                const end = off(self.src, self.toks[i + 1]) + self.toks[i + 1].text.len;
                try self.write("operand-type", try std.mem.concat(self.a, u8, &.{ self.src[0..o], "add i32", self.src[end..] }));
                break;
            }
        }
        // Literals outside LLVM's token grammar.
        for (self.toks) |t| {
            if (t.kind == .int and t.text.len > 0 and std.ascii.isDigit(t.text[0])) {
                try self.write("int-underscore", try self.replaceTok(t, try std.fmt.allocPrint(self.a, "{s}_0", .{t.text})));
                try self.write("int-plus", try self.replaceTok(t, try std.fmt.allocPrint(self.a, "+{s}", .{t.text})));
                break;
            }
        }
        for (self.toks) |t| {
            if (t.kind == .word and std.mem.eql(u8, t.text, "i32")) {
                try self.write("type-plus", try self.replaceTok(t, "i+32"));
                try self.write("type-underscore", try self.replaceTok(t, "i3_2"));
                break;
            }
        }
    }
};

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
    if (args.len == 4 and std.mem.eql(u8, args[1], "mutate")) {
        const src = try read(init.io, a, args[2]);
        var lf: lex.Failure = .{};
        // An input that does not lex has no token-level mutations.
        const toks = lex.lex(a, src, &lf) catch return out(init.io, "mutations: 0\n");
        var m: Mutator = .{ .a = a, .io = init.io, .src = src, .toks = toks, .dir = args[3] };
        try m.run();
        return out(init.io, try std.fmt.allocPrint(a, "mutations: {d}\n", .{m.count}));
    }
    if (args.len == 4 and std.mem.eql(u8, args[1], "split")) return split(init.io, a, args[2], args[3]);
    std.debug.print("usage: oracle verdict FILE | compare ORIG REPRINT | mutate FILE OUTDIR | split ROWS OUTDIR\n", .{});
    std.process.exit(2);
}
