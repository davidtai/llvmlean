// SPDX-License-Identifier: Apache-2.0
const std = @import("std");
const llvmlean = @import("root.zig");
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

const STRICT_IR =
    \\; ModuleID = 'norm.ll'
    \\define void @norm_kernel(float %total, float %width, float %eps, float %w, float %x, ptr addrspace(1) %out) #0 !dbg !4 {
    \\entry:
    \\  %mean = fdiv float %total, %width, !dbg !10
    \\  %var = fadd float %mean, %eps, !dbg !11
    \\  %inv = call float @air.rsqrt.f32(float %var), !dbg !12
    \\  %prod = fmul float %x, %inv, !dbg !13
    \\  %bf = fptrunc float %prod to bfloat, !dbg !14
    \\  %ext = fpext bfloat %bf to float, !dbg !15
    \\  %scaled = fmul float %w, %ext, !dbg !16
    \\  store float %scaled, ptr addrspace(1) %out, !dbg !17
    \\  ret void
    \\}
    \\declare float @air.rsqrt.f32(float)
    \\attributes #0 = { nounwind "no-trapping-math"="true" }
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
;

test "parse module, debug locations, inventory" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const mod = try parse(a, STRICT_IR);
    try testing.expectEqual(@as(usize, 2), mod.functions.len);
    try testing.expect(mod.functions[0].defined and !mod.functions[1].defined);
    try testing.expectEqual(@as(usize, 0), (try parse(a, " \n; only a comment\n")).functions.len);
    // A file cut off inside a function body fails (review finding: truncated input).
    try testing.expectError(error.Syntax, parse(a, "define void @f() {\n  ret void\n"));

    const func = &mod.functions[0];
    try testing.expectEqualStrings("norm.hpp", func.loc.file);
    try testing.expectEqual(@as(u32, 10), func.loc.line);
    try testing.expectEqual(@as(u32, 23), func.blocks[0].insts[2].loc.line);
    try testing.expectEqual(@as(u32, 12), func.blocks[0].insts[2].loc.column);

    var inv_buf = std.Io.Writer.Allocating.init(a);
    try llvmlean.emitInventory(&inv_buf.writer, "norm.ll", &mod);
    try expectContains(inv_buf.written(), "norm.ll\t7\t3\tfmul\tfmul\t%prod = fmul float %x , %inv\n");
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
}

test "fast-math flags and unsafe FP function attributes fail translation, with the source location" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const flags = [_]S{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" };
    for (flags) |fmf| {
        const ir = try std.fmt.allocPrint(a,
            \\define void @bad_fmf(float %a, float %b) {{
            \\  %r = fmul {s} float %a, %b, !dbg !2
            \\  ret void
            \\}}
            \\!1 = !DIFile(filename: "k.hpp", directory: "/s")
            \\!3 = distinct !DISubprogram(name: "bad_fmf", file: !1, line: 1)
            \\!2 = !DILocation(line: 9, column: 4, scope: !3)
        , .{fmf});
        const mod = try parse(a, ir);
        var fail: translate.Failure = .{};
        var out = std.Io.Writer.Allocating.init(a);
        try testing.expectError(error.FastMathFlag, translate.translate(a, &mod, "bad_fmf", "k", &out.writer, &fail));
        try testing.expectEqualStrings(fmf, fail.reason);
        try testing.expectEqualStrings("k.hpp", fail.loc.file);
        try testing.expectEqual(@as(u32, 9), fail.loc.line);
        try testing.expectEqual(@as(u32, 2), fail.line);
        try testing.expectEqual(@as(u32, 13), fail.col);
    }

    const bad_attrs = [_]S{
        "\"unsafe-fp-math\"=\"true\"",
        "\"approx-func-fp-math\"=\"true\"",
        "\"no-infs-fp-math\"=\"true\"",
        "\"no-nans-fp-math\"=\"true\"",
        "\"no-signed-zeros-fp-math\"=\"true\"",
        "\"no-trapping-math\"=\"false\"",
        "\"no-trapping-math\"",
        "memory(none)",
        "alignstack=8",
    };
    for (bad_attrs) |attr| {
        const ir = try std.fmt.allocPrint(a,
            \\target datalayout = "e"
            \\define void @"air::kernel"(float %x) #0 !dbg !2 {{
            \\  ret void
            \\}}
            \\attributes #0 = {{ nounwind {s} }}
            \\!1 = !DIFile(filename: "air.metal", directory: "/s")
            \\!2 = distinct !DISubprogram(name: "kernel", file: !1, line: 7)
        , .{attr});
        try testing.expectError(error.Unsupported, termOf(a, ir, "\"air::kernel\""));
    }
}

// Translation tests. Each rule: IR in, expected Lean text out, and a mutation of the IR that must
// change the text. Registers: %p = 0, %n = 1, %x = 2, %b = 3, %v = 4; the first result is 5.
// The body starts on line 7.
const AIR_LAYOUT = "target datalayout = \"e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32\"\n";

const PRELUDE = AIR_LAYOUT ++
    \\@tg = internal addrspace(3) global [4 x float] zeroinitializer, align 4
    \\@cst = internal addrspace(2) global i32 0, align 4
    \\@tginit = internal addrspace(3) global float 1.000000e+00, align 4
    \\@tgzero = internal addrspace(3) global bfloat 0xR0000, align 2
    \\define void @k(ptr addrspace(1) noundef %p, i32 noundef %n, float %x, bfloat %b, <4 x bfloat> %v) local_unnamed_addr #0 {
    \\
;
const POSTLUDE =
    \\
    \\  ret void
    \\}
    \\declare float @"\01air.simd_sum.f32"(float)
    \\declare float @"\01air.simd_broadcast.f32"(float, i16)
    \\declare float @"\01air.rsqrt.f32"(float)
    \\declare void @"\01air.wg.barrier"(i32)
    \\declare float @llvm.fmuladd.f32(float, float, float)
    \\declare float @llvm.fma.f32(float, float, float)
    \\attributes #0 = { mustprogress nounwind "no-trapping-math"="true" "target-cpu"="x" }
    \\attributes #1 = { nounwind }
    \\attributes #2 = { nounwind "denormal-fp-math"="preserve-sign" }
    \\!3 = !{!"tbaa"}
    \\
;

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
    try testing.expectError(err, lean(a, body));
}

test "every translation rule: expected Lean term, and a mutation changes it" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const rules = [_][3]S{
        .{ "  %r = add nuw nsw i32 %n, 7", "(some 5, .ibin .add { nuw := true, nsw := true } 32 (.reg 1) (.int 32 7))", "  %r = add nuw i32 %n, 7" },
        .{ "  %r = sub i32 %n, -1", "(some 5, .ibin .sub {} 32 (.reg 1) (.int 32 4294967295))", "  %r = sub i32 -1, %n" },
        .{ "  %r = mul i32 %n, %n", ".ibin .mul {} 32 (.reg 1) (.reg 1)", "  %r = shl i32 %n, %n" },
        .{ "  %r = or disjoint i32 %n, 1", ".ibin .or { disjoint := true } 32", "  %r = or i32 %n, 1" },
        .{ "  %r = lshr exact i32 %n, 2", ".ibin .lshr { exact := true } 32", "  %r = ashr exact i32 %n, 2" },
        .{ "  %r = and i32 %n, 3", ".ibin .and {} 32", "  %r = xor i32 %n, 3" },
        .{ "  %r = udiv i32 %n, 3", ".ibin .udiv {} 32", "  %r = urem i32 %n, 3" },
        .{ "  %r = sdiv i32 %n, 3", ".ibin .sdiv {} 32", "  %r = srem i32 %n, 3" },
        .{ "  %r = icmp samesign ult i32 %n, 3", ".icmp .ult { samesign := true } (.int 32) (.reg 1) (.int 32 3)", "  %r = icmp samesign ule i32 %n, 3" },
        .{ "  %r = icmp eq i32 %n, 0", ".icmp .eq {} (.int 32)", "  %r = icmp ne i32 %n, 0" },
        .{ "  %r = fadd float %x, 1.000000e+00", ".fbin .fadd .f32 (.reg 2) (.flt .f32 1065353216)", "  %r = fadd float 1.000000e+00, %x" },
        .{ "  %r = fmul bfloat %b, %b", ".fbin .fmul .bf16 (.reg 3) (.reg 3)", "  %r = fmul bfloat %b, 0xR3F80" },
        .{ "  %r = fdiv float %x, 0x3FF0000000000000", ".fbin .fdiv .f32 (.reg 2) (.flt .f32 1065353216)", "  %r = fdiv float %x, 0x4000000000000000" },
        .{ "  %r = fsub float %x, -0.000000e+00", ".fbin .fsub .f32 (.reg 2) (.flt .f32 2147483648)", "  %r = fsub float %x, 0.000000e+00" },
        .{ "  %r = fneg float %x", ".fneg .f32 (.reg 2)", "  %r = fneg float 0.000000e+00" },
        .{ "  %r = fpext bfloat %b to float", ".cast .fpext {} .bf16 .f32 (.reg 3)", "  %r = fpext bfloat 0xR0000 to float" },
        .{ "  %r = fptrunc float %x to bfloat", ".cast .fptrunc {} .f32 .bf16 (.reg 2)", "  %r = fptrunc float 1.000000e+00 to bfloat" },
        .{ "  %r = zext nneg i32 %n to i64", ".cast .zext { nneg := true } (.int 32) (.int 64) (.reg 1)", "  %r = zext i32 %n to i64" },
        .{ "  %r = trunc nuw i32 %n to i16", ".cast .trunc { nuw := true } (.int 32) (.int 16) (.reg 1)", "  %r = trunc nsw i32 %n to i16" },
        .{ "  %r = sext i32 %n to i64", ".cast .sext {} (.int 32) (.int 64)", "  %r = sext i32 %n to i48" },
        .{ "  %r = uitofp i32 %n to float", ".cast .uitofp {} (.int 32) .f32 (.reg 1)", "  %r = sitofp i32 %n to float" },
        .{ "  %r = ptrtoint ptr addrspace(1) %p to i64", ".cast .ptrtoint {} (.ptr 1) (.int 64) (.reg 0)", "  %r = ptrtoint ptr addrspace(1) %p to i32" },
        .{ "  %r = select i1 true, float %x, float 0.000000e+00", ".select .f32 (.int 1 1) (.reg 2) (.flt .f32 0)", "  %r = select i1 false, float %x, float 0.000000e+00" },
        // llvmlean#1 finding: an index change (i + 0 vs i + 1) must change the term.
        .{ "  %r = getelementptr inbounds nuw bfloat, ptr addrspace(1) %p, i64 1", ".gep true true .bf16 (.reg 0) [((.int 64), (.int 64 1))]", "  %r = getelementptr inbounds nuw bfloat, ptr addrspace(1) %p, i64 0" },
        .{ "  %i = add i64 0, 0\n  %r = getelementptr [4 x float], ptr addrspace(3) @tg, i64 0, i64 %i", ".gep false false (.arr 4 .f32) (.glob 0) [((.int 64), (.int 64 0)), ((.int 64), (.reg 5))]", "  %i = add i64 0, 0\n  %r = getelementptr [4 x float], ptr addrspace(3) @tg, i64 1, i64 %i" },
        .{ "  %r = load bfloat, ptr addrspace(1) %p, align 2, !tbaa !3", ".load .bf16 (.reg 0) 2", "  %r = load bfloat, ptr addrspace(1) %p, align 4" },
        .{ "  %r = load <4 x bfloat>, ptr addrspace(1) %p, align 8", ".load (.vec 4 .bf16) (.reg 0) 8", "  %r = load <2 x bfloat>, ptr addrspace(1) %p, align 8" },
        .{ "  store float %x, ptr addrspace(3) @tg, align 4", "(none, .store .f32 (.reg 2) (.glob 0) 4)", "  store float 0.000000e+00, ptr addrspace(3) @tg, align 4" },
        .{ "  %r = extractelement <4 x bfloat> %v, i64 2", ".extract (.vec 4 .bf16) (.reg 4) (.int 64 2)", "  %r = extractelement <4 x bfloat> %v, i64 3" },
        .{ "  %r = insertelement <4 x bfloat> poison, bfloat %b, i64 0", ".insert (.vec 4 .bf16) (.poison (.vec 4 .bf16)) (.reg 3) (.int 64 0)", "  %r = insertelement <4 x bfloat> zeroinitializer, bfloat %b, i64 0" },
        .{ "  %r = tail call noundef float @\"\\01air.simd_sum.f32\"(float noundef %x) #1", ".call (.simdSum .f32) [(.reg 2)]", "  %r = tail call noundef float @\"\\01air.rsqrt.f32\"(float noundef %x) #1" },
        .{ "  %r = call float @\"\\01air.simd_broadcast.f32\"(float %x, i16 noundef zeroext 0)", ".call (.simdBroadcast .f32) [(.reg 2), (.int 16 0)]", "  %r = call float @\"\\01air.simd_broadcast.f32\"(float %x, i16 1)" },
        .{ "  call void @\"\\01air.wg.barrier\"(i32 2)", "(none, .call .wgBarrier [(.int 32 2)])", "  call void @\"\\01air.wg.barrier\"(i32 1)" },
        .{ "  %r = call float @llvm.fmuladd.f32(float %x, float 2.000000e+00, float %x)", ".call (.fmuladd .f32) [(.reg 2), (.flt .f32 1073741824), (.reg 2)]", "  %r = call float @llvm.fmuladd.f32(float 2.000000e+00, float %x, float %x)" },
    };
    for (rules) |r| try expectRule(a, r[0], r[1], r[2]);
}

