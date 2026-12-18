// SPDX-License-Identifier: Apache-2.0
const std = @import("std");
const llvmlean = @import("root.zig");
const gate = @import("gate.zig");
const lex = @import("lex.zig");
const module = @import("module.zig");
const translate = @import("translate.zig");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const S = []const u8;

fn parse(a: Allocator, src: S) module.Error!module.Module {
    var fail: module.Failure = .{};
    return module.parse(a, src, &fail);
}

/// The Lean text of function `name` in `src`.
fn termOf(a: Allocator, src: S, name: S) ![]const u8 {
    const mod = try parse(a, src);
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    try translate.translate(a, &mod, name, "k", &out.writer, &fail);
    return out.written();
}

fn expectContains(hay: S, needle: S) !void {
    if (std.mem.indexOf(u8, hay, needle) == null) {
        std.debug.print("expected `{s}` in:\n{s}\n", .{ needle, hay });
        return error.TestExpectedEqual;
    }
}

fn replace(a: Allocator, s: S, pairs: []const [2]S) !S {
    var out = s;
    for (pairs) |p| {
        if (std.mem.indexOf(u8, out, p[0]) == null) {
            std.debug.print("`{s}` is not in the text\n", .{p[0]});
            return error.TestExpectedEqual;
        }
        out = try std.mem.replaceOwned(u8, a, out, p[0], p[1]);
    }
    return out;
}

// The AIR module frame of the tests: the target lines, then the definitions under test, then
// `AIR_TAIL` with the primitives' declarations and the attribute groups and named metadata in
// the exact forms of the meaning table. A kernel takes `local_unnamed_addr #0`.
const AIR_HEAD = "target datalayout = \"e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32\"\n" ++
    "target triple = \"air64_v29-apple-macosx27.2.0\"\n";
const AIR_ATTRS =
    \\attributes #0 = { convergent mustprogress nounwind "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" }
    \\attributes #1 = { mustprogress nofree nosync nounwind readnone willreturn }
    \\attributes #2 = { nounwind readnone willreturn }
    \\attributes #3 = { convergent mustprogress nounwind willreturn }
    \\attributes #4 = { convergent nounwind willreturn }
    \\attributes #5 = { mustprogress nocallback nofree nosync nounwind readnone speculatable willreturn }
    \\attributes #6 = { argmemonly mustprogress nocallback nofree nosync nounwind willreturn }
    \\attributes #7 = { nounwind }
    \\!air.compile_options = !{!900, !901, !902}
    \\!900 = !{!"air.compile.denorms_disable"}
    \\!901 = !{!"air.compile.fast_math_disable"}
    \\!902 = !{!"air.compile.framebuffer_fetch_enable"}
    \\!903 = !{!"tbaa"}
    \\
;
const AIR_DECLS =
    \\declare float @air.simd_sum.f32(float) local_unnamed_addr #3
    \\declare float @air.simd_broadcast.f32(float, i16) local_unnamed_addr #3
    \\declare float @air.rsqrt.f32(float) local_unnamed_addr #1
    \\declare void @air.wg.barrier(i32, i32, i32) local_unnamed_addr #3
    \\declare float @air.convert.f.f32.u.i32(i32) local_unnamed_addr #1
    \\declare float @llvm.fmuladd.f32(float, float, float) #5
    \\declare float @llvm.fma.f32(float, float, float) #5
    \\declare void @llvm.lifetime.start.p0i8(i64 immarg, i8* nocapture) #6
    \\declare void @llvm.lifetime.end.p0i8(i64 immarg, i8* nocapture) #6
    \\
;
const AIR_TAIL = AIR_DECLS ++ AIR_ATTRS;

/// `text` (definitions) in the AIR frame.
fn air(a: Allocator, text: S) !S {
    return std.mem.concat(a, u8, &.{ AIR_HEAD, text, "\n", AIR_TAIL });
}

/// `text` in the AIR frame without the declarations, for tests that declare primitives.
fn airNoDecls(a: Allocator, text: S) !S {
    return std.mem.concat(a, u8, &.{ AIR_HEAD, text, "\n", AIR_ATTRS });
}

test "lexer: tokens, names and failures" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var lf: lex.Failure = .{};
    const toks = try lex.lex(a, "%x = fadd float %\"a b\", 0x3FF0000000000000 ; c\n\"q r\": -l: 7: ... !dbg !{!\"s\"} #3 @5 0xR3F80 -1.5e+3", &lf);
    const kinds = [_]lex.Kind{ .local, .punct, .word, .word, .local, .punct, .float, .label, .label, .label, .ellipsis, .meta, .exclaim, .punct, .exclaim, .string, .punct, .attr, .global, .float, .float };
    try testing.expectEqual(kinds.len, toks.len);
    for (kinds, toks) |k, t| try testing.expectEqual(k, t.kind);
    try testing.expectEqual(@as(u32, 2), toks[7].line);
    try testing.expectEqual(@as(u32, 1), toks[7].col);

    // Each bad token fails with its position.
    const bad = [_]struct { src: S, line: u32, col: u32 }{
        .{ .src = "add i32 %a, 1_000", .line = 1, .col = 13 },
        .{ .src = "\n  align +4", .line = 2, .col = 9 },
        .{ .src = "0x", .line = 1, .col = 1 },
        .{ .src = "0xZZ", .line = 1, .col = 1 },
        .{ .src = "%5x", .line = 1, .col = 1 },
        .{ .src = "%", .line = 1, .col = 1 },
        .{ .src = "\"open", .line = 1, .col = 1 },
        .{ .src = "\"two\nlines\"", .line = 1, .col = 1 },
        .{ .src = "#x", .line = 1, .col = 1 },
        .{ .src = "..", .line = 1, .col = 1 },
        .{ .src = "1.5e", .line = 1, .col = 1 },
        .{ .src = "1.5x", .line = 1, .col = 1 },
        .{ .src = "-x", .line = 1, .col = 1 },
        .{ .src = "-", .line = 1, .col = 1 },
        .{ .src = "~", .line = 1, .col = 1 },
        .{ .src = "i+32", .line = 1, .col = 2 },
    };
    for (bad) |b| {
        lf = .{};
        try testing.expectError(error.BadToken, lex.lex(a, b.src, &lf));
        try testing.expectEqual(b.line, lf.line);
        try testing.expectEqual(b.col, lf.col);
    }

    // Name identity: unescaped bytes; numbered and quoted digits differ; `%05` is `%5`.
    const n = struct {
        fn of(al: Allocator, src: S) !lex.Name {
            var f: lex.Failure = .{};
            return lex.name(al, (try lex.lex(al, src, &f))[0]);
        }
    }.of;
    try testing.expect((try n(a, "%x")).eql(try n(a, "%\"x\"")));
    try testing.expect((try n(a, "%x")).eql(try n(a, "%\"\\78\"")));
    try testing.expect(!(try n(a, "%5")).eql(try n(a, "%\"5\"")));
    try testing.expect((try n(a, "%5")).eql(try n(a, "%05")));
    try testing.expect((try n(a, "@\"\\01air\"")).bytes[0] == 1);
    try testing.expectEqualStrings("a\\b", (try n(a, "%\"a\\\\b\"")).bytes);
    try testing.expectError(error.BadToken, n(a, "%\"a\\00\""));
    try testing.expectError(error.BadToken, n(a, "%\"a\\0\""));
    try testing.expectError(error.BadToken, n(a, "%\"a\\zz\""));
    try testing.expectError(error.BadToken, lex.name(a, toks[2]));
    try testing.expectError(error.BadToken, lex.unescape(a, "x"));

    // Metadata names are their unescaped bytes too (L4): `!\61ir.kernel` is `air.kernel`.
    const m = struct {
        fn of(al: Allocator, src: S) !S {
            var f: lex.Failure = .{};
            return lex.metaName(al, (try lex.lex(al, src, &f))[0]);
        }
    }.of;
    try testing.expectEqualStrings("air.kernel", try m(a, "!\\61ir.kernel"));
    try testing.expectEqualStrings("dbg", try m(a, "!\\64bg"));
    try testing.expectEqualStrings("a\\b", try m(a, "!a\\\\b"));
    try testing.expectError(error.BadToken, m(a, "!a\\zz"));
    try testing.expectError(error.BadToken, m(a, "!12"));
    try testing.expectError(error.BadToken, m(a, "%x"));
}

const NORM_IR = AIR_HEAD ++
    \\define void @norm_kernel(float %total, float %width, float %eps, float %w, float %x, float addrspace(1)* %out) local_unnamed_addr #0 !dbg !4 {
    \\entry:
    \\  %mean = fdiv float %total, %width, !dbg !10
    \\  %var = fadd float %mean, %eps, !dbg !11
    \\  %inv = tail call float @air.rsqrt.f32(float %var) #2, !dbg !12
    \\  %prod = fmul float %x, %inv, !dbg !13
    \\  %bf = fptrunc float %prod to bfloat, !dbg !14
    \\  %ext = fpext bfloat %bf to float, !dbg !15
    \\  %scaled = fmul float %w, %ext, !dbg !16
    \\  store float %scaled, float addrspace(1)* %out, align 4, !dbg !17
    \\  ret void
    \\}
    \\!1 = !DIFile(filename: "norm.hpp", directory: "/src")
    \\!4 = distinct !DISubprogram(name: "norm_kernel", file: !1, line: 10)
    \\!5 = distinct !DILexicalBlock(scope: !4, file: !1, line: 12)
    \\!10 = !DILocation(line: 21, column: 9, scope: !5)
    \\!11 = !DILocation(line: 22, column: 9, scope: !5)
    \\!12 = !DILocation(line: 23, column: 12, scope: !5)
    \\!13 = !DILocation(line: 28, column: 16, scope: !4)
    \\!14 = !DILocation(line: 28, column: 11, scope: !4)
    \\!15 = !DILocation(line: 29, column: 15, scope: !4)
    \\!16 = !DILocation(line: 29, column: 10, scope: !4)
    \\!17 = !DILocation(line: 30, column: 5, scope: !4)
    \\
++ AIR_TAIL;

test "parse module, debug locations, inventory" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const mod = try parse(a, NORM_IR);
    try testing.expect(mod.functions[0].defined and !mod.functions[1].defined);
    try testing.expectEqual(@as(usize, 0), (try parse(a, " \n; only a comment\n")).functions.len);
    // A file cut off inside a function body fails (review finding: truncated input).
    try testing.expectError(error.Syntax, parse(a, "define void @f() {\n  ret void\n"));

    const func = &mod.functions[0];
    try testing.expectEqualStrings("norm.hpp", func.loc.file);
    try testing.expectEqual(@as(u32, 10), func.loc.line);
    try testing.expectEqual(@as(u32, 23), func.blocks[0].insts[2].loc.line);
    try testing.expectEqual(@as(u32, 12), func.blocks[0].insts[2].loc.column);
    _ = try termOf(a, NORM_IR, "norm_kernel");

    var inv_buf = std.Io.Writer.Allocating.init(a);
    try llvmlean.emitInventory(&inv_buf.writer, "norm.ll", &mod);
    try expectContains(inv_buf.written(), "norm.ll\t8\t3\tfmul\tfmul\t%prod = fmul float %x , %inv\n");
}

test "fast-math flags fail translation, with the source location" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    for (module.FAST_MATH_FLAGS) |fmf| {
        const ir = try air(a, try std.fmt.allocPrint(a,
            \\define void @bad_fmf(float %a, float %b) local_unnamed_addr #0 {{
            \\  %r = fmul {s} float %a, %b, !dbg !2
            \\  ret void
            \\}}
            \\!1 = !DIFile(filename: "k.hpp", directory: "/s")
            \\!3 = distinct !DISubprogram(name: "bad_fmf", file: !1, line: 1)
            \\!2 = !DILocation(line: 9, column: 4, scope: !3)
        , .{fmf}));
        const mod = try parse(a, ir);
        var fail: translate.Failure = .{};
        var out = std.Io.Writer.Allocating.init(a);
        try testing.expectError(error.FastMathFlag, translate.translate(a, &mod, "bad_fmf", "k", &out.writer, &fail));
        try testing.expectEqualStrings(fmf, fail.reason);
        try testing.expectEqualStrings("k.hpp", fail.loc.file);
        try testing.expectEqual(@as(u32, 9), fail.loc.line);
        try testing.expectEqual(@as(u32, 4), fail.line);
        try testing.expectEqual(@as(u32, 13), fail.col);
    }
}

// Translation tests. Each rule: IR in, expected Lean text out, and a mutation of the IR that must
// change the text. Registers: %p = 0, %n = 1, %x = 2, %b = 3, %v = 4; the first result is 5.
// The body starts on line 9.
const PRELUDE = AIR_HEAD ++
    \\@tg = internal unnamed_addr addrspace(3) global [4 x float] undef, align 4
    \\@tgf = internal unnamed_addr addrspace(3) global float undef, align 4
    \\@cst = internal unnamed_addr addrspace(2) global i32 undef, align 4
    \\@tgzero = internal unnamed_addr addrspace(3) global float zeroinitializer, align 4
    \\@tgone = internal unnamed_addr addrspace(3) global float 1.000000e+00, align 4
    \\define void @k(bfloat addrspace(1)* noundef %p, i32 noundef %n, float %x, bfloat %b, <4 x bfloat> %v) local_unnamed_addr #0 {
    \\
;
const POSTLUDE = "\n  ret void\n}\n" ++ AIR_TAIL;

fn lean(a: Allocator, body: S) ![]const u8 {
    return termOf(a, try std.mem.concat(a, u8, &.{ PRELUDE, body, POSTLUDE }), "k");
}

fn expectRule(a: Allocator, body: S, expected: S, mutated: S) !void {
    const got = try lean(a, body);
    try expectContains(got, expected);
    const got_mut = try lean(a, mutated);
    try testing.expect(!std.mem.eql(u8, got, got_mut));
}

fn expectReject(a: Allocator, body: S, err: anyerror) !void {
    if (lean(a, body)) |_| {
        std.debug.print("`{s}` translated, expected {s}\n", .{ body, @errorName(err) });
        return error.TestExpectedError;
    } else |got| if (got != err) {
        std.debug.print("`{s}`: expected {s}, got {s}\n", .{ body, @errorName(err), @errorName(got) });
        return error.TestExpectedError;
    }
}

