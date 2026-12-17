// SPDX-License-Identifier: Apache-2.0
const std = @import("std");
const llvmlean = @import("root.zig");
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

test "parse module, strict fast-math audit, algebra and expr_tree lowering" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const mod = try llvmlean.Module.parse(a, STRICT_IR);
    try testing.expectEqual(@as(usize, 1), mod.functions.len);

    var diag: llvmlean.Diagnostic = .{};
    try llvmlean.auditModuleFastMath(&mod, null, .precise, &diag);
    try llvmlean.auditModuleFastMath(&mod, "norm_kernel", .precise, &diag);
    try testing.expectError(error.FunctionNotFound, llvmlean.auditModuleFastMath(&mod, "missing", .precise, &diag));

    const func = mod.findFunction("norm_kernel", false).?;
    try testing.expect(mod.findFunction("norm_", true) != null);
    try testing.expectEqualStrings("norm.hpp", func.loc.file);

    const calls = [_]llvmlean.CallRule{
        .{ .callee = "@air.rsqrt.f32", .op = "op.rsqrt", .arity = 1 },
    };
    const alg_cfg: llvmlean.LowerConfig = .{
        .format = .algebra,
        .calls = &calls,
    };

    const inv = try llvmlean.lowerRule(a, func, alg_cfg, .{
        .name = "invTerm",
        .params = &.{ "total", "width", "eps" },
        .select_kind = "call",
        .select_match = "@air.rsqrt.f32(",
    });
    try testing.expectEqualStrings("(op.rsqrt (op.add (op.div total width) eps))", inv.lean_expr);
    try testing.expectEqualStrings("norm.hpp", inv.loc.file);
    try testing.expectEqual(@as(u32, 23), inv.loc.line);
    try testing.expectEqual(@as(u32, 12), inv.loc.column);

    const scale = try llvmlean.lowerRule(a, func, alg_cfg, .{
        .name = "scaleTerm",
        .params = &.{ "w", "x", "inv" },
        .select_kind = "opcode",
        .select_match = "fmul",
        .select_require_operand_op = "fpext",
        .stop_patterns = &.{"@air.rsqrt.f32"},
    });
    try testing.expectEqualStrings("(op.mul w (op.T (op.mul x inv)))", scale.lean_expr);
    try testing.expectEqualStrings("def scaleTerm {α : Type} (op : Arithmetic α) (w x inv : α) := (op.mul w (op.T (op.mul x inv)))\n", scale.lean_def);

    // Without stop_patterns, the full composed expression expands across inv -> (w, x, total, width, eps).
    const fused = try llvmlean.lowerRule(a, func, alg_cfg, .{
        .name = "fusedTerm",
        .params = &.{ "w", "x", "total", "width", "eps" },
        .select_kind = "store",
    });
    try testing.expectEqualStrings("(op.mul w (op.T (op.mul x (op.rsqrt (op.add (op.div total width) eps)))))", fused.lean_expr);

    // Same IR lowered to ExprTree form (preserving explicit bf16ToF32 widening!).
    const et_calls = [_]llvmlean.CallRule{
        .{ .callee = "@air.rsqrt.f32", .op = "ExprTree.preciseRsqrt", .arity = 1 },
    };
    const et_cfg: llvmlean.LowerConfig = .{
        .format = .expr_tree,
        .calls = &et_calls,
    };
    const et_inv = try llvmlean.lowerRule(a, func, et_cfg, .{
        .name = "invTree",
        .params = &.{ "total", "width", "eps" },
        .select_kind = "call",
        .select_match = "@air.rsqrt.f32(",
    });
    try testing.expectEqualStrings("(ExprTree.preciseRsqrt (ExprTree.f32Add (ExprTree.f32Div total width) eps))", et_inv.lean_expr);
    try testing.expectEqualStrings("def invTree (total width eps : ExprTree) := (ExprTree.preciseRsqrt (ExprTree.f32Add (ExprTree.f32Div total width) eps))\n", et_inv.lean_def);

    const et_scale = try llvmlean.lowerRule(a, func, et_cfg, .{
        .name = "scaleTree",
        .params = &.{ "w", "x", "inv" },
        .select_kind = "store",
        .stop_patterns = &.{"@air.rsqrt.f32"},
    });
    try testing.expectEqualStrings("(ExprTree.f32Mul w (ExprTree.bf16ToF32 (ExprTree.f32ToBf16 (ExprTree.f32Mul x inv))))", et_scale.lean_expr);

    // Inventory emission.
    var inv_buf = std.Io.Writer.Allocating.init(a);
    try llvmlean.emitInventory(&inv_buf.writer, "norm.ll", &mod);
    try testing.expect(std.mem.indexOf(u8, inv_buf.written(), "norm.ll\t") != null);
    try testing.expect(std.mem.indexOf(u8, inv_buf.written(), "\tfmul\tfmul\t") != null);
}