test "header, globals, blocks, phi and branches translate whole" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ir = AIR_LAYOUT ++
        \\@sums = linkonce_odr local_unnamed_addr addrspace(3) global [32 x float] zeroinitializer, align 4
        \\define linkonce_odr void @loop(ptr addrspace(2) noundef readonly align 4 captures(none) dereferenceable(16) %0, i32 %1) #0 {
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
        \\  store float 0.000000e+00, ptr addrspace(3) @sums, align 4
        \\  ret void
        \\}
        \\attributes #0 = { nounwind }
        \\!5 = distinct !{!5}
    ;
    const got = try termOf(a, ir, "loop");
    const expected = [_]S{
        "def k : Llvmlean.Func where",
        "{ ty := (.ptr 2), readonly := true, align := some 4, nocapture := true, deref := some 16 }",
        "{ name := \"@sums\", ty := (.arr 32 .f32), space := 3, align := 4 }",
        "regNames := #[\"%0\", \"%1\", \"%3\", \"%5\", \"%6\", \"%7\", \"%8\", \"%9\"]",
        "{ label := \"%2\", insts := #[(some 2, .icmp .eq {} (.int 32) (.reg 1) (.int 32 0))], term := .condbr (.reg 2) 2 1 }",
        "(some 3, .phi (.int 32) [((.int 32 0), 0), ((.reg 5), 1)])",
        "(some 4, .phi .f32 [((.flt .f32 0), 0), ((.reg 6), 1)])",
        "term := .condbr (.reg 7) 1 2 }",
        "{ label := \"%10\", insts := #[(none, .store .f32 (.flt .f32 0) (.glob 0) 4)], term := .retVoid }",
    };
    for (expected) |e| try expectContains(got, e);
    // `unreachable` and an unconditional branch.
    try expectContains(try lean(a, "  br label %next\nnext:\n  unreachable\nend:"), "term := .unreachable");
}