test "every translation rule: expected Lean term, and a mutation changes it" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const rules = [_][3]S{
        .{ "  %r = add nuw nsw i32 %n, 7", "(some 5, .ibin .add { nuw := true, nsw := true } 32 (.reg 1) (.int 32 7))", "  %r = add nuw i32 %n, 7" },
        .{ "  %r = sub i32 %n, -1", "(some 5, .ibin .sub {} 32 (.reg 1) (.int 32 4294967295))", "  %r = sub i32 -1, %n" },
        .{ "  %r = mul i32 %n, %n", ".ibin .mul {} 32 (.reg 1) (.reg 1)", "  %r = shl i32 %n, %n" },
        .{ "  %r = or i32 %n, 1", ".ibin .or {} 32 (.reg 1) (.int 32 1)", "  %r = or i32 %n, 2" },
        .{ "  %r = lshr exact i32 %n, 2", ".ibin .lshr { exact := true } 32", "  %r = ashr exact i32 %n, 2" },
        .{ "  %r = and i32 %n, 3", ".ibin .and {} 32", "  %r = xor i32 %n, 3" },
        .{ "  %r = udiv i32 %n, 3", ".ibin .udiv {} 32", "  %r = urem i32 %n, 3" },
        .{ "  %r = sdiv i32 %n, 3", ".ibin .sdiv {} 32", "  %r = srem i32 %n, 3" },
        .{ "  %r = icmp ult i32 %n, 3", ".icmp .ult (.int 32) (.reg 1) (.int 32 3)", "  %r = icmp ule i32 %n, 3" },
        .{ "  %r = icmp eq i32 %n, 0", ".icmp .eq (.int 32)", "  %r = icmp ne i32 %n, 0" },
        .{ "  %r = fadd float %x, 1.000000e+00", ".fbin .fadd .f32 (.reg 2) (.flt .f32 1065353216)", "  %r = fadd float 1.000000e+00, %x" },
        .{ "  %r = fmul bfloat %b, %b", ".fbin .fmul .bf16 (.reg 3) (.reg 3)", "  %r = fmul bfloat %b, 0xR3F80" },
        .{ "  %r = fdiv float %x, 0x3FF0000000000000", ".fbin .fdiv .f32 (.reg 2) (.flt .f32 1065353216)", "  %r = fdiv float %x, 0x4000000000000000" },
        .{ "  %r = fsub float %x, -0.000000e+00", ".fbin .fsub .f32 (.reg 2) (.flt .f32 2147483648)", "  %r = fsub float %x, 0.000000e+00" },
        .{ "  %r = fneg float %x", ".fneg .f32 (.reg 2)", "  %r = fneg float 0.000000e+00" },
        .{ "  %r = fpext bfloat %b to float", ".cast .fpext .bf16 .f32 (.reg 3)", "  %r = fpext bfloat 0xR0000 to float" },
        .{ "  %r = fptrunc float %x to bfloat", ".cast .fptrunc .f32 .bf16 (.reg 2)", "  %r = fptrunc float 1.000000e+00 to bfloat" },
        .{ "  %r = zext i32 %n to i64", ".cast .zext (.int 32) (.int 64) (.reg 1)", "  %r = sext i32 %n to i64" },
        .{ "  %r = trunc i32 %n to i16", ".cast .trunc (.int 32) (.int 16) (.reg 1)", "  %r = trunc i32 %n to i8" },
        .{ "  %r = sext i32 %n to i64", ".cast .sext (.int 32) (.int 64)", "  %r = sext i32 %n to i48" },
        .{ "  %r = uitofp i32 %n to float", ".cast .uitofp (.int 32) .f32 (.reg 1)", "  %r = sitofp i32 %n to float" },
        .{ "  %r = ptrtoint bfloat addrspace(1)* %p to i64", ".cast .ptrtoint (.ptr 1) (.int 64) (.reg 0)", "  %r = ptrtoint bfloat addrspace(1)* %p to i32" },
        .{ "  %r = bitcast bfloat addrspace(1)* %p to float addrspace(1)*", ".cast .bitcast (.ptr 1) (.ptr 1) (.reg 0)", "  %r = bitcast bfloat addrspace(1)* undef to float addrspace(1)*" },
        .{ "  %r = select i1 true, float %x, float 0.000000e+00", ".select .f32 (.int 1 1) (.reg 2) (.flt .f32 0)", "  %r = select i1 false, float %x, float 0.000000e+00" },
        .{ "  %r = freeze i32 %n", "(some 5, .freeze (.int 32) (.reg 1))", "  %r = freeze i32 0" },
        // llvmlean#1 finding: an index change (i + 0 vs i + 1) must change the term.
        .{ "  %r = getelementptr inbounds bfloat, bfloat addrspace(1)* %p, i64 1", ".gep true .bf16 (.reg 0) [((.int 64), (.int 64 1))]", "  %r = getelementptr inbounds bfloat, bfloat addrspace(1)* %p, i64 0" },
        .{ "  %i = add i64 0, 0\n  %r = getelementptr [4 x float], [4 x float] addrspace(3)* @tg, i64 0, i64 %i", ".gep false (.arr 4 .f32) (.glob 0) [((.int 64), (.int 64 0)), ((.int 64), (.reg 5))]", "  %i = add i64 0, 0\n  %r = getelementptr [4 x float], [4 x float] addrspace(3)* @tg, i64 1, i64 %i" },
        .{ "  %r = load bfloat, bfloat addrspace(1)* %p, align 2, !tbaa !903", ".load .bf16 (.reg 0) 2", "  %r = load bfloat, bfloat addrspace(1)* %p, align 4" },
        .{ "  %q = bitcast bfloat addrspace(1)* %p to <4 x bfloat> addrspace(1)*\n  %r = load <4 x bfloat>, <4 x bfloat> addrspace(1)* %q, align 8", ".load (.vec 4 .bf16) (.reg 5) 8", "  %q = bitcast bfloat addrspace(1)* %p to <2 x bfloat> addrspace(1)*\n  %r = load <2 x bfloat>, <2 x bfloat> addrspace(1)* %q, align 8" },
        .{ "  store float %x, float addrspace(3)* @tgf, align 4", "(none, .store .f32 (.reg 2) (.glob 0) 4)", "  store float 0.000000e+00, float addrspace(3)* @tgf, align 4" },
        .{ "  %r = extractelement <4 x bfloat> %v, i64 2", ".extract (.vec 4 .bf16) (.reg 4) (.int 64 2)", "  %r = extractelement <4 x bfloat> %v, i64 3" },
        .{ "  %r = insertelement <4 x bfloat> poison, bfloat %b, i64 0", ".insert (.vec 4 .bf16) (.poison (.vec 4 .bf16)) (.reg 3) (.int 64 0)", "  %r = insertelement <4 x bfloat> zeroinitializer, bfloat %b, i64 0" },
        .{ "  %r = alloca [4 x float], align 4", "(some 5, .alloca (.arr 4 .f32) 4)", "  %r = alloca [4 x float], align 8" },
        .{ "  %r = tail call float @air.simd_sum.f32(float %x) #4", ".call (.simdSum .f32) [(.reg 2)]", "  %r = tail call float @air.rsqrt.f32(float %x) #2" },
        .{ "  %r = tail call float @air.simd_broadcast.f32(float %x, i16 0) #4", ".call (.simdBroadcast .f32) [(.reg 2), (.int 16 0)]", "  %r = tail call float @air.simd_broadcast.f32(float %x, i16 1) #4" },
        .{ "  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #4", "(none, .call .wgBarrier [(.int 32 2), (.int 32 5), (.int 32 1)])", "  tail call void @air.wg.barrier(i32 1, i32 5, i32 1) #4" },
        .{ "  %r = tail call float @air.convert.f.f32.u.i32(i32 %n) #2", ".call .convertF32U32 [(.reg 1)]", "  %r = tail call float @air.convert.f.f32.u.i32(i32 7) #2" },
        .{ "  %r = tail call float @llvm.fmuladd.f32(float %x, float 2.000000e+00, float %x)", ".call (.fmuladd .f32) [(.reg 2), (.flt .f32 1073741824), (.reg 2)]", "  %r = tail call float @llvm.fmuladd.f32(float 2.000000e+00, float %x, float %x)" },
        .{ "  %s = alloca i8, align 1\n  call void @llvm.lifetime.start.p0i8(i64 1, i8* nonnull %s) #7", "(none, .call .lifetimeStart [(.int 64 1), (.reg 5)])", "  %s = alloca i8, align 1\n  call void @llvm.lifetime.end.p0i8(i64 1, i8* nonnull %s) #7" },
    };
    for (rules) |r| try expectRule(a, r[0], r[1], r[2]);
    // A row of `module.OPS` that no rule above translates (as the rule or as its mutation) is a
    // gap in this test; the terminators and phi have their own tests below.
    for (module.OPS) |op| {
        const needle = try std.fmt.allocPrint(a, " {s} ", .{op.op});
        const covered = for (rules) |r| {
            if (std.mem.indexOf(u8, r[0], needle) != null or std.mem.indexOf(u8, r[2], needle) != null) break true;
        } else op.rule == .br or op.rule == .ret or op.rule == .unreachable_ or op.rule == .phi;
        if (!covered) {
            std.debug.print("no rule test for `{s}`\n", .{op.op});
            return error.TestExpectedEqual;
        }
    }
}

test "header, globals, blocks, phi and branches translate whole" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ir = try air(a,
        \\@sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
        \\define void @loop(i32 addrspace(2)* noundef readonly align 4 nocapture dereferenceable(16) %0, i32 noundef %1) local_unnamed_addr #0 {
        \\  %3 = icmp eq i32 %1, 0
        \\  br i1 %3, label %10, label %4
        \\
        \\4:                                                ; preds = %2, %4
        \\  %5 = phi i32 [ 0, %2 ], [ %7, %4 ]
        \\  %6 = phi float [ 0.000000e+00, %2 ], [ %8, %4 ]
        \\  %7 = add nuw i32 %5, 1
        \\  %8 = fadd float %6, 1.000000e+00
        \\  %9 = icmp ult i32 %7, %1
        \\  br i1 %9, label %4, label %10, !llvm.loop !5
        \\
        \\10:
        \\  %11 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @sums, i64 0, i64 0
        \\  store float 0.000000e+00, float addrspace(3)* %11, align 4
        \\  ret void
        \\}
        \\!5 = distinct !{!5}
    );
    const got = try termOf(a, ir, "loop");
    const expected = [_]S{
        "def k : Llvmlean.Func where",
        "{ ty := (.ptr 2), readonly := true, align := some 4, nocapture := true, deref := some 16 }",
        "{ name := \"@sums\", ty := (.arr 32 .f32), space := 3, align := 4 }",
        "regNames := #[\"%0\", \"%1\", \"%3\", \"%5\", \"%6\", \"%7\", \"%8\", \"%9\", \"%11\"]",
        "{ label := \"%2\", insts := #[(some 2, .icmp .eq (.int 32) (.reg 1) (.int 32 0))], term := .condbr (.reg 2) 2 1 }",
        "(some 3, .phi (.int 32) [((.int 32 0), 0), ((.reg 5), 1)])",
        "(some 4, .phi .f32 [((.flt .f32 0), 0), ((.reg 6), 1)])",
        "term := .condbr (.reg 7) 1 2 }",
        "(none, .store .f32 (.flt .f32 0) (.reg 8) 4)], term := .retVoid }",
    };
    for (expected) |e| try expectContains(got, e);
    // `unreachable` and an unconditional branch.
    try expectContains(try lean(a, "  br label %next\nnext:\n  unreachable\nend:"), "term := .unreachable");
}

