// SPDX-License-Identifier: Apache-2.0
const std = @import("std");
const llvmlean = @import("root.zig");
const translate = @import("translate.zig");
const testing = std.testing;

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

    const mod = try llvmlean.Module.parse(a, STRICT_IR);
    try testing.expectEqual(@as(usize, 1), mod.functions.len);
    try testing.expectError(error.EmptyIr, llvmlean.Module.parse(a, " \n"));

    const func = &mod.functions[0];
    try testing.expectEqualStrings("norm.hpp", func.loc.file);
    try testing.expectEqual(@as(u32, 23), func.insts[2].loc.line);
    try testing.expectEqual(@as(u32, 12), func.insts[2].loc.column);

    var inv_buf = std.Io.Writer.Allocating.init(a);
    try llvmlean.emitInventory(&inv_buf.writer, "norm.ll", &mod);
    try testing.expect(std.mem.indexOf(u8, inv_buf.written(), "norm.ll\t") != null);
    try testing.expect(std.mem.indexOf(u8, inv_buf.written(), "\tfmul\tfmul\t") != null);
}

test "fast-math flags and unsafe FP function attributes fail translation, with the source location" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const flags = [_][]const u8{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" };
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
        const mod = try llvmlean.Module.parse(a, ir);
        var fail: translate.Failure = .{};
        var out = std.Io.Writer.Allocating.init(a);
        try testing.expectError(error.FastMathFlag, translate.translate(a, &mod, "bad_fmf", "k", &out.writer, &fail));
        try testing.expectEqualStrings(fmf, fail.reason);
        try testing.expectEqualStrings("k.hpp", fail.loc.file);
        try testing.expectEqual(@as(u32, 9), fail.loc.line);
        try testing.expectEqual(@as(u32, 2), fail.line);
    }

    const bad_attrs = [_][]const u8{
        "\"unsafe-fp-math\"=\"true\"",
        "\"approx-func-fp-math\"=\"true\"",
        "\"no-infs-fp-math\"=\"true\"",
        "\"no-nans-fp-math\"=\"true\"",
        "\"no-signed-zeros-fp-math\"=\"true\"",
    };
    for (bad_attrs) |attr| {
        const ir = try std.fmt.allocPrint(a,
            \\define void @"air::kernel"(float %x) #0 !dbg !2 {{
            \\  ret void
            \\}}
            \\attributes #0 = {{ nounwind {s} }}
            \\!1 = !DIFile(filename: "air.metal", directory: "/s")
            \\!2 = distinct !DISubprogram(name: "kernel", file: !1, line: 7)
        , .{attr});
        const mod = try llvmlean.Module.parse(a, ir);
        var fail: translate.Failure = .{};
        var out = std.Io.Writer.Allocating.init(a);
        try testing.expectError(error.Unsupported, translate.translate(a, &mod, "air::kernel", "k", &out.writer, &fail));
    }
}

// Translation tests. Each rule: IR in, expected Lean text out, and a mutation of the IR that must
// change the text. Registers: %p = 0, %n = 1, %x = 2, %b = 3, %v = 4; the first result is 5.
// %x, %b and %v are loads from %p. The body starts on line 10.
const PRELUDE =
    \\@tg = internal addrspace(3) global [4 x float] zeroinitializer, align 4
    \\@cst = internal addrspace(2) global i32 0, align 4
    \\@tginit = internal addrspace(3) global float 1.000000e+00, align 4
    \\@tgzero = internal addrspace(3) global bfloat 0xR0000, align 2
    \\%struct.P = type { i32, float, [2 x bfloat] }
    \\define void @k(ptr addrspace(1) noundef %p, i32 noundef %n) local_unnamed_addr #0 {
    \\  %x = load float, ptr addrspace(1) %p, align 4
    \\  %b = load bfloat, ptr addrspace(1) %p, align 2
    \\  %v = load <4 x bfloat>, ptr addrspace(1) %p, align 8
    \\
;
const POSTLUDE =
    \\
    \\  ret void
    \\}
    \\attributes #0 = { mustprogress nounwind "no-trapping-math"="true" "target-cpu"="x" }
    \\attributes #1 = { nounwind }
    \\attributes #2 = { nounwind "denormal-fp-math"="preserve-sign" }
    \\!air.kernel = !{!100}
    \\!100 = !{ptr @k, !{}, !{!101, !102}}
    \\!101 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read_write", !"air.address_space", i32 1}
    \\!102 = !{i32 1, !"air.thread_index_in_threadgroup", !"air.arg_type_name", !"uint"}
    \\