test "reject all 8 instruction fast-math flags and all 5 unsafe FP function attributes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const flags = [_][]const u8{ "fast", "contract", "reassoc", "afn", "arcp", "nnan", "ninf", "nsz" };
    for (flags) |fmf| {
        const ir = try std.fmt.allocPrint(a,
            \\define float @bad_fmf(float %a, float %b) {{
            \\  %r = fmul {s} float %a, %b, !dbg !2
            \\  ret float %r
            \\}}
            \\!1 = !DIFile(filename: "k.hpp", directory: "/s")
            \\!3 = distinct !DISubprogram(name: "bad_fmf", file: !1, line: 1)
            \\!2 = !DILocation(line: 9, column: 4, scope: !3)
        , .{fmf});
        const mod = try llvmlean.Module.parse(a, ir);
        var diag: llvmlean.Diagnostic = .{};
        try testing.expectError(error.FastMathFlagForbidden, llvmlean.auditModuleFastMath(&mod, null, .precise, &diag));
        try testing.expectEqualStrings(fmf, diag.flag);
        try testing.expectEqualStrings("bad_fmf", diag.function);
        try testing.expectEqualStrings("k.hpp", diag.loc.file);
        try testing.expectEqual(@as(u32, 9), diag.loc.line);
        // Allowed only in explicit fast mode.
        try llvmlean.auditModuleFastMath(&mod, null, .fast, null);
    }

    // Reject fast-math flags on FP call instructions (e.g. `tail call afn float @air.rsqrt.f32(...)`).
    const call_fmf_ir =
        \\define float @bad_call(float %x) {
        \\  %r = tail call afn float @air.rsqrt.f32(float %x), !dbg !2
        \\  ret float %r
        \\}
        \\!1 = !DIFile(filename: "air.ll", directory: "/s")
        \\!3 = distinct !DISubprogram(name: "bad_call", file: !1, line: 1)
        \\!2 = !DILocation(line: 4, column: 2, scope: !3)
    ;
    const call_mod = try llvmlean.Module.parse(a, call_fmf_ir);
    var cdiag: llvmlean.Diagnostic = .{};
    try testing.expectError(error.FastMathFlagForbidden, llvmlean.auditModuleFastMath(&call_mod, null, .precise, &cdiag));
    try testing.expectEqualStrings("afn", cdiag.flag);
    try testing.expectEqual(@as(u32, 4), cdiag.loc.line);

    // Reject all 5 function-level unsafe/approx FP attributes via `#0` attribute group (like AIR output).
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
        var diag: llvmlean.Diagnostic = .{};
        try testing.expectError(error.UnsafeFpAttrForbidden, llvmlean.auditModuleFastMath(&mod, null, .precise, &diag));
        try testing.expectEqualStrings(attr, diag.flag);
        try testing.expectEqualStrings("air::kernel", diag.function);
    }
}