test "anything outside the meaning table fails: no default leaf, no dropped construct" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Fast-math flags on every float instruction kind (llvmlean#1 finding: fmuladd/fast audit).
    for (module.FAST_MATH_FLAGS) |f| {
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = fadd {s} float %x, %x", .{f}), error.FastMathFlag);
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = fptrunc {s} float %x to bfloat", .{f}), error.FastMathFlag);
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = tail call {s} float @air.rsqrt.f32(float %x) #2", .{f}), error.FastMathFlag);
    }
    try expectReject(a, "  %r = select nnan i1 true, float %x, float %x", error.FastMathFlag);
    try expectReject(a, "  br label %l\nl:\n  %r = phi nsz float [ %x, %0 ], [ %x, %l ]\n  br label %l\ny:", error.FastMathFlag);
    try expectReject(a, "  %r = fneg fast float %x", error.FastMathFlag);

    // Only the listed callees exist (llvmlean#1 finding: air.fast_*). llvm.fmuladd is an opaque
    // primitive of its own, never `fadd(fmul)`; other llvm intrinsics fail.
    try expectReject(a, "  %r = tail call float @llvm.fma.f32(float %x, float %x, float %x)", error.UnknownCallee);
    // An undeclared callee is undefined (LLVM rejects it), whatever its name.
    try expectReject(a, "  %r = call bfloat @llvm.fmuladd.bf16(bfloat %b, bfloat %b, bfloat %b)", error.Undefined);
    try expectReject(a, "  %r = call float @air.fast_exp.f32(float %x)", error.Undefined);
    try testing.expectError(error.UnknownCallee, termOf(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = tail call float @air.fast_rsqrt.f32(float %x) #2", POSTLUDE, "declare float @air.fast_rsqrt.f32(float) local_unnamed_addr #1\n" }), "k"));
    // `@"\01air.rsqrt.f32"` is another name than `@air.rsqrt.f32`.
    try testing.expectError(error.UnknownCallee, termOf(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = tail call float @\"\\01air.rsqrt.f32\"(float %x) #2", POSTLUDE, "declare float @\"\\01air.rsqrt.f32\"(float) local_unnamed_addr #1\n" }), "k"));
    try expectReject(a, "  %r = call float %x(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @tg(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @k(float %x)", error.UnknownCallee);
    // A call of another type is valid IR (the callee is a pointer) but not the primitive. An
    // explicit function type must be the primitive's.
    try expectReject(a, "  %r = tail call float @air.rsqrt.f32(float %x, float %x) #2", error.Unsupported);
    try expectReject(a, "  %r = tail call float @air.rsqrt.f32() #2", error.Unsupported);
    try expectReject(a, "  %r = tail call float @air.rsqrt.f32(bfloat %b) #2", error.Unsupported);
    try expectReject(a, "  %r = tail call bfloat @air.rsqrt.f32(float %x) #2", error.Unsupported);
    try expectReject(a, "  %r = tail call float (bfloat) @air.rsqrt.f32(bfloat %b) #2", error.Unsupported);
    try expectReject(a, "  %r = tail call float (float, ...) @air.rsqrt.f32(float %x) #2", error.UnknownCallee);
    try expectReject(a, "  %r = tail call float (float float) @air.rsqrt.f32(float %x) #2", error.Malformed);
    try expectContains(try lean(a, "  %r = tail call float (float) @air.rsqrt.f32(float %x) #2"), ".call (.rsqrt .f32) [(.reg 2)]");
    // P36: a constant-expression callee is not a direct `@name`.
    try expectReject(a, "  %r = tail call float bitcast (float (float)* @air.rsqrt.f32 to float (float)*)(float %x) #2", error.UnknownCallee);
    try expectReject(a, "  %r = musttail call float @air.rsqrt.f32(float %x) #2", error.Unsupported);
    try expectReject(a, "  %r = notail call float @air.rsqrt.f32(float %x) #2", error.Unsupported);
    // K3 (class B of the oracle run): a calling convention or return attribute at a call site is
    // valid IR outside the table: Unsupported, never Malformed.
    try expectReject(a, "  %r = tail call fastcc float @air.rsqrt.f32(float %x) #2", error.Unsupported);
    try expectReject(a, "  %r = tail call noundef float @air.rsqrt.f32(float %x) #2", error.Unsupported);

    // Unknown instructions have no translation (llvmlean#1 finding: default opaque leaf).
    try expectReject(a, "  %r = fcmp olt float %x, %x", error.Unsupported);
    try expectReject(a, "  %r = frem float %x, %x", error.Unsupported);
    try expectReject(a, "  %r = alloca i32", error.Unsupported);
    try expectReject(a, "  %r = alloca i32, i32 2, align 4", error.Unsupported);
    try expectReject(a, "  %r = alloca i32, align 4, addrspace(5)", error.Unsupported);
    try expectReject(a, "  %r = alloca i32, align 3", error.Malformed);
    try expectReject(a, "  switch i32 %n, label %d [ i32 0, label %d ]\nd:", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 1, !range !903", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 1 extra", error.Unsupported);
    try expectReject(a, "  ret i32 %n\ny:", error.Unsupported);
    try expectReject(a, "  %r = br label %y\ny:", error.Unsupported);
    try expectReject(a, "  br label %y\n  br label %y\ny:", error.Syntax);
    try expectReject(a, "  %r = tail fadd float %x, %x", error.Unsupported);

    // Constants and values. `undef` is refined to poison by the interpreter. Valid IR outside
    // the table: `null`, an integer outside its type (LLVM truncates it).
    try expectContains(try lean(a, "  %r = add i32 %n, undef"), "(.undef (.int 32))");
    try expectReject(a, "  %r = add i32 %n, 4294967296", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, -2147483649", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 99999999999999999999999999999999999999999", error.Unsupported);
    try expectReject(a, "  %r = load bfloat, bfloat addrspace(1)* null, align 2", error.Unsupported);
    try expectReject(a, "  %r = load bfloat, bfloat addrspace(1)* zeroinitializer, align 2", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, null", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, true", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, blockaddress", error.Unsupported);
    // A scalar `zeroinitializer` is the scalar zero, as LLVM prints it.
    try expectContains(try lean(a, "  %r = add i32 %n, zeroinitializer"), ".ibin .add {} 32 (.reg 1) (.int 32 0)");
    try expectContains(try lean(a, "  %r = fadd float %x, zeroinitializer"), "(.flt .f32 0)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, zeroinitializer"), "(.flt .bf16 0)");
    try expectReject(a, "  %r = add i32 %n, %missing", error.Undefined);
    try expectReject(a, "  %r = add i32 %n, \"s\"", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, %0", error.UnknownValue);
    try expectReject(a, "  %r = fadd float %x, 1.000000e-50", error.BadLiteral);
    // NaN is valid IR but outside the table; a literal must convert to its type exactly.
    try expectReject(a, "  %r = fadd float %x, 0x7FF8000000000000", error.Unsupported);
    try expectReject(a, "  %r = fadd bfloat %b, 0xR7FC0", error.Unsupported);
    try expectReject(a, "  %r = fadd float %x, 0x3FF", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 0x10000000000000000", error.Unsupported);
    try expectReject(a, "  %r = fadd float %x, 0xR3F80", error.BadLiteral);
    try expectReject(a, "  %r = fadd bfloat %b, 0xR13F80", error.Unsupported);
    try expectReject(a, "  %r = fadd bfloat %b, 1.00390625", error.BadLiteral);
    try expectContains(try lean(a, "  %r = fadd float %x, 0x0"), "(.flt .f32 0)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, 1.0"), "(.flt .bf16 16256)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, 0x3FF0000000000000"), "(.flt .bf16 16256)");
    try expectReject(a, "  %r = fadd float %x, 0xZZZZZZZZZZZZZZZZ", error.BadToken);
    try expectReject(a, "  %r = fadd float %x, 1", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, 1.0", error.BadLiteral);
    try expectReject(a, "  store bfloat addrspace(1)* null, bfloat addrspace(1)** undef, align 8", error.Unsupported);
    try expectReject(a, "  %r = load i32, i32 addrspace(2)* @cst, align 4", error.Unsupported);
    try expectReject(a, "  %r = load i32, i32 addrspace(3)* @nope, align 4", error.Undefined);
    // G1: threadgroup memory starts uninitialized; only Apple's `undef` form is in the table.
    try expectReject(a, "  %r = load float, float addrspace(3)* @tgone, align 4", error.Unsupported);
    try expectReject(a, "  %r = load float, float addrspace(3)* @tgzero, align 4", error.Unsupported);
    // Every block has a terminator; a name is defined once.
    try expectReject(a, "  br label %b\na:\nb:", error.Syntax);
    try expectReject(a, "  %r = add i32 %n, 1\n  %r = add i32 %n, 2", error.Redefinition);

    // Every register operand has the type of its definition (LLVM verifier), forward uses too.
    try expectReject(a, "  %r = add i32 %x, 1", error.Malformed);
    try expectReject(a, "  %r = fadd float %b, %b", error.Malformed);
    try expectReject(a, "  %r = load bfloat, bfloat addrspace(3)* %p, align 2", error.Malformed);
    try expectReject(a, "  %c = icmp eq i32 %n, 0\n  %r = add i32 %c, 1", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = phi i32 [ 0, %0 ], [ %s, %l ]\n  %s = fadd float %x, %x\n  br label %l\ny:", error.Malformed);
    try expectReject(a, "  %r = insertelement <4 x bfloat> %v, float %x, i64 0", error.Malformed);
    try expectReject(a, "  %r = store float %x, float addrspace(3)* @tgf, align 4", error.Malformed);
    try expectReject(a, "  %r = tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #4", error.Malformed);
    // Through a typed pointer, the accessed type is the pointee.
    try expectReject(a, "  %r = load float, bfloat addrspace(1)* %p, align 4", error.Malformed);
    try expectReject(a, "  store float %x, bfloat addrspace(1)* %p, align 4", error.Malformed);
    try expectReject(a, "  %r = getelementptr float, bfloat addrspace(1)* %p, i64 1", error.Malformed);
    // A global operand is a pointer to its value type in the global's address space.
    try expectReject(a, "  store float %x, float addrspace(1)* @tgf, align 4", error.Malformed);
    try expectReject(a, "  store float %x, bfloat addrspace(3)* @tgf, align 4", error.Malformed);

    // Alignment is a power of two up to 2^32.
    for ([_]S{ "0", "3", "8589934592" }) |al| {
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = load bfloat, bfloat addrspace(1)* %p, align {s}", .{al}), error.Malformed);
    }
    try expectReject(a, "  %r = load bfloat, bfloat addrspace(1)* %p", error.Unsupported);

    // Phis come first, and their entries are the predecessor edges with one value per edge.
    // Only a phi may use its own result.
    try expectReject(a, "  br label %l\nl:\n  %w = fadd float %x, %x\n  %r = phi float [ %x, %0 ]\n  ret void\ny:", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = phi float [ %x, %y ]\n  br label %y\ny:", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = phi float [ %x, %0 ], [ 1.0, %0 ]\n  ret void\ny:", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = add i32 %r, 1\n  br label %l\ny:", error.Malformed);
    _ = try lean(a, "  %c = icmp eq i32 %n, 0\n  br i1 %c, label %m, label %m\nm:\n  %r = phi float [ %x, %0 ], [ %x, %0 ]\n  ret void\ny:");
    _ = try lean(a, "  br label %l\nl:\n  %r = phi i32 [ 0, %0 ], [ %r, %l ]\n  br label %l\ny:");

    // Types.
    try expectReject(a, "  %r = fadd half %x, %x", error.Unsupported);
    try expectReject(a, "  %r = add i128 %n, %n", error.Unsupported);
    try expectReject(a, "  %r = add <4 x i32> %n, %n", error.Unsupported);
    try expectReject(a, "  %r = fadd <4 x bfloat> %v, %v", error.Unsupported);
    try expectReject(a, "  %r = fpext <4 x bfloat> %v to <4 x float>", error.Unsupported);
    try expectReject(a, "  %r = select <4 x i1> %v, float %x, float %x", error.Unsupported);
    try expectReject(a, "  %r = select i1 true, float %x, bfloat %b", error.Malformed);
    try expectReject(a, "  %r = load bfloat, ptr addrspace(1) %p, align 2", error.Unsupported);
    // T3: an address space or element count beyond 32 bits fails instead of truncating.
    try expectReject(a, "  %r = load bfloat, bfloat addrspace(4294967297)* %p, align 2", error.Malformed);
    try expectReject(a, "  %r = extractelement <4294967297 x bfloat> %v, i64 0", error.Unsupported);

    // I8 residue: a cast whose types its row does not relate.
    for ([_]S{ "  %r = zext i32 %n to i16", "  %r = trunc i32 %n to i64", "  %r = fpext float %x to float", "  %r = fptrunc bfloat %b to bfloat", "  %r = sitofp i32 %n to i32", "  %r = ptrtoint float %x to i64", "  %r = bitcast bfloat addrspace(1)* %p to float addrspace(3)*", "  %r = bitcast i32 %n to float" }) |c|
        try expectReject(a, c, error.Unsupported);

    // Flags: only the row's flags, each once (I2 residue).
    try expectReject(a, "  %r = and nuw i32 %n, 1", error.Unsupported);
    try expectReject(a, "  %r = add nuw nuw i32 %n, 1", error.Unsupported);
    try expectReject(a, "  %r = getelementptr inbounds inbounds bfloat, bfloat addrspace(1)* %p, i64 1", error.Unsupported);
    try expectReject(a, "  %r = load volatile i32, i32 addrspace(3)* undef, align 4", error.Unsupported);
    try expectReject(a, "  %r = icmp olt i32 %n, %n", error.Malformed);
    try expectReject(a, "  %r = icmp eq float %x, %x", error.Unsupported);
    try expectReject(a, "  br label %nowhere\ny:", error.Undefined);
    try expectReject(a, "  br label %n\ny:", error.UnknownLabel);
    try expectReject(a, "  br i32 %n, label %y, label %y\ny:", error.Malformed);
    // S1 and the other LLVM 17-22 flags are not AIR: outside the table (and LLVM 16 rejects them).
    try expectReject(a, "  %r = getelementptr inbounds nuw bfloat, bfloat addrspace(1)* %p, i64 1", error.Unsupported);
    try expectReject(a, "  %r = or disjoint i32 %n, 1", error.Unsupported);
    try expectReject(a, "  %r = zext nneg i32 %n to i64", error.Unsupported);
    try expectReject(a, "  %r = icmp samesign ult i32 %n, 3", error.Unsupported);
    try expectReject(a, "  %r = trunc nuw i32 %n to i8", error.Unsupported);
}

/// A kernel that calls `prim`: its declaration and call site in exactly the table's form, with
/// `decl_attrs`, `call_attrs` and `tail` changed when given.
fn primitiveModule(a: Allocator, prim: module.Primitive, decl_attrs: []const S, call_attrs: []const S, tail: bool) !S {
    var params: std.ArrayList(u8) = .empty;
    var args: std.ArrayList(u8) = .empty;
    var kparams: std.ArrayList(u8) = .empty;
    for (prim.params, 0..) |p, i| {
        if (i > 0) {
            try params.appendSlice(a, ", ");
            try args.appendSlice(a, ", ");
            try kparams.appendSlice(a, ", ");
        }
        try params.print(a, "{s}", .{p.ty});
        for (p.decl) |w| try params.print(a, " {s}", .{w});
        try args.print(a, "{s}", .{p.ty});
        for (p.call) |w| try args.print(a, " {s}", .{w});
        try args.print(a, " %a{d}", .{i});
        try kparams.print(a, "{s} %a{d}", .{ p.ty, i });
    }
    const result: S = if (std.mem.eql(u8, prim.ret, "void")) "" else "%r = ";
    return airNoDecls(a, try std.fmt.allocPrint(a,
        \\define void @k({s}) local_unnamed_addr #0 {{
        \\  {s}{s}call {s} @{s}({s}) #20
        \\  ret void
        \\}}
        \\declare {s} @{s}({s}) {s} #21
        \\attributes #20 = {{ {s} }}
        \\attributes #21 = {{ {s} }}
    , .{
        kparams.items,                        result,                               if (tail) "tail " else "", prim.ret, prim.name, args.items,
        prim.ret,                             prim.name,                            params.items,              prim.unnamed_addr,
        try std.mem.join(a, " ", call_attrs), try std.mem.join(a, " ", decl_attrs),
    }));
}

test "meaning table: each primitive translates in exactly its listed form (K4)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Attributes that would change what LLVM reads: a barrier or collective that does not
    // synchronize or touch memory, a speculated call. None may be added to any row.
    const foreign = [_]S{ "nosync", "memory(none)", "speculatable", "readnone", "readonly", "convergent", "nounwind" };
    for (module.PRIMITIVES) |prim| {
        try expectContains(try termOf(a, try primitiveModule(a, prim, prim.decl, prim.call, prim.tail), "k"), prim.lean);
        // The other tail marker.
        try testing.expectError(error.Unsupported, termOf(a, try primitiveModule(a, prim, prim.decl, prim.call, !prim.tail), "k"));
        // One attribute fewer, at the declaration or at the call site.
        for (0..prim.decl.len) |i| {
            const fewer = try std.mem.concat(a, S, &.{ prim.decl[0..i], prim.decl[i + 1 ..] });
            try testing.expectError(error.Unsupported, termOf(a, try primitiveModule(a, prim, fewer, prim.call, prim.tail), "k"));
        }
        for (0..prim.call.len) |i| {
            const fewer = try std.mem.concat(a, S, &.{ prim.call[0..i], prim.call[i + 1 ..] });
            try testing.expectError(error.Unsupported, termOf(a, try primitiveModule(a, prim, prim.decl, fewer, prim.tail), "k"));
        }
        // One attribute more: a new one, or a repeat (A4 residue).
        for (foreign ++ [_]S{"mustprogress"}) |extra| {
            const more_decl = try std.mem.concat(a, S, &.{ prim.decl, &.{extra} });
            try testing.expectError(error.Unsupported, termOf(a, try primitiveModule(a, prim, more_decl, prim.call, prim.tail), "k"));
            const more_call = try std.mem.concat(a, S, &.{ prim.call, &.{extra} });
            try testing.expectError(error.Unsupported, termOf(a, try primitiveModule(a, prim, prim.decl, more_call, prim.tail), "k"));
        }
    }

    // The merged set counts every source: inline words and every `#N` group, at the
    // declaration and at the call site. A repeat across sources is rejected.
    const rsqrt = module.primitive(.{ .numbered = false, .bytes = "air.rsqrt.f32" }).?;
    const base = try primitiveModule(a, rsqrt, rsqrt.decl, rsqrt.call, true);
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "local_unnamed_addr #21", "local_unnamed_addr nounwind #21" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "local_unnamed_addr #21", "local_unnamed_addr #21 #7" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ ") #20", ") #20 #7" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ ") #20", ") nosync #20" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "attributes #21 = {", "attributes #21 = { nosync }\nattributes #21 = {" }}), "k"));
    // A split group with the same attributes once each is the same set.
    try expectContains(try termOf(a, try replace(a, base, &.{.{ "attributes #21 = { mustprogress nofree ", "attributes #21 = { mustprogress }\nattributes #21 = { nofree " }}), "k"), ".call (.rsqrt .f32)");
    // The declaration's other forms: no `local_unnamed_addr`, a return or parameter attribute,
    // linkage, a calling convention, metadata.
    for ([_][2]S{
        .{ "local_unnamed_addr #21", "#21" },
        .{ "declare float @air", "declare noundef float @air" },
        .{ "@air.rsqrt.f32(float)", "@air.rsqrt.f32(float noundef)" },
        .{ "declare float", "declare extern_weak float" },
        .{ "declare float", "declare fastcc float" },
        .{ "local_unnamed_addr #21", "local_unnamed_addr #21 !dbg !903" },
        .{ "@air.rsqrt.f32(float)", "@air.rsqrt.f32(float, ...)" },
    }) |r| {
        if (termOf(a, try replace(a, base, &.{r}), "k")) |_| {
            std.debug.print("`{s}` translated\n", .{r[1]});
            return error.TestExpectedError;
        } else |_| {}
    }
}