;

fn lean(a: std.mem.Allocator, body: []const u8) ![]const u8 {
    const ir = try std.mem.concat(a, u8, &.{ PRELUDE, body, POSTLUDE });
    const mod = try llvmlean.Module.parse(a, ir);
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    try translate.translate(a, &mod, "k", "k", &out.writer, &fail);
    return out.written();
}

fn expectRule(a: std.mem.Allocator, body: []const u8, expected: []const u8, mutated: []const u8) !void {
    const got = try lean(a, body);
    if (std.mem.indexOf(u8, got, expected) == null) {
        std.debug.print("expected `{s}` in:\n{s}\n", .{ expected, got });
        return error.TestExpectedEqual;
    }
    const got_mut = try lean(a, mutated);
    try testing.expect(!std.mem.eql(u8, got, got_mut));
}

fn expectReject(a: std.mem.Allocator, body: []const u8, err: translate.Error) !void {
    try testing.expectError(err, lean(a, body));
}

test "every translation rule: expected Lean term, and a mutation changes it" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const rules = [_][3][]const u8{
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
        .{ "  %r = tail call noundef float @air.simd_sum.f32(float noundef %x) #1", ".call (.simdSum .f32) [(.reg 2)]", "  %r = tail call noundef float @air.rsqrt.f32(float noundef %x) #1" },
        .{ "  %r = call float @air.simd_broadcast.f32(float %x, i16 noundef zeroext 0)", ".call (.simdBroadcast .f32) [(.reg 2), (.int 16 0)]", "  %r = call float @air.simd_broadcast.f32(float %x, i16 1)" },
        .{ "  call void @air.wg.barrier(i32 2, i32 5, i32 1)", "(none, .call .wgBarrier [(.int 32 2), (.int 32 5), (.int 32 1)])", "  call void @air.wg.barrier(i32 1, i32 5, i32 1)" },
        .{ "  %r = tail call float @air.convert.f.f32.u.i32(i32 %n) #1", ".call .convertF32U32 [(.reg 1)]", "  %r = tail call float @air.convert.f.f32.u.i32(i32 0) #1" },
        // Typed-pointer IR: pointer types, bitcast, struct GEP, alloca, lifetime, freeze, undef.
        .{ "  %r = bitcast float addrspace(1)* %p to <4 x bfloat> addrspace(1)*", ".cast .bitcast {} (.ptr 1) (.ptr 1) (.reg 0)", "  %r = bitcast float addrspace(1)* %p to i8 addrspace(1)*\n  %s = add i32 0, 0" },
        .{ "  %r = getelementptr inbounds %struct.P, %struct.P addrspace(1)* %p, i64 0, i32 2", ".gep true false (.struct [(.int 32), .f32, (.arr 2 .bf16)]) (.reg 0) [((.int 64), (.int 64 0)), ((.int 32), (.int 32 2))]", "  %r = getelementptr inbounds %struct.P, %struct.P addrspace(1)* %p, i64 0, i32 1" },
        .{ "  %r = alloca [4 x float], align 4", "(some 5, .alloca (.arr 4 .f32) 4)", "  %r = alloca [4 x float], align 16" },
        .{ "  %r = alloca [4 x float], align 4\n  %q = bitcast [4 x float]* %r to i8*\n  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %q) #1", "(none, .call .lifetimeStart [(.int 64 16), (.reg 6)])", "  %r = alloca [4 x float], align 4\n  %q = bitcast [4 x float]* %r to i8*\n  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %q) #1" },
        .{ "  %r = freeze float %x", ".freeze .f32 (.reg 2)", "  %r = freeze float 0.000000e+00" },
        .{ "  %r = insertelement <4 x bfloat> undef, bfloat %b, i32 %n", ".insert (.vec 4 .bf16) (.undef (.vec 4 .bf16)) (.reg 3) (.reg 1)", "  %r = insertelement <4 x bfloat> poison, bfloat %b, i32 %n" },
        .{ "  %r = call float @llvm.fmuladd.f32(float %x, float 2.000000e+00, float %x)", ".call (.fmuladd .f32) [(.reg 2), (.flt .f32 1073741824), (.reg 2)]", "  %r = call float @llvm.fmuladd.f32(float 2.000000e+00, float %x, float %x)" },
    };
    for (rules) |r| try expectRule(a, r[0], r[1], r[2]);
}