test "pre-InstCombine -O0 alloca/store/load forwarding preserves exact operand order" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const o0_ir =
        \\define float @scale_o0(float %w, float %x, float %inv) {
        \\entry:
        \\  %w.addr = alloca float, align 4
        \\  %x.addr = alloca float, align 4
        \\  %inv.addr = alloca float, align 4
        \\  %scaled = alloca float, align 4
        \\  store float %w, ptr %w.addr, align 4
        \\  store float %x, ptr %x.addr, align 4
        \\  store float %inv, ptr %inv.addr, align 4
        \\  %0 = load float, ptr %x.addr, align 4
        \\  %1 = load float, ptr %inv.addr, align 4
        \\  %mul = fmul float %0, %1
        \\  %trunc = fptrunc float %mul to bfloat
        \\  %ext = fpext bfloat %trunc to float
        \\  store float %ext, ptr %scaled, align 4
        \\  %2 = load float, ptr %w.addr, align 4
        \\  %3 = load float, ptr %scaled, align 4
        \\  %res = fmul float %2, %3
        \\  ret float %res
        \\}
    ;
    const mod = try llvmlean.Module.parse(a, o0_ir);
    const func = mod.findFunction("scale_o0", false).?;

    // Strict positional order (leaf_first = false): exact source order `w * T(x * inv)`.
    const term = try llvmlean.lowerRule(a, func, .{ .format = .algebra }, .{
        .name = "scaleO0",
        .params = &.{ "w", "x", "inv" },
        .select_kind = "ret",
    });
    try testing.expectEqualStrings("(op.mul w (op.T (op.mul x inv)))", term.lean_expr);

    // Swapping `(w * x) * inv` reassociation produces a DIFFERENT Lean expression.
    const reassoc_ir =
        \\define float @reassoc_o0(float %w, float %x, float %inv) {
        \\entry:
        \\  %m1 = fmul float %w, %x
        \\  %m2 = fmul float %m1, %inv
        \\  ret float %m2
        \\}
    ;
    const rmod = try llvmlean.Module.parse(a, reassoc_ir);
    const rterm = try llvmlean.lowerRule(a, rmod.findFunction("reassoc_o0", false).?, .{}, .{
        .name = "reassoc",
        .params = &.{ "w", "x", "inv" },
        .select_kind = "ret",
    });
    try testing.expectEqualStrings("(op.mul (op.mul w x) inv)", rterm.lean_expr);
}