test "meaning table: the kernel's header, named metadata, globals and data layout" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const base = try air(a, "define void @k(float addrspace(1)* noundef \"air-buffer-no-alias\" %p, i32 noundef %n) local_unnamed_addr #0 {\n  ret void\n}");
    _ = try termOf(a, base, "k");
    // Kernel attributes: exactly the table's set (K4 on the kernel: `nosync`).
    for (module.KERNEL_ATTRS) |r| {
        const attr = if (r.values.len == 0) r.key else try std.fmt.allocPrint(a, "{s}=\"{s}\"", .{ r.key, r.values[0] });
        const fewer = try replace(a, base, &.{.{ try std.fmt.allocPrint(a, " {s}", .{attr}), "" }});
        try testing.expectError(error.Unsupported, termOf(a, fewer, "k"));
    }
    for ([_]S{ "nosync", "memory(none)", "convergent", "\"denormal-fp-math\"=\"preserve-sign\"", "\"unsafe-fp-math\"=\"true\"" }) |extra| {
        const more = try replace(a, base, &.{.{ "attributes #0 = {", try std.fmt.allocPrint(a, "attributes #0 = {{ {s}", .{extra}) }});
        try testing.expectError(error.Unsupported, termOf(a, more, "k"));
    }
    // `"min-legal-vector-width"` takes "0" or "128" and no other value. Given twice, with two
    // values, it is refused.
    const mlvw = "\"min-legal-vector-width\"=\"0\"";
    _ = try termOf(a, try replace(a, base, &.{.{ mlvw, "\"min-legal-vector-width\"=\"128\"" }}), "k");
    for ([_]S{ "\"min-legal-vector-width\"=\"256\"", "\"min-legal-vector-width\"=\"\"", "\"min-legal-vector-width\"" }) |other| {
        try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ mlvw, other }}), "k"));
    }
    // A row without a value refuses its key with a value.
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "\"no-builtins\"", "\"no-builtins\"=\"x\"" }}), "k"));
    const twice = try std.mem.concat(a, u8, &.{ try replace(a, base, &.{.{ "local_unnamed_addr #0 {", "local_unnamed_addr #0 #8 {" }}), "attributes #8 = { \"min-legal-vector-width\"=\"128\" }\n" });
    try testing.expectError(error.Unsupported, termOf(a, twice, "k"));
    _ = try termOf(a, try replace(a, twice, &.{.{ " " ++ mlvw, "" }}), "k");
    // A repeated string key takes the last value, as in LLVM: a later `"false"` is read.
    const last = "\"stack-protector-buffer-size\"=\"8\" }";
    _ = try termOf(a, try replace(a, base, &.{.{ "attributes #0 = {", "attributes #0 = { \"no-trapping-math\"=\"false\"" }}), "k");
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ last, "\"stack-protector-buffer-size\"=\"8\" \"no-trapping-math\"=\"false\" }" }}), "k"));
    // The string attributes compare unescaped: `"no\2Dbuiltins"` is `"no-builtins"`.
    _ = try termOf(a, try replace(a, base, &.{.{ "\"no-builtins\"", "\"no\\2Dbuiltins\"" }}), "k");

    // The store-only set: accepted on a body that only stores through its arguments.
    const store_only = try air(a,
        \\define void @k(i32 addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %p) local_unnamed_addr #9 {
        \\  store i32 4096, i32 addrspace(1)* %p, align 4
        \\  ret void
        \\}
        \\attributes #9 = { argmemonly mustprogress nofree norecurse nosync nounwind willreturn writeonly "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" }
    );
    try expectContains(try termOf(a, store_only, "k"), "(none, .store (.int 32) (.int 32 4096) (.reg 0) 4)");
    // The two sets share their common rows: `"min-legal-vector-width"="128"` is accepted here too.
    _ = try termOf(a, try replace(a, store_only, &.{.{ mlvw, "\"min-legal-vector-width\"=\"128\"" }}), "k");
    for (module.KERNEL_ATTRS_STORE_ONLY) |r| {
        const attr = if (r.values.len == 0) r.key else try std.fmt.allocPrint(a, "{s}=\"{s}\"", .{ r.key, r.values[0] });
        const fewer = try replace(a, store_only, &.{.{ try std.fmt.allocPrint(a, " {s}", .{attr}), "" }});
        try testing.expectError(error.Unsupported, termOf(a, fewer, "k"));
    }
    for ([_][2]S{
        .{ "attributes #9 = {", "attributes #9 = { convergent" },
        .{ "  store i32 4096", "  %v = load i32, i32 addrspace(1)* %p, align 4\n  store i32 %v" },
        .{ "  ret void\n}\nattributes #9", "  call void @air.wg.barrier(i32 2, i32 5, i32 1) #3\n  ret void\n}\nattributes #9" },
        .{ "  store i32 4096", "  %q = alloca i32, align 4\n  store i32 4096" },
    }) |r| try testing.expectError(error.Unsupported, termOf(a, try replace(a, store_only, &.{r}), "k"));
    // A body that names a global (a threadgroup global the module defines), with no load, call or
    // alloca, is refused; the same global, unnamed by the body, is accepted.
    const with_global = try replace(a, store_only, &.{.{ "define void @k(", "@g = internal unnamed_addr addrspace(3) global i32 undef, align 4\ndefine void @k(" }});
    _ = try termOf(a, with_global, "k");
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, with_global, &.{.{ "i32 addrspace(1)* %p, align 4", "i32 addrspace(3)* @g, align 4" }}), "k"));
    for ([_][2]S{
        .{ "local_unnamed_addr #0 {", "#0 {" },
        .{ "define void", "define internal void" },
        .{ "define void", "define noundef void" },
        .{ "define void", "define fastcc void" },
        .{ "i32 noundef %n", "i32 noundef noundef %n" },
        .{ "i32 noundef %n", "i32 noundef align 4 %n" },
        .{ "i32 noundef %n", "i32 noundef readonly %n" },
        .{ "noundef \"air-buffer-no-alias\" %p", "noundef noalias %p" },
        .{ "noundef \"air-buffer-no-alias\" %p", "noundef \"air-buffer-no-alias\"=\"x\" %p" },
        .{ "noundef \"air-buffer-no-alias\" %p", "noundef align 4 align 8 %p" },
    }) |r| {
        if (termOf(a, try replace(a, base, &.{r}), "k")) |_| {
            std.debug.print("`{s}` translated\n", .{r[1]});
            return error.TestExpectedError;
        } else |_| {}
    }
    try expectContains(try termOf(a, try replace(a, base, &.{.{ "noundef \"air-buffer-no-alias\" %p", "nocapture noundef writeonly align 4 dereferenceable(8) \"air\\2Dbuffer-no-alias\" %p" }}), "k"), "{ ty := (.ptr 1), nocapture := true, writeonly := true, align := some 4, deref := some 8 }");

    // Named metadata: only the table's names, compared unescaped (L4); compile options exactly
    // the table's set.
    try testing.expectError(error.Unsupported, termOf(a, try std.mem.concat(a, u8, &.{ base, "!llvmlean.other = !{}\n" }), "k"));
    _ = try termOf(a, try std.mem.concat(a, u8, &.{ base, "!\\6Clvm.ident = !{}\n" }), "k");
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "!{!900, !901, !902}", "!{!900, !901}" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "!{!900, !901, !902}", "!{!900, !901, !902, !903}" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "!{!900, !901, !902}", "!{!900, !901, !902, !902}" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "!air.compile_options = !{!900, !901, !902}", "" }}), "k"));
    _ = try termOf(a, try replace(a, base, &.{.{ "!air.compile_options = !{!900, !901, !902}", "!\\61ir.compile_options = !{!900}\n!air.compile_options = !{!901, !902}" }}), "k");

    // Attachments: the table's kinds, compared unescaped.
    const body = "define void @k(float %x) local_unnamed_addr #0 {\n  %r = fadd float %x, %x, !KIND !903\n  ret void\n}";
    _ = try termOf(a, try air(a, try replace(a, body, &.{.{ "KIND", "tbaa" }})), "k");
    _ = try termOf(a, try air(a, try replace(a, body, &.{.{ "KIND", "\\74baa" }})), "k");
    try testing.expectError(error.Unsupported, termOf(a, try air(a, try replace(a, body, &.{.{ "KIND", "range" }})), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try air(a, try replace(a, body, &.{.{ "KIND", "tbaa.struct" }})), "k"));

    // Threadgroup globals: exactly `internal unnamed_addr addrspace(3) global T undef, align N`.
    const g = "@tg = internal unnamed_addr addrspace(3) global float undef, align 4\ndefine void @k() local_unnamed_addr #0 {\n  store float 0.0, float addrspace(3)* @tg, align 4\n  ret void\n}";
    try expectContains(try termOf(a, try air(a, g), "k"), "{ name := \"@tg\", ty := .f32, space := 3, align := 4 }");
    for ([_][2]S{
        .{ "undef, align 4", "zeroinitializer, align 4" },
        .{ "undef, align 4", "0.0, align 4" },
        .{ "undef, align 4", "poison, align 4" },
        .{ "undef, align 4", "undef" },
        .{ "align 4\n", "align 4, section \"s\"\n" },
        .{ "internal unnamed_addr", "internal" },
        .{ "internal unnamed_addr", "private unnamed_addr" },
        .{ "internal unnamed_addr", "internal local_unnamed_addr" },
        .{ "addrspace(3) global", "addrspace(3) externally_initialized global" },
        .{ "addrspace(3) global", "addrspace(3) constant" },
    }) |r| {
        if (termOf(a, try air(a, try replace(a, g, &.{r})), "k")) |_| {
            std.debug.print("global `{s}` translated\n", .{r[1]});
            return error.TestExpectedError;
        } else |_| {}
    }

    // DL3: a pointer index size other than the pointer size is outside the table.
    const dl = try replace(a, base, &.{.{ "e-p:64:64:64-", "e-p:64:64:64:32-" }});
    try testing.expectError(error.Unsupported, termOf(a, dl, "k"));
    _ = try termOf(a, try replace(a, base, &.{.{ "e-p:64:64:64-", "e-p:64:64:64:64-" }}), "k");
    try expectContains(try termOf(a, try replace(a, base, &.{.{ "e-p:64:64:64-", "e-p:64:64:64-p1:32:32-" }}), "k"), "ptrs := [(0, 8, 8), (1, 4, 4)]");

    // Only AIR is translated: another triple or none fails.
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "air64_v29-apple-macosx27.2.0", "arm64-apple-macosx15.0.0" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ "target triple = \"air64_v29-apple-macosx27.2.0\"\n", "" }}), "k"));
}