test "header, globals, blocks, phi and branches translate whole" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ir =
        \\@sums = linkonce_odr local_unnamed_addr addrspace(3) global [32 x float] zeroinitializer, align 4
        \\define linkonce_odr void @loop(ptr addrspace(2) noundef readonly align 4 captures(none) dereferenceable(16) %0, i32 %1) #0 {
        \\  %3 = icmp eq i32 %1, 0
        \\  br i1 %3, label %9, label %4
        \\
        \\4:                                                ; preds = %2, %4
        \\  %5 = phi i32 [ 0, %2 ], [ %7, %4 ]
        \\  %6 = phi float [ 0.000000e+00, %2 ], [ %8, %4 ]
        \\  %7 = add nuw i32 %5, 1
        \\  %8 = fadd float %6, 1.000000e+00
        \\  %10 = icmp ult i32 %7, %1
        \\  br i1 %10, label %4, label %9, !llvm.loop !5
        \\
        \\9:
        \\  store float 0.000000e+00, ptr addrspace(3) @sums, align 4
        \\  ret void
        \\}
        \\attributes #0 = { nounwind }
        \\!air.kernel = !{!20}
        \\!20 = distinct !{ptr @loop, !21, !22, !25}
        \\!21 = !{}
        \\!22 = !{!24, !23}
        \\!23 = !{i32 0, !"air.buffer", !"air.buffer_size", i32 16, !"air.location_index", i32 3, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 16, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"P, \22q\22", !"air.arg_name", !"p"}
        \\!24 = !{i32 1, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"n", !"air.arg_unused"}
        \\!25 = !{!"air.max_work_group_size", i32 1024}
    ;
    const mod = try llvmlean.Module.parse(a, ir);
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    try translate.translate(a, &mod, "loop", "loopFn", &out.writer, &fail);
    const got = out.written();
    const expected = [_][]const u8{
        "def loopFn : Llvmlean.Func where",
        "{ ty := (.ptr 2), readonly := true, align := some 4, nocapture := true, deref := some 16 }",
        "binds := #[(.buffer 3 2 .read), .lsize]",
        "{ name := \"@sums\", ty := (.arr 32 .f32), space := 3, align := 4 }",
        "regNames := #[\"%0\", \"%1\", \"%3\", \"%5\", \"%6\", \"%7\", \"%8\", \"%10\"]",
        "{ label := \"%2\", insts := #[(some 2, .icmp .eq {} (.int 32) (.reg 1) (.int 32 0))], term := .condbr (.reg 2) 2 1 }",
        "(some 3, .phi (.int 32) [((.int 32 0), 0), ((.reg 5), 1)])",
        "(some 4, .phi .f32 [((.flt .f32 0), 0), ((.reg 6), 1)])",
        "term := .condbr (.reg 7) 1 2 }",
        "{ label := \"%9\", insts := #[(none, .store .f32 (.flt .f32 0) (.glob 0) 4)], term := .retVoid }",
    };
    for (expected) |e| {
        if (std.mem.indexOf(u8, got, e) == null) {
            std.debug.print("expected `{s}` in:\n{s}\n", .{ e, got });
            return error.TestExpectedEqual;
        }
    }
    // `unreachable` and an unconditional branch.
    try testing.expect(std.mem.indexOf(u8, try lean(a, "  br label %next\nnext:\n  unreachable\nend:"), "term := .unreachable") != null);
}