test "anything outside the subset fails: no default leaf, no dropped construct" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Fast-math flags on every float instruction kind (llvmlean#1 finding: fmuladd/fast audit).
    for ([_]S{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" }) |f| {
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = fadd {s} float %x, %x", .{f}), error.FastMathFlag);
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = fptrunc {s} float %x to bfloat", .{f}), error.FastMathFlag);
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = call {s} float @\"\\01air.rsqrt.f32\"(float %x)", .{f}), error.FastMathFlag);
    }
    try expectReject(a, "  %r = select nnan i1 true, float %x, float %x", error.FastMathFlag);
    try expectReject(a, "  %r = phi nsz float [ %x, %0 ]", error.FastMathFlag);
    try expectReject(a, "  %r = fneg fast float %x", error.FastMathFlag);

    // Only the listed callees exist (llvmlean#1 finding: air.fast_*). llvm.fmuladd is an opaque
    // primitive of its own, never `fadd(fmul)`; other llvm intrinsics fail.
    try expectReject(a, "  %r = call float @llvm.fma.f32(float %x, float %x, float %x)", error.UnknownCallee);
    // An undeclared callee is undefined (LLVM rejects it), whatever its name.
    try expectReject(a, "  %r = call bfloat @llvm.fmuladd.bf16(bfloat %b, bfloat %b, bfloat %b)", error.Undefined);
    try expectReject(a, "  %r = call float @air.fast_exp.f32(float %x)", error.Undefined);
    try expectReject(a, "  %r = call float @\"\\01air.fast_rsqrt.f32\"(float %x)", error.Undefined);
    try testing.expectError(error.UnknownCallee, termOf(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = call float @\"\\01air.fast_rsqrt.f32\"(float %x)", POSTLUDE, "declare float @\"\\01air.fast_rsqrt.f32\"(float)\n" }), "k"));
    try expectReject(a, "  %r = call float %x(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @tg(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @k(float %x)", error.UnknownCallee);
    // A call of another type is valid IR (the callee is a pointer) but not the primitive. An
    // explicit function type must be the primitive's, and the arguments must match it.
    try expectReject(a, "  %r = call float @\"\\01air.rsqrt.f32\"(float %x, float %x)", error.Unsupported);
    try expectReject(a, "  %r = call float @\"\\01air.rsqrt.f32\"()", error.Unsupported);
    try expectReject(a, "  %r = call float @\"\\01air.rsqrt.f32\"(bfloat %b)", error.Unsupported);
    try expectReject(a, "  %r = call bfloat @\"\\01air.rsqrt.f32\"(float %x)", error.Unsupported);
    try expectReject(a, "  %r = call float (bfloat) @\"\\01air.rsqrt.f32\"(bfloat %b)", error.Unsupported);
    try expectReject(a, "  %r = call float (float, ...) @\"\\01air.rsqrt.f32\"(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float (float) @\"\\01air.rsqrt.f32\"(bfloat %b)", error.Malformed);
    try expectReject(a, "  %r = call float (float) @\"\\01air.rsqrt.f32\"(float %x, float %x)", error.Malformed);
    try expectReject(a, "  %r = call float (float float) @\"\\01air.rsqrt.f32\"(float %x)", error.Malformed);
    try expectContains(try lean(a, "  %r = call float (float) @\"\\01air.rsqrt.f32\"(float %x)"), ".call (.rsqrt .f32) [(.reg 2)]");
    try expectContains(try lean(a, "  call void (i32) @\"\\01air.wg.barrier\"(i32 2)"), "(none, .call .wgBarrier [(.int 32 2)])");
    // P36: a constant-expression callee is not a direct `@name`.
    try expectReject(a, "  %r = call float bitcast (ptr @\"\\01air.rsqrt.f32\" to ptr)(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @\"\\01air.rsqrt.f32\"(float %x) nounwind", error.Unsupported);
    try expectReject(a, "  %r = call float @\"\\01air.rsqrt.f32\"(float %x) #2", error.Unsupported);
    try expectReject(a, "  %r = musttail call float @\"\\01air.rsqrt.f32\"(float %x)", error.Unsupported);
    try expectReject(a, "  %r = notail call float @\"\\01air.rsqrt.f32\"(float %x)", error.Unsupported);

    // Unknown instructions have no translation (llvmlean#1 finding: default opaque leaf).
    try expectReject(a, "  %r = fcmp olt float %x, %x", error.Unsupported);
    try expectReject(a, "  %r = freeze i32 %n", error.Unsupported);
    try expectReject(a, "  %r = frem float %x, %x", error.Unsupported);
    try expectReject(a, "  %r = alloca i32, align 4", error.Unsupported);
    try expectReject(a, "  switch i32 %n, label %d [ i32 0, label %d ]\nd:", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 1, !range !3", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 1 extra", error.Unsupported);
    try expectReject(a, "  ret i32 %n\ny:", error.Malformed);
    try expectReject(a, "  %r = br label %y\ny:", error.Unsupported);
    try expectReject(a, "  br label %y\n  br label %y\ny:", error.Syntax);

    // Constants and values.
    // Valid IR outside the subset: `undef`, `null`, an integer outside its type (LLVM truncates).
    try expectReject(a, "  %r = add i32 %n, undef", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 4294967296", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, -2147483649", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 99999999999999999999999999999999999999999", error.Unsupported);
    try expectReject(a, "  %r = load float, ptr addrspace(1) null, align 4", error.Unsupported);
    try expectReject(a, "  %r = load float, ptr addrspace(1) zeroinitializer, align 4", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, null", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, true", error.BadLiteral);
    // A scalar `zeroinitializer` is the scalar zero, as LLVM prints it.
    try expectContains(try lean(a, "  %r = add i32 %n, zeroinitializer"), ".ibin .add {} 32 (.reg 1) (.int 32 0)");
    try expectContains(try lean(a, "  %r = fadd float %x, zeroinitializer"), "(.flt .f32 0)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, zeroinitializer"), "(.flt .bf16 0)");
    try expectReject(a, "  %r = add i32 %n, %missing", error.Undefined);
    try expectReject(a, "  %r = add i32 %n, \"s\"", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, %0", error.UnknownValue);
    try expectReject(a, "  %r = fadd float %x, 1.000000e-50", error.BadLiteral);
    // NaN is valid IR but outside the subset; a literal must convert to its type exactly.
    try expectReject(a, "  %r = fadd float %x, 0x7FF8000000000000", error.Unsupported);
    try expectReject(a, "  %r = fadd bfloat %b, 0xR7FC0", error.Unsupported);
    try expectReject(a, "  %r = fadd bfloat %b, 0x7FF8000000000000", error.Unsupported);
    try expectReject(a, "  %r = fadd float %x, 0x3FF", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 0x10000000000000000", error.Unsupported);
    try expectReject(a, "  %r = fadd float %x, 0xR3F80", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 0xH3C00", error.BadLiteral);
    try expectReject(a, "  %r = fadd bfloat %b, 0xR13F80", error.Unsupported);
    try expectReject(a, "  %r = fadd bfloat %b, 1.1", error.BadLiteral);
    try expectReject(a, "  %r = fadd bfloat %b, 1.00390625", error.BadLiteral);
    try expectContains(try lean(a, "  %r = fadd float %x, 0x0"), "(.flt .f32 0)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, 1.0"), "(.flt .bf16 16256)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, 0x3FF0000000000000"), "(.flt .bf16 16256)");
    try expectContains(try lean(a, "  %r = fadd bfloat %b, 0xR0"), "(.flt .bf16 0)");
    try expectReject(a, "  %r = fadd float %x, 0xZZZZZZZZZZZZZZZZ", error.BadToken);
    try expectReject(a, "  %r = fadd float %x, one", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 1", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, 1.0", error.BadLiteral);
    try expectReject(a, "  %r = fadd bfloat %b, 0xRZZZZ", error.BadToken);
    try expectReject(a, "  store ptr addrspace(1) null, ptr addrspace(1) %p, align 8", error.Unsupported);
    try expectReject(a, "  %r = load i32, ptr addrspace(2) @cst, align 4", error.Unsupported);
    try expectReject(a, "  %r = load i32, ptr addrspace(3) @nope, align 4", error.Undefined);
    try expectReject(a, "  %r = load i32, ptr addrspace(3) @k, align 4", error.Unsupported);
    // Threadgroup memory is not initialized by the GPU: a non-zero initializer fails.
    try expectReject(a, "  %r = load float, ptr addrspace(3) @tginit, align 4", error.Unsupported);
    _ = try lean(a, "  %r = load bfloat, ptr addrspace(3) @tgzero, align 2");
    // Every block has a terminator; a name is defined once.
    try expectReject(a, "  br label %b\na:\nb:", error.Syntax);
    try expectReject(a, "  %r = add i32 %n, 1\n  %r = add i32 %n, 2", error.Redefinition);

    // Every register operand has the type of its definition (LLVM verifier), forward uses too.
    try expectReject(a, "  %r = add i32 %x, 1", error.Malformed);
    try expectReject(a, "  %r = fadd float %b, %b", error.Malformed);
    try expectReject(a, "  %r = load float, ptr addrspace(3) %p, align 4", error.Malformed);
    try expectReject(a, "  %c = icmp eq i32 %n, 0\n  %r = add i32 %c, 1", error.Malformed);
    try expectReject(a, "  %r = fptrunc float %x to bfloat\n  %s = fadd float %r, %x", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = phi i32 [ 0, %0 ], [ %s, %l ]\n  %s = fadd float %x, %x\n  br label %l\ny:", error.Malformed);
    try expectReject(a, "  br i1 %n, label %y, label %y\ny:", error.Malformed);
    try expectReject(a, "  %r = insertelement <4 x bfloat> %v, float %x, i64 0", error.Malformed);
    try expectReject(a, "  %r = extractelement <4 x bfloat> %v, i64 0\n  %s = fadd float %r, %x", error.Malformed);
    try expectReject(a, "  %r = store float %x, ptr addrspace(1) %p, align 4", error.Malformed);
    try expectReject(a, "  %r = call void @\"\\01air.wg.barrier\"(i32 2)", error.Malformed);
    _ = try lean(a, "  br label %l\nl:\n  %r = phi float [ 0.0, %0 ], [ %s, %l ]\n  %s = fadd float %r, %x\n  %g = getelementptr float, ptr addrspace(1) %p, i64 1\n  store float %s, ptr addrspace(1) %g, align 4\n  %e = extractelement <4 x bfloat> %v, i64 0\n  %f = fpext bfloat %e to float\n  br label %l\ny:");
    try testing.expectError(error.Malformed, termOf(a, try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(void %a) {\n  ret void\n}\n" }), "k"));

    // A global operand is a pointer in the global's address space (lead check, item 1).
    try expectReject(a, "  store float %x, ptr addrspace(1) @tg, align 4", error.Malformed);
    try expectReject(a, "  %r = fadd float %x, @tginit", error.Malformed);
    try expectReject(a, "  %r = getelementptr float, ptr addrspace(1) @tg, i64 1", error.Malformed);
    try expectReject(a, "  %r = load float, ptr @tg, align 4", error.Malformed);
    try expectReject(a, "  %r = load float, ptr addrspace(2) @cst, align 4", error.Unsupported);
    try expectReject(a, "  %r = load float, ptr @k, align 4", error.Unsupported);

    // Alignment is a power of two up to 2^32 (item 4).
    for ([_]S{ "0", "3", "6", "8589934592", "18446744073709551616" }) |al| {
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = load float, ptr addrspace(1) %p, align {s}", .{al}), error.Malformed);
        try expectReject(a, try std.fmt.allocPrint(a, "  store float %x, ptr addrspace(1) %p, align {s}", .{al}), error.Malformed);
    }
    try expectReject(a, "  %r = load float, ptr addrspace(1) %p, align -4", error.Malformed);
    try expectContains(try lean(a, "  %r = load float, ptr addrspace(1) %p, align 4294967296"), ".load .f32 (.reg 0) 4294967296");

    // Phis come first, and their entries are the predecessor edges with one value per edge
    // (item 5). Only a phi may use its own result.
    try expectReject(a, "  br label %l\nl:\n  %w = fadd float %x, %x\n  %r = phi float [ %x, %0 ]\n  ret void\ny:", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = phi float [ %x, %y ]\n  br label %y\ny:", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = phi float [ %x, %0 ], [ 1.0, %0 ]\n  ret void\ny:", error.Malformed);
    try expectReject(a, "  %c = icmp eq i32 %n, 0\n  br i1 %c, label %l, label %m\nl:\n  br label %m\nm:\n  %r = phi float [ %x, %0 ]\n  ret void\ny:", error.Malformed);
    try expectReject(a, "  %c = icmp eq i32 %n, 0\n  br i1 %c, label %m, label %m\nm:\n  %r = phi float [ %x, %0 ], [ 1.0, %0 ]\n  ret void\ny:", error.Malformed);
    try expectReject(a, "  br label %l\nl:\n  %r = add i32 %r, 1\n  br label %l\ny:", error.Malformed);
    _ = try lean(a, "  %c = icmp eq i32 %n, 0\n  br i1 %c, label %m, label %m\nm:\n  %r = phi float [ %x, %0 ], [ %x, %0 ]\n  ret void\ny:");
    _ = try lean(a, "  %c = icmp eq i32 %n, 0\n  br i1 %c, label %l, label %m\nl:\n  br label %m\nm:\n  %r = phi float [ %x, %0 ], [ 1.0, %l ]\n  %s = phi i32 [ 0, %l ], [ 1, %0 ]\n  ret void\ny:");
    _ = try lean(a, "  br label %l\nl:\n  %r = phi i32 [ 0, %0 ], [ %r, %l ]\n  br label %l\ny:");

    // Types.
    try expectReject(a, "  %r = fadd half %x, %x", error.Unsupported);
    try expectReject(a, "  %r = add i128 %n, %n", error.Unsupported);
    try expectReject(a, "  %r = load ptr addrspace(5), ptr addrspace(1) %p, align 8", error.Unsupported);
    try expectReject(a, "  %r = add <4 x i32> %n, %n", error.Unsupported);
    try expectReject(a, "  %r = fadd <4 x bfloat> %v, %v", error.Unsupported);
    try expectReject(a, "  %r = load <2 x ptr>, ptr addrspace(1) %p, align 8", error.Unsupported);
    try expectReject(a, "  %r = load [2 x void], ptr addrspace(1) %p, align 8", error.Malformed);
    try expectReject(a, "  %r = fpext <4 x bfloat> %v to <4 x float>", error.Unsupported);
    try expectReject(a, "  %r = select <4 x i1> %v, float %x, float %x", error.Unsupported);
    try expectReject(a, "  %r = select i1 true, float %x, bfloat %b", error.Malformed);

    // Flags and memory forms outside the subset.
    try expectReject(a, "  %r = and nuw i32 %n, 1", error.Unsupported);
    try expectReject(a, "  %r = load volatile i32, ptr addrspace(1) %p, align 4", error.Unsupported);
    try expectReject(a, "  store atomic i32 %n, ptr addrspace(1) %p, align 4", error.Unsupported);
    try expectReject(a, "  %r = getelementptr nusw i8, ptr addrspace(1) %p, i64 1", error.Unsupported);
    try expectReject(a, "  %r = getelementptr i8, <2 x ptr> %v, i64 1", error.Unsupported);
    try expectReject(a, "  %r = getelementptr i8, ptr addrspace(1) %p, float %x", error.Unsupported);
    try expectReject(a, "  %r = icmp olt i32 %n, %n", error.Malformed);
    try expectReject(a, "  %r = icmp eq float %x, %x", error.Unsupported);
    try expectReject(a, "  br label %nowhere\ny:", error.Undefined);
    try expectReject(a, "  br label %n\ny:", error.UnknownLabel);
    try expectReject(a, "  br label @tg\ny:", error.Malformed);
    try expectReject(a, "  br label %y\n  ret void", error.Syntax);
    try expectReject(a, "  %r = phi i32 [ 0, %nowhere ]", error.Undefined);
    try expectReject(a, "  %r = phi i32 [ 0, @tg ]", error.Malformed);
    try expectReject(a, "  %r = phi i32 [ 0, %n ]", error.UnknownLabel);
    try expectReject(a, "  br i32 %n, label %y, label %y\ny:", error.Malformed);
}

test "function selection, signature and attributes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ir = AIR_LAYOUT ++
        \\define void @kernel_a(i32 %n) {
        \\  ret void
        \\}
        \\define void @kernel_ab(i32 %n) {
        \\  ret void
        \\}
        \\define i32 @returns(i32 %n) {
        \\  ret i32 %n
        \\}
        \\define void @nonnull_param(ptr nonnull %p) {
        \\  ret void
        \\}
        \\define void @section_attr(i32 %n) section "x" {
        \\  ret void
        \\}
        \\define void @denormal(i32 %n) #2 {
        \\  ret void
        \\}
        \\define void @dbg(i32 %n) !dbg !4 {
        \\  ret void
        \\}
        \\define weak void @weak(i32 %n) {
        \\  ret void
        \\}
        \\define void @varargs(i32 %n, ...) {
        \\  ret void
        \\}
        \\define void @"k k"(i32 %n) {
        \\  ret void
        \\}
        \\declare void @decl()
        \\@g = internal addrspace(3) global i32 0, align 4
        \\attributes #2 = { nounwind "denormal-fp-math"="preserve-sign" }
        \\!4 = distinct !DISubprogram(name: "dbg")
    ;
    const mod = try parse(a, ir);
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    // llvmlean#1 finding: a substring never selects a function. `--fn` is an LLVM name.
    for ([_]S{ "kernel", "decl", "g", "k k", "kernel_a extra", "", "%kernel_a" }) |name|
        try testing.expectError(error.FunctionNotFound, translate.translate(a, &mod, name, "k", &out.writer, &fail));
    try translate.translate(a, &mod, "kernel_a", "k", &out.writer, &fail);
    try translate.translate(a, &mod, "\"kernel_a\"", "k", &out.writer, &fail);
    try translate.translate(a, &mod, "\"k k\"", "k", &out.writer, &fail);
    try expectContains(out.written(), "name := \"k k\"");
    for ([_]S{ "returns", "nonnull_param", "section_attr", "weak", "varargs" }) |name|
        try testing.expectError(error.Unsupported, translate.translate(a, &mod, name, "k", &out.writer, &fail));
    try testing.expectError(error.Unsupported, translate.translate(a, &mod, "denormal", "k", &out.writer, &fail));
    try testing.expectEqualStrings("function attribute", fail.reason);
    try translate.translate(a, &mod, "dbg", "k", &out.writer, &fail);

    // The failure names the line and column of the token.
    const body = "  %r = fcmp olt float %x, %x";
    const m2 = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, body, POSTLUDE }));
    try testing.expectError(error.Unsupported, translate.translate(a, &m2, "k", "k", &out.writer, &fail));
    try testing.expectEqual(@as(u32, 7), fail.line);
    try testing.expectEqual(@as(u32, 8), fail.col);
    try testing.expectEqualStrings("instruction", fail.reason);

    // The data layout comes from the module (review finding: GEP strides were packed sizes).
    const got = try lean(a, "  ret void\ny:");
    try expectContains(got, "layout := { ints := [(1, 1), (8, 1), (16, 2), (32, 4), (64, 8)], floats := [(16, 2), (32, 4), (64, 8), (128, 16)], vecs := [(64, 8), (128, 16), (16, 2), (24, 4), (32, 4), (48, 8), (96, 16), (192, 32), (256, 32), (512, 64), (1024, 128)], ptrs := [(0, 8, 8)] }");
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
        .{ .dl = "target datalayout = \"e-i+32:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i99999999999:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-ix:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-px:64:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:60:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64:64:32\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64:64:64:128\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-p:64:64:64:64:1\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-a:0:64:1\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-a:64:32\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-a1:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-i64:x\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e--i64:64\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-:8\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"ee\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-m:q\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-m\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-n32:0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-ni:0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-S12\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-S0\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-Fx8\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-F\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-Ax\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e-z\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = \"e\n", .err = error.BadToken },
        .{ .dl = "target datalayout = \"e\"\ntarget datalayout = \"e\"\n", .err = error.Redefinition },
        .{ .dl = "target layout = \"e\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout \"e\"\n", .err = error.Syntax },
        .{ .dl = "target datalayout = e\n", .err = error.Syntax },
    };
    for (bad_layouts) |c| {
        // `@f`: the name occurs earlier in its define line (the llvmlean#2 substring defect).
        const src = try std.mem.concat(a, u8, &.{ c.dl, "define void @f() {\n  ret void\n}\n" });
        try testing.expectError(c.err, termOf(a, src, "f"));
    }
    try expectContains(try termOf(a, "target datalayout = \"e-m:o-p270:32:32-p:32:32-i64:64-n32:64-S128-Fn32-a:0:64\"\ntarget triple = \"air64\"\ndefine void @f() {\n  ret void\n}\n", "f"), "ptrs := [(0, 4, 4), (270, 4, 4)]");
    try expectContains(try termOf(a, "target datalayout = \"e-p1:32:32:64:16-i64:64:128-f80:128-v96:128-S64-Fi8-a0:0-n8:16:32:64\"\ndefine void @f() {\n  ret void\n}\n", "f"), "ints := [(1, 1), (8, 1), (16, 2), (32, 4), (64, 8)], floats := [(16, 2), (32, 4), (64, 8), (128, 16), (80, 16)], vecs := [(64, 8), (128, 16), (96, 16)], ptrs := [(0, 8, 8), (1, 4, 4)]");
    try expectContains(try termOf(a, "target datalayout = \"\"\ndefine void @f() {\n  ret void\n}\n", "f"), "ptrs := [(0, 8, 8)]");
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
        .{ .src = "@a = alias i32, ptr @b", .err = error.Unsupported },
        .{ .src = "@a = internal global i32 0 define", .err = error.Syntax },
        .{ .src = "@a internal global i32 0", .err = error.Syntax },
        .{ .src = "attributes 0 = { }", .err = error.Syntax },
        .{ .src = "attributes #0 { }", .err = error.Syntax },
        .{ .src = "attributes #0 = nounwind", .err = error.Syntax },
        .{ .src = "attributes #0 = { nounwind", .err = error.Syntax },
        .{ .src = "attributes #0 = { , }", .err = error.Syntax },
        .{ .src = "attributes #0 = { \"a\"= }", .err = error.Syntax },
        .{ .src = "attributes #0 = { alignstack= }", .err = error.Syntax },
        .{ .src = "attributes #0 = { memory(none }", .err = error.Syntax },
        .{ .src = "attributes #99999999999 = { }", .err = error.Syntax },
        .{ .src = "!0 = !{!1", .err = error.Syntax },
        .{ .src = "!0 = !{}\n!0 = !{}", .err = error.Redefinition },
        .{ .src = "!0 = !{,}", .err = error.Syntax },
        .{ .src = "!0 !{}", .err = error.Syntax },
        .{ .src = "!0 = !\"s\"", .err = error.Syntax },
        .{ .src = "!0 = i32 0", .err = error.Unsupported },
        .{ .src = "!0 =", .err = error.Syntax },
        .{ .src = "!99999999999 = !{}", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(filename \"x\")", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(filename: )", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(line: 1 line: 2)", .err = error.Syntax },
        .{ .src = "!0 = !DIFile x", .err = error.Syntax },
        .{ .src = "!0 = !DILocation(line: 1, line: 2)", .err = error.Redefinition },
        .{ .src = "!n = !{!0", .err = error.Syntax },
        .{ .src = "!n = !{!0 !1}", .err = error.Syntax },
        .{ .src = "!n = !{i32 0}", .err = error.Syntax },
        .{ .src = "!n = {}", .err = error.Syntax },
        .{ .src = "!n = !(", .err = error.Syntax },
        .{ .src = "define", .err = error.Syntax },
        .{ .src = "define void", .err = error.Syntax },
        .{ .src = "define void @f", .err = error.Syntax },
        .{ .src = "define \"s\" @f() {}", .err = error.Syntax },
        .{ .src = "define void @f(i32 %a i32 %b) {}", .err = error.Syntax },
        .{ .src = "define void @f(i32 %a,) {}", .err = error.Syntax },
        .{ .src = "define void @f(i32 %a, ... x) {}", .err = error.Syntax },
        .{ .src = "define void @f(i32 (%a) {}", .err = error.Unsupported },
        .{ .src = "declare void @f(i32 %a i32)", .err = error.Syntax },
        .{ .src = "define void @f(i32) {\n  ret void\n}", .err = error.Unsupported },
        .{ .src = "define void @f() foo( {}", .err = error.Syntax },
        .{ .src = "define void @f() foo(x {}", .err = error.Syntax },
        .{ .src = "declare void @f() foo((", .err = error.Syntax },
        .{ .src = "define void @f() !dbg {}", .err = error.Syntax },
        .{ .src = "define void @f() ret void", .err = error.Syntax },
        .{ .src = "declare void @f() {", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void\n  %x = add i32 0, 0\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void\nx:\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void\n}\ny:", .err = error.Unsupported },
        .{ .src = "define void @f() {\nx:\n  ret void\nx:\n  ret void\n}", .err = error.Redefinition },
        .{ .src = "define void @f() {\n  %x\n  ret void\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  %x = 1\n  ret void\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void, !dbg\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void, !dbg !0, !tbaa\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void, !dbg !x\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  %2 = add i32 0, 0\n  %1 = add i32 0, 0\n  ret void\n}", .err = error.Syntax },
        .{ .src = "@a = weird global i32 0", .err = error.Syntax },
        .{ .src = "@a = global", .err = error.Syntax },
        .{ .src = "@a = addrspace(x) global i32 0", .err = error.Syntax },
        .{ .src = "@a = addrspace global i32 0", .err = error.Syntax },
        .{ .src = "@a = addrspace(1 global i32 0", .err = error.Syntax },
        .{ .src = "@a = addrspace(99999999999) global i32 0", .err = error.Syntax },
        .{ .src = "@a = global i32 0, align", .err = error.Syntax },
        .{ .src = "@a = global i32 0, align 4, align 8", .err = error.Syntax },
        .{ .src = "@a = global i32 0, section x", .err = error.Syntax },
        .{ .src = "@a = global i32 0,", .err = error.Syntax },
        .{ .src = "@a = global i32 0, !dbg", .err = error.Syntax },
        .{ .src = "@a = global i32 0, !dbg !x", .err = error.Syntax },
        .{ .src = "@a = global i32 0, !dbg x", .err = error.Syntax },
        .{ .src = "@a = global [2 x i32] [i32 1 i32 2]", .err = error.Syntax },
        .{ .src = "@a = global [2 x i32 [i32 1]", .err = error.Syntax },
        .{ .src = "@a = global [2 i32] zeroinitializer", .err = error.Syntax },
        .{ .src = "@a = global [x x i32] zeroinitializer", .err = error.Syntax },
        .{ .src = "@a = global <vscale 2 x i32> zeroinitializer", .err = error.Syntax },
        .{ .src = "@a = global <{ i32 } zeroinitializer", .err = error.Syntax },
        .{ .src = "@a = global {i32 i32} zeroinitializer", .err = error.Syntax },
        .{ .src = "@a = global ) 0", .err = error.Syntax },
        .{ .src = "@a = global \"s\" 0", .err = error.Syntax },
        .{ .src = "@a = global i32 \"s\"", .err = error.Syntax },
        .{ .src = "@a = global i32 )", .err = error.Syntax },
        .{ .src = "@a = global i32 bogus", .err = error.Syntax },
        .{ .src = "@a = global i32 c", .err = error.Syntax },
        .{ .src = "@a = global [2 x i8] c \"hi\"", .err = error.Syntax },
        .{ .src = "@a = global i32 getelementptr i32", .err = error.Unsupported },
        .{ .src = "@a = global i32 bitcast (i32 0", .err = error.Unsupported },
        .{ .src = "@a = global [1 x i32] [i32 1", .err = error.Syntax },
        .{ .src = "@a = global <{ i32 }> <{ i32 1 }", .err = error.Syntax },
        .{ .src = "@a = global i32 0 0", .err = error.Syntax },
        .{ .src = "@a = global %T zeroinitializer", .err = error.Unsupported },
        .{ .src = "%T = type { i32 }", .err = error.Unsupported },
        .{ .src = "define void @f() !dbg !9 {\n  ret void\n}", .err = error.Undefined },
        .{ .src = "define void @f() #7 {\n  ret void\n}", .err = error.Unsupported },
        .{ .src = "!n = !{!3}", .err = error.Undefined },
        .{ .src = "@a = global ptr @nope", .err = error.Undefined },
        .{ .src = "!0 = !{!1 !2}\n!1 = !{}\n!2 = !{}", .err = error.Syntax },
        .{ .src = "!0 = !{i32}", .err = error.Syntax },
        .{ .src = "!0 = !{!\"s\" !\"t\"}", .err = error.Syntax },
        .{ .src = "!0 = !{\"s\"}", .err = error.Syntax },
        .{ .src = "!0 = !{(i32)}", .err = error.Syntax },
        .{ .src = "!0 = !{[2 x i32] [i32 1, i32 2], <1 x i32> <i32 1>, { i32 } { i32 1 }, null, i32", .err = error.Syntax },
        .{ .src = "define void @f() {\n  %99999999999 = add i32 0, 0\n  ret void\n}", .err = error.Syntax },
        .{ .src = "define void @f() {\n  ret void\n", .err = error.Syntax },
        .{ .src = "define void @f() {\nx:", .err = error.Syntax },
        .{ .src = "define void @f() {\nx:\n  %y =", .err = error.Syntax },
        .{ .src = "define void @\"a\\00\"() {\n  ret void\n}", .err = error.BadToken },
        .{ .src = "define void @f(i32 %\"a\\00\") {\n  ret void\n}", .err = error.BadToken },
        .{ .src = "@\"a\\00\" = global i32 0", .err = error.BadToken },
        .{ .src = "define void @f() {\n\"a\\00\":\n  ret void\n}", .err = error.BadToken },
        .{ .src = "define void @f() {\n  %\"a\\00\" = add i32 0, 0\n  ret void\n}", .err = error.BadToken },
    };
    for (bad) |c| {
        var fail: module.Failure = .{};
        _ = module.parse(a, c.src, &fail) catch |err| {
            if (err != c.err) {
                std.debug.print("`{s}`: expected {s}, got {s} ({s})\n", .{ c.src, @errorName(c.err), @errorName(err), fail.reason });
                return error.TestExpectedEqual;
            }
            try testing.expect(fail.reason.len > 0 and fail.line > 0);
            continue;
        };
        std.debug.print("`{s}`: expected {s}, parsed\n", .{ c.src, @errorName(c.err) });
        return error.TestExpectedEqual;
    }

    // Accepted forms: word attributes with arguments and `=N`, quoted labels, a declaration's
    // unnamed parameters, function prefix words, attachments.
    const ok =
        \\source_filename = "a b"
        \\attributes #0 = { memory(argmem: read) alignstack=8 "k" "k2"="v" }
        \\define internal void @f(i32 %a) unnamed_addr #0 !dbg !1 !other !1 {
        \\"x y":
        \\  ret void, !dbg !1
        \\}
        \\declare void @g(i32, float) #0
        \\!1 = distinct !DISubprogram(name: "f", scope: null)
        \\@a = external global i32
        \\@b = private unnamed_addr constant [2 x i8] c"hi", align 1
        \\@c = global { i32, [2 x float] } { i32 1, [2 x float] [float 1.0, float 2.0] }, section "s", partition "p"
        \\@d = global <{ i32 }> <{ i32 1 }>
        \\@v = global <vscale x 2 x i32> zeroinitializer
        \\@p = addrspace(1) global ptr addrspace(3) null, !dbg !1
        \\@s = global {} {}
        \\@z = global [0 x i32] []
        \\@t = dso_local global <2 x i1> <i1 true, i1 false>
    ;
    const mod = try parse(a, ok);
    try testing.expectEqual(@as(usize, 9), mod.globals.len);
    try testing.expectEqual(@as(usize, 0), mod.globals[0].init.len);
    try testing.expect(mod.globals[1].constant and mod.globals[1].alignment.? == 1);
    try testing.expectEqual(@as(u32, 1), mod.globals[5].space);
    try testing.expectEqual(@as(usize, 2), mod.globals[5].extra.len);
    // Constant expressions are outside the subset (LLVM type-checks them; llvmlean does not
    // parse them), in initializers and in operands.
    try testing.expectError(error.Unsupported, parse(a, "@b = global i8 0\n@e = global ptr getelementptr inbounds (i8, ptr @b, i64 1)"));
    try testing.expectError(error.Unsupported, termOf(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  store float %x, ptr addrspace(3) getelementptr ([4 x float], ptr addrspace(3) @tg, i64 0, i64 1), align 4", POSTLUDE }), "k"));
    try testing.expectError(error.BadLiteral, termOf(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = add i32 %n, blockaddress", POSTLUDE }), "k"));
    try testing.expectEqual(@as(usize, 4), mod.globals[2].extra.len);
    const grp = mod.attr_groups.get(0).?;
    try testing.expectEqual(@as(usize, 4), grp.len);
    try testing.expectEqualStrings("argmem", grp[0].args[0].text);
    try testing.expectEqualStrings("8", grp[1].args[0].text);
    try testing.expect(grp[2].value == null);
    try testing.expectEqualStrings("v", grp[3].value.?);
    try testing.expectEqual(@as(usize, 2), mod.functions[0].attach.len);
    try testing.expectEqual(@as(usize, 2), mod.functions[1].params.len);
    try testing.expect((try mod.functions[0].local(a, .{ .kind = .local, .text = "%\"x y\"", .line = 0, .col = 0 })).? == .block);
    try testing.expect(mod.node(.{ .kind = .meta, .text = "!x", .line = 0, .col = 0 }) == null);
    try testing.expect(mod.node(.{ .kind = .word, .text = "x", .line = 0, .col = 0 }) == null);
    try testing.expectEqualStrings("<unknown>", mod.functions[0].loc.file);
}

test "module grammar: typed constants, float literals, debug-info kinds, attachments" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Accepted: each constant form against its type, and each literal form for its type.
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
        \\@p = global ptr @a
        \\@pf = global ptr @k
        \\@p1 = addrspace(1) global i32 0
        \\@pp = global ptr addrspace(1) @p1
        \\@s = global [2 x i8] c"hi"
        \\@v = global <2 x i32> splat (i32 1)
        \\@agg = global { i32, [2 x float] } { i32 1, [2 x float] [float 1.0, float 2.0] }
        \\@pk = global <{ i32 }> <{ i32 1 }>
        \\@bo = global i1 true
        \\@nl = global ptr null
        \\@un = global [2 x i32] undef
        \\define void @k() {
        \\  ret void, !foo !{}, !bar !DIExpression()
        \\}
        \\define void @k2() !foo !{} {
        \\  ret void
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
        "@a = global i32 0\n@p = global ptr addrspace(1) @a",
        "@p1 = addrspace(1) global i32 0\n@p = global ptr @p1",
        "define void @k() {\n  ret void\n}\n@p = global ptr addrspace(1) @k",
        "@s = global [3 x i8] c\"hi\"",
        "@s = global [2 x i16] c\"hi\"",
        "@s = global i8 c\"h\"",
        "@v = global i32 splat (i32 1)",
        "@v = global <2 x i32> splat (i64 1)",
        "@v = global <2 x i32> splat i32 1",
        "@v = global <2 x i32> splat (i32 1",
        "@a = global [2 x i32] [i32 1]",
        "@a = global [2 x i32] [i64 1, i64 2]",
        "@a = global { i32 } <{ i32 1 }>",
        "@a = global <{ i32 }> { i32 1 }",
        "@a = global { i32 } { i32 1, i32 2 }",
        "@a = global <2 x i32> [i32 1, i32 2]",
        "@a = global void zeroinitializer",
        "@a = global i32 none",
    };
    for (bad) |src| {
        if (parse(a, src)) |_| {
            std.debug.print("`{s}` parsed\n", .{src});
            return error.TestExpectedError;
        } else |err| {
            if (err != error.Syntax) {
                std.debug.print("`{s}`: {s}\n", .{ src, @errorName(err) });
                return error.TestUnexpectedError;
            }
        }
    }
    // Over-wide hex literals are left to the translator (outside the subset there).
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
        .{ .src = "!0 = !DIExpression(DW_OP_deref", .err = error.Syntax },
        .{ .src = "!0 = !DIBogus()", .err = error.Unsupported },
        .{ .src = "!0 = !DIBasicType(llvmlean: 1)", .err = error.Unsupported },
        .{ .src = "!0 = !DIBasicType(value: i32 1)", .err = error.Unsupported },
        .{ .src = "!0 = !DIBasicType(size: -1)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(name: 5)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(tag: x)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(flags: DIFlagZero |)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(flags: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(scope: 5)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(isUnsigned: 1)", .err = error.Syntax },
        .{ .src = "!0 = !DIEnumerator(value: x)", .err = error.Syntax },
        .{ .src = "!0 = !DIBasicType(thisAdjustment: x)", .err = error.Syntax },
        .{ .src = "!0 = !DICompileUnit(language: 1, file: null, emissionKind: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DICompileUnit(language: 1, file: null, nameTableKind: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(filename: \"a\", directory: \"b\", checksumkind: Bogus)", .err = error.Syntax },
        .{ .src = "!0 = !DILocation(line: 1)", .err = error.Syntax },
        .{ .src = "!0 = !DIFile(filename: \"a\")", .err = error.Syntax },
        .{ .src = "!0 = !DICompileUnit(language: 1)", .err = error.Syntax },
        // Inline nodes in fields are parsed like any other.
        .{ .src = "!0 = !DILocation(line: 1, scope: !DIBogus())", .err = error.Unsupported },
        .{ .src = "!1 = !{}\n!0 = !DILocation(line: 1, scope: !1, inlinedAt: !DILocation(line: 3))", .err = error.Syntax },
        .{ .src = "!1 = !{}\n!0 = !DILocation(line: 1, scope: !1, inlinedAt: !{} !{})", .err = error.Syntax },
        .{ .src = "define void @k() {\n  ret void, !foo !\"s\"\n}", .err = error.Syntax },
        .{ .src = "define void @k() {\n  ret void, !foo 1\n}", .err = error.Syntax },
    };
    for (di_bad) |c| try testing.expectError(c.err, parse(a, c.src));

    // A translator lookup that misses is an internal error, not undefined behavior.
    var mod = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = fadd float %x, %x", POSTLUDE }));
    mod.symbols = .empty;
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    try testing.expectError(error.FunctionNotFound, translate.translate(a, &mod, "k", "k", &out.writer, &fail));
    var mod2 = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = call float @\"\\01air.rsqrt.f32\"(float %x)", POSTLUDE }));
    const k = mod2.symbols.get("$k").?;
    mod2.symbols = .empty;
    try mod2.symbols.put(a, "$k", k);
    try testing.expectError(error.Internal, translate.translate(a, &mod2, "k", "k", &out.writer, &fail));
    var mod3 = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = fadd float %x, %x", POSTLUDE }));
    @constCast(&mod3.functions[0]).locals = .empty;
    try testing.expectError(error.Internal, translate.translate(a, &mod3, "k", "k", &out.writer, &fail));
    var mod4 = try parse(a, try std.mem.concat(a, u8, &.{ PRELUDE, "  %r = fadd float %x, %x", POSTLUDE }));
    mod4.attr_groups = .empty;
    try testing.expectError(error.Internal, translate.translate(a, &mod4, "k", "k", &out.writer, &fail));
}