test "module grammar: top-level entities, attribute groups, metadata" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const bad = [_]struct { src: S, err: anyerror }{
        .{ .src = "module asm \"x\"", .err = error.Unsupported },
        .{ .src = "source_filename \"x\"", .err = error.Syntax },
        .{ .src = "source_filename = x", .err = error.Syntax },
        .{ .src = "source_filename = \"\\zz\"", .err = error.BadToken },
        .{ .src = "target triple = \"a\"\ntarget triple = \"b\"", .err = error.Redefinition },
        .{ .src = "@a = alias i32, i32* @b", .err = error.Unsupported },
        .{ .src = "@a = internal global i32 0 define", .err = error.Syntax },
        .{ .src = "attributes 0 = { }", .err = error.Syntax },
        .{ .src = "attributes #0 { }", .err = error.Syntax },
        .{ .src = "attributes #0 = { nounwind", .err = error.Syntax },
        .{ .src = "attributes #0 = { \"a\"= }", .err = error.Syntax },
        .{ .src = "attributes #0 = { alignstack= }", .err = error.Syntax },
        .{ .src = "attributes #0 = { memory(none }", .err = error.Syntax },
        .{ .src = "!0 = !{!1", .err = error.Syntax },
        .{ .src = "!0 = !{}\n!0 = !{}", .err = error.Redefinition },
        .{ .src = "!0 = !{,}", .err = error.Syntax },
        .{ .src = "!0 = i32 0", .err = error.Unsupported },
        .{ .src = "!0 = !DIFile(filename \"x\")", .err = error.Syntax },
        .{ .src = "!0 = !DILocation(line: 1, line: 2)", .err = error.Redefinition },
        .{ .src = "!n = !{!0 !1}", .err = error.Syntax },
        .{ .src = "!n = !{i32 0}", .err = error.Syntax },
        .{ .src = "!\\zz = !{}", .err = error.BadToken },
        .{ .src = "define void @f(i32 %a i32 %b) {}", .err = error.Syntax },
        .{ .src = "define void @f(i32) {\n  ret void\n}", .err = error.Unsupported },
        .{ .src = "define void @f() {\n  ret void\n  %x = add i32 0, 0\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void\n}\ny:", .err = error.Unsupported },
        .{ .src = "define void @f() {\n  %x = 1\n  ret void\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void, !dbg\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void, !\\zz !0\n}\n!0 = !{}", .err = error.BadToken },
        .{ .src = "@a = addrspace(99999999999) global i32 0", .err = error.Syntax },
        .{ .src = "@a = global i32 0, align 4, align 8", .err = error.Syntax },
        .{ .src = "@a = global i32 getelementptr i32", .err = error.Unsupported },
        // Named types: one namespace of their own, defined once, every use defined.
        .{ .src = "@a = external global %T", .err = error.Undefined },
        .{ .src = "%T = type { i32 }\n%T = type { i32 }", .err = error.Redefinition },
        .{ .src = "%T = type opaque\n@a = global %T zeroinitializer", .err = error.Syntax },
        // AIR spells pointers as typed pointers; the opaque `ptr` is outside the subset.
        .{ .src = "@a = global ptr null", .err = error.Unsupported },
        .{ .src = "@a = global i32 addrspace(1) null", .err = error.Syntax },
        .{ .src = "@b = global i32 0\n@a = global float* @b", .err = error.Syntax },
        .{ .src = "@b = global i32 0\n@a = global i32 addrspace(1)* @b", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void\n}\n@a = global i32* @f", .err = error.Syntax },
        // LLVM 16 has no gaps in unnamed numbering and none of the LLVM 17-22 words (A6).
        .{ .src = "define void @f(i32 %0) {\n  %3 = add i32 0, 0\n  ret void\n}", .err = error.Syntax },
        .{ .src = "declare void @f(i32* captures(none))", .err = error.Unsupported },
        .{ .src = "@v = global <2 x i32> splat (i32 1)", .err = error.Syntax },
        .{ .src = "define void @f() #7 {\n  ret void\n}", .err = error.Unsupported },
        .{ .src = "!n = !{!3}", .err = error.Undefined },
        .{ .src = "@a = global i32* @nope", .err = error.Undefined },
        // T3: a 33-bit address space fails instead of truncating.
        .{ .src = "@a = addrspace(4294967297) global i32 0", .err = error.Syntax },
        .{ .src = "define void @\"a\\00\"() {\n  ret void\n}", .err = error.BadToken },
    };
    for (bad) |c| {
        var fail: module.Failure = .{};
        _ = module.parse(a, c.src, &fail) catch |err| {
            if (err != c.err) {
                std.debug.print("`{s}`: expected {s}, got {s} ({s})\n", .{ c.src, @errorName(c.err), @errorName(err), fail.reason });
                return error.TestExpectedEqual;
            }
            try testing.expect(fail.reason.len > 0);
            continue;
        };
        std.debug.print("`{s}`: expected {s}, parsed\n", .{ c.src, @errorName(c.err) });
        return error.TestExpectedEqual;
    }

    // Accepted forms: function types and function pointers, `externally_initialized` after the
    // address space (Apple's function constants), named types, attachments.
    const mod = try parse(a,
        \\%struct.P = type { i32, float }
        \\@llvm.global_ctors = appending global [1 x { i32, void ()*, i8* }] [{ i32, void ()*, i8* } { i32 65535, void ()* @ctor, i8* null }]
        \\@fc = linkonce_odr hidden local_unnamed_addr addrspace(2) externally_initialized constant i8 undef, section "air.fc_initializer", align 1
        \\@sp = global %struct.P addrspace(2)* null
        \\define internal void @ctor() {
        \\  ret void
        \\}
        \\attributes #0 = { memory(argmem: read) alignstack=8 "k" "k2"="v" }
        \\!1 = !{void (float addrspace(1)*, i32, ...)* null}
    );
    try testing.expect(mod.globals[1].externally_initialized and mod.globals[1].constant);
    // After the parameters: words with arguments; an unnamed call that is not `void` takes a
    // number. Unbalanced arguments fail.
    const post = try parse(a, "define void @f() addrspace(1) {\n  call float\n  ret void\n}\n");
    try testing.expect(post.functions[0].blocks[0].insts[0].implicit);
    try testing.expectError(error.Syntax, parse(a, "define void @f() foo( {}"));
    try testing.expectError(error.Syntax, parse(a, "define void @f() foo(x {}"));
    try testing.expectEqualStrings("{i32, void ()*, i8*}", try module.typeKey(a, mod.globals[0].vtype.array.elem.*));
    const grp = mod.attr_groups.get(0).?;
    try testing.expectEqual(@as(usize, 4), grp.len);
    try testing.expectEqualStrings("argmem", grp[0].args[0].text);
}

test "module grammar: data layouts, typed constants, float literals, debug info" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // The datalayout grammar is the front end's (LLVM's rules, digits only); the translator
    // models alignment and size tables of a little-endian layout.
    const bad_layouts = [_]struct { dl: S, err: anyerror }{
        .{ .dl = "", .err = error.Unsupported },
        .{ .dl = "target datalayout = \"E-i64:64\"\n", .err = error.Unsupported },
        .{ .dl = "target datalayout = \"e-A5\"\n", .err = error.Unsupported },
        .{ .dl = "target datalayout = \"e-P1\"\n", .err = error.Unsupported },
        .{ .dl = "target datalayout = \"e-G1\"\n", .err = error.Unsupported },
        .{ .dl = "target datalayout = \"e-ni:1:2\"\n", .err = error.Unsupported },
        .{ .dl = "target datalayout = \"e-i64:12\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i64:0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i64:64:32\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i64:64:64:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i8:16\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i0:8\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i16777216:8\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i3_2:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i99999999999:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-ix:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:60:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64:64:32\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64:64:64:128\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64:64:64:64:1\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-a:0:64:1\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-a:64:32\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-a1:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e--i64:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"ee\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-m:q\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-n32:0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-ni:0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-S12\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-S0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-Fx8\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-F\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-Ax\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-z\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e\"\ntarget datalayout = \"e\"\n", .err = error.Redefinition },
        .{ .dl = "target layout = \"e\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = e\n", .err = error.Syntax },
    };
    const triple = "target triple = \"air64_v29-apple-macosx27.2.0\"\n";
    const f = "define void @f() local_unnamed_addr #0 {\n  ret void\n}\n" ++ AIR_ATTRS;
    for (bad_layouts) |c| try testing.expectError(c.err, termOf(a, try std.mem.concat(a, u8, &.{ c.dl, triple, f }), "f"));
    try expectContains(try termOf(a, "target datalayout = \"e-m:o-p270:32:32-p:32:32-i64:64-n32:64-S128-Fn32-a:0:64\"\n" ++ triple ++ f, "f"), "ptrs := [(0, 4, 4), (270, 4, 4)]");
    try expectContains(try termOf(a, "target datalayout = \"e-p1:32:32:64:32-i64:64:128-f80:128-v96:128-S64-Fi8-a0:0-n8:16:32:64\"\n" ++ triple ++ f, "f"), "ints := [(1, 1), (8, 1), (16, 2), (32, 4), (64, 8)], floats := [(16, 2), (32, 4), (64, 8), (128, 16), (80, 16)], vecs := [(64, 8), (128, 16), (96, 16)], ptrs := [(0, 8, 8), (1, 4, 4)]");
    try expectContains(try termOf(a, "target datalayout = \"\"\n" ++ triple ++ f, "f"), "ptrs := [(0, 8, 8)]");

    // Each constant form against its type, and each literal form for its type.
    _ = try parse(a,
        \\@a = global i32 0
        \\@h = global half 0xH3C00
        \\@h2 = global half 1.0
        \\@b = global bfloat 0xR3F80
        \\@d = global double 0.1
        \\@x = global x86_fp80 0xK3FFF8000000000000000
        \\@q = global fp128 0xL00000000000000003FFF000000000000
        \\@m = global ppc_fp128 0xM3FF00000000000000000000000000000
        \\@x2 = global x86_fp80 1.5
        \\@n = global float 0x7FF8000000000000
        \\@hn = global half 0xH7E00
        \\@p = global i32* @a
        \\@p1 = addrspace(1) global i32 0
        \\@pp = global i32 addrspace(1)* @p1
        \\@s = global [2 x i8] c"hi"
        \\@agg = global { i32, [2 x float] } { i32 1, [2 x float] [float 1.0, float 2.0] }
        \\@pk = global <{ i32 }> <{ i32 1 }>
        \\@vv = global <2 x i32> <i32 1, i32 2>
        \\@bo = global i1 true
        \\@nl = global i32* null
        \\@un = global [2 x i32] undef
        \\@z = global [0 x i32] []
        \\define void @k() {
        \\  ret void, !foo !{}, !bar !DIExpression()
        \\}
    );
    const bad = [_]S{
        "@f = global float 0xH3C00",
        "@f = global float 0xR3F80",
        "@f = global float 0xK3FFF8000000000000000",
        "@f = global float 0.1",
        "@h = global half 1.0e10",
        "@b = global bfloat 1.1",
        "@f = global float 1",
        "@i = global i32 1.0",
        "@i = global i32 true",
        "@i = global i32 null",
        "@i = global i32 @i",
        "@s = global [3 x i8] c\"hi\"",
        "@s = global i8 c\"h\"",
        "@s = global [2 x i8] c \"hi\"",
        "@a = global [2 x i32] [i32 1]",
        "@a = global [2 x i32] [i64 1, i64 2]",
        "@a = global { i32 } <{ i32 1 }>",
        "@a = global <{ i32 }> { i32 1 }",
        "@a = global { i32 } { i32 1, i32 2 }",
        "@a = global <2 x i32> [i32 1, i32 2]",
        "@a = global [2 x i32] [i32 1 i32 2]",
        "@a = global void zeroinitializer",
        "@a = global i32 none",
        "@a = global i32 \"s\"",
        "@a = global [2 i32] zeroinitializer",
        "@a = global {i32 i32} zeroinitializer",
        "@a = global <vscale 2 x i32> zeroinitializer",
    };
    for (bad) |src| try testing.expectError(error.Syntax, parse(a, src));
    // Over-wide hex literals are left to the translator (outside the table there).
    _ = try parse(a, "@x = global x86_fp80 0xK3FFF8000000000000000000000000000000000");
    _ = try parse(a, "@h = global half 0xH3C0000");
    _ = try parse(a, "@d = global double 0x10000000000000000");

    // Debug-info nodes: positional expressions, field kinds, required fields.
    _ = try parse(a,
        \\!0 = !DIExpression(DW_OP_plus_uconst, 8, !1)
        \\!1 = !DIExpression()
        \\!2 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed, flags: DIFlagZero | 4)
        \\!3 = distinct !DICompileUnit(language: DW_LANG_C99, file: !4, flags: "x", emissionKind: NoDebug, nameTableKind: None, isOptimized: true, runtimeVersion: 0)
        \\!4 = !DIFile(filename: "a", directory: "b", checksumkind: CSK_MD5, checksum: "00")
        \\!5 = !DIEnumerator(name: "e", value: -1)
        \\!6 = !DISubrange(count: 4, lowerBound: !7)
        \\!7 = !DILocation(line: 1, column: 2, scope: !8, inlinedAt: !DILocation(line: 3, scope: !8))
        \\!8 = distinct !DISubprogram(name: "k", scope: null, spFlags: DISPFlagDefinition | DISPFlagOptimized, thisAdjustment: -8, tag: 5)
    );
    const di_bad = [_]struct { src: S, err: anyerror }{
        .{ .src = "!0 = !DIExpression(llvmlean)", .err = error.Unsupported },
        .{ .src = "!0 = !DIExpression(DW_OP_deref 8)", .err = error.Syntax },
        .{ .src = "!0 = !DIBogus()", .err = error.Unsupported },
        .{ .src = "!0 = !DIBasicType(llvmlean: 1)", .err = error.Unsupported },
        .{ .src = "!0 = !DIBasicType(size: -1)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(name: 5)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(tag: x)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(flags: DIFlagZero |)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(scope: 5)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(isUnsigned: 1)", .err = error.Syntax },
        .{ .src = "!0 = !DIEnumerator(value: x)", .err = error.Syntax },
        .{ .src = "!0 = !DICompileUnit(language: 1, file: null, emissionKind: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DICompileUnit(language: 1, file: null, nameTableKind: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(filename: \"a\", directory: \"b\", checksumkind: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DILocation(line: 1)", .err = error.Syntax },
        .{ .src = "!0 = !DILocation(line: 1, scope: !DIBogus())", .err = error.Unsupported },
        .{ .src = "!1 = !{}\n!0 = !DILocation(line: 1, scope: !1, inlinedAt: !{} !{})", .err = error.Syntax },
        .{ .src = "!0 = !{!1 !2}\n!1 = !{}\n!2 = !{}", .err = error.Syntax },
        .{ .src = "!0 = !{i32}", .err = error.Syntax },
        .{ .src = "!0 = !{\"s\"}", .err = error.Syntax },
        .{ .src = "define void @k() {\n  ret void, !foo !\"s\"\n}", .err = error.Syntax },
    };
    for (di_bad) |c| try testing.expectError(c.err, parse(a, c.src));

    // Inline attributes count in the merged set like a group's: a word with arguments and a
    // string key with a value, at the call site; another token is outside the table.
    const base = try primitiveModule(a, module.primitive(.{ .numbered = false, .bytes = "llvm.fmuladd.f32" }).?, &.{ "mustprogress", "nocallback", "nofree", "nosync", "nounwind", "readnone", "speculatable", "willreturn" }, &.{}, true);
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ ") #20", ") memory(none) #20" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ ") #20", ") \"k\"=\"v\" #20" }}), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, base, &.{.{ ") #20", ") \"k\" #20" }}), "k"));

    // A translator lookup that misses is an internal error, not undefined behavior.
    var mod = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = fadd float %x, %x", POSTLUDE }));
    @constCast(&mod.functions[0]).locals = .empty;
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    try testing.expectError(error.Internal, translate.translate(a, &mod, "k", "k", &out.writer, &fail));
}