test "anything outside the subset fails: no default leaf, no dropped construct" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // Fast-math flags on every float instruction kind (llvmlean#1 finding: fmuladd/fast audit).
    for ([_][]const u8{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" }) |f| {
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = fadd {s} float %x, %x", .{f}), error.FastMathFlag);
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = fptrunc {s} float %x to bfloat", .{f}), error.FastMathFlag);
        try expectReject(a, try std.fmt.allocPrint(a, "  %r = call {s} float @air.rsqrt.f32(float %x)", .{f}), error.FastMathFlag);
    }
    try expectReject(a, "  %r = select nnan i1 true, float %x, float %x", error.FastMathFlag);
    try expectReject(a, "  %r = phi nsz float [ %x, %0 ]", error.FastMathFlag);
    try expectReject(a, "  %r = fneg fast float %x", error.FastMathFlag);

    // Only the listed callees exist (llvmlean#1 finding: air.fast_*). llvm.fmuladd is an opaque
    // primitive of its own, never `fadd(fmul)`; other llvm intrinsics fail.
    try expectReject(a, "  %r = call float @llvm.fma.f32(float %x, float %x, float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call bfloat @llvm.fmuladd.bf16(bfloat %b, bfloat %b, bfloat %b)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @air.fast_exp.f32(float %x)", error.UnknownCallee);
    try expectReject(a, "  %r = call float @air.fast_rsqrt.f32(float %x)", error.UnknownCallee);
    // The laptop shim's spelling is not an AIR callee.
    try expectReject(a, "  %r = call float @\"\\01air.rsqrt.f32\"(float %x)", error.UnknownCallee);
    // Only the AIR barrier arity, and only pointer-to-pointer bitcasts in one address space.
    try expectReject(a, "  call void @air.wg.barrier(i32 2)", error.Malformed);
    try expectReject(a, "  %r = bitcast float %x to i32", error.Unsupported);
    try expectReject(a, "  %r = bitcast float addrspace(1)* %p to float addrspace(3)*", error.Unsupported);
    try expectReject(a, "  %r = alloca i32, i32 4, align 4", error.Malformed);
    try expectReject(a, "  %r = load i32, i32 addrspace(1)* %p, align 4\n  %s = load %struct.nope, %struct.nope* %r, align 4", error.Unsupported);
    try expectReject(a, "  %r = load i32, void addrspace(1)* %p, align 4", error.Unsupported);
    try expectReject(a, "  %r = call float @air.rsqrt.f32(float %x, float %x)", error.Malformed);
    try expectReject(a, "  %r = call float @air.rsqrt.f32()", error.Malformed);
    try expectReject(a, "  %r = call float @air.rsqrt.f32(bfloat %b)", error.Malformed);
    try expectReject(a, "  %r = call bfloat @air.rsqrt.f32(float %x)", error.Malformed);
    try expectReject(a, "  %r = call float @air.rsqrt.f32(float %x) nounwind", error.Unsupported);
    try expectReject(a, "  %r = call float @air.rsqrt.f32(float %x) #2", error.Unsupported);
    try expectReject(a, "  %r = musttail call float @air.rsqrt.f32(float %x)", error.Unsupported);

    // Unknown instructions have no translation (llvmlean#1 finding: default opaque leaf).
    try expectReject(a, "  %r = fcmp olt float %x, %x", error.Unsupported);
    try expectReject(a, "  %r = atomicrmw add i32 addrspace(1)* %p, i32 1 seq_cst", error.Unsupported);
    try expectReject(a, "  %r = frem float %x, %x", error.Unsupported);
    try expectReject(a, "  %r = alloca i32, align 4, addrspace(5)", error.Unsupported);
    try expectReject(a, "  switch i32 %n, label %d [ i32 0, label %d ]\nd:", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 1, !range !3", error.Unsupported);
    try expectReject(a, "  %r = add i32 %n, 1 extra", error.Unsupported);
    try expectReject(a, "  ret i32 %n\nx:", error.Malformed);

    // Constants and values.
    try expectReject(a, "  %r = add i32 %n, null", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, 4294967296", error.BadLiteral);
    try expectReject(a, "  %r = add i32 %n, %missing", error.UnknownValue);
    try expectReject(a, "  %r = fadd float %x, 1.000000e-50", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 0x7FF8000000000000", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 0x3FF", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, 0xZZZZZZZZZZZZZZZZ", error.BadLiteral);
    try expectReject(a, "  %r = fadd float %x, one", error.BadLiteral);
    try expectReject(a, "  %r = fadd bfloat %b, 1.0", error.BadLiteral);
    try expectReject(a, "  %r = fadd bfloat %b, 0xRZZZZ", error.BadLiteral);
    try expectReject(a, "  store ptr addrspace(1) null, ptr addrspace(1) %p, align 8", error.Unsupported);
    try expectReject(a, "  %r = load i32, ptr addrspace(2) @cst, align 4", error.Unsupported);
    try expectReject(a, "  %r = load i32, ptr addrspace(3) @nope, align 4", error.UnknownValue);
    // Threadgroup memory is not initialized by the GPU: a non-zero initializer fails.
    try expectReject(a, "  %r = load float, ptr addrspace(3) @tginit, align 4", error.Unsupported);
    _ = try lean(a, "  %r = load bfloat, ptr addrspace(3) @tgzero, align 2");
    // Block ids must be consecutive and every label must have instructions.
    try expectReject(a, "  br label %b\na:\nb:", error.Malformed);
    try expectReject(a, "  %r = add i32 %n, 1\n  %r = add i32 %n, 2", error.Malformed);

    // Types.
    try expectReject(a, "  %r = fadd half %x, %x", error.Unsupported);
    try expectReject(a, "  %r = add i128 %n, %n", error.Unsupported);
    try expectReject(a, "  %r = load ptr addrspace(5), ptr addrspace(1) %p, align 8", error.Unsupported);
    try expectReject(a, "  %r = add <4 x i32> %n, %n", error.Unsupported);
    try expectReject(a, "  %r = fadd <4 x bfloat> %v, %v", error.Unsupported);
    try expectReject(a, "  %r = load <2 x ptr>, ptr addrspace(1) %p, align 8", error.Unsupported);
    try expectReject(a, "  %r = fpext <4 x bfloat> %v to <4 x float>", error.Unsupported);
    try expectReject(a, "  %r = select <4 x i1> %v, float %x, float %x", error.Unsupported);

    // Flags and memory forms outside the subset.
    try expectReject(a, "  %r = and nuw i32 %n, 1", error.Unsupported);
    try expectReject(a, "  %r = load volatile i32, ptr addrspace(1) %p, align 4", error.Unsupported);
    try expectReject(a, "  store atomic i32 %n, ptr addrspace(1) %p, align 4", error.Unsupported);
    try expectReject(a, "  %r = getelementptr nusw i8, ptr addrspace(1) %p, i64 1", error.Unsupported);
    try expectReject(a, "  %r = getelementptr i8, <2 x ptr> %v, i64 1", error.Unsupported);
    try expectReject(a, "  %r = getelementptr i8, ptr addrspace(1) %p, float %x", error.Unsupported);
    try expectReject(a, "  %r = icmp olt i32 %n, %n", error.Malformed);
    try expectReject(a, "  %r = icmp eq float %x, %x", error.Unsupported);
    try expectReject(a, "  br label %nowhere", error.UnknownLabel);
    try expectReject(a, "  %r = phi i32 [ 0, %nowhere ]", error.UnknownLabel);
}

test "function selection, signature and attributes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const ir =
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
        \\attributes #2 = { nounwind "denormal-fp-math"="preserve-sign" }
        \\!air.kernel = !{!1, !2}
        \\!1 = !{ptr @kernel_a, !{}, !{!3}}
        \\!2 = !{ptr @"dbg", !{}, !{!3}}
        \\!3 = !{i32 0, !"air.thread_index_in_threadgroup", !"air.arg_type_name", !"uint"}
    ;
    const mod = try llvmlean.Module.parse(a, ir);
    var out = std.Io.Writer.Allocating.init(a);
    var fail: translate.Failure = .{};
    // llvmlean#1 finding: a substring never selects a function.
    try testing.expectError(error.FunctionNotFound, translate.translate(a, &mod, "kernel", "k", &out.writer, &fail));
    try translate.translate(a, &mod, "kernel_a", "k", &out.writer, &fail);
    try testing.expectError(error.Unsupported, translate.translate(a, &mod, "returns", "k", &out.writer, &fail));
    try testing.expectError(error.Unsupported, translate.translate(a, &mod, "nonnull_param", "k", &out.writer, &fail));
    try testing.expectError(error.Unsupported, translate.translate(a, &mod, "section_attr", "k", &out.writer, &fail));
    fail = .{};
    try testing.expectError(error.Unsupported, translate.translate(a, &mod, "denormal", "k", &out.writer, &fail));
    try testing.expectEqualStrings("function attribute", fail.reason);
    try translate.translate(a, &mod, "dbg", "k", &out.writer, &fail);

    const dup = try llvmlean.Module.parse(a, "define void @f() {\n  ret void\n}\ndefine void @f() {\n  ret void\n}\n");
    try testing.expectError(error.DuplicateFunction, translate.translate(a, &dup, "f", "k", &out.writer, &fail));
    const empty = try llvmlean.Module.parse(a, "define void @f() {\n  ret void\nx:\n}\n");
    try testing.expectError(error.Malformed, translate.translate(a, &empty, "f", "k", &out.writer, &fail));

    // Binding comes only from !air.kernel; anything missing or unknown fails.
    try testing.expectError(error.Unsupported, translate.translate(a, &mod, "kernel_ab", "k", &out.writer, &fail));
    try testing.expectEqualStrings("no !air.kernel entry for this function", fail.reason);
    const bare = try llvmlean.Module.parse(a, "define void @f() {\n  ret void\n}\n");
    fail = .{};
    try testing.expectError(error.Unsupported, translate.translate(a, &bare, "f", "k", &out.writer, &fail));
    try testing.expectEqualStrings("no !air.kernel metadata", fail.reason);
    const bad_binds = [_]struct { meta: []const u8, err: translate.Error }{
        // argument count, repeated index, index out of range
        .{ .meta = "!{ptr @f, !{}, !{}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!{i32 0, !\"air.thread_index_in_threadgroup\", !\"air.arg_type_name\", !\"uint\"}, !{i32 0, !\"air.buffer\"}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!{i32 5, !\"air.buffer\"}, !{i32 1, !\"air.buffer\"}}}", .err = error.Malformed },
        // unknown argument kind and keys; uint3 builtin; builtin without type name
        .{ .meta = "!{ptr @f, !{}, !{!{i32 0, !\"air.texture\"}, !{i32 1, !\"air.buffer\"}}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}, !{!{i32 0, !\"air.thread_index_in_threadgroup\", !\"air.arg_type_name\", !\"uint\", !\"air.weird\"}, !{i32 1, !\"air.buffer\"}}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}, !{!{i32 0, !\"air.thread_index_in_threadgroup\", !\"air.arg_type_name\", !\"uint3\"}, !{i32 1, !\"air.buffer\"}}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}, !{!{i32 0, !\"air.thread_index_in_threadgroup\"}, !{i32 1, !\"air.buffer\"}}}", .err = error.Malformed },
        // buffer: missing keys, wrong address space, two access modes, array, unknown key, on an int
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.read\", !\"air.address_space\", i32 1}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.address_space\", i32 1}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.read\"}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.read\", !\"air.address_space\", i32 2}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.read\", !\"air.write\", !\"air.address_space\", i32 1}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 4, !\"air.read\", !\"air.address_space\", i32 1}}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.read\", !\"air.address_space\", i32 1, !\"air.raster_order_group\", i32 0}}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}, !{!{i32 0, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.read\", !\"air.address_space\", i32 1}, !{i32 1, !\"air.buffer\"}}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !{!B, !{i32 x, !\"air.buffer\"}}}", .err = error.Malformed },
        // entry shape: outputs, unknown extra, too few fields, not a tuple, undefined node, two entries
        .{ .meta = "!{ptr @f, !{!\"out\"}, !{}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}, !{!B, !BUF}, !{!\"air.other\", i32 1}}", .err = error.Unsupported },
        .{ .meta = "!{ptr @f, !{}}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !\"args\"}", .err = error.Malformed },
        .{ .meta = "!{ptr @f, !{}, !999}", .err = error.Malformed },
    };
    for (bad_binds) |c| {
        const meta = try std.mem.replaceOwned(u8, a, c.meta, "!BUF", "!{i32 1, !\"air.buffer\", !\"air.location_index\", i32 0, i32 1, !\"air.read\", !\"air.address_space\", i32 1}");
        const meta2 = try std.mem.replaceOwned(u8, a, meta, "!B,", "!{i32 0, !\"air.thread_index_in_threadgroup\", !\"air.arg_type_name\", !\"uint\"},");
        const src = try std.fmt.allocPrint(a, "define void @f(i32 %n, ptr addrspace(1) %p) {{\n  ret void\n}}\n!air.kernel = !{{!7}}\n!7 = {s}\n", .{meta2});
        const m = try llvmlean.Module.parse(a, src);
        if (translate.translate(a, &m, "f", "k", &out.writer, &fail)) |_| {
            std.debug.print("expected {s} for {s}\n", .{ @errorName(c.err), meta2 });
            return error.TestExpectedError;
        } else |e| try testing.expectEqual(c.err, e);
    }
    const twice = try llvmlean.Module.parse(a, "define void @f() {\n  ret void\n}\n!air.kernel = !{!7, !7}\n!7 = !{ptr @f, !{}, !{}}\n");
    try testing.expectError(error.Malformed, translate.translate(a, &twice, "f", "k", &out.writer, &fail));

    // The failure names the line and the instruction.
    fail = .{};
    try testing.expectError(error.Unsupported, lean(a, "  %r = fcmp olt float %x, %x"));
    const body = "  %r = fcmp olt float %x, %x";
    const full = try std.mem.concat(a, u8, &.{ PRELUDE, body, POSTLUDE });
    const m2 = try llvmlean.Module.parse(a, full);
    try testing.expectError(error.Unsupported, translate.translate(a, &m2, "k", "k", &out.writer, &fail));
    try testing.expectEqual(@as(u32, 10), fail.line);
    try testing.expectEqualStrings("%r = fcmp olt float %x, %x", fail.text);
    try testing.expectEqualStrings("instruction", fail.reason);
}
