// SPDX-License-Identifier: Apache-2.0
//! Generic CLI for llvmlean: spec-driven LLVM IR / AIR -> Lean extraction,
//! standalone fast-math auditing, and instruction inventory.

const std = @import("std");
const llvmlean = @import("root.zig");
const S = []const u8;

const DeclSpec = struct {
    name: S,
    match_contains: bool = false,
    rules: []const llvmlean.Rule = &.{},
};

const Spec = struct {
    mode: S = "precise",
    emit: S = "algebra",
    alg_type: S = "Arithmetic α",
    lean_output: S = "Llvm.lean",
    sites_output: ?S = null,
    spans_output: ?S = null,
    header: S = "",
    footer: S = "",
    casts: []const llvmlean.CastRule = &.{},
    calls: []const llvmlean.CallRule = &.{},
    opaque_leaf_calls: []const S = &.{},
    div_one_sqrt_op: ?S = null,
    strict_calls: bool = true,
    declarations: []const DeclSpec,
};

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

fn read(io: std.Io, a: std.mem.Allocator, path: S) !S {
    return std.Io.Dir.cwd().readFileAlloc(io, path, a, .limited(128 * 1024 * 1024));
}

fn save(io: std.Io, path: S, bytes: S) !void {
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = bytes });
}

fn parseMode(raw: S) !llvmlean.Mode {
    if (eq(raw, "precise")) return .precise;
    if (eq(raw, "fast")) return .fast;
    return error.InvalidMode;
}

fn parseFormat(raw: S) !llvmlean.EmitFormat {
    if (eq(raw, "algebra")) return .algebra;
    if (eq(raw, "expr_tree")) return .expr_tree;
    return error.InvalidFormat;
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

fn runSpec(io: std.Io, a: std.mem.Allocator, args: []const S) !void {
    if (args.len < 4) return error.ExpectedSpecOutDirAndIr;
    const spec = try std.json.parseFromSliceLeaky(Spec, a, try read(io, a, args[1]), .{});
    const out_dir = args[2];
    const mode = try parseMode(spec.mode);
    const format = try parseFormat(spec.emit);

    const cfg: llvmlean.LowerConfig = .{
        .format = format,
        .alg_type = spec.alg_type,
        .casts = spec.casts,
        .calls = spec.calls,
        .opaque_leaf_calls = spec.opaque_leaf_calls,
        .div_one_sqrt_op = spec.div_one_sqrt_op,
        .strict_calls = spec.strict_calls,
    };

    var modules: std.ArrayList(struct { path: S, mod: llvmlean.Module }) = .empty;
    for (args[3..]) |path| {
        const ir = try read(io, a, path);
        try modules.append(a, .{ .path = path, .mod = try llvmlean.Module.parse(a, ir) });
    }

    var lean = std.Io.Writer.Allocating.init(a);
    var sites = std.Io.Writer.Allocating.init(a);
    var spans = std.Io.Writer.Allocating.init(a);
    try lean.writer.writeAll(spec.header);

    for (spec.declarations) |decl| {
        var found_mod: ?*const llvmlean.Module = null;
        var found_fn: ?*const llvmlean.Function = null;
        var found_path: S = "";
        for (modules.items) |*item| {
            if (item.mod.findFunction(decl.name, decl.match_contains)) |f| {
                if (found_fn != null) return error.AmbiguousDeclaration;
                found_mod = &item.mod;
                found_fn = f;
                found_path = item.path;
            }
        }
        const func = found_fn orelse return error.FunctionNotFound;
        var diag: llvmlean.Diagnostic = .{};
        llvmlean.auditFunctionFastMath(found_mod.?, func, mode, &diag) catch |err| {
            printDiag(diag, err);
            std.process.exit(1);
        };
        if (spec.spans_output != null) {
            try spans.writer.writeAll(found_mod.?.ir[func.start..func.stop]);
        }
        for (decl.rules) |rule| {
            const term = llvmlean.lowerRule(a, func, cfg, rule) catch |err| {
                std.debug.print("llvmlean: rule {s} in @{s} failed: {s}\n", .{ rule.name, func.name, @errorName(err) });
                std.process.exit(1);
            };
            try lean.writer.writeAll(term.lean_def);
            if (spec.sites_output != null) {
                try sites.writer.print("{s}\t{d}\t{d}\t{s}\t{s}:{d}:{d}\n", .{
                    std.fs.path.basename(found_path),
                    term.start,
                    term.stop,
                    term.name,
                    term.loc.file,
                    term.loc.line,
                    term.loc.column,
                });
            }
        }
    }

    try lean.writer.writeAll(spec.footer);
    const lean_path = try std.fmt.allocPrint(a, "{s}/{s}", .{ out_dir, spec.lean_output });
    try save(io, lean_path, lean.written());
    if (spec.sites_output) |name| {
        const p = try std.fmt.allocPrint(a, "{s}/{s}", .{ out_dir, name });
        try save(io, p, sites.written());
    }
    if (spec.spans_output) |name| {
        const p = try std.fmt.allocPrint(a, "{s}/{s}", .{ out_dir, name });
        try save(io, p, spans.written());
    }
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len < 2) return error.ExpectedArguments;
    if (eq(args[1], "--audit")) {
        try runAudit(init.io, a, args);
    } else if (eq(args[1], "--inventory")) {
        try runInventory(init.io, a, args);
    } else {
        try runSpec(init.io, a, args);
    }
}