test "metadata: uniquing (D2) and named metadata by unescaped name (L4)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const mod = try parse(a,
        \\!0 = !{i32 1, !"a"}
        \\!1 = !{i32 01, !"\61"}
        \\!2 = distinct !{i32 1, !"a"}
        \\!3 = !{!0}
        \\!4 = !{!1}
        \\!5 = !{!2}
        \\!6 = !DIFile(filename: "a", directory: "b")
        \\!7 = !DIFile(directory: "b", filename: "a")
        \\!8 = !DIFile(filename: "a", directory: "b")
        \\!air.kernel = !{!3}
        \\!\61ir.kernel = !{!4}
    );
    const id = struct {
        fn of(m: *const module.Module, n: u32) u32 {
            return m.md_canonical.get(n).?;
        }
    }.of;
    // Structurally equal uniqued nodes are one node, operands compared by the same rule.
    try testing.expectEqual(id(&mod, 0), id(&mod, 1));
    try testing.expectEqual(id(&mod, 3), id(&mod, 4));
    // A distinct node, and a node that refers to one, are only themselves.
    try testing.expect(id(&mod, 2) != id(&mod, 0));
    try testing.expect(id(&mod, 5) != id(&mod, 3));
    try testing.expectEqual(id(&mod, 6), id(&mod, 8));
    try testing.expect(id(&mod, 6) != id(&mod, 7));
    // The two spellings of `!air.kernel` are one named node with both operands.
    try testing.expectEqual(@as(usize, 2), mod.named_md.get("air.kernel").?.len);
    try testing.expectEqual(@as(?[]const lex.Tok, null), mod.named_md.get("\\61ir.kernel"));
}

const AIR_MODULE = AIR_HEAD ++
    \\%struct.P = type { i32, float }
    \\@tg = internal unnamed_addr addrspace(3) global [4 x float] undef, align 4
    \\define void @k(float addrspace(1)* noundef "air-buffer-no-alias" %0, %struct.P addrspace(2)* nocapture noundef readonly "air-buffer-no-alias" %1, i32 noundef %2) local_unnamed_addr #0 {
    \\  %4 = getelementptr inbounds %struct.P, %struct.P addrspace(2)* %1, i64 0, i32 1
    \\  %5 = load float, float addrspace(2)* %4, align 4
    \\  %6 = getelementptr inbounds [4 x float], [4 x float] addrspace(3)* @tg, i64 0, i64 1
    \\  store float %5, float addrspace(3)* %6, align 4
    \\  %7 = bitcast float addrspace(1)* %0 to <2 x float> addrspace(1)*
    \\  %8 = tail call float @air.rsqrt.f32(float %5) #2
    \\  store float %8, float addrspace(1)* %0, align 4
    \\  ret void
    \\}
    \\!air.kernel = !{!10}
    \\!10 = !{void (float addrspace(1)*, %struct.P addrspace(2)*, i32)* @k, !11, !12}
    \\!11 = !{}
    \\!12 = !{!13, !14, !15}
    \\!13 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_name", !"out", !"air.arg_type_name", !"float"}
    \\!14 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 8, !"air.struct_type_info", !16, !"air.arg_name", !"p", !"air.arg_type_name", !"P"}
    \\!15 = !{i32 2, !"air.thread_position_in_threadgroup", !"air.arg_name", !"tid", !"air.arg_type_name", !"uint"}
    \\!16 = !{i32 0, i32 4, i32 0, !"int", !"a", i32 4, i32 4, i32 0, !"float", !"b"}
    \\
++ AIR_TAIL;

/// The argument description `translate` carries from `!air.kernel` for `AIR_MODULE`.
const AIR_ARGS = [_]S{
    "argNames := #[\"out\", \"p\", \"tid\"]",
    "argTypes := #[\"float\", \"P\", \"uint\"]",
    "argFields := #[[], [{ offset := 0, size := 4, count := 0, ty := \"int\", name := \"a\" }, { offset := 4, size := 4, count := 0, ty := \"float\", name := \"b\" }], []]",
};

test "AIR: typed pointers, named types, the !air.kernel binding" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const got = try termOf(a, AIR_MODULE, "k");
    for ([_]S{
        "binds := #[(.buffer 0 1 .readWrite), (.buffer 1 2 .read), .tid]",
        "{ ty := (.ptr 2), nocapture := true, readonly := true }",
        "(some 5, .gep true (.arr 4 .f32) (.glob 0) [((.int 64), (.int 64 0)), ((.int 64), (.int 64 1))])",
        "(some 3, .gep true (.struct [(.int 32), .f32]) (.reg 1) [((.int 64), (.int 64 0)), ((.int 32), (.int 32 1))])",
        "(some 4, .load .f32 (.reg 3) 4)",
        "(some 6, .cast .bitcast (.ptr 1) (.ptr 1) (.reg 0))",
        "(some 7, .call (.rsqrt .f32) [(.reg 4)])",
        "{ name := \"@tg\", ty := (.arr 4 .f32), space := 3, align := 4 }",
    }) |e| try expectContains(got, e);

    // Each mutation breaks one rule of the typed pointers or of the binding.
    const cases = [_]struct { from: S, to: S, err: anyerror }{
        .{ .from = "load float, float addrspace(2)* %4", .to = "load i32, float addrspace(2)* %4", .err = error.Malformed },
        .{ .from = "store float %5, float addrspace(3)* %6", .to = "store float %5, float addrspace(1)* %6", .err = error.Malformed },
        .{ .from = "[4 x float] addrspace(3)* @tg", .to = "[2 x float] addrspace(3)* @tg", .err = error.Malformed },
        .{ .from = "%struct.P, %struct.P addrspace(2)* %1", .to = "{ i32, float }, %struct.P addrspace(2)* %1", .err = error.Malformed },
        .{ .from = "i64 0, i32 1\n", .to = "i64 0, i32 %2\n", .err = error.Malformed },
        .{ .from = "i64 0, i32 1\n", .to = "i64 0, i32 2\n", .err = error.Malformed },
        .{ .from = "i64 0, i64 1\n", .to = "i64 0, i64 1, i64 0\n", .err = error.Malformed },
        .{ .from = "to <2 x float> addrspace(1)*", .to = "to <2 x float> addrspace(3)*", .err = error.Unsupported },
        .{ .from = "float addrspace(2)* %4, align 4", .to = "ptr addrspace(2) %4, align 4", .err = error.Unsupported },
        .{ .from = "  %5 = load", .to = "  %9 = load", .err = error.Syntax },
        // The binding: field 0 is the kernel with its own type; one entry; every argument once.
        .{ .from = "!{void (float addrspace(1)*, %struct.P addrspace(2)*, i32)* @k", .to = "!{void (float addrspace(1)*, i32)* @k", .err = error.Malformed },
        .{ .from = "!{void (float addrspace(1)*, %struct.P addrspace(2)*, i32)* @k", .to = "!{void (float addrspace(1)*, %struct.P addrspace(2)*, i32) @k", .err = error.Malformed },
        .{ .from = "!{void (float addrspace(1)*, %struct.P addrspace(2)*, i32)* @k", .to = "!{[4 x float] addrspace(3)* @tg", .err = error.Malformed },
        .{ .from = "!air.kernel = !{!10}", .to = "!air.kernel = !{!10, !10}", .err = error.Unsupported },
        .{ .from = "!12 = !{!13, !14, !15}", .to = "!12 = !{!13, !14}", .err = error.Malformed },
        .{ .from = "!12 = !{!13, !14, !15}", .to = "!12 = !{!13, !13, !15}", .err = error.Malformed },
        .{ .from = "!12 = !{!13, !14, !15}", .to = "!12 = !{!13, !14, i32 5}", .err = error.Malformed },
        .{ .from = "@k, !11, !12}", .to = "@k, !11}", .err = error.Malformed },
        .{ .from = "!11 = !{}", .to = "!11 = !{!15}", .err = error.Unsupported },
        .{ .from = "@k, !11, !12}", .to = "@k, !11, !12, !15}", .err = error.Unsupported },
        .{ .from = "!\"air.address_space\", i32 1", .to = "!\"air.address_space\", i32 3", .err = error.Malformed },
        .{ .from = "!\"air.read_write\", ", .to = "", .err = error.Malformed },
        .{ .from = "!\"air.read_write\"", .to = "!\"air.read_write\", !\"air.read\"", .err = error.Malformed },
        .{ .from = "!\"air.location_index\", i32 0, i32 1, ", .to = "", .err = error.Malformed },
        .{ .from = "!\"air.location_index\", i32 0, i32 1", .to = "!\"air.location_index\", i32 0, i32 4", .err = error.Unsupported },
        .{ .from = "!\"air.arg_type_name\", !\"float\"}", .to = "!\"air.llvmlean\"}", .err = error.Unsupported },
        .{ .from = "!\"air.arg_type_name\", !\"float\"}", .to = "!\"air.arg_name\", i32 1}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"float\"}", .to = "!\"air.arg_name\"}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"uint\"}", .to = "!\"air.arg_type_name\", !\"ushort\"}", .err = error.Unsupported },
        .{ .from = ", !\"air.arg_type_name\", !\"uint\"}", .to = "}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"uint\"}", .to = "!\"air.arg_type_name\", !\"uint\", !\"air.llvmlean\"}", .err = error.Unsupported },
        .{ .from = "!\"air.arg_type_name\", !\"uint\"}", .to = "!\"air.arg_type_name\", !\"uint\", i32 1}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"uint\"}", .to = "!\"air.arg_type_name\"}", .err = error.Malformed },
        .{ .from = "!{i32 2, !\"air.thread_position_in_threadgroup\"", .to = "!{i32 2, !\"air.llvmlean\"", .err = error.Unsupported },
        .{ .from = "!{i32 2, !\"air.thread_position_in_threadgroup\"", .to = "!{i32 2, i32 7", .err = error.Malformed },
        .{ .from = "!{i32 1, !\"air.buffer\"", .to = "!{i32 1, !\"air.thread_position_in_threadgroup\"", .err = error.Unsupported },
        .{ .from = "!{i32 2, !\"air.thread_position_in_threadgroup\"", .to = "!{i32 2, !\"air.buffer\"", .err = error.Malformed },
        .{ .from = "!{i32 1, !\"air.buffer\"", .to = "!{i32 -1, !\"air.buffer\"", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"P\"}", .to = "!\"air.buffer_size\", !\"P\"}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"P\"}", .to = "!\"air.struct_type_info\", i32 1}", .err = error.Malformed },
        .{ .from = "(float addrspace(1)* noundef", .to = "(token noundef", .err = error.Unsupported },
        // Argument names, type names and struct members: each once, in the listed forms.
        .{ .from = "!\"air.arg_name\", !\"out\", ", .to = "", .err = error.Malformed },
        .{ .from = "!\"air.arg_name\", !\"tid\", ", .to = "", .err = error.Malformed },
        .{ .from = "!\"air.arg_name\", !\"out\"", .to = "!\"air.arg_name\", !\"out\", !\"air.arg_name\", !\"y\"", .err = error.Malformed },
        .{ .from = "!\"air.arg_name\", !\"tid\"", .to = "!\"air.arg_name\", !\"tid\", !\"air.arg_name\", !\"t\"", .err = error.Malformed },
        .{ .from = ", !\"air.arg_type_name\", !\"float\"}", .to = "}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_name\", !\"P\"}", .to = "!\"air.arg_type_name\", !\"P\", !\"air.arg_type_name\", !\"Q\"}", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_size\", i32 8", .to = "!\"air.arg_type_size\", i32 8, !\"air.arg_type_size\", i32 8", .err = error.Malformed },
        .{ .from = "!\"air.arg_type_size\", i32 8", .to = "!\"air.arg_type_size\", i32 6", .err = error.Malformed },
        .{ .from = "i32 4, i32 4, i32 0, !\"float\"", .to = "i32 2, i32 4, i32 0, !\"float\"", .err = error.Malformed },
        .{ .from = "i32 4, i32 4, i32 0, !\"float\"", .to = "i32 4, i32 0, i32 0, !\"float\"", .err = error.Malformed },
        .{ .from = "i32 4, i32 4, i32 0, !\"float\"", .to = "i32 4, i32 4, i32 2, !\"float\"", .err = error.Malformed },
        .{ .from = ", !\"float\", !\"b\"}", .to = ", !\"float\"}", .err = error.Malformed },
        .{ .from = "!\"float\", !\"b\"}", .to = "i32 0, !\"b\"}", .err = error.Malformed },
        .{ .from = "!\"float\", !\"b\"}", .to = "!\"float\", i32 0}", .err = error.Malformed },
        .{ .from = "!16 = !{i32 0, i32 4, i32 0, !\"int\", !\"a\", ", .to = "!16 = !{i32 0, i32 4, !\"int\", !\"a\", ", .err = error.Malformed },
        .{ .from = "!16 = !{i32 0, i32 4, i32 0, !\"int\", !\"a\", i32 4, i32 4, i32 0, !\"float\", !\"b\"}", .to = "!16 = !{}", .err = error.Malformed },
        .{ .from = "!\"air.struct_type_info\", !16", .to = "!\"air.struct_type_info\", !16, !\"air.struct_type_info\", !16", .err = error.Malformed },
    };
    var bad: usize = 0;
    for (cases, 0..) |c, i| {
        const src = replace(a, AIR_MODULE, &.{.{ c.from, c.to }}) catch {
            bad += 1;
            continue;
        };
        if (termOf(a, src, "k")) |_| {
            std.debug.print("case {d} translated\n", .{i});
            bad += 1;
        } else |err| if (err != c.err) {
            std.debug.print("case {d}: expected {s}, got {s}\n", .{ i, @errorName(c.err), @errorName(err) });
            bad += 1;
        }
    }
    try testing.expectEqual(0, bad);

    // Metadata that names, sizes or describes an argument does not change its binding.
    const binds = "binds := #[(.buffer 0 1 .readWrite), (.buffer 1 2 .read), .tid]";
    for ([_][2]S{
        .{ "!\"air.arg_type_name\", !\"uint\"}", "!\"air.arg_type_name\", !\"uint\", !\"air.arg_unused\"}" },
        .{ "!\"air.arg_type_name\", !\"float\"}", "!\"air.buffer_size\", i32 4, !\"air.arg_type_size\", i32 4, !\"air.arg_type_align_size\", i32 4, !\"air.arg_type_name\", !\"float\"}" },
        .{ "!\"air.arg_name\", !\"out\"", "!\"air.arg_name\", !\"y\"" },
        .{ "!\"float\", !\"b\"}", "!\"float\", !\"c\"}" },
    }) |r| try expectContains(try termOf(a, try replace(a, AIR_MODULE, &.{r}), "k"), binds);

    // The argument description is carried whole; each change to a name, a type name, or a
    // struct member's offset, size, count, type or name changes it.
    for (AIR_ARGS) |e| try expectContains(got, e);
    for ([_][2]S{
        .{ "!\"air.arg_name\", !\"out\"", "!\"air.arg_name\", !\"y\"" },
        .{ "!\"air.arg_name\", !\"tid\"", "!\"air.arg_name\", !\"t\"" },
        .{ "!\"air.arg_type_name\", !\"P\"", "!\"air.arg_type_name\", !\"Q\"" },
        .{ "!\"air.arg_type_name\", !\"float\"}", "!\"air.arg_type_name\", !\"half\"}" },
        .{ "i32 4, i32 4, i32 0, !\"float\"", "i32 5, i32 3, i32 0, !\"float\"" },
        .{ "i32 4, i32 4, i32 0, !\"float\"", "i32 4, i32 2, i32 0, !\"float\"" },
        .{ "i32 4, i32 4, i32 0, !\"float\"", "i32 4, i32 2, i32 2, !\"float\"" },
        .{ "!\"float\", !\"b\"}", "!\"uint\", !\"b\"}" },
        .{ "!\"float\", !\"b\"}", "!\"float\", !\"c\"}" },
        .{ "!\"int\", !\"a\"", "!\"int\", !\"z\"" },
    }) |r| {
        const mutated = try termOf(a, try replace(a, AIR_MODULE, &.{r}), "k");
        var changed = false;
        for (AIR_ARGS) |e| if (std.mem.indexOf(u8, mutated, e) == null) {
            changed = true;
        };
        if (!changed) {
            std.debug.print("`{s}` -> `{s}` did not change the argument description\n", .{ r[0], r[1] });
            return error.TestExpectedEqual;
        }
    }
    // Without an entry there is no description either.
    try expectContains(try termOf(a, try replace(a, AIR_MODULE, &.{.{ "!air.kernel = !{!10}", "!air.kernel = !{}" }}), "k"), "argNames := #[]\n  argTypes := #[]\n  argFields := #[]\n  maxThreads := none");

    // `air.max_work_group_size` is the kernel's declared thread limit: carried when present,
    // `none` when absent, and refused when malformed or repeated.
    try expectContains(got, "maxThreads := none");
    const with_max = try replace(a, AIR_MODULE, &.{
        .{ "@k, !11, !12}", "@k, !11, !12, !17}" },
        .{ "!16 = !{", "!17 = !{!\"air.max_work_group_size\", i32 64}\n!16 = !{" },
    });
    try expectContains(try termOf(a, with_max, "k"), "maxThreads := (some 64)");
    try expectContains(try termOf(a, try replace(a, with_max, &.{.{ "i32 64}", "i32 128}" }}), "k"), "maxThreads := (some 128)");
    for ([_][2]S{
        .{ "i32 64}", "!\"64\"}" },
        .{ "i32 64}", "i32 0}" },
        .{ "i32 64}", "i32 -1}" },
        .{ "@k, !11, !12, !17}", "@k, !11, !12, !17, !17}" },
    }) |r| try testing.expectError(error.Malformed, termOf(a, try replace(a, with_max, &.{r}), "k"));

    // `alloca` gives a typed pointer in address space 0, and the lifetime markers take `i8*`.
    const stack =
        \\  %9 = alloca [2 x i32], align 4
        \\  %10 = bitcast [2 x i32]* %9 to i8*
        \\  call void @llvm.lifetime.start.p0i8(i64 8, i8* nonnull %10) #7
        \\  %11 = getelementptr inbounds [2 x i32], [2 x i32]* %9, i64 0, i64 1
        \\  store i32 %2, i32* %11, align 4
        \\  call void @llvm.lifetime.end.p0i8(i64 8, i8* nonnull %10) #7
        \\  ret void
        \\}
    ;
    const with_stack = try replace(a, AIR_MODULE, &.{.{ "  ret void\n}", stack }});
    const stack_term = try termOf(a, with_stack, "k");
    for ([_]S{
        "(some 8, .alloca (.arr 2 (.int 32)) 4)",
        "(some 9, .cast .bitcast (.ptr 0) (.ptr 0) (.reg 8))",
        "(none, .call .lifetimeStart [(.int 64 8), (.reg 9)])",
        "(none, .store (.int 32) (.reg 2) (.reg 10) 4)",
        "(none, .call .lifetimeEnd [(.int 64 8), (.reg 9)])",
    }) |e| try expectContains(stack_term, e);
    for ([_][2]S{
        .{ "i8* nonnull %10) #7\n  %11", "i32* nonnull %10) #7\n  %11" },
        .{ "store i32 %2, i32* %11", "store i32 %2, i64* %11" },
        .{ "alloca [2 x i32], align 4", "alloca [2 x i32], align 4, addrspace(3)" },
        .{ "i8* nonnull %10) #7\n  %11", "i8* %10) #7\n  %11" },
    }) |r| {
        if (termOf(a, try replace(a, with_stack, &.{r}), "k")) |_| {
            std.debug.print("`{s}` translated\n", .{r[1]});
            return error.TestExpectedError;
        } else |_| {}
    }

    // `!air.kernel` split over lines, or spelled `!\61ir.kernel`, is one node (L4). A module
    // without an entry has no binding.
    try expectContains(try termOf(a, try replace(a, AIR_MODULE, &.{.{ "!air.kernel = !{!10}", "!air.kernel = !{}\n!air.kernel = !{!10}" }}), "k"), binds);
    try expectContains(try termOf(a, try replace(a, AIR_MODULE, &.{.{ "!air.kernel = !{!10}", "!\\61ir.kernel = !{!10}" }}), "k"), binds);
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, AIR_MODULE, &.{.{ "!air.kernel = !{!10}", "!air.kernel = !{!10}\n!\\61ir.kernel = !{!10}" }}), "k"));
    try expectContains(try termOf(a, try replace(a, AIR_MODULE, &.{.{ "!air.kernel = !{!10}", "!air.kernel = !{}" }}), "k"), "binds := #[]");
    // D2: a second entry that LLVM uniques to the same node is still a second entry.
    try testing.expectError(error.Unsupported, termOf(a, try replace(a, AIR_MODULE, &.{.{ "!air.kernel = !{!10}", "!air.kernel = !{!10, !20}\n!20 = !{void (float addrspace(1)*, %struct.P addrspace(2)*, i32)* @k, !11, !12}" }}), "k"));
}