test "InstCombine leaf_first, 1.0/sqrt, fneg, fsub, 3-arg fma, opaque calls, and error paths" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // -O1 IR where InstCombine placed complex subexpression before simple leaf `w`,
    // plus `1.0 / sqrt(...)`, `fsub`, `fneg`, 3-arg `@llvm.fma.f32`, and opaque load helper.
    const ir =
        \\define float @combo(float %a, float %b, float %c, ptr addrspace(1) %p) {
        \\  %ld = call float @load_elem(ptr addrspace(1) %p)
        \\  %s = call float @llvm.sqrt.f32(float %a)
        \\  %rs = fdiv float 1.000000e+00, %s
        \\  %neg = fneg float %b
        \\  %diff = fsub float %neg, %c
        \\  %fma = musttail call float @llvm.fma.f32(float %ld, float %rs, float %diff)
        \\  %mul1 = fmul float %ld, %rs
        \\  %rd = fptrunc float %mul1 to bfloat
        \\  %ex = fpext bfloat %rd to float
        \\  %instcomb = fmul float %ex, %a
        \\  %badcall = notail call float @unknown_intrinsic(float %a)
        \\  ret float %fma
        \\}
    ;
    const mod = try llvmlean.Module.parse(a, ir);
    const func = mod.findFunction("combo", false).?;

    const calls = [_]llvmlean.CallRule{
        .{ .callee = "@llvm.fma.f32", .op = "ExprTree.f32Fma", .arity = 3 },
    };
    const opaque_calls = [_][]const u8{"@load_elem"};
    const custom_casts = [_]llvmlean.CastRule{
        .{ .from_ty = "float", .to_ty = "bfloat", .op = "op.T", .transparent = false },
        .{ .from_ty = "bfloat", .to_ty = "float", .op = "", .transparent = true },
    };

    // Test 1.0/sqrt + fneg + fsub + 3-arg fma + opaque leaf call in expr_tree mode.
    const et = try llvmlean.lowerRule(a, func, .{
        .format = .expr_tree,
        .calls = &calls,
        .opaque_leaf_calls = &opaque_calls,
        .div_one_sqrt_op = "ExprTree.preciseRsqrt",
    }, .{
        .name = "comboFma",
        .params = &.{ "ld", "a", "b", "c" },
        .select_kind = "ret",
    });
    try testing.expectEqualStrings(
        "(ExprTree.f32Fma ld (ExprTree.preciseRsqrt a) (ExprTree.f32Sub (ExprTree.f32Neg b) c))",
        et.lean_expr,
    );

    // Test explicit `leaf_first: true` for InstCombine `complex * leaf` -> `leaf * complex` without reassociation.
    const ic = try llvmlean.lowerRule(a, func, .{
        .format = .algebra,
        .casts = &custom_casts,
        .opaque_leaf_calls = &opaque_calls,
        .div_one_sqrt_op = "op.rsqrt",
    }, .{
        .name = "instCombScale",
        .params = &.{ "a", "ld" },
        .select_kind = "ssa",
        .select_match = "%instcomb",
        .leaf_first = true,
    });
    try testing.expectEqualStrings("(op.mul a (op.T (op.mul ld (op.rsqrt a))))", ic.lean_expr);

    // Test strict_calls rejects unmapped intrinsic.
    try testing.expectError(error.UnsupportedCall, llvmlean.lowerRule(a, func, .{ .strict_calls = true }, .{
        .name = "bad",
        .params = &.{"a"},
        .select_kind = "ssa",
        .select_match = "%badcall",
    }));

    // Test strict_calls = false treats unmapped call as leaf.
    const loose = try llvmlean.lowerRule(a, func, .{ .strict_calls = false }, .{
        .name = "loose",
        .params = &.{"u"},
        .select_kind = "ssa",
        .select_match = "%badcall",
    });
    try testing.expectEqualStrings("u", loose.lean_expr);

    // Test LeafCountMismatch, TermNotFound, EmptyIr, occurrence selection, and max_depth truncation.
    try testing.expectError(error.LeafCountMismatch, llvmlean.lowerRule(a, func, .{
        .opaque_leaf_calls = &opaque_calls,
        .div_one_sqrt_op = "op.rsqrt",
    }, .{
        .name = "wrongCount",
        .params = &.{"only_one"},
        .select_kind = "opcode",
        .select_match = "fmul",
        .select_occurrence = 0,
    }));
    try testing.expectError(error.TermNotFound, llvmlean.lowerRule(a, func, .{}, .{
        .name = "missing",
        .params = &.{"x"},
        .select_kind = "ssa",
        .select_match = "%nope",
    }));
    try testing.expectError(error.EmptyIr, llvmlean.Module.parse(a, "  \n\t "));

    const shallow = try llvmlean.lowerRule(a, func, .{}, .{
        .name = "shallow",
        .params = &.{"x"},
        .select_kind = "ssa",
        .select_match = "%neg",
        .max_depth = 0,
    });
    try testing.expectEqualStrings("x", shallow.lean_expr);
}