// One test per FAIL row of the name-resolution map. Each checks the correct outcome: LLVM
// rejects the input and llvmlean rejects it, or LLVM accepts it and llvmlean gives the right
// term or location.
const ROW_TAIL =
    \\declare float @"\01air.rsqrt.f32"(float)
    \\attributes #0 = { nounwind }
    \\attributes #1 = { nounwind }
    \\
;

fn row(a: Allocator, text: S) !S {
    return std.mem.concat(a, u8, &.{ AIR_LAYOUT, text, "\n", ROW_TAIL });
}

test "name-resolution map: every FAIL row" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // P03: `@f` and `@"\66"` are one symbol, so two definitions are a redefinition.
    try testing.expectError(error.Redefinition, parse(a, "define void @f() {\n  ret void\n}\ndefine void @\"\\66\"() {\n  ret void\n}\n"));
    try testing.expectError(error.Redefinition, parse(a, "declare void @f()\ndefine void @f() {\n  ret void\n}\n"));
    try testing.expectError(error.Redefinition, parse(a, "declare void @f()\ndeclare void @f()\n"));
    try testing.expectError(error.Redefinition, parse(a, "@f = global i32 0\ndeclare void @f()\n"));
    try expectContains(try termOf(a, try row(a, "define void @\"\\66\"() #0 {\n  ret void\n}"), "f"), "name := \"f\"");

    // P04: whitespace between tokens is free, `define<TAB>` included.
    const tabbed = try termOf(a, try row(a, "define\tvoid\t@k(i32\t%n)\t#0\t{\n\tret\tvoid\n}"), "k");
    try testing.expectEqualStrings(try termOf(a, try row(a, "define void @k(i32 %n) #0 {\n  ret void\n}"), "k"), tabbed);

    // P10: `tail` only before `call`.
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(float %a) #0 {\n  %r = tail fadd float %a, %a\n  ret void\n}"), "k"));
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(float %a) #0 {\n  %r = tail\n  ret void\n}"), "k"));

    // P11: `!dbg` comes from the attachment, never from text inside a quoted name.
    const p11 = try row(a,
        \\define void @"k!dbg !3"(float %"v!dbg !7") #0 !dbg !4 {
        \\  %r = fadd float %"v!dbg !7", %"v!dbg !7", !dbg !10
        \\  ret void
        \\}
        \\!1 = !DIFile(filename: "right.metal", directory: "/s")
        \\!2 = !DIFile(filename: "wrong.metal", directory: "/s")
        \\!3 = distinct !DISubprogram(name: "w", file: !2, line: 99)
        \\!4 = distinct !DISubprogram(name: "k", file: !1, line: 5)
        \\!7 = !DILocation(line: 98, column: 1, scope: !3)
        \\!10 = !DILocation(line: 6, column: 2, scope: !4)
    );
    const m11 = try parse(a, p11);
    try testing.expectEqual(@as(u32, 5), m11.functions[0].loc.line);
    try testing.expectEqualStrings("right.metal", m11.functions[0].loc.file);
    try testing.expectEqual(@as(u32, 6), m11.functions[0].blocks[0].insts[0].loc.line);
    try testing.expectEqualStrings("right.metal", m11.functions[0].blocks[0].insts[0].loc.file);

    // P12: a metadata id is defined once.
    try testing.expectError(error.Redefinition, parse(a, "!5 = !{!\"a\"}\n!5 = !{!\"b\"}\n"));

    // P13, P14: `line`, `file` and `scope` are fields, not text inside a string field.
    const p13 = try row(a,
        \\define void @k() #0 !dbg !4 {
        \\  ret void
        \\}
        \\!1 = !DIFile(filename: "right.metal", directory: "/s")
        \\!9 = !DIFile(filename: "wrong.metal", directory: "/s")
        \\!4 = distinct !DISubprogram(name: "k line: 99 file: !9 scope: !9", scope: !1, file: !1, line: 10)
    );
    const m13 = try parse(a, p13);
    try testing.expectEqual(@as(u32, 10), m13.functions[0].loc.line);
    try testing.expectEqualStrings("right.metal", m13.functions[0].loc.file);

    // P17: repeated `attributes #0` lines merge, so a forbidden attribute on any line fails.
    const p17 = try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "attributes #0 = { \"no-nans-fp-math\"=\"true\" }\ndefine void @k() #0 {\n  ret void\n}\nattributes #0 = { nounwind }\n" });
    try testing.expectError(error.Unsupported, termOf(a, p17, "k"));
    const p17b = try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k() #0 {\n  ret void\n}\nattributes #0 = { nounwind }\nattributes #0 = { memory(none) }\n" });
    try testing.expectError(error.Unsupported, termOf(a, p17b, "k"));

    // P20: `"key"=value` takes a string value.
    try testing.expectError(error.BadToken, parse(a, "attributes #0 = { \"no-trapping-math\"=Xtrue\" }\n"));
    try testing.expectError(error.Syntax, parse(a, "attributes #0 = { \"no-trapping-math\"=true }\n"));

    // P22: `%x` and `%"x"` are one name: a use resolves, a second definition fails.
    const p22 = try termOf(a, try row(a, "define void @k(i32 %x) #0 {\n  %r = add i32 %\"x\", %\"\\78\"\n  ret void\n}"), "k");
    try expectContains(p22, ".ibin .add {} 32 (.reg 0) (.reg 0)");
    try testing.expectError(error.Redefinition, parse(a, "define void @k(i32 %x) {\n  %\"x\" = add i32 0, 0\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %0) {\n  %00 = add i32 0, 0\n  ret void\n}\n"));
    // `%5` and `%"5"` differ.
    const p22b = try termOf(a, try row(a, "define void @k(i32 %0, i32 %\"0\") #0 {\n  %r = add i32 %0, %\"0\"\n  ret void\n}"), "k");
    try expectContains(p22b, "(.reg 0) (.reg 1)");
    try expectContains(p22b, "regNames := #[\"%0\", \"%\\\"0\\\"\", \"%r\"]");

    // P23: a label is defined once, and `%"a"` is `a:`.
    try testing.expectError(error.Redefinition, parse(a, "define void @k() {\na:\n  br label %a\na:\n  ret void\n}\n"));
    const p23 = try termOf(a, try row(a, "define void @k() #0 {\n  br label %\"a\"\na:\n  ret void\n}"), "k");
    try expectContains(p23, "term := .br 1 }");

    // P24: values and labels share one namespace.
    try testing.expectError(error.Redefinition, parse(a, "define void @k() {\n  %x = add i32 0, 0\n  br label %x\nx:\n  ret void\n}\n"));
    try testing.expectError(error.Redefinition, parse(a, "define void @k(i32 %x) {\nx:\n  ret void\n}\n"));

    // P25: the unlabelled entry block takes the next number, so a later `2:` cannot be numbered 2.
    // Unnamed numbers increase in definition order; LLVM 22 (the oracle) allows gaps.
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %0, i32 %1) {\n  br label %2\n2:\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %1, i32 %0) {\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %4294967295) {\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(i32 %4294967294) {\n  ret void\n}\n"));
    const p25 = try termOf(a, try row(a, "define void @k(i32 %0, i32 %1) #0 {\n  br label %3\n3:\n  ret void\n}"), "k");
    try expectContains(p25, "{ label := \"%2\", insts := #[], term := .br 1 }");
    try expectContains(p25, "{ label := \"%3\", insts := #[], term := .retVoid }");
    const gap = try termOf(a, try row(a, "define void @k(i32 %5) #0 {\n  %7 = add i32 %5, 1\n  br label %9\n9:\n  ret void\n}"), "k");
    try expectContains(gap, "regNames := #[\"%5\", \"%7\"]");
    try expectContains(gap, "{ label := \"%6\", insts := #[(some 1, .ibin .add {} 32 (.reg 0) (.int 32 1))], term := .br 1 }");
    // One counter (lead check, item 2): an unnamed instruction that produces a value takes the
    // next number; every opcode starts a statement.
    const n1 = try row(a, "define void @k(float %x) #0 {\n  fadd float %x, %x\n  %1 = fadd float %x, %x\n  ret void\n}");
    try testing.expectError(error.Syntax, parse(a, n1));
    const n2 = try termOf(a, try row(a, "define void @k(float %x) #0 {\n  fadd float %x, %x\n  %r = fadd float %1, %x\n  ret void\n}"), "k");
    try expectContains(n2, "regNames := #[\"%x\", \"%1\", \"%r\"]");
    try expectContains(n2, "(some 2, .fbin .fadd .f32 (.reg 1) (.reg 0))");
    const n3 = try termOf(a, try row(a, "define void @k(float %x) #0 {\n  call float @\"\\01air.rsqrt.f32\"(float %x)\n  call void @\"\\01air.wg.barrier\"(i32 2)\n  %2 = fadd float %1, %x\n  ret void\n}\ndeclare void @\"\\01air.wg.barrier\"(i32)"), "k");
    try expectContains(n3, "(some 1, .call (.rsqrt .f32) [(.reg 0)])");
    try expectContains(n3, "(none, .call .wgBarrier [(.int 32 2)])");
    // Two instructions on one line are two statements.
    try expectContains(try termOf(a, try row(a, "define void @k(float %x, ptr addrspace(1) %p) #0 {\n  %r = fadd float %x, %x  %s = fmul float %r, %r  store float %s, ptr addrspace(1) %p, align 4  ret void\n}"), "k"), "(some 3, .fbin .fmul .f32 (.reg 2) (.reg 2))");
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(float %x) #0 {\n  %r = fadd float %x, %x fmul\n  ret void\n}"), "k"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(float %x) {\n  %r = fadd float %x, %x)\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(float %x) {\n  %r = fadd float (%x, %x\n  ret void\n}\n"));
    try testing.expectError(error.Syntax, parse(a, "define void @k(float %x) {\n  %r = bogus float %x\n  ret void\n}\n"));
    // A constant expression and the operation of `atomicrmw` are not statements.
    _ = try parse(a, "@g = global i32 0\ndefine void @k() {\n  store i32 0, ptr getelementptr inbounds (i8, ptr @g, i64 1), align 1\n  %a = atomicrmw add ptr @g, i32 1 seq_cst\n  %b = atomicrmw volatile xor ptr @g, i32 1 seq_cst\n  ret void\n}\n");

    // The entry block has no predecessors (LLVM verifier); a phi may still name it.
    try testing.expectError(error.Malformed, termOf(a, try row(a, "define void @k(i32 %0, i32 %1) #0 {\n  br label %3\n3:\n  br label %2\n}"), "k"));
    _ = try termOf(a, try row(a, "define void @k() #0 {\nentry:\n  br label %b\nb:\n  %r = phi i32 [ 0, %entry ]\n  ret void\n}"), "k");

    // P27: a global is defined once.
    try testing.expectError(error.Redefinition, parse(a, "@tg = internal addrspace(3) global float 0.0, align 4\n@\"tg\" = internal addrspace(3) global float 0.0, align 4\n"));

    // P30: a threadgroup initializer is a constant of its type.
    for ([_]S{ "float e", "float 1.0e", "i32 1", "float 5.0e-1", "float -0.0", "float 0xR0000", "bfloat 1.0", "float zero", "float @k" }) |init| {
        const src = try row(a, try std.fmt.allocPrint(a, "@tg = internal addrspace(3) global {s}, align 4\ndefine void @k() #0 {{\n  %r = load float, ptr addrspace(3) @tg, align 4\n  ret void\n}}", .{init}));
        if (termOf(a, src, "k")) |_| {
            std.debug.print("P30: `{s}` accepted\n", .{init});
            return error.TestExpectedError;
        } else |_| {}
    }
    for ([_]S{ "float 0.0", "float 0x0000000000000000", "float undef", "float poison", "float zeroinitializer", "i32 0", "bfloat 0xR0000", "bfloat 0.0" }) |init| {
        const src = try row(a, try std.fmt.allocPrint(a, "@tg = internal addrspace(3) global {s}, align 4\ndefine void @k() #0 {{\n  %r = load float, ptr addrspace(3) @tg, align 4\n  ret void\n}}", .{init}));
        _ = try termOf(a, src, "k");
    }
    const tg_bad = [_]struct { g: S, err: anyerror, p: S = "ptr addrspace(3)" }{
        .{ .g = "@tg = internal addrspace(3) global float 0.0, align 4, section \"s\"", .err = error.Unsupported },
        .{ .g = "@tg = internal addrspace(3) global float 0.0, align 4, !dbg !0\n!0 = !{}", .err = error.Unsupported },
        .{ .g = "@tg = internal addrspace(3) global float 0.0", .err = error.Unsupported },
        .{ .g = "@tg = internal addrspace(3) global float 0.0 align 4", .err = error.Syntax },
        .{ .g = "@tg = internal addrspace(3) global float 0.0, size 4", .err = error.Unsupported },
        .{ .g = "@tg = internal addrspace(3) global float", .err = error.Syntax },
        .{ .g = "@tg = internal addrspace(3) constant float 0.0, align 4", .err = error.Unsupported },
        .{ .g = "@tg = internal global float 0.0, align 4", .err = error.Unsupported, .p = "ptr" },
        .{ .g = "@tg = internal addrspace(1) global float 0.0, align 4", .err = error.Unsupported, .p = "ptr addrspace(1)" },
        .{ .g = "@tg = internal addrspace(1) global float 0.0, align 4", .err = error.Malformed },
        .{ .g = "@tg = internal addrspace(3) global [2 x float] [float 0.0, float 0.0], align 4", .err = error.Unsupported },
        .{ .g = "@tg = internal addrspace(3) global { float } zeroinitializer, align 4", .err = error.Malformed },
        .{ .g = "@tg = internal dso_preemptable addrspace(3) global float 0.0, align 4", .err = error.Unsupported },
        .{ .g = "@tg = internal addrspace(3) dso_preemptable global float 0.0, align 4", .err = error.Syntax },
        // An `extern_weak` or `external` global takes no initializer.
        .{ .g = "@tg = extern_weak addrspace(3) global float 0.0, align 4", .err = error.Syntax },
        .{ .g = "@tg = extern_weak addrspace(3) global float, align 4", .err = error.Unsupported },
    };
    for (tg_bad) |c| {
        const src = try row(a, try std.mem.concat(a, u8, &.{ c.g, "\ndefine void @k() #0 {\n  %r = load float, ", c.p, " @tg, align 4\n  ret void\n}" }));
        try testing.expectError(c.err, termOf(a, src, "k"));
    }

    // P34: integer types are `i` and decimal digits.
    try testing.expectError(error.BadToken, parse(a, "define void @k() {\n  %r = add i+32 0, 0\n  ret void\n}\n"));
    try testing.expectError(error.Unsupported, termOf(a, try row(a, "define void @k() #0 {\n  %r = add i3_2 0, 0\n  ret void\n}"), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try row(a, "define void @k() #0 {\n  %r = add i0 0, 0\n  ret void\n}"), "k"));

    // P35: numeric literals follow LLVM's token grammar.
    try testing.expectError(error.BadToken, parse(a, "define void @k(i32 %a) {\n  %r = add i32 %a, 1_000\n  ret void\n}\n"));
    try testing.expectError(error.BadLiteral, termOf(a, try row(a, "define void @k(float %a) #0 {\n  %r = fadd float %a, inf\n  ret void\n}"), "k"));
    try testing.expectError(error.BadToken, parse(a, "define void @k(ptr %p) {\n  %r = load i32, ptr %p, align +4\n  ret void\n}\n"));
    try testing.expectError(error.BadToken, parse(a, "!0 = !{i32 +3}\n"));
    // A decimal float may carry a `+`.
    try expectContains(try termOf(a, try row(a, "define void @k(float %a) #0 {\n  %r = fadd float %a, +1.0\n  ret void\n}"), "k"), "(.flt .f32 1065353216)");

    // P36: a call is a primitive only if the module declares, not defines, the callee.
    const p36 = try std.mem.concat(a, u8, &.{ AIR_LAYOUT,
        \\define void @k(float %x) {
        \\  %r = call float @"\01air.rsqrt.f32"(float %x)
        \\  ret void
        \\}
        \\define float @"\01air.rsqrt.f32"(float %x) {
        \\  ret float %x
        \\}
        \\
    });
    try testing.expectError(error.UnknownCallee, termOf(a, p36, "k"));
    const callee_bad = [_]struct { decl: S, err: anyerror }{
        .{ .decl = "", .err = error.Undefined },
        .{ .decl = "declare extern_weak float @\"\\01air.rsqrt.f32\"(float)", .err = error.UnknownCallee },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float, ...)", .err = error.UnknownCallee },
        // A declaration of another type is valid IR, but not the primitive.
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(bfloat)", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float, float)", .err = error.Unsupported },
        .{ .decl = "declare bfloat @\"\\01air.rsqrt.f32\"(float)", .err = error.Unsupported },
        .{ .decl = "declare float float @\"\\01air.rsqrt.f32\"(float)", .err = error.Syntax },
        .{ .decl = "declare bogus float @\"\\01air.rsqrt.f32\"(float)", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float bogus)", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float float)", .err = error.Syntax },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float align 3)", .err = error.Syntax },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float dereferenceable 4)", .err = error.Syntax },
        .{ .decl = "declare cc x float @\"\\01air.rsqrt.f32\"(float)", .err = error.Syntax },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float inreg)", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float) #2", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float) #3", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float) #4", .err = error.Unsupported },
        .{ .decl = "declare float @\"\\01air.rsqrt.f32\"(float) nounwind", .err = error.Unsupported },
        .{ .decl = "declare cc 10 float @\"\\01air.rsqrt.f32\"(float)", .err = error.Unsupported },
        .{ .decl = "declare fastcc float @\"\\01air.rsqrt.f32\"(float)", .err = error.Unsupported },
        .{ .decl = "@\"\\01air.rsqrt.f32\" = internal addrspace(3) global float 0.0, align 4", .err = error.UnknownCallee },
    };
    for (callee_bad) |c| {
        const src = try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(float %x) {\n  %r = call float @\"\\01air.rsqrt.f32\"(float %x)\n  ret void\n}\n", c.decl, "\nattributes #2 = { memory(read) }\nattributes #3 = { \"no-nans-fp-math\"=\"true\" }\nattributes #4 = { inlinehint }\n" });
        try testing.expectError(c.err, termOf(a, src, "k"));
    }
    // Declaration facts (`speculatable`, `memory(none)`) are accepted on the callee's
    // declaration only, never on the translated function.
    const intrinsic_attrs = "{ mustprogress nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none) }";
    _ = try termOf(a, try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(float %x) {\n  %r = call float @\"\\01air.rsqrt.f32\"(float %x)\n  ret void\n}\ndeclare float @\"\\01air.rsqrt.f32\"(float) #1\nattributes #1 = ", intrinsic_attrs, "\n" }), "k");
    try testing.expectError(error.Unsupported, termOf(a, try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(float %x) #1 {\n  ret void\n}\nattributes #1 = ", intrinsic_attrs, "\n" }), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(float %x) #1 {\n  ret void\n}\nattributes #1 = { speculatable }\n" }), "k"));
    try testing.expectError(error.Unsupported, termOf(a, try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(float %x) {\n  %r = call float @\"\\01air.rsqrt.f32\"(float %x) #1\n  ret void\n}\ndeclare float @\"\\01air.rsqrt.f32\"(float)\nattributes #1 = { speculatable }\n" }), "k"));
    const good = try std.mem.concat(a, u8, &.{ AIR_LAYOUT, "define void @k(float %x) {\n  %r = call float @\"\\01air.rsqrt.f32\"(float %x)\n  ret void\n}\ndeclare noundef float @\"\\01air.rsqrt.f32\"(float noundef) local_unnamed_addr #1\nattributes #1 = { nounwind }\n" });
    try expectContains(try termOf(a, good, "k"), ".call (.rsqrt .f32) [(.reg 0)]");

    // P38: after the parameters, `!dbg` takes a `!N` node.
    try testing.expectError(error.Syntax, parse(a, "define void @k() !dbg #1 {\n  ret void\n}\n"));

    // P40 (front-end part): repeated named-metadata lines append to one node.
    const p40 = try parse(a, "!air.kernel = !{!1}\n!1 = !{}\n!2 = !{}\n!air.kernel = !{!2}\n!air.kernel = !{}\n");
    const kernels = p40.named_md.get("air.kernel").?;
    try testing.expectEqual(@as(usize, 2), kernels.len);
    try testing.expectEqualStrings("!1", kernels[0].text);
    try testing.expectEqualStrings("!2", kernels[1].text);
}