// Rows of the name-resolution map (llvmlean#2 review) and the statement-boundary row M4.
fn row(a: Allocator, text: S) !S {
    return air(a, text);
}

test "names, statements and locations" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // P03: `@f` and `@"\66"` are one symbol, so two definitions are a redefinition.
    try testing.expectError(error.Redefinition, parse(a, "define void @f() {\n  ret void\n}\ndefine void @\"\\66\"() {\n  ret void\n}\n"));
    try testing.expectError(error.Redefinition, parse(a, "declare void @f()\ndefine void @f() {\n  ret void\n}\n"));
    try testing.expectError(error.Redefinition, parse(a, "@f = global i32 0\ndeclare void @f()\n"));
    try expectContains(try termOf(a, try row(a, "define void @\"\\66\"() local_unnamed_addr #0 {\n  ret void\n}"), "f"), "name := \"f\"");

    // Function selection by LLVM name, never by substring (llvmlean#1).
    const sel = try row(a, "define void @kernel_a(i32 %n) local_unnamed_addr #0 {\n  ret void\n}\ndefine void @\"k k\"(i32 %n) local_unnamed_addr #0 {\n  ret void\n}");
    const mod = try parse(a, sel);
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    for ([_]S{ "kernel", "air.rsqrt.f32", "k k", "kernel_a extra", "", "%kernel_a" }) |name|
        try testing.expectError(error.FunctionNotFound, translate.translate(a, &mod, name, "k", &out.writer, &fail));
    try translate.translate(a, &mod, "\"kernel_a\"", "k", &out.writer, &fail);
    try translate.translate(a, &mod, "\"k k\"", "k", &out.writer, &fail);
    try expectContains(out.written(), "name := \"k k\"");

    // The failure names the line and column of the token.
    const m2 = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = fcmp olt float %x, %x", POSTLUDE }));
    try testing.expectError(error.Unsupported, translate.translate(a, &m2, "k", "k", &out.writer, &fail));
    try testing.expectEqual(@as(u32, 9), fail.line);
    try testing.expectEqual(@as(u32, 8), fail.col);
    try testing.expectEqualStrings("instruction", fail.reason);

    // P11, P13: `!dbg`, `line` and `file` come from the parsed attachment and fields, never from
    // text inside a quoted name or a string; an escaped kind `!\64bg` is `!dbg`.
    const p11 = try row(a,
        \\define void @"k!dbg !3"(float %"v!dbg !7") local_unnamed_addr #0 !dbg !4 {
        \\  %r = fadd float %"v!dbg !7", %"v!dbg !7", !\64bg !10
        \\  ret void
        \\}
        \\!1 = !DIFile(filename: "right.metal", directory: "/s")
        \\!2 = !DIFile(filename: "wrong.metal", directory: "/s")
        \\!3 = distinct !DISubprogram(name: "w", file: !2, line: 99)
        \\!4 = distinct !DISubprogram(name: "k line: 99 file: !2", file: !1, line: 5)
        \\!7 = !DILocation(line: 98, column: 1, scope: !3)
        \\!10 = !DILocation(line: 6, column: 2, scope: !4)
    );
    const m11 = try parse(a, p11);
    try testing.expectEqual(@as(u32, 5), m11.functions[0].loc.line);
    try testing.expectEqualStrings("right.metal", m11.functions[0].loc.file);
    try testing.expectEqual(@as(u32, 6), m11.functions[0].blocks[0].insts[0].loc.line);

    // P22: `%x` and `%"x"` are one name: a use resolves, a second definition fails.
    try expectContains(try termOf(a, try row(a, "define void @k(i32 %x) local_unnamed_addr #0 {\n  %r = add i32 %\"x\", %\"\\78\"\n  ret void\n}"), "k"), ".ibin .add {} 32 (.reg 0) (.reg 0)");
    try testing.expectError(error.Redefinition, parse(a, "define void @k(i32 %x) {\n  %\"x\" = add i32 0, 0\n  ret void\n}\n"));
    // `%5` and `%"5"` differ.
    const p22b = try termOf(a, try row(a, "define void @k(i32 %0, i32 %\"0\") local_unnamed_addr #0 {\n  %r = add i32 %0, %\"0\"\n  ret void\n}"), "k");
    try expectContains(p22b, "(.reg 0) (.reg 1)");
    try expectContains(p22b, "regNames := #[\"%0\", \"%\\\"0\\\"\", \"%r\"]");
    // P23, P24: a label is defined once; values and labels share one namespace.
    try testing.expectError(error.Redefinition, parse(a, "define void @k() {\na:\n  br label %a\na:\n  ret void\n}\n"));
    try testing.expectError(error.Redefinition, parse(a, "define void @k(i32 %x) {\nx:\n  ret void\n}\n"));
    try expectContains(try termOf(a, try row(a, "define void @k() local_unnamed_addr #0 {\n  br label %\"a\"\na:\n  ret void\n}"), "k"), "term := .br 1 }");
    // P25: the unlabelled entry block takes the next number; numbers have no gaps (LLVM 16).
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %0, i32 %1) {\n  br label %2\n2:\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %1, i32 %0) {\n  ret void\n}\n"));
    const p25 = try termOf(a, try row(a, "define void @k(i32 %0, i32 %1) local_unnamed_addr #0 {\n  br label %3\n3:\n  ret void\n}"), "k");
    try expectContains(p25, "{ label := \"%2\", insts := #[], term := .br 1 }");
    // The entry block has no predecessors (LLVM verifier); a phi may still name it.
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(i32 %0, i32 %1) local_unnamed_addr #0 {\n  br label %3\n3:\n  br label %2\n}"), "k"));

    // M4: statement boundaries come from the grammar. An unnamed instruction that produces a
    // value takes the next number, and every opcode starts a statement.
    const n2 = try termOf(a, try row(a, "define void @k(float %x) local_unnamed_addr #0 {\n  fadd float %x, %x\n  %r = fadd float %1, %x\n  ret void\n}"), "k");
    try expectContains(n2, "(some 2, .fbin .fadd .f32 (.reg 1) (.reg 0))");
    try testing.expectError(error.Syntax, parse(a, try row(a, "define void @k(float %x) local_unnamed_addr #0 {\n  fadd float %x, %x\n  %1 = fadd float %x, %x\n  ret void\n}")));
    // Two instructions on one line are two statements; a boundary the grammar does not allow
    // fails in either direction: tokens left over after an instruction (a missed boundary), or
    // an instruction cut short (a boundary inside it).
    try expectContains(try termOf(a, try row(a, "define void @k(float %x, float addrspace(1)* %p) local_unnamed_addr #0 {\n  %r = fadd float %x, %x  %s = fmul float %r, %r  store float %s, float addrspace(1)* %p, align 4  ret void\n}"), "k"), "(some 3, .fbin .fmul .f32 (.reg 2) (.reg 2))");
    try testing.expectError(error.Unsupported, termOf(a, try row(a, "define void @k(float %x) local_unnamed_addr #0 {\n  %r = fadd float %x, %x, float %x\n  ret void\n}"), "k"));
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(float %x) local_unnamed_addr #0 {\n  %r = fadd float %x, fmul\n  ret void\n}"), "k"));
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(float %x) local_unnamed_addr #0 {\n  %r = fadd float %x, %x fmul\n  ret void\n}"), "k"));
    // A constant expression and the operation of `atomicrmw` are not statements.
    _ = try parse(a, "@g = global i32 0\ndefine void @k() {\n  store i32 0, i32* getelementptr inbounds (i32, i32* @g, i64 1), align 1\n  %a = atomicrmw add i32* @g, i32 1 seq_cst\n  %b = atomicrmw volatile xor i32* @g, i32 1 seq_cst\n  ret void\n}\n");

    // P35: numeric literals follow LLVM's token grammar; a decimal float may carry a `+`.
    try expectContains(try termOf(a, try row(a, "define void @k(float %a) local_unnamed_addr #0 {\n  %r = fadd float %a, +1.0\n  ret void\n}"), "k"), "(.flt .f32 1065353216)");
    // P36: a call is a primitive only if the module declares, not defines, the callee.
    try testing.expectError(error.UnknownCallee, termOf(a, try airNoDecls(a, "define void @k(float %x) local_unnamed_addr #0 {\n  %r = tail call float @air.rsqrt.f32(float %x) #2\n  ret void\n}\ndefine float @air.rsqrt.f32(float %x) {\n  ret float %x\n}"), "k"));
}