test "loop reduction step (mem2reg phi and -O0), reject linear cross-block forwarding" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // 1. mem2reg SSA reduction loop: loop-header phi is a loop-carried parameter, never collapsed to 0.0.
    const phi_loop_ir =
        \\define float @sum_sq_ssa(ptr addrspace(1) %x, i32 %n) {
        \\entry:
        \\  br label %for.cond
        \\for.cond:                                         ; preds = %for.body, %entry
        \\  %acc = phi float [ 0.000000e+00, %entry ], [ %acc.next, %for.body ]
        \\  %i = phi i32 [ 0, %entry ], [ %i.next, %for.body ]
        \\  %cmp = icmp slt i32 %i, %n
        \\  br i1 %cmp, label %for.body, label %for.end
        \\for.body:                                         ; preds = %for.cond
        \\  %ptr = getelementptr float, ptr addrspace(1) %x, i32 %i
        \\  %v = load float, ptr addrspace(1) %ptr
        \\  %sq = fmul float %v, %v
        \\  %acc.next = fadd float %acc, %sq
        \\  %i.next = add i32 %i, 1
        \\  br label %for.cond
        \\for.end:                                          ; preds = %for.cond
        \\  ret float %acc
        \\}
    ;
    const phi_mod = try llvmlean.Module.parse(a, phi_loop_ir);
    const phi_fn = phi_mod.findFunction("sum_sq_ssa", false).?;

    const step = try llvmlean.lowerRule(a, phi_fn, .{ .format = .algebra }, .{
        .name = "sumSqStep",
        .params = &.{ "acc", "v" },
        .select_kind = "opcode",
        .select_match = "fadd",
    });
    try testing.expectEqualStrings("(op.add acc (op.mul v v))", step.lean_expr);

    // Directly lowering the phi itself (or post-loop return of phi) must be refused, never collapsed to 0.0.
    try testing.expectError(error.UnresolvedPhiMerge, llvmlean.lowerRule(a, phi_fn, .{}, .{
        .name = "badPhiRet",
        .params = &.{"acc"},
        .select_kind = "ret",
    }));

    // 2. -O0 reduction loop: pre-loop `store 0.0, %acc` MUST NOT forward into %header or %exit.
    const o0_loop_ir =
        \\define float @sum_sq_o0(ptr addrspace(1) %x, i32 %n) {
        \\entry:
        \\  %acc = alloca float, align 4
        \\  %v.slot = alloca float, align 4
        \\  store float 0.000000e+00, ptr %acc, align 4
        \\  br label %header
        \\header:                                           ; preds = %body, %entry
        \\  %a = load float, ptr %acc, align 4
        \\  %cmp = icmp slt i32 0, %n
        \\  br i1 %cmp, label %body, label %exit
        \\body:                                             ; preds = %header
        \\  %ld = load float, ptr addrspace(1) %x, align 4
        \\  store float %ld, ptr %v.slot, align 4
        \\  %v1 = load float, ptr %v.slot, align 4
        \\  %v2 = load float, ptr %v.slot, align 4
        \\  %sq = fmul float %v1, %v2
        \\  %a2 = fadd float %a, %sq
        \\  store float %a2, ptr %acc, align 4
        \\  br label %header
        \\exit:                                             ; preds = %header
        \\  %out = load float, ptr %acc, align 4
        \\  ret float %out
        \\}
    ;
    const o0_mod = try llvmlean.Module.parse(a, o0_loop_ir);
    const o0_fn = o0_mod.findFunction("sum_sq_o0", false).?;

    // Negative test: old linear forwarding would have aliased %a and %out to `0.000000e+00`!
    // Both must be rejected with CrossBlockSlotLoad.
    try testing.expectError(error.CrossBlockSlotLoad, llvmlean.lowerRule(a, o0_fn, .{}, .{
        .name = "headerLoad",
        .params = &.{},
        .select_kind = "ssa",
        .select_match = "%a",
    }));
    try testing.expectError(error.CrossBlockSlotLoad, llvmlean.lowerRule(a, o0_fn, .{}, .{
        .name = "exitLoad",
        .params = &.{},
        .select_kind = "ret",
    }));

    // Loop body step extracts `acc + (v * v)` (with %a as loop-carried `acc`, NEVER `0.0`).
    const o0_step = try llvmlean.lowerRule(a, o0_fn, .{ .format = .algebra }, .{
        .name = "o0Step",
        .params = &.{ "acc", "v" },
        .select_kind = "opcode",
        .select_match = "fadd",
    });
    try testing.expectEqualStrings("(op.add acc (op.mul v v))", o0_step.lean_expr);
}

