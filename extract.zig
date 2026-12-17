// SPDX-License-Identifier: Apache-2.0
//! CLI for llvmlean: whole-function LLVM IR / AIR -> Lean translation (`--lean`),
//! standalone fast-math auditing (`--audit`) and instruction inventory (`--inventory`).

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

fn parseMode(raw: S) !llvmlean.Mode {
    if (eq(raw, "precise")) return .precise;
    if (eq(raw, "fast")) return .fast;
    return error.InvalidMode;
}

fn printDiag(diag: llvmlean.Diagnostic, err: anyerror) void {
    std.debug.print("llvmlean: {s} in @{s} at {s}:{d}:{d} (flag {s}): {s}\n", .{
        @errorName(err),
        diag.function,
        diag.loc.file,
        diag.loc.line,
        diag.loc.column,
        diag.flag,
        diag.instruction,
    });
}

fn runAudit(io: std.Io, a: std.mem.Allocator, args: []const S) !void {
    var mode: llvmlean.Mode = .precise;
    var fn_filter: ?S = null;
    var i: usize = 2;
    while (i < args.len) : (i += 1) {
        if (eq(args[i], "--mode") and i + 1 < args.len) {
            mode = try parseMode(args[i + 1]);
            i += 1;
        } else if (eq(args[i], "--fn") and i + 1 < args.len) {
            fn_filter = args[i + 1];
            i += 1;
        } else break;
    }
    if (i >= args.len) return error.ExpectedIrPaths;
    for (args[i..]) |path| {
        const ir = try read(io, a, path);
        const mod = try llvmlean.Module.parse(a, ir);
        var diag: llvmlean.Diagnostic = .{};
        llvmlean.auditModuleFastMath(&mod, fn_filter, mode, &diag) catch |err| {
            printDiag(diag, err);
            std.process.exit(1);
        };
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
    var fail: translate.Failure = .{};
    translate.translate(a, &mod, args[3], args[4], &out.writer, &fail) catch |err| {
        std.debug.print("llvmlean: {s}: {s} at {s}:{d}: {s}\n", .{ @errorName(err), fail.reason, path, fail.line, fail.text });
        std.process.exit(1);
    };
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
        try runAudit(init.io, a, args);
    } else if (eq(args[1], "--inventory")) {
        try runInventory(init.io, a, args);
    } else if (eq(args[1], "--lean")) {
        try runLean(init.io, a, args);
    } else return error.UnknownMode;
}
