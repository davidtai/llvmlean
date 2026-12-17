// SPDX-License-Identifier: Apache-2.0
//! CLI for llvmlean: whole-function AIR -> Lean translation (`--lean`), the same translation as
//! a pass/fail check (`--audit`), and instruction inventory (`--inventory`). `--lean` and
//! `--audit` read only admitted inputs (`gate.zig`).

const std = @import("std");
const llvmlean = @import("root.zig");
const module = llvmlean.module;
const translate = llvmlean.translate;
const gate = llvmlean.gate;
const S = []const u8;

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn read(io: std.Io, a: std.mem.Allocator, path: S) !S {
    return std.Io.Dir.cwd().readFileAlloc(io, path, a, .limited(128 * 1024 * 1024));
}

/// Reads `path` once and parses those bytes only if the admission manifest admits them, or
/// prints the failure and exits 1.
fn parseAdmittedOrExit(io: std.Io, a: std.mem.Allocator, path: S) !module.Module {
    const bytes = try read(io, a, path);
    gate.require(gate.MANIFEST, bytes) catch |err| {
        std.debug.print("llvmlean: {s}: {s} is not an admitted input (admission/manifest.tsv)\n", .{ @errorName(err), path });
        std.process.exit(1);
    };
    return parseOrExit(a, bytes, path);
}

/// Parses `bytes` (read from `path`), or prints the failure and exits 1.
fn parseOrExit(a: std.mem.Allocator, bytes: S, path: S) !module.Module {
    var fail: module.Failure = .{};
    return module.parse(a, bytes, &fail) catch |err| {
        std.debug.print("llvmlean: {s}: {s} at {s}:{d}:{d}\n", .{ @errorName(err), fail.reason, path, fail.line, fail.col });
        std.process.exit(1);
    };
}

/// Translates `fn_name` from `mod`, or prints the failure and exits 1.
fn translateOrExit(a: std.mem.Allocator, mod: *const module.Module, path: S, fn_name: S, def_name: S, w: *std.Io.Writer) void {
    var fail: translate.Failure = .{};
    translate.translate(a, mod, fn_name, def_name, w, &fail) catch |err| {
        std.debug.print("llvmlean: {s}: {s} in @{s} at {s}:{d}:{d} (source {s}:{d}:{d})\n", .{
            @errorName(err), fail.reason, fn_name, path, fail.line, fail.col, fail.loc.file, fail.loc.line, fail.loc.column,
        });
        std.process.exit(1);
    };
}

/// `--audit [--fn NAME] <ir.ll>...`: passes only if every file is admitted, parses, defines at
/// least one function, and every defined function (or the named one) translates. It is the
/// translator itself, so the audit and the translation cannot disagree.
fn runAudit(a: std.mem.Allocator, io: std.Io, args: []const S) !void {
    var fn_filter: ?S = null;
    var i: usize = 2;
    if (i + 1 < args.len and eq(args[i], "--fn")) {
        fn_filter = args[i + 1];
        i += 2;
    }
    if (i >= args.len) return error.ExpectedIrPaths;
    for (args[i..]) |path| {
        const mod = try parseAdmittedOrExit(io, a, path);
        var defined: usize = 0;
        for (mod.functions) |f| {
            if (f.defined) defined += 1;
        }
        if (defined == 0) {
            std.debug.print("llvmlean: NoFunction: {s} defines no function\n", .{path});
            std.process.exit(1);
        }
        var sink = std.Io.Writer.Allocating.init(a);
        if (fn_filter) |name| {
            translateOrExit(a, &mod, path, name, "audit", &sink.writer);
        } else for (mod.functions) |f| {
            if (!f.defined) continue;
            translateOrExit(a, &mod, path, f.name.text[1..], "audit", &sink.writer);
        }
    }
}

fn runInventory(io: std.Io, a: std.mem.Allocator, args: []const S) !void {
    if (args.len < 3) return error.ExpectedIrPaths;
    var buf: [65536]u8 = undefined;
    var stream = std.Io.File.stdout().writer(io, &buf);
    const out = &stream.interface;
    for (args[2..]) |path| {
        const mod = try parseOrExit(a, try read(io, a, path), path);
        try llvmlean.emitInventory(out, path, &mod);
    }
    try out.flush();
}

/// `--lean <ir.ll> <function> <lean-def-name>`: print the whole function as a Lean `Llvmlean.Func`.
/// `<function>` is an LLVM name without the `@` (`k`, `"k k"`). The input must be admitted.
fn runLean(io: std.Io, a: std.mem.Allocator, args: []const S) !void {
    if (args.len != 5) return error.ExpectedIrFunctionAndDefName;
    const path = args[2];
    const mod = try parseAdmittedOrExit(io, a, path);
    var out = std.Io.Writer.Allocating.init(a);
    translateOrExit(a, &mod, path, args[3], args[4], &out.writer);
    var buf: [65536]u8 = undefined;
    var stream = std.Io.File.stdout().writer(io, &buf);
    try stream.interface.writeAll(out.written());
    try stream.interface.flush();
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len < 2) return error.ExpectedArguments;
    if (eq(args[1], "--audit")) {
        try runAudit(a, init.io, args);
    } else if (eq(args[1], "--inventory")) {
        try runInventory(init.io, a, args);
    } else if (eq(args[1], "--lean")) {
        try runLean(init.io, a, args);
    } else return error.UnknownMode;
}