test "two-arm branch slot/phi merge rejected, select extracted, intra-block call/write invalidates forward" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    // 1. -O0 two-arm branch writing a slot -> merge load must be refused (CrossBlockSlotLoad).
    const branch_slot_ir =
        \\define float @branch_slot(i1 %c, float %x, float %y) {
        \\entry:
        \\  %res = alloca float, align 4
        \\  br i1 %c, label %then, label %else
        \\then:
        \\  %t = fmul float %x, %x
        \\  store float %t, ptr %res, align 4
        \\  br label %merge
        \\else:
        \\  %e = fadd float %x, %y
        \\  store float %e, ptr %res, align 4
        \\  br label %merge
        \\merge:
        \\  %v = load float, ptr %res, align 4
        \\  ret float %v
        \\}
    ;
    const bs_mod = try llvmlean.Module.parse(a, branch_slot_ir);
    const bs_fn = bs_mod.findFunction("branch_slot", false).?;
    try testing.expectError(error.CrossBlockSlotLoad, llvmlean.lowerRule(a, bs_fn, .{}, .{
        .name = "badBranch",
        .params = &.{"x"},
        .select_kind = "ret",
    }));

    // 2. mem2reg diamond phi merge -> must be refused (UnresolvedPhiMerge), never collapsed to one arm.
    const branch_phi_ir =
        \\define float @branch_phi(i1 %c, float %x, float %y) {
        \\entry:
        \\  br i1 %c, label %then, label %else
        \\then:
        \\  %t = fmul float %x, %x
        \\  br label %merge
        \\else:
        \\  %e = fadd float %x, %y
        \\  br label %merge
        \\merge:
        \\  %m = phi float [ %t, %then ], [ %e, %else ]
        \\  ret float %m
        \\}
    ;
    const bp_mod = try llvmlean.Module.parse(a, branch_phi_ir);
    const bp_fn = bp_mod.findFunction("branch_phi", false).?;
    try testing.expectError(error.UnresolvedPhiMerge, llvmlean.lowerRule(a, bp_fn, .{}, .{
        .name = "badPhi",
        .params = &.{ "x", "y" },
        .select_kind = "ret",
    }));

    // 3. Branchless select extracts explicitly as op.select / ExprTree.select.
    const select_ir =
        \\define float @branch_select(i1 %c, float %x, float %y) {
        \\entry:
        \\  %t = fmul float %x, %y
        \\  %e = fadd float %x, %y
        \\  %r = select i1 %c, float %t, float %e
        \\  ret float %r
        \\}
    ;
    const sel_mod = try llvmlean.Module.parse(a, select_ir);
    const sel_fn = sel_mod.findFunction("branch_select", false).?;
    const sel_alg = try llvmlean.lowerRule(a, sel_fn, .{ .format = .algebra }, .{
        .name = "selAlg",
        .params = &.{ "c", "x", "y" },
        .select_kind = "ret",
    });
    try testing.expectEqualStrings("(op.select c (op.mul x y) (op.add x y))", sel_alg.lean_expr);
    const sel_et = try llvmlean.lowerRule(a, sel_fn, .{ .format = .expr_tree }, .{
        .name = "selTree",
        .params = &.{ "c", "x", "y" },
        .select_kind = "ret",
    });
    try testing.expectEqualStrings("(ExprTree.select c (ExprTree.f32Mul x y) (ExprTree.f32Add x y))", sel_et.lean_expr);

    // 4. Intra-block call, unknown store, and escaped alloca MUST NOT forward earlier stores.
    const barrier_ir =
        \\define float @barriers(float %x, float %y, ptr %ext) {
        \\entry:
        \\  %s1 = alloca float, align 4
        \\  %s2 = alloca float, align 4
        \\  %s3 = alloca float, align 4
        \\  %m = fmul float %x, %y
        \\  store float %m, ptr %s1, align 4
        \\  call void @opaque_effect(ptr %s3)
        \\  %after_call = load float, ptr %s1, align 4
        \\  store float %m, ptr %s2, align 4
        \\  store float %x, ptr %ext, align 4
        \\  %after_unk = load float, ptr %s2, align 4
        \\  store float %m, ptr %s3, align 4
        \\  %after_esc = load float, ptr %s3, align 4
        \\  %sum = fadd float %after_call, %after_unk
        \\  %fin = fadd float %sum, %after_esc
        \\  ret float %fin
        \\}
    ;
    const bar_mod = try llvmlean.Module.parse(a, barrier_ir);
    const bar_fn = bar_mod.findFunction("barriers", false).?;
    // None of %after_call, %after_unk, %after_esc were forwarded to `%m = fmul %x, %y`,
    // so they remain 3 distinct opaque leaves (never expanded into `op.mul`).
    const bar_term = try llvmlean.lowerRule(a, bar_fn, .{}, .{
        .name = "barTerm",
        .params = &.{ "a", "b", "c" },
        .select_kind = "ret",
    });
    try testing.expectEqualStrings("(op.add (op.add a b) c)", bar_term.lean_expr);
}