// Property test: changes that keep the program must keep the term; duplicates must fail.
const PROP_HEAD = "source_filename = \"k.metal\"\n" ++ AIR_LAYOUT ++
    \\@sums = internal addrspace(3) global [4 x float] zeroinitializer, align 4
    \\
;
const PROP_FUNC =
    \\define void @k(ptr addrspace(1) noundef %out, i32 noundef %n, float %x) local_unnamed_addr #0 !dbg !4 {
    \\entry:
    \\  %c = icmp eq i32 %n, 0, !dbg !10
    \\  br i1 %c, label %done, label %loop
    \\loop:
    \\  %i = phi i32 [ 0, %entry ], [ %next, %loop ]
    \\  %acc = phi float [ 0.000000e+00, %entry ], [ %sum, %loop ]
    \\  %r = tail call float @"\01air.rsqrt.f32"(float %x) #1
    \\  %sum = call float @llvm.fmuladd.f32(float %acc, float %r, float %x)
    \\  %next = add nuw i32 %i, 1
    \\  %more = icmp ult i32 %next, %n
    \\  br i1 %more, label %loop, label %done, !llvm.loop !12
    \\done:
    \\  %p = getelementptr inbounds float, ptr addrspace(1) %out, i64 1
    \\  store float %x, ptr addrspace(1) %p, align 4
    \\  store float %x, ptr addrspace(3) @sums, align 4
    \\  ret void
    \\}
    \\
