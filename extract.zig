// SPDX-License-Identifier: Apache-2.0
//! CLI for llvmlean: whole-function LLVM IR / AIR -> Lean translation (`--lean`), the same
//! translation as a pass/fail check (`--audit`), and instruction inventory (`--inventory`).

const std = @import("std");
const llvmlean = @import("root.zig");
const translate = @import("translate.zig");
const S = []const u8;

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn read(io: std.Io, a: std.mem.Allocator, path: S) !S {
    return std.Io.Dir.cwd().readFileAlloc(io, path, a, .limited(128 * 1024 * 1024));
}

/// Translates `fn_name` from `mod`, or prints the failure and exits 1.
fn translateOrExit(a: std.mem.Allocator, mod: *const llvmlean.Module, path: S, fn_name: S, def_name: S, w: *std.Io.Writer) void {
    var fail: translate.Failure = .{};
    translate.translate(a, mod, fn_name, def_name, w, &fail) catch |err| {
        std.debug.print("llvmlean: {s}: {s} in @{s} at {s}:{d} (source {s}:{d}:{d}): {s}\n", .{
            @errorName(err), fail.reason, fn_name, path, fail.line, fail.loc.file, fail.loc.line, fail.loc.column, fail.text,
        });
        std.process.exit(1);
    };
}

/// `--audit [--fn NAME] <ir.ll>...`: passes only if every file parses to its end, defines at
/// least one function, and every function (or the named one) translates. It is the translator
/// itself, so the audit and the translation cannot disagree.
fn runAudit(a: std.mem.Allocator, io: std.Io, args: []const S) !void {
    var fn_filter: ?S = null;
    var i: usize = 2;
    if (i + 1 < args.len and eq(args[i], "--fn")) {
        fn_filter = args[i + 1];
        i += 2;
    }
    if (i >= args.len) return error.ExpectedIrPaths;
    for (args[i..]) |path| {
        const mod = llvmlean.Module.parse(a, try read(io, a, path)) catch |err| {
            std.debug.print("llvmlean: {s}: {s}\n", .{ @errorName(err), path });
            std.process.exit(1);
        };
        if (mod.functions.len == 0) {
            std.debug.print("llvmlean: NoFunction: {s} defines no function\n", .{path});
            std.process.exit(1);
        }
        var sink = std.Io.Writer.Allocating.init(a);
        if (fn_filter) |name| {
            translateOrExit(a, &mod, path, name, "audit", &sink.writer);
        } else for (mod.functions) |f| {
            translateOrExit(a, &mod, path, f.name, "audit", &sink.writer);
        }
    }
}

fn runInventory(io: std.Io, a: std.mem.Allocator, args: []const S) !void {
    if (args.len < 3) return error.ExpectedIrPaths;
    var buf: [65536]u8 = undefined;
    var stream = std.Io.File.stdout().writer(io, &buf);
    const out = &stream.interface;
    for (args[2..]) |path| {
        const ir = try read(io, a, path);
        const mod = try llvmlean.Module.parse(a, ir);
        try llvmlean.emitInventory(out, path, &mod);
    }
    try out.flush();
}

/// `--lean <ir.ll> <function> <lean-def-name>`: print the whole function as a Lean `Llvmlean.Func`.
fn runLean(io: std.Io, a: std.mem.Allocator, args: []const S) !void {
    if (args.len != 5) return error.ExpectedIrFunctionAndDefName;
    const path = args[2];
    const mod = try llvmlean.Module.parse(a, try read(io, a, path));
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