// The full modules of `admission/air/`: the run path admits them, and they are the proof
// inputs. `manifest` is the manifest compiled into llvmlean.
const FULL = [_]struct { path: S, kernels: []const S }{
    .{ .path = "admission/air/qs_ops.mlxflags.ll", .kernels = &.{"qs_rms_norm_mlx_bf16"} },
    .{ .path = "admission/air/qs_ops.qsflags.ll", .kernels = &.{"qs_rms_norm_mlx_bf16"} },
    .{ .path = "admission/air/mlx_rms_norm.mlxflags.ll", .kernels = &.{ "rmsbfloat16", "rms_loopedbfloat16" } },
    .{ .path = "admission/air/mlx_rms_norm.qsflags.ll", .kernels = &.{ "rmsbfloat16", "rms_loopedbfloat16" } },
};

fn readFile(a: Allocator, path: S) !S {
    return std.Io.Dir.cwd().readFileAlloc(std.testing.io, path, a, .limited(16 * 1024 * 1024));
}

test "admission: the run path translates only bytes the manifest admits with a pass" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var rows: usize = 0;
    var lines = std.mem.splitScalar(u8, gate.MANIFEST, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] == '#') continue;
        var cols = std.mem.splitScalar(u8, line, '\t');
        _ = cols.next();
        const verdict = cols.next().?;
        const path = cols.next().?;
        const bytes = try readFile(a, path);
        rows += 1;
        if (std.mem.eql(u8, verdict, "pass")) {
            try gate.require(gate.MANIFEST, bytes);
        } else {
            // Every invalid-IR row of the map: the run path refuses it.
            try testing.expectError(error.RejectedByLlvm, gate.require(gate.MANIFEST, bytes));
        }
        // One byte more, and the input is no longer the admitted one.
        try testing.expectError(error.NotAdmitted, gate.require(gate.MANIFEST, try std.mem.concat(a, u8, &.{ bytes, "\n" })));
    }
    try testing.expect(rows >= FULL.len + 14);
    for (FULL) |f| {
        const bytes = try readFile(a, f.path);
        try gate.require(gate.MANIFEST, bytes);
        for (f.kernels) |k| _ = try termOf(a, bytes, k);
    }
    try testing.expectError(error.NotAdmitted, gate.require(gate.MANIFEST, NORM_IR));
    try testing.expectError(error.BadManifest, gate.require("abc\tpass\n", "x"));
    try testing.expectError(error.BadManifest, gate.require("0000000000000000000000000000000000000000000000000000000000000000\tmaybe\tp\t-\n", ""));
    try testing.expectError(error.BadManifest, gate.require("000000000000000000000000000000000000000000000000000000000000000Z\tpass\tp\t-\n", ""));
    try testing.expectError(error.BadManifest, gate.require("0000000000000000000000000000000000000000000000000000000000000000\tpass\tp\t-\textra\n", ""));
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash("x", &digest, .{});
    const row_x = try std.fmt.allocPrint(a, "{s}\tmaybe\tp\t-\n", .{std.fmt.bytesToHex(digest, .lower)});
    try testing.expectError(error.BadManifest, gate.require(row_x, "x"));
}

test "full modules: the binding, and source changes that must change the term" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const qs = try readFile(a, "admission/air/qs_ops.qsflags.ll");
    const base = try termOf(a, qs, "qs_rms_norm_mlx_bf16");
    try expectContains(base, "binds := #[(.buffer 0 1 .read), (.buffer 1 1 .read), (.buffer 2 1 .readWrite), (.buffer 3 2 .read), .tgid, .tid, .lsize, .lane, .sgi]");
    try expectContains(base, "argNames := #[\"x\", \"w\", \"out\", \"p\", \"tgid\", \"tid\", \"lsize\", \"lane\", \"sgi\"]");
    try expectContains(base, "argTypes := #[\"bfloat\", \"bfloat\", \"bfloat\", \"QsRmsNormParams\", \"uint\", \"uint\", \"uint\", \"uint\", \"uint\"]");
    try expectContains(base, "argFields := #[[], [], [], [{ offset := 0, size := 4, count := 0, ty := \"uint\", name := \"M\" }, { offset := 4, size := 4, count := 0, ty := \"uint\", name := \"H\" }, { offset := 8, size := 4, count := 0, ty := \"float\", name := \"eps\" }, { offset := 12, size := 4, count := 0, ty := \"uint\", name := \"has_weight\" }], [], [], [], [], []]");
    // Both flag sets give the same kernel.
    try testing.expectEqualStrings(base, try termOf(a, try readFile(a, "admission/air/qs_ops.mlxflags.ll"), "qs_rms_norm_mlx_bf16"));
    // Each change to the kernel's source changes the term.
    for ([_][2]S{
        .{ "%struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 2", "%struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 1" },
        .{ "%141 = fmul float %122, %140", "%141 = fmul float %140, %122" },
        .{ "@air.wg.barrier(i32 2, i32 5, i32 1)", "@air.wg.barrier(i32 1, i32 5, i32 1)" },
        .{ "!{i32 7, !\"air.thread_index_in_simdgroup\"", "!{i32 7, !\"air.simdgroup_index_in_threadgroup\"" },
    }) |r| {
        const got = termOf(a, try std.mem.replaceOwned(u8, a, qs, r[0], r[1]), "qs_rms_norm_mlx_bf16") catch continue;
        if (std.mem.indexOf(u8, qs, r[0]) == null or std.mem.eql(u8, got, base)) {
            std.debug.print("`{s}` -> `{s}` did not change the term\n", .{ r[0], r[1] });
            return error.TestExpectedEqual;
        }
    }
    // M4 on real compiler output: the term does not depend on line breaks or spacing.
    var lf: lex.Failure = .{};
    const toks = try lex.lex(a, qs, &lf);
    for ([_]S{ " ", "\n\t " }) |sep| {
        var b: std.ArrayList(u8) = .empty;
        for (toks, 0..) |t, i| {
            if (i > 0) try b.appendSlice(a, sep);
            try b.appendSlice(a, t.text);
            if (t.kind == .label) try b.append(a, ':');
        }
        try testing.expectEqualStrings(base, try termOf(a, b.items, "qs_rms_norm_mlx_bf16"));
    }
}

// Property test: changes that keep the program must keep the term; duplicates must fail.
const PROP_HEAD = "source_filename = \"k.metal\"\n" ++ AIR_HEAD ++
    \\@sums = internal unnamed_addr addrspace(3) global float undef, align 4
    \\
;
const PROP_FUNC =
    \\define void @k(float addrspace(1)* noundef %out, i32 noundef %n, float %x) local_unnamed_addr #0 !dbg !4 {
    \\entry:
    \\  %c = icmp eq i32 %n, 0, !dbg !10
    \\  br i1 %c, label %done, label %loop
    \\loop:
    \\  %i = phi i32 [ 0, %entry ], [ %next, %loop ]
    \\  %acc = phi float [ 0.000000e+00, %entry ], [ %sum, %loop ]
    \\  %r = tail call float @air.rsqrt.f32(float %x) #2
    \\  %sum = tail call float @llvm.fmuladd.f32(float %acc, float %r, float %x)
    \\  %next = add nuw i32 %i, 1
    \\  %more = icmp ult i32 %next, %n
    \\  br i1 %more, label %loop, label %done, !llvm.loop !12
    \\done:
    \\  %p = getelementptr inbounds float, float addrspace(1)* %out, i64 1
    \\  store float %x, float addrspace(1)* %p, align 4
    \\  store float %x, float addrspace(3)* @sums, align 4
    \\  ret void
    \\}
    \\
;
const PROP_MD =
    \\!llvm.ident = !{!0}
    \\!0 = !{!"clang"}
    \\!1 = !DIFile(filename: "k.metal", directory: "/s")
    \\!4 = distinct !DISubprogram(name: "k", file: !1, line: 1)
    \\!10 = !DILocation(line: 2, column: 3, scope: !4)
    \\!12 = distinct !{!12}
    \\
;
const PROP_BASE = PROP_HEAD ++ PROP_FUNC ++ AIR_DECLS ++ AIR_ATTRS ++ PROP_MD;

test "property: the term is invariant under renames, quoting, layout and order; duplicates fail" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const base = try termOf(a, PROP_BASE, "k");
    try expectContains(base, ".call (.fmuladd .f32) [(.reg 5), (.reg 6), (.reg 2)]");

    // Re-quoted and escape-encoded names denote the same names.
    const requote = [_][2]S{
        .{ "%acc", "%\"acc\"" },
        .{ "%loop", "%\"loop\"" },
        .{ "loop:", "\"loop\":" },
        .{ "@sums", "@\"sums\"" },
        .{ "@llvm.fmuladd.f32", "@\"llvm.fmuladd.f32\"" },
        .{ "%x", "%\"\\78\"" },
        .{ "@k(", "@\"\\6B\"(" },
        .{ "!llvm.ident", "!\\6Clvm.ident" },
        .{ "!dbg", "!\\64bg" },
    };
    // Whitespace, tabs and line breaks between tokens, and end-of-line comments with decoys.
    const spacing = [_][2]S{ .{ " ", " \t " }, .{ ",", "\n    ," } };
    const comments = [_][2]S{.{ "\n", " ; %acc = fadd fast float %x, %x !dbg !99 define void @k() \"\n" }};
    // Decoy text in strings and metadata.
    const decoys = "source_filename = \"define void @k() { ret void } !dbg !99\"\n" ++
        "!30 = !{!\"%acc = fadd fast float %x, %x !dbg !99 attributes #0 = { \\22unsafe-fp-math\\22 }\"}\n";
    // Attribute groups split over lines, with a repeated key whose last value is kept.
    const split_attrs = try replace(a, AIR_ATTRS, &.{.{ "attributes #0 = { convergent mustprogress nounwind \"frame-pointer\"=\"all\"", "attributes #0 = { convergent \"frame-pointer\"=\"none\" }\nattributes #0 = { mustprogress nounwind \"frame-pointer\"=\"all\"" }});
    const variants = [_]S{
        try replace(a, PROP_BASE, &requote),
        try replace(a, PROP_BASE, &spacing),
        try replace(a, PROP_BASE, &comments),
        try replace(a, try replace(a, try replace(a, PROP_BASE, &requote), &spacing), &comments),
        try std.mem.concat(a, u8, &.{ PROP_HEAD[std.mem.indexOfScalar(u8, PROP_HEAD, '\n').? + 1 ..], decoys, PROP_FUNC, AIR_DECLS, AIR_ATTRS, PROP_MD }),
        // Forward references: metadata, attribute groups and declarations before their users.
        try std.mem.concat(a, u8, &.{ PROP_MD, AIR_ATTRS, AIR_DECLS, PROP_HEAD, PROP_FUNC }),
        try std.mem.concat(a, u8, &.{ PROP_HEAD, PROP_FUNC, AIR_DECLS, split_attrs, PROP_MD }),
    };
    for (variants, 0..) |v, i| {
        const got = termOf(a, v, "k") catch |err| {
            std.debug.print("variant {d} failed: {s}\n{s}\n", .{ i, @errorName(err), v });
            return err;
        };
        if (!std.mem.eql(u8, base, got)) {
            std.debug.print("variant {d} changed the term:\n{s}\n---\n{s}\n", .{ i, base, got });
            return error.TestExpectedEqual;
        }
    }

    // Safe renames change only the names in the term.
    const renames = [_][2][2]S{
        .{ .{ "%acc", "%total" }, .{ "\"%acc\"", "\"%total\"" } },
        .{ .{ "@sums", "@tgs" }, .{ "\"@sums\"", "\"@tgs\"" } },
        .{ .{ "%x", "%\"a b\"" }, .{ "\"%x\"", "\"%\\\"a b\\\"\"" } },
    };
    for (renames) |r| try testing.expectEqualStrings(try replace(a, base, &.{r[1]}), try termOf(a, try replace(a, PROP_BASE, &.{r[0]}), "k"));

    // Every duplicate definition fails.
    const dups = [_]S{
        try std.mem.concat(a, u8, &.{ PROP_BASE, "@sums = internal unnamed_addr addrspace(3) global float undef, align 4\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "@\"sums\" = internal unnamed_addr addrspace(3) global float undef, align 4\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "declare float @llvm.fmuladd.f32(float, float, float)\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "define void @\"k\"() {\n  ret void\n}\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "!10 = !{}\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "target datalayout = \"e\"\n" }),
        try replace(a, PROP_BASE, &.{.{ "%next", "%acc" }}),
        try replace(a, PROP_BASE, &.{.{ "%c", "%loop" }}),
        try replace(a, PROP_BASE, &.{.{ "%n", "%out" }}),
        try replace(a, PROP_BASE, &.{.{ "%sum =", "%\"acc\" =" }}),
    };
    for (dups, 0..) |d, i| {
        if (parse(a, d)) |_| {
            std.debug.print("duplicate {d} parsed\n", .{i});
            return error.TestExpectedError;
        } else |err| try testing.expectEqual(error.Redefinition, err);
    }
}