;
const PROP_DECLS =
    \\declare float @"\01air.rsqrt.f32"(float)
    \\declare float @llvm.fmuladd.f32(float, float, float)
    \\
;
const PROP_ATTRS =
    \\attributes #0 = { nounwind "no-trapping-math"="true" }
    \\attributes #1 = { nounwind }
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
const PROP_BASE = PROP_HEAD ++ PROP_FUNC ++ PROP_DECLS ++ PROP_ATTRS ++ PROP_MD;

fn replace(a: Allocator, s: S, pairs: []const [2]S) !S {
    var out = s;
    for (pairs) |p| out = try std.mem.replaceOwned(u8, a, out, p[0], p[1]);
    return out;
}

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
    };
    // Whitespace, tabs and line breaks between tokens, and end-of-line comments with decoys.
    const spacing = [_][2]S{ .{ " ", " \t " }, .{ ",", "\n    ," } };
    const comments = [_][2]S{.{ "\n", " ; %acc = fadd fast float %x, %x !dbg !99 define void @k() \"\n" }};
    // Decoy text in strings and metadata, and an unused declaration whose name holds `@k`.
    const decoys = "source_filename = \"define void @k() { ret void } !dbg !99\"\n" ++
        "!30 = !{!\"%acc = fadd fast float %x, %x !dbg !99 attributes #0 = { \\22unsafe-fp-math\\22 }\"}\n" ++
        "declare void @\"k!dbg !3 define void @k\"()\n";
    // Attribute groups split over lines, with a repeated key whose last value is kept.
    const split_attrs =
        \\attributes #0 = { nounwind }
        \\attributes #0 = { "no-trapping-math"="false" }
        \\attributes #1 = { nounwind }
        \\attributes #0 = { "no-trapping-math"="true" }
        \\
    ;
    const variants = [_]S{
        try replace(a, PROP_BASE, &requote),
        try replace(a, PROP_BASE, &spacing),
        try replace(a, PROP_BASE, &comments),
        try replace(a, try replace(a, try replace(a, PROP_BASE, &requote), &spacing), &comments),
        try std.mem.concat(a, u8, &.{ PROP_HEAD[std.mem.indexOfScalar(u8, PROP_HEAD, '\n').? + 1 ..], decoys, PROP_FUNC, PROP_DECLS, PROP_ATTRS, PROP_MD }),
        // Forward references: metadata, attribute groups and declarations before their users.
        try std.mem.concat(a, u8, &.{ PROP_MD, PROP_ATTRS, PROP_DECLS, PROP_HEAD, PROP_FUNC }),
        try std.mem.concat(a, u8, &.{ PROP_HEAD, PROP_FUNC, PROP_DECLS, split_attrs, PROP_MD }),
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
        .{ .{ "loop", "body" }, .{ "\"%loop\"", "\"%body\"" } },
        .{ .{ "@sums", "@tgs" }, .{ "\"@sums\"", "\"@tgs\"" } },
        .{ .{ "%x", "%\"a b\"" }, .{ "\"%x\"", "\"%\\\"a b\\\"\"" } },
    };
    for (renames) |r| {
        // `loop` also occurs in `!llvm.loop`; keep that kind.
        const renamed = try replace(a, PROP_BASE, &.{ r[0], .{ "!llvm.body", "!llvm.loop" } });
        const got = try termOf(a, renamed, "k");
        try testing.expectEqualStrings(try replace(a, base, &.{r[1]}), got);
    }

    // Split named metadata appends.
    const named = try parse(a, try std.mem.concat(a, u8, &.{ PROP_BASE, "!llvm.ident = !{!1}\n" }));
    try testing.expectEqual(@as(usize, 2), named.named_md.get("llvm.ident").?.len);

    // Every duplicate definition fails.
    const dups = [_]S{
        try std.mem.concat(a, u8, &.{ PROP_BASE, "@sums = internal addrspace(3) global float 0.0, align 4\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "@\"sums\" = internal addrspace(3) global float 0.0, align 4\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "declare float @llvm.fmuladd.f32(float, float, float)\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "define float @\"\\01air.rsqrt.f32\"(float %a) {\n  ret float %a\n}\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "define void @\"k\"() {\n  ret void\n}\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "!10 = !{}\n" }),
        try std.mem.concat(a, u8, &.{ PROP_BASE, "target datalayout = \"e\"\n" }),
        try replace(a, PROP_BASE, &.{.{ "%next", "%acc" }}),
        try replace(a, PROP_BASE, &.{.{ "%c", "%loop" }}),
        try replace(a, PROP_BASE, &.{ .{ "done", "loop" }, .{ "!llvm.loop", "!llvm.x" } }),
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
