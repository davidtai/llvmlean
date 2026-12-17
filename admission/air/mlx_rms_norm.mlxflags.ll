; ModuleID = 'mlx/backend/metal/kernels/rms_norm.metal'
source_filename = "mlx/backend/metal/kernels/rms_norm.metal"
target datalayout = "e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32"
target triple = "air64_v29-apple-macosx27.2.0"

@_ZL5has_w = internal unnamed_addr addrspace(2) global i8 undef, align 1
@_Z5has_w.MTL_FC_INIT_20_b = linkonce_odr hidden local_unnamed_addr addrspace(2) externally_initialized constant i8 undef, section "air.fc_initializer", align 1
@_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2 = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2 = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2 = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2 = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2 = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2 = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@llvm.global_ctors = appending global [1 x { i32, void ()*, i8* }] [{ i32, void ()*, i8* } { i32 65535, void ()* @_GLOBAL__sub_I_rms_norm.metal, i8* null }]

; Function Attrs: convergent mustprogress nounwind
define void @rmsfloat32(float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, float addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %2, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %3, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %4, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9) local_unnamed_addr #0 {
  %11 = alloca [4 x float], align 4
  %12 = bitcast [4 x float]* %11 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %12) #7
  %13 = zext i32 %6 to i64
  %14 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !88, !noalias !91
  %15 = zext i32 %14 to i64
  %16 = mul nuw i64 %15, %13
  %17 = shl i32 %7, 2
  %18 = zext i32 %17 to i64
  %19 = add nuw i64 %16, %18
  %20 = getelementptr inbounds float, float addrspace(1)* %0, i64 %19
  %21 = load i32, i32 addrspace(2)* %5, align 4, !tbaa !84, !alias.scope !97, !noalias !98
  %22 = shl i32 %7, 2
  %23 = mul i32 %22, %21
  %24 = zext i32 %23 to i64
  %25 = getelementptr inbounds float, float addrspace(1)* %1, i64 %24
  %26 = add i32 %17, 4
  %27 = icmp ugt i32 %26, %14
  br i1 %27, label %38, label %28

28:                                               ; preds = %10, %28
  %29 = phi i32 [ %36, %28 ], [ 0, %10 ]
  %30 = phi float [ %35, %28 ], [ 0.000000e+00, %10 ]
  %31 = zext i32 %29 to i64
  %32 = getelementptr inbounds float, float addrspace(1)* %20, i64 %31
  %33 = load float, float addrspace(1)* %32, align 4, !tbaa !99, !alias.scope !101, !noalias !102
  %34 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %31
  store float %33, float* %34, align 4, !tbaa !99
  %35 = tail call float @llvm.fmuladd.f32(float %33, float %33, float %30)
  %36 = add nuw nsw i32 %29, 1
  %37 = icmp eq i32 %36, 4
  br i1 %37, label %53, label %28, !llvm.loop !103

38:                                               ; preds = %10, %47
  %39 = phi i32 [ %51, %47 ], [ 0, %10 ]
  %40 = phi float [ %50, %47 ], [ 0.000000e+00, %10 ]
  %41 = add nuw nsw i32 %39, %17
  %42 = icmp ult i32 %41, %14
  %43 = zext i32 %39 to i64
  br i1 %42, label %44, label %47

44:                                               ; preds = %38
  %45 = getelementptr inbounds float, float addrspace(1)* %20, i64 %43
  %46 = load float, float addrspace(1)* %45, align 4, !tbaa !99, !alias.scope !101, !noalias !102
  br label %47

47:                                               ; preds = %38, %44
  %48 = phi float [ %46, %44 ], [ 0.000000e+00, %38 ]
  %49 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %43
  store float %48, float* %49, align 4, !tbaa !99
  %50 = tail call float @llvm.fmuladd.f32(float %48, float %48, float %40)
  %51 = add nuw nsw i32 %39, 1
  %52 = icmp eq i32 %51, 4
  br i1 %52, label %53, label %38, !llvm.loop !105

53:                                               ; preds = %28, %47
  %54 = phi float [ %50, %47 ], [ %35, %28 ]
  %55 = tail call float @air.simd_sum.f32(float %54) #8
  %56 = icmp eq i32 %9, 0
  br i1 %56, label %57, label %60

57:                                               ; preds = %53
  %58 = zext i32 %8 to i64
  %59 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %58
  store float 0.000000e+00, float addrspace(3)* %59, align 4, !tbaa !99
  br label %60

60:                                               ; preds = %57, %53
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %61 = icmp eq i32 %8, 0
  br i1 %61, label %62, label %65

62:                                               ; preds = %60
  %63 = zext i32 %9 to i64
  %64 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %63
  store float %55, float addrspace(3)* %64, align 4, !tbaa !99
  br label %65

65:                                               ; preds = %62, %60
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %56, label %66, label %78

66:                                               ; preds = %65
  %67 = zext i32 %8 to i64
  %68 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %67
  %69 = load float, float addrspace(3)* %68, align 4, !tbaa !99
  %70 = tail call float @air.simd_sum.f32(float %69) #8
  br i1 %61, label %71, label %78

71:                                               ; preds = %66
  %72 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !88, !noalias !91
  %73 = tail call float @air.convert.f.f32.u.i32(i32 %72) #9
  %74 = fdiv float %70, %73
  %75 = load float, float addrspace(2)* %3, align 4, !tbaa !99, !alias.scope !106, !noalias !107
  %76 = fadd float %74, %75
  %77 = tail call float @air.rsqrt.f32(float %76) #9
  store float %77, float addrspace(3)* @_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0, align 4, !tbaa !99
  br label %78

78:                                               ; preds = %66, %71, %65
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %79 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !88, !noalias !91
  %80 = zext i32 %79 to i64
  %81 = mul nuw i64 %80, %13
  %82 = add i64 %81, %18
  %83 = getelementptr inbounds float, float addrspace(1)* %2, i64 %82
  %84 = icmp ugt i32 %26, %79
  %85 = load i32, i32 addrspace(2)* %5, align 4
  %86 = load float, float addrspace(3)* @_ZZ14rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0, align 4
  br i1 %84, label %101, label %87

87:                                               ; preds = %78, %87
  %88 = phi i32 [ %99, %87 ], [ 0, %78 ]
  %89 = mul i32 %88, %85
  %90 = zext i32 %89 to i64
  %91 = getelementptr inbounds float, float addrspace(1)* %25, i64 %90
  %92 = load float, float addrspace(1)* %91, align 4, !tbaa !99, !alias.scope !108, !noalias !109
  %93 = zext i32 %88 to i64
  %94 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %93
  %95 = load float, float* %94, align 4, !tbaa !99
  %96 = fmul float %86, %95
  %97 = fmul float %92, %96
  %98 = getelementptr inbounds float, float addrspace(1)* %83, i64 %93
  store float %97, float addrspace(1)* %98, align 4, !tbaa !99, !alias.scope !110, !noalias !111
  %99 = add nuw nsw i32 %88, 1
  %100 = icmp eq i32 %99, 4
  br i1 %100, label %119, label %87, !llvm.loop !112

101:                                              ; preds = %78, %116
  %102 = phi i32 [ %117, %116 ], [ 0, %78 ]
  %103 = add nuw nsw i32 %102, %17
  %104 = icmp ult i32 %103, %79
  br i1 %104, label %105, label %116

105:                                              ; preds = %101
  %106 = mul i32 %102, %85
  %107 = zext i32 %106 to i64
  %108 = getelementptr inbounds float, float addrspace(1)* %25, i64 %107
  %109 = load float, float addrspace(1)* %108, align 4, !tbaa !99, !alias.scope !108, !noalias !109
  %110 = zext i32 %102 to i64
  %111 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %110
  %112 = load float, float* %111, align 4, !tbaa !99
  %113 = fmul float %86, %112
  %114 = fmul float %109, %113
  %115 = getelementptr inbounds float, float addrspace(1)* %83, i64 %110
  store float %114, float addrspace(1)* %115, align 4, !tbaa !99, !alias.scope !110, !noalias !111
  br label %116

116:                                              ; preds = %101, %105
  %117 = add nuw nsw i32 %102, 1
  %118 = icmp eq i32 %117, 4
  br i1 %118, label %119, label %101, !llvm.loop !113

119:                                              ; preds = %87, %116
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %12) #7
  ret void
}

; Function Attrs: argmemonly mustprogress nocallback nofree nosync nounwind willreturn
declare void @llvm.lifetime.start.p0i8(i64 immarg, i8* nocapture) #1

; Function Attrs: mustprogress nocallback nofree nosync nounwind readnone speculatable willreturn
declare float @llvm.fmuladd.f32(float, float, float) #2

; Function Attrs: argmemonly mustprogress nocallback nofree nosync nounwind willreturn
declare void @llvm.lifetime.end.p0i8(i64 immarg, i8* nocapture) #1

; Function Attrs: mustprogress nofree nosync nounwind readnone willreturn
declare float @air.convert.f.f32.u.i32(i32) local_unnamed_addr #3

; Function Attrs: convergent mustprogress nounwind
define void @vjp_rmsfloat32(float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %2, float addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %3, float addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %4, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %6, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %7, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %8, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %9, i32 noundef %10, i32 noundef %11, i32 noundef %12, i32 noundef %13) local_unnamed_addr #0 {
  %15 = alloca [4 x float], align 4
  %16 = alloca [4 x float], align 4
  %17 = alloca [4 x float], align 4
  %18 = alloca [4 x float], align 4
  %19 = load i32, i32 addrspace(2)* %7, align 4, !tbaa !84, !alias.scope !114, !noalias !117
  %20 = shl i32 %11, 2
  %21 = mul i32 %20, %19
  %22 = zext i32 %21 to i64
  %23 = getelementptr inbounds float, float addrspace(1)* %1, i64 %22
  %24 = bitcast [4 x float]* %15 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %24) #7
  %25 = shl i32 %11, 2
  %26 = add i32 %25, 4
  %27 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !127, !noalias !128
  %28 = icmp ugt i32 %26, %27
  br i1 %28, label %39, label %29

29:                                               ; preds = %14, %29
  %30 = phi i32 [ %37, %29 ], [ 0, %14 ]
  %31 = mul i32 %30, %19
  %32 = zext i32 %31 to i64
  %33 = getelementptr inbounds float, float addrspace(1)* %23, i64 %32
  %34 = load float, float addrspace(1)* %33, align 4, !tbaa !99, !alias.scope !129, !noalias !130
  %35 = zext i32 %30 to i64
  %36 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %35
  store float %34, float* %36, align 4, !tbaa !99
  %37 = add nuw nsw i32 %30, 1
  %38 = icmp eq i32 %37, 4
  br i1 %38, label %54, label %29, !llvm.loop !131

39:                                               ; preds = %14, %48
  %40 = phi i32 [ %52, %48 ], [ 0, %14 ]
  %41 = add nuw nsw i32 %40, %25
  %42 = icmp ult i32 %41, %27
  br i1 %42, label %43, label %48

43:                                               ; preds = %39
  %44 = mul i32 %40, %19
  %45 = zext i32 %44 to i64
  %46 = getelementptr inbounds float, float addrspace(1)* %23, i64 %45
  %47 = load float, float addrspace(1)* %46, align 4, !tbaa !99, !alias.scope !129, !noalias !130
  br label %48

48:                                               ; preds = %39, %43
  %49 = phi float [ %47, %43 ], [ 0.000000e+00, %39 ]
  %50 = zext i32 %40 to i64
  %51 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %50
  store float %49, float* %51, align 4, !tbaa !99
  %52 = add nuw nsw i32 %40, 1
  %53 = icmp eq i32 %52, 4
  br i1 %53, label %54, label %39, !llvm.loop !132

54:                                               ; preds = %29, %48
  %55 = bitcast [4 x float]* %16 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %55) #7
  %56 = bitcast [4 x float]* %17 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %56) #7
  %57 = bitcast [4 x float]* %18 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %57) #7
  br label %80

58:                                               ; preds = %80
  %59 = load i32, i32 addrspace(2)* %9, align 4, !tbaa !84, !alias.scope !133, !noalias !134
  %60 = mul i32 %59, %10
  %61 = add i32 %60, %59
  %62 = load i32, i32 addrspace(2)* %8, align 4, !tbaa !84, !alias.scope !135, !noalias !136
  %63 = tail call i32 @llvm.umin.i32(i32 %61, i32 %62)
  %64 = icmp ult i32 %60, %63
  br i1 %64, label %67, label %65

65:                                               ; preds = %58
  %66 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1, !tbaa !137, !range !139
  br label %86

67:                                               ; preds = %58
  %68 = zext i32 %25 to i64
  %69 = icmp eq i32 %13, 0
  %70 = zext i32 %12 to i64
  %71 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx, i64 0, i64 %70
  %72 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2, i64 0, i64 %70
  %73 = icmp eq i32 %12, 0
  %74 = zext i32 %13 to i64
  %75 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx, i64 0, i64 %74
  %76 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2, i64 0, i64 %74
  %77 = getelementptr inbounds float, float addrspace(1)* %0, i64 %68
  %78 = getelementptr inbounds float, float addrspace(1)* %2, i64 %68
  %79 = getelementptr inbounds float, float addrspace(1)* %3, i64 %68
  br label %90

80:                                               ; preds = %54, %80
  %81 = phi i32 [ 0, %54 ], [ %84, %80 ]
  %82 = zext i32 %81 to i64
  %83 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %82
  store float 0.000000e+00, float* %83, align 4, !tbaa !99
  %84 = add nuw nsw i32 %81, 1
  %85 = icmp eq i32 %84, 4
  br i1 %85, label %58, label %80, !llvm.loop !140

86:                                               ; preds = %224, %65
  %87 = phi i32 [ %27, %65 ], [ %168, %224 ]
  %88 = phi i8 [ %66, %65 ], [ %173, %224 ]
  %89 = icmp eq i8 %88, 0
  br i1 %89, label %255, label %227

90:                                               ; preds = %67, %224
  %91 = phi i32 [ %27, %67 ], [ %168, %224 ]
  %92 = phi i32 [ %60, %67 ], [ %225, %224 ]
  %93 = zext i32 %92 to i64
  %94 = zext i32 %91 to i64
  %95 = mul nuw i64 %94, %93
  %96 = getelementptr inbounds float, float addrspace(1)* %77, i64 %95
  %97 = getelementptr inbounds float, float addrspace(1)* %78, i64 %95
  %98 = icmp ugt i32 %26, %91
  br i1 %98, label %117, label %99

99:                                               ; preds = %90, %99
  %100 = phi i32 [ %115, %99 ], [ 0, %90 ]
  %101 = phi float [ %114, %99 ], [ 0.000000e+00, %90 ]
  %102 = phi float [ %110, %99 ], [ 0.000000e+00, %90 ]
  %103 = zext i32 %100 to i64
  %104 = getelementptr inbounds float, float addrspace(1)* %96, i64 %103
  %105 = load float, float addrspace(1)* %104, align 4, !tbaa !99, !alias.scope !141, !noalias !142
  %106 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %103
  store float %105, float* %106, align 4, !tbaa !99
  %107 = getelementptr inbounds float, float addrspace(1)* %97, i64 %103
  %108 = load float, float addrspace(1)* %107, align 4, !tbaa !99, !alias.scope !143, !noalias !144
  %109 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %103
  store float %108, float* %109, align 4, !tbaa !99
  %110 = tail call float @llvm.fmuladd.f32(float %105, float %105, float %102)
  %111 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %103
  %112 = load float, float* %111, align 4, !tbaa !99
  %113 = fmul float %105, %112
  %114 = tail call float @llvm.fmuladd.f32(float %113, float %108, float %101)
  %115 = add nuw nsw i32 %100, 1
  %116 = icmp eq i32 %115, 4
  br i1 %116, label %141, label %99, !llvm.loop !145

117:                                              ; preds = %90, %136
  %118 = phi i32 [ %139, %136 ], [ 0, %90 ]
  %119 = phi float [ %138, %136 ], [ 0.000000e+00, %90 ]
  %120 = phi float [ %137, %136 ], [ 0.000000e+00, %90 ]
  %121 = add nuw nsw i32 %118, %25
  %122 = icmp ult i32 %121, %91
  br i1 %122, label %123, label %136

123:                                              ; preds = %117
  %124 = zext i32 %118 to i64
  %125 = getelementptr inbounds float, float addrspace(1)* %96, i64 %124
  %126 = load float, float addrspace(1)* %125, align 4, !tbaa !99, !alias.scope !141, !noalias !142
  %127 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %124
  store float %126, float* %127, align 4, !tbaa !99
  %128 = getelementptr inbounds float, float addrspace(1)* %97, i64 %124
  %129 = load float, float addrspace(1)* %128, align 4, !tbaa !99, !alias.scope !143, !noalias !144
  %130 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %124
  store float %129, float* %130, align 4, !tbaa !99
  %131 = tail call float @llvm.fmuladd.f32(float %126, float %126, float %120)
  %132 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %124
  %133 = load float, float* %132, align 4, !tbaa !99
  %134 = fmul float %126, %133
  %135 = tail call float @llvm.fmuladd.f32(float %134, float %129, float %119)
  br label %136

136:                                              ; preds = %117, %123
  %137 = phi float [ %131, %123 ], [ %120, %117 ]
  %138 = phi float [ %135, %123 ], [ %119, %117 ]
  %139 = add nuw nsw i32 %118, 1
  %140 = icmp eq i32 %139, 4
  br i1 %140, label %141, label %117, !llvm.loop !146

141:                                              ; preds = %99, %136
  %142 = phi float [ %137, %136 ], [ %110, %99 ]
  %143 = phi float [ %138, %136 ], [ %114, %99 ]
  %144 = tail call float @air.simd_sum.f32(float %142) #8
  %145 = tail call float @air.simd_sum.f32(float %143) #8
  br i1 %69, label %146, label %147

146:                                              ; preds = %141
  store float 0.000000e+00, float addrspace(3)* %72, align 4, !tbaa !99
  store float 0.000000e+00, float addrspace(3)* %71, align 4, !tbaa !99
  br label %147

147:                                              ; preds = %146, %141
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %73, label %148, label %149

148:                                              ; preds = %147
  store float %144, float addrspace(3)* %76, align 4, !tbaa !99
  store float %145, float addrspace(3)* %75, align 4, !tbaa !99
  br label %149

149:                                              ; preds = %148, %147
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %69, label %150, label %163

150:                                              ; preds = %149
  %151 = load float, float addrspace(3)* %72, align 4, !tbaa !99
  %152 = tail call float @air.simd_sum.f32(float %151) #8
  %153 = load float, float addrspace(3)* %71, align 4, !tbaa !99
  %154 = tail call float @air.simd_sum.f32(float %153) #8
  br i1 %73, label %155, label %163

155:                                              ; preds = %150
  %156 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !127, !noalias !128
  %157 = tail call float @air.convert.f.f32.u.i32(i32 %156) #9
  %158 = fdiv float %154, %157
  store float %158, float addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0, align 4, !tbaa !99
  %159 = fdiv float %152, %157
  %160 = load float, float addrspace(2)* %5, align 4, !tbaa !99, !alias.scope !147, !noalias !148
  %161 = fadd float %159, %160
  %162 = tail call float @air.rsqrt.f32(float %161) #9
  store float %162, float addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0, align 4, !tbaa !99
  br label %163

163:                                              ; preds = %150, %155, %149
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %164 = load float, float addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0, align 4, !tbaa !99
  %165 = load float, float addrspace(3)* @_ZZ18vjp_rms_single_rowIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0, align 4, !tbaa !99
  %166 = fmul float %165, %165
  %167 = fmul float %165, %166
  %168 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !127, !noalias !128
  %169 = zext i32 %168 to i64
  %170 = mul nuw i64 %169, %93
  %171 = getelementptr inbounds float, float addrspace(1)* %79, i64 %170
  %172 = icmp ugt i32 %26, %168
  %173 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1
  %174 = icmp eq i8 %173, 0
  br i1 %172, label %198, label %175

175:                                              ; preds = %163, %195
  %176 = phi i32 [ %196, %195 ], [ 0, %163 ]
  %177 = zext i32 %176 to i64
  %178 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %177
  %179 = load float, float* %178, align 4, !tbaa !99
  %180 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %177
  %181 = load float, float* %180, align 4, !tbaa !99
  %182 = fmul float %179, %181
  %183 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %177
  %184 = load float, float* %183, align 4, !tbaa !99
  %185 = fneg float %184
  %186 = fmul float %164, %185
  %187 = fmul float %167, %186
  %188 = tail call float @llvm.fmuladd.f32(float %182, float %165, float %187)
  %189 = getelementptr inbounds float, float addrspace(1)* %171, i64 %177
  store float %188, float addrspace(1)* %189, align 4, !tbaa !99, !alias.scope !149, !noalias !150
  br i1 %174, label %195, label %190

190:                                              ; preds = %175
  %191 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %177
  %192 = fmul float %179, %184
  %193 = load float, float* %191, align 4, !tbaa !99
  %194 = tail call float @llvm.fmuladd.f32(float %192, float %165, float %193)
  store float %194, float* %191, align 4, !tbaa !99
  br label %195

195:                                              ; preds = %175, %190
  %196 = add nuw nsw i32 %176, 1
  %197 = icmp eq i32 %196, 4
  br i1 %197, label %224, label %175, !llvm.loop !151

198:                                              ; preds = %163, %221
  %199 = phi i32 [ %222, %221 ], [ 0, %163 ]
  %200 = add nuw nsw i32 %199, %25
  %201 = icmp ult i32 %200, %168
  br i1 %201, label %202, label %221

202:                                              ; preds = %198
  %203 = zext i32 %199 to i64
  %204 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %203
  %205 = load float, float* %204, align 4, !tbaa !99
  %206 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %203
  %207 = load float, float* %206, align 4, !tbaa !99
  %208 = fmul float %205, %207
  %209 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %203
  %210 = load float, float* %209, align 4, !tbaa !99
  %211 = fneg float %210
  %212 = fmul float %164, %211
  %213 = fmul float %167, %212
  %214 = tail call float @llvm.fmuladd.f32(float %208, float %165, float %213)
  %215 = getelementptr inbounds float, float addrspace(1)* %171, i64 %203
  store float %214, float addrspace(1)* %215, align 4, !tbaa !99, !alias.scope !149, !noalias !150
  br i1 %174, label %221, label %216

216:                                              ; preds = %202
  %217 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %203
  %218 = fmul float %205, %210
  %219 = load float, float* %217, align 4, !tbaa !99
  %220 = tail call float @llvm.fmuladd.f32(float %218, float %165, float %219)
  store float %220, float* %217, align 4, !tbaa !99
  br label %221

221:                                              ; preds = %198, %216, %202
  %222 = add nuw nsw i32 %199, 1
  %223 = icmp eq i32 %222, 4
  br i1 %223, label %224, label %198, !llvm.loop !152

224:                                              ; preds = %195, %221
  %225 = add nuw i32 %92, 1
  %226 = icmp eq i32 %225, %63
  br i1 %226, label %86, label %90, !llvm.loop !153

227:                                              ; preds = %86
  %228 = zext i32 %10 to i64
  %229 = zext i32 %87 to i64
  %230 = mul nuw i64 %229, %228
  %231 = zext i32 %25 to i64
  %232 = add nuw i64 %230, %231
  %233 = getelementptr inbounds float, float addrspace(1)* %4, i64 %232
  %234 = icmp ugt i32 %26, %87
  br i1 %234, label %243, label %235

235:                                              ; preds = %227, %235
  %236 = phi i32 [ %241, %235 ], [ 0, %227 ]
  %237 = zext i32 %236 to i64
  %238 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %237
  %239 = load float, float* %238, align 4, !tbaa !99
  %240 = getelementptr inbounds float, float addrspace(1)* %233, i64 %237
  store float %239, float addrspace(1)* %240, align 4, !tbaa !99, !alias.scope !154, !noalias !155
  %241 = add nuw nsw i32 %236, 1
  %242 = icmp eq i32 %241, 4
  br i1 %242, label %255, label %235, !llvm.loop !156

243:                                              ; preds = %227, %252
  %244 = phi i32 [ %253, %252 ], [ 0, %227 ]
  %245 = add nuw nsw i32 %244, %25
  %246 = icmp ult i32 %245, %87
  br i1 %246, label %247, label %252

247:                                              ; preds = %243
  %248 = zext i32 %244 to i64
  %249 = getelementptr inbounds float, float addrspace(1)* %233, i64 %248
  %250 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %248
  %251 = load float, float* %250, align 4, !tbaa !99
  store float %251, float addrspace(1)* %249, align 4, !tbaa !99, !alias.scope !154, !noalias !155
  br label %252

252:                                              ; preds = %243, %247
  %253 = add nuw nsw i32 %244, 1
  %254 = icmp eq i32 %253, 4
  br i1 %254, label %255, label %243, !llvm.loop !157

255:                                              ; preds = %235, %252, %86
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %57) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %56) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %55) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %24) #7
  ret void
}

; Function Attrs: convergent mustprogress nounwind
define void @rms_loopedfloat32(float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, float addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %2, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %3, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %4, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9, i32 noundef %10) local_unnamed_addr #0 {
  %12 = zext i32 %6 to i64
  %13 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !158, !noalias !161
  %14 = zext i32 %13 to i64
  %15 = mul nuw i64 %14, %12
  %16 = shl i32 %7, 2
  %17 = zext i32 %16 to i64
  %18 = add nuw i64 %15, %17
  %19 = getelementptr inbounds float, float addrspace(1)* %0, i64 %18
  %20 = load i32, i32 addrspace(2)* %5, align 4, !tbaa !84, !alias.scope !167, !noalias !168
  %21 = shl i32 %7, 2
  %22 = mul i32 %21, %20
  %23 = zext i32 %22 to i64
  %24 = getelementptr inbounds float, float addrspace(1)* %1, i64 %23
  %25 = icmp eq i32 %13, 0
  br i1 %25, label %28, label %26

26:                                               ; preds = %11
  %27 = shl i32 %8, 2
  br label %32

28:                                               ; preds = %63, %11
  %29 = phi float [ 0.000000e+00, %11 ], [ %64, %63 ]
  %30 = tail call float @air.simd_sum.f32(float %29) #8
  %31 = icmp eq i32 %10, 0
  br i1 %31, label %67, label %70

32:                                               ; preds = %26, %63
  %33 = phi i32 [ 0, %26 ], [ %65, %63 ]
  %34 = phi float [ 0.000000e+00, %26 ], [ %64, %63 ]
  %35 = add i32 %33, %16
  %36 = add i32 %35, 4
  %37 = icmp ugt i32 %36, %13
  br i1 %37, label %48, label %38

38:                                               ; preds = %32, %38
  %39 = phi i32 [ %46, %38 ], [ 0, %32 ]
  %40 = phi float [ %45, %38 ], [ %34, %32 ]
  %41 = add nuw nsw i32 %39, %33
  %42 = zext i32 %41 to i64
  %43 = getelementptr inbounds float, float addrspace(1)* %19, i64 %42
  %44 = load float, float addrspace(1)* %43, align 4, !tbaa !99, !alias.scope !169, !noalias !170
  %45 = tail call float @llvm.fmuladd.f32(float %44, float %44, float %40)
  %46 = add nuw nsw i32 %39, 1
  %47 = icmp eq i32 %46, 4
  br i1 %47, label %63, label %38, !llvm.loop !171

48:                                               ; preds = %32, %59
  %49 = phi i32 [ %61, %59 ], [ 0, %32 ]
  %50 = phi float [ %60, %59 ], [ %34, %32 ]
  %51 = add i32 %49, %35
  %52 = icmp ult i32 %51, %13
  br i1 %52, label %53, label %59

53:                                               ; preds = %48
  %54 = add nuw nsw i32 %49, %33
  %55 = zext i32 %54 to i64
  %56 = getelementptr inbounds float, float addrspace(1)* %19, i64 %55
  %57 = load float, float addrspace(1)* %56, align 4, !tbaa !99, !alias.scope !169, !noalias !170
  %58 = tail call float @llvm.fmuladd.f32(float %57, float %57, float %50)
  br label %59

59:                                               ; preds = %48, %53
  %60 = phi float [ %58, %53 ], [ %50, %48 ]
  %61 = add nuw nsw i32 %49, 1
  %62 = icmp eq i32 %61, 4
  br i1 %62, label %63, label %48, !llvm.loop !172

63:                                               ; preds = %38, %59
  %64 = phi float [ %60, %59 ], [ %45, %38 ]
  %65 = add i32 %33, %27
  %66 = icmp ult i32 %65, %13
  br i1 %66, label %32, label %28, !llvm.loop !173

67:                                               ; preds = %28
  %68 = zext i32 %9 to i64
  %69 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %68
  store float 0.000000e+00, float addrspace(3)* %69, align 4, !tbaa !99
  br label %70

70:                                               ; preds = %67, %28
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %71 = icmp eq i32 %9, 0
  br i1 %71, label %72, label %75

72:                                               ; preds = %70
  %73 = zext i32 %10 to i64
  %74 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %73
  store float %30, float addrspace(3)* %74, align 4, !tbaa !99
  br label %75

75:                                               ; preds = %72, %70
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %31, label %76, label %88

76:                                               ; preds = %75
  %77 = zext i32 %9 to i64
  %78 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %77
  %79 = load float, float addrspace(3)* %78, align 4, !tbaa !99
  %80 = tail call float @air.simd_sum.f32(float %79) #8
  br i1 %71, label %81, label %88

81:                                               ; preds = %76
  %82 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !158, !noalias !161
  %83 = tail call float @air.convert.f.f32.u.i32(i32 %82) #9
  %84 = fdiv float %80, %83
  %85 = load float, float addrspace(2)* %3, align 4, !tbaa !99, !alias.scope !174, !noalias !175
  %86 = fadd float %84, %85
  %87 = tail call float @air.rsqrt.f32(float %86) #9
  store float %87, float addrspace(3)* @_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0, align 4, !tbaa !99
  br label %88

88:                                               ; preds = %76, %81, %75
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %89 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !158, !noalias !161
  %90 = zext i32 %89 to i64
  %91 = mul nuw i64 %90, %12
  %92 = add i64 %91, %17
  %93 = getelementptr inbounds float, float addrspace(1)* %2, i64 %92
  %94 = icmp eq i32 %89, 0
  br i1 %94, label %99, label %95

95:                                               ; preds = %88
  %96 = load i32, i32 addrspace(2)* %5, align 4
  %97 = load float, float addrspace(3)* @_ZZ10rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0, align 4
  %98 = shl i32 %8, 2
  br label %100

99:                                               ; preds = %139, %88
  ret void

100:                                              ; preds = %95, %139
  %101 = phi i32 [ 0, %95 ], [ %140, %139 ]
  %102 = add i32 %101, %16
  %103 = add i32 %102, 4
  %104 = icmp ugt i32 %103, %89
  br i1 %104, label %120, label %105

105:                                              ; preds = %100, %105
  %106 = phi i32 [ %118, %105 ], [ 0, %100 ]
  %107 = add nuw nsw i32 %106, %101
  %108 = mul i32 %107, %96
  %109 = zext i32 %108 to i64
  %110 = getelementptr inbounds float, float addrspace(1)* %24, i64 %109
  %111 = load float, float addrspace(1)* %110, align 4, !tbaa !99, !alias.scope !176, !noalias !177
  %112 = zext i32 %107 to i64
  %113 = getelementptr inbounds float, float addrspace(1)* %19, i64 %112
  %114 = load float, float addrspace(1)* %113, align 4, !tbaa !99, !alias.scope !169, !noalias !170
  %115 = fmul float %97, %114
  %116 = fmul float %111, %115
  %117 = getelementptr inbounds float, float addrspace(1)* %93, i64 %112
  store float %116, float addrspace(1)* %117, align 4, !tbaa !99, !alias.scope !178, !noalias !179
  %118 = add nuw nsw i32 %106, 1
  %119 = icmp eq i32 %118, 4
  br i1 %119, label %139, label %105, !llvm.loop !180

120:                                              ; preds = %100, %136
  %121 = phi i32 [ %137, %136 ], [ 0, %100 ]
  %122 = add i32 %121, %102
  %123 = icmp ult i32 %122, %89
  br i1 %123, label %124, label %136

124:                                              ; preds = %120
  %125 = add nuw nsw i32 %121, %101
  %126 = mul i32 %125, %96
  %127 = zext i32 %126 to i64
  %128 = getelementptr inbounds float, float addrspace(1)* %24, i64 %127
  %129 = load float, float addrspace(1)* %128, align 4, !tbaa !99, !alias.scope !176, !noalias !177
  %130 = zext i32 %125 to i64
  %131 = getelementptr inbounds float, float addrspace(1)* %19, i64 %130
  %132 = load float, float addrspace(1)* %131, align 4, !tbaa !99, !alias.scope !169, !noalias !170
  %133 = fmul float %97, %132
  %134 = fmul float %129, %133
  %135 = getelementptr inbounds float, float addrspace(1)* %93, i64 %130
  store float %134, float addrspace(1)* %135, align 4, !tbaa !99, !alias.scope !178, !noalias !179
  br label %136

136:                                              ; preds = %120, %124
  %137 = add nuw nsw i32 %121, 1
  %138 = icmp eq i32 %137, 4
  br i1 %138, label %139, label %120, !llvm.loop !181

139:                                              ; preds = %105, %136
  %140 = add i32 %101, %98
  %141 = icmp ult i32 %140, %89
  br i1 %141, label %100, label %99, !llvm.loop !182
}

; Function Attrs: convergent mustprogress nounwind
define void @vjp_rms_loopedfloat32(float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, float addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %2, float addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %3, float addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %4, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %6, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %7, i32 noundef %8, i32 noundef %9, i32 noundef %10, i32 noundef %11, i32 noundef %12) local_unnamed_addr #0 {
  %14 = zext i32 %8 to i64
  %15 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !183, !noalias !186
  %16 = zext i32 %15 to i64
  %17 = mul nuw i64 %16, %14
  %18 = shl i32 %9, 2
  %19 = zext i32 %18 to i64
  %20 = add nuw i64 %17, %19
  %21 = getelementptr inbounds float, float addrspace(1)* %0, i64 %20
  %22 = getelementptr inbounds float, float addrspace(1)* %2, i64 %20
  %23 = load i32, i32 addrspace(2)* %7, align 4, !tbaa !84, !alias.scope !194, !noalias !195
  %24 = shl i32 %9, 2
  %25 = mul i32 %24, %23
  %26 = zext i32 %25 to i64
  %27 = getelementptr inbounds float, float addrspace(1)* %1, i64 %26
  %28 = icmp eq i32 %15, 0
  br i1 %28, label %31, label %29

29:                                               ; preds = %13
  %30 = shl i32 %10, 2
  br label %37

31:                                               ; preds = %88, %13
  %32 = phi float [ 0.000000e+00, %13 ], [ %89, %88 ]
  %33 = phi float [ 0.000000e+00, %13 ], [ %90, %88 ]
  %34 = tail call float @air.simd_sum.f32(float %33) #8
  %35 = tail call float @air.simd_sum.f32(float %32) #8
  %36 = icmp eq i32 %12, 0
  br i1 %36, label %93, label %97

37:                                               ; preds = %29, %88
  %38 = phi float [ 0.000000e+00, %29 ], [ %90, %88 ]
  %39 = phi float [ 0.000000e+00, %29 ], [ %89, %88 ]
  %40 = phi i32 [ 0, %29 ], [ %91, %88 ]
  %41 = add i32 %40, %18
  %42 = add i32 %41, 4
  %43 = icmp ugt i32 %42, %15
  br i1 %43, label %63, label %44

44:                                               ; preds = %37, %44
  %45 = phi float [ %58, %44 ], [ %38, %37 ]
  %46 = phi float [ %60, %44 ], [ %39, %37 ]
  %47 = phi i32 [ %61, %44 ], [ 0, %37 ]
  %48 = add nuw nsw i32 %47, %40
  %49 = zext i32 %48 to i64
  %50 = getelementptr inbounds float, float addrspace(1)* %21, i64 %49
  %51 = load float, float addrspace(1)* %50, align 4, !tbaa !99, !alias.scope !196, !noalias !197
  %52 = mul i32 %48, %23
  %53 = zext i32 %52 to i64
  %54 = getelementptr inbounds float, float addrspace(1)* %27, i64 %53
  %55 = load float, float addrspace(1)* %54, align 4, !tbaa !99, !alias.scope !198, !noalias !199
  %56 = getelementptr inbounds float, float addrspace(1)* %22, i64 %49
  %57 = load float, float addrspace(1)* %56, align 4, !tbaa !99, !alias.scope !200, !noalias !201
  %58 = tail call float @llvm.fmuladd.f32(float %51, float %51, float %45)
  %59 = fmul float %51, %55
  %60 = tail call float @llvm.fmuladd.f32(float %59, float %57, float %46)
  %61 = add nuw nsw i32 %47, 1
  %62 = icmp eq i32 %61, 4
  br i1 %62, label %88, label %44, !llvm.loop !202

63:                                               ; preds = %37, %83
  %64 = phi float [ %85, %83 ], [ %38, %37 ]
  %65 = phi float [ %84, %83 ], [ %39, %37 ]
  %66 = phi i32 [ %86, %83 ], [ 0, %37 ]
  %67 = add i32 %66, %41
  %68 = icmp ult i32 %67, %15
  br i1 %68, label %69, label %83

69:                                               ; preds = %63
  %70 = add nuw nsw i32 %66, %40
  %71 = zext i32 %70 to i64
  %72 = getelementptr inbounds float, float addrspace(1)* %21, i64 %71
  %73 = load float, float addrspace(1)* %72, align 4, !tbaa !99, !alias.scope !196, !noalias !197
  %74 = mul i32 %70, %23
  %75 = zext i32 %74 to i64
  %76 = getelementptr inbounds float, float addrspace(1)* %27, i64 %75
  %77 = load float, float addrspace(1)* %76, align 4, !tbaa !99, !alias.scope !198, !noalias !199
  %78 = getelementptr inbounds float, float addrspace(1)* %22, i64 %71
  %79 = load float, float addrspace(1)* %78, align 4, !tbaa !99, !alias.scope !200, !noalias !201
  %80 = tail call float @llvm.fmuladd.f32(float %73, float %73, float %64)
  %81 = fmul float %73, %77
  %82 = tail call float @llvm.fmuladd.f32(float %81, float %79, float %65)
  br label %83

83:                                               ; preds = %63, %69
  %84 = phi float [ %82, %69 ], [ %65, %63 ]
  %85 = phi float [ %80, %69 ], [ %64, %63 ]
  %86 = add nuw nsw i32 %66, 1
  %87 = icmp eq i32 %86, 4
  br i1 %87, label %88, label %63, !llvm.loop !203

88:                                               ; preds = %44, %83
  %89 = phi float [ %84, %83 ], [ %60, %44 ]
  %90 = phi float [ %85, %83 ], [ %58, %44 ]
  %91 = add i32 %40, %30
  %92 = icmp ult i32 %91, %15
  br i1 %92, label %37, label %31, !llvm.loop !204

93:                                               ; preds = %31
  %94 = zext i32 %11 to i64
  %95 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %94
  %96 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %94
  store float 0.000000e+00, float addrspace(3)* %96, align 4, !tbaa !99
  store float 0.000000e+00, float addrspace(3)* %95, align 4, !tbaa !99
  br label %97

97:                                               ; preds = %93, %31
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %98 = icmp eq i32 %11, 0
  br i1 %98, label %99, label %103

99:                                               ; preds = %97
  %100 = zext i32 %12 to i64
  %101 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %100
  %102 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %100
  store float %34, float addrspace(3)* %102, align 4, !tbaa !99
  store float %35, float addrspace(3)* %101, align 4, !tbaa !99
  br label %103

103:                                              ; preds = %99, %97
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %36, label %104, label %120

104:                                              ; preds = %103
  %105 = zext i32 %11 to i64
  %106 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %105
  %107 = load float, float addrspace(3)* %106, align 4, !tbaa !99
  %108 = tail call float @air.simd_sum.f32(float %107) #8
  %109 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %105
  %110 = load float, float addrspace(3)* %109, align 4, !tbaa !99
  %111 = tail call float @air.simd_sum.f32(float %110) #8
  br i1 %98, label %112, label %120

112:                                              ; preds = %104
  %113 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !183, !noalias !186
  %114 = tail call float @air.convert.f.f32.u.i32(i32 %113) #9
  %115 = fdiv float %111, %114
  store float %115, float addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0, align 4, !tbaa !99
  %116 = fdiv float %108, %114
  %117 = load float, float addrspace(2)* %5, align 4, !tbaa !99, !alias.scope !205, !noalias !206
  %118 = fadd float %116, %117
  %119 = tail call float @air.rsqrt.f32(float %118) #9
  store float %119, float addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0, align 4, !tbaa !99
  br label %120

120:                                              ; preds = %104, %112, %103
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %121 = load float, float addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0, align 4, !tbaa !99
  %122 = load float, float addrspace(3)* @_ZZ14vjp_rms_loopedIfLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0, align 4, !tbaa !99
  %123 = fmul float %122, %122
  %124 = fmul float %122, %123
  %125 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !183, !noalias !186
  %126 = zext i32 %125 to i64
  %127 = mul nuw i64 %126, %14
  %128 = add i64 %127, %19
  %129 = getelementptr inbounds float, float addrspace(1)* %3, i64 %128
  %130 = getelementptr inbounds float, float addrspace(1)* %4, i64 %128
  %131 = icmp eq i32 %125, 0
  br i1 %131, label %137, label %132

132:                                              ; preds = %120
  %133 = load i32, i32 addrspace(2)* %7, align 4
  %134 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1
  %135 = icmp eq i8 %134, 0
  %136 = shl i32 %10, 2
  br label %138

137:                                              ; preds = %196, %120
  ret void

138:                                              ; preds = %132, %196
  %139 = phi i32 [ 0, %132 ], [ %197, %196 ]
  %140 = add i32 %139, %18
  %141 = add i32 %140, 4
  %142 = icmp ugt i32 %141, %125
  br i1 %142, label %168, label %143

143:                                              ; preds = %138, %165
  %144 = phi i32 [ %166, %165 ], [ 0, %138 ]
  %145 = add nuw nsw i32 %144, %139
  %146 = zext i32 %145 to i64
  %147 = getelementptr inbounds float, float addrspace(1)* %21, i64 %146
  %148 = load float, float addrspace(1)* %147, align 4, !tbaa !99, !alias.scope !196, !noalias !197
  %149 = mul i32 %145, %133
  %150 = zext i32 %149 to i64
  %151 = getelementptr inbounds float, float addrspace(1)* %27, i64 %150
  %152 = load float, float addrspace(1)* %151, align 4, !tbaa !99, !alias.scope !198, !noalias !199
  %153 = getelementptr inbounds float, float addrspace(1)* %22, i64 %146
  %154 = load float, float addrspace(1)* %153, align 4, !tbaa !99, !alias.scope !200, !noalias !201
  %155 = fmul float %152, %154
  %156 = fneg float %148
  %157 = fmul float %121, %156
  %158 = fmul float %124, %157
  %159 = tail call float @llvm.fmuladd.f32(float %155, float %122, float %158)
  %160 = getelementptr inbounds float, float addrspace(1)* %129, i64 %146
  store float %159, float addrspace(1)* %160, align 4, !tbaa !99, !alias.scope !207, !noalias !208
  br i1 %135, label %165, label %161

161:                                              ; preds = %143
  %162 = getelementptr inbounds float, float addrspace(1)* %130, i64 %146
  %163 = fmul float %148, %154
  %164 = fmul float %122, %163
  store float %164, float addrspace(1)* %162, align 4, !tbaa !99, !alias.scope !209, !noalias !210
  br label %165

165:                                              ; preds = %161, %143
  %166 = add nuw nsw i32 %144, 1
  %167 = icmp eq i32 %166, 4
  br i1 %167, label %196, label %143, !llvm.loop !211

168:                                              ; preds = %138, %193
  %169 = phi i32 [ %194, %193 ], [ 0, %138 ]
  %170 = add i32 %169, %140
  %171 = icmp ult i32 %170, %125
  br i1 %171, label %172, label %193

172:                                              ; preds = %168
  %173 = add nuw nsw i32 %169, %139
  %174 = zext i32 %173 to i64
  %175 = getelementptr inbounds float, float addrspace(1)* %21, i64 %174
  %176 = load float, float addrspace(1)* %175, align 4, !tbaa !99, !alias.scope !196, !noalias !197
  %177 = mul i32 %173, %133
  %178 = zext i32 %177 to i64
  %179 = getelementptr inbounds float, float addrspace(1)* %27, i64 %178
  %180 = load float, float addrspace(1)* %179, align 4, !tbaa !99, !alias.scope !198, !noalias !199
  %181 = getelementptr inbounds float, float addrspace(1)* %22, i64 %174
  %182 = load float, float addrspace(1)* %181, align 4, !tbaa !99, !alias.scope !200, !noalias !201
  %183 = fmul float %180, %182
  %184 = fneg float %176
  %185 = fmul float %121, %184
  %186 = fmul float %124, %185
  %187 = tail call float @llvm.fmuladd.f32(float %183, float %122, float %186)
  %188 = getelementptr inbounds float, float addrspace(1)* %129, i64 %174
  store float %187, float addrspace(1)* %188, align 4, !tbaa !99, !alias.scope !207, !noalias !208
  br i1 %135, label %193, label %189

189:                                              ; preds = %172
  %190 = getelementptr inbounds float, float addrspace(1)* %130, i64 %174
  %191 = fmul float %176, %182
  %192 = fmul float %122, %191
  store float %192, float addrspace(1)* %190, align 4, !tbaa !99, !alias.scope !209, !noalias !210
  br label %193

193:                                              ; preds = %172, %189, %168
  %194 = add nuw nsw i32 %169, 1
  %195 = icmp eq i32 %194, 4
  br i1 %195, label %196, label %168, !llvm.loop !212

196:                                              ; preds = %165, %193
  %197 = add i32 %139, %136
  %198 = icmp ult i32 %197, %125
  br i1 %198, label %138, label %137, !llvm.loop !213
}

; Function Attrs: convergent mustprogress nounwind
define void @rmsfloat16(half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, half addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %2, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %3, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %4, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9) local_unnamed_addr #0 {
  %11 = alloca [4 x float], align 4
  %12 = bitcast [4 x float]* %11 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %12) #7
  %13 = zext i32 %6 to i64
  %14 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !214, !noalias !217
  %15 = zext i32 %14 to i64
  %16 = mul nuw i64 %15, %13
  %17 = shl i32 %7, 2
  %18 = zext i32 %17 to i64
  %19 = add nuw i64 %16, %18
  %20 = getelementptr inbounds half, half addrspace(1)* %0, i64 %19
  %21 = load i32, i32 addrspace(2)* %5, align 4, !tbaa !84, !alias.scope !223, !noalias !224
  %22 = shl i32 %7, 2
  %23 = mul i32 %22, %21
  %24 = zext i32 %23 to i64
  %25 = getelementptr inbounds half, half addrspace(1)* %1, i64 %24
  %26 = add i32 %17, 4
  %27 = icmp ugt i32 %26, %14
  br i1 %27, label %39, label %28

28:                                               ; preds = %10, %28
  %29 = phi i32 [ %37, %28 ], [ 0, %10 ]
  %30 = phi float [ %36, %28 ], [ 0.000000e+00, %10 ]
  %31 = zext i32 %29 to i64
  %32 = getelementptr inbounds half, half addrspace(1)* %20, i64 %31
  %33 = load half, half addrspace(1)* %32, align 2, !tbaa !225, !alias.scope !227, !noalias !228
  %34 = fpext half %33 to float
  %35 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %31
  store float %34, float* %35, align 4, !tbaa !99
  %36 = tail call float @llvm.fmuladd.f32(float %34, float %34, float %30)
  %37 = add nuw nsw i32 %29, 1
  %38 = icmp eq i32 %37, 4
  br i1 %38, label %55, label %28, !llvm.loop !229

39:                                               ; preds = %10, %49
  %40 = phi i32 [ %53, %49 ], [ 0, %10 ]
  %41 = phi float [ %52, %49 ], [ 0.000000e+00, %10 ]
  %42 = add nuw nsw i32 %40, %17
  %43 = icmp ult i32 %42, %14
  %44 = zext i32 %40 to i64
  br i1 %43, label %45, label %49

45:                                               ; preds = %39
  %46 = getelementptr inbounds half, half addrspace(1)* %20, i64 %44
  %47 = load half, half addrspace(1)* %46, align 2, !tbaa !225, !alias.scope !227, !noalias !228
  %48 = fpext half %47 to float
  br label %49

49:                                               ; preds = %39, %45
  %50 = phi float [ %48, %45 ], [ 0.000000e+00, %39 ]
  %51 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %44
  store float %50, float* %51, align 4, !tbaa !99
  %52 = tail call float @llvm.fmuladd.f32(float %50, float %50, float %41)
  %53 = add nuw nsw i32 %40, 1
  %54 = icmp eq i32 %53, 4
  br i1 %54, label %55, label %39, !llvm.loop !230

55:                                               ; preds = %28, %49
  %56 = phi float [ %52, %49 ], [ %36, %28 ]
  %57 = tail call float @air.simd_sum.f32(float %56) #8
  %58 = icmp eq i32 %9, 0
  br i1 %58, label %59, label %62

59:                                               ; preds = %55
  %60 = zext i32 %8 to i64
  %61 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %60
  store float 0.000000e+00, float addrspace(3)* %61, align 4, !tbaa !99
  br label %62

62:                                               ; preds = %59, %55
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %63 = icmp eq i32 %8, 0
  br i1 %63, label %64, label %67

64:                                               ; preds = %62
  %65 = zext i32 %9 to i64
  %66 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %65
  store float %57, float addrspace(3)* %66, align 4, !tbaa !99
  br label %67

67:                                               ; preds = %64, %62
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %58, label %68, label %80

68:                                               ; preds = %67
  %69 = zext i32 %8 to i64
  %70 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %69
  %71 = load float, float addrspace(3)* %70, align 4, !tbaa !99
  %72 = tail call float @air.simd_sum.f32(float %71) #8
  br i1 %63, label %73, label %80

73:                                               ; preds = %68
  %74 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !214, !noalias !217
  %75 = tail call float @air.convert.f.f32.u.i32(i32 %74) #9
  %76 = fdiv float %72, %75
  %77 = load float, float addrspace(2)* %3, align 4, !tbaa !99, !alias.scope !231, !noalias !232
  %78 = fadd float %76, %77
  %79 = tail call float @air.rsqrt.f32(float %78) #9
  store float %79, float addrspace(3)* @_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0, align 4, !tbaa !99
  br label %80

80:                                               ; preds = %68, %73, %67
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %81 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !214, !noalias !217
  %82 = zext i32 %81 to i64
  %83 = mul nuw i64 %82, %13
  %84 = add i64 %83, %18
  %85 = getelementptr inbounds half, half addrspace(1)* %2, i64 %84
  %86 = icmp ugt i32 %26, %81
  %87 = load i32, i32 addrspace(2)* %5, align 4
  %88 = load float, float addrspace(3)* @_ZZ14rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0, align 4
  br i1 %86, label %104, label %89

89:                                               ; preds = %80, %89
  %90 = phi i32 [ %102, %89 ], [ 0, %80 ]
  %91 = mul i32 %90, %87
  %92 = zext i32 %91 to i64
  %93 = getelementptr inbounds half, half addrspace(1)* %25, i64 %92
  %94 = load half, half addrspace(1)* %93, align 2, !tbaa !225, !alias.scope !233, !noalias !234
  %95 = zext i32 %90 to i64
  %96 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %95
  %97 = load float, float* %96, align 4, !tbaa !99
  %98 = fmul float %88, %97
  %99 = fptrunc float %98 to half
  %100 = fmul half %94, %99
  %101 = getelementptr inbounds half, half addrspace(1)* %85, i64 %95
  store half %100, half addrspace(1)* %101, align 2, !tbaa !225, !alias.scope !235, !noalias !236
  %102 = add nuw nsw i32 %90, 1
  %103 = icmp eq i32 %102, 4
  br i1 %103, label %123, label %89, !llvm.loop !237

104:                                              ; preds = %80, %120
  %105 = phi i32 [ %121, %120 ], [ 0, %80 ]
  %106 = add nuw nsw i32 %105, %17
  %107 = icmp ult i32 %106, %81
  br i1 %107, label %108, label %120

108:                                              ; preds = %104
  %109 = mul i32 %105, %87
  %110 = zext i32 %109 to i64
  %111 = getelementptr inbounds half, half addrspace(1)* %25, i64 %110
  %112 = load half, half addrspace(1)* %111, align 2, !tbaa !225, !alias.scope !233, !noalias !234
  %113 = zext i32 %105 to i64
  %114 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %113
  %115 = load float, float* %114, align 4, !tbaa !99
  %116 = fmul float %88, %115
  %117 = fptrunc float %116 to half
  %118 = fmul half %112, %117
  %119 = getelementptr inbounds half, half addrspace(1)* %85, i64 %113
  store half %118, half addrspace(1)* %119, align 2, !tbaa !225, !alias.scope !235, !noalias !236
  br label %120

120:                                              ; preds = %104, %108
  %121 = add nuw nsw i32 %105, 1
  %122 = icmp eq i32 %121, 4
  br i1 %122, label %123, label %104, !llvm.loop !238

123:                                              ; preds = %89, %120
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %12) #7
  ret void
}

; Function Attrs: convergent mustprogress nounwind
define void @vjp_rmsfloat16(half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %2, half addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %3, half addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %4, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %6, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %7, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %8, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %9, i32 noundef %10, i32 noundef %11, i32 noundef %12, i32 noundef %13) local_unnamed_addr #0 {
  %15 = alloca [4 x float], align 4
  %16 = alloca [4 x float], align 4
  %17 = alloca [4 x float], align 4
  %18 = alloca [4 x float], align 4
  %19 = load i32, i32 addrspace(2)* %7, align 4, !tbaa !84, !alias.scope !239, !noalias !242
  %20 = shl i32 %11, 2
  %21 = mul i32 %20, %19
  %22 = zext i32 %21 to i64
  %23 = getelementptr inbounds half, half addrspace(1)* %1, i64 %22
  %24 = bitcast [4 x float]* %15 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %24) #7
  %25 = shl i32 %11, 2
  %26 = add i32 %25, 4
  %27 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !252, !noalias !253
  %28 = icmp ugt i32 %26, %27
  br i1 %28, label %40, label %29

29:                                               ; preds = %14, %29
  %30 = phi i32 [ %38, %29 ], [ 0, %14 ]
  %31 = mul i32 %30, %19
  %32 = zext i32 %31 to i64
  %33 = getelementptr inbounds half, half addrspace(1)* %23, i64 %32
  %34 = load half, half addrspace(1)* %33, align 2, !tbaa !225, !alias.scope !254, !noalias !255
  %35 = fpext half %34 to float
  %36 = zext i32 %30 to i64
  %37 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %36
  store float %35, float* %37, align 4, !tbaa !99
  %38 = add nuw nsw i32 %30, 1
  %39 = icmp eq i32 %38, 4
  br i1 %39, label %56, label %29, !llvm.loop !256

40:                                               ; preds = %14, %50
  %41 = phi i32 [ %54, %50 ], [ 0, %14 ]
  %42 = add nuw nsw i32 %41, %25
  %43 = icmp ult i32 %42, %27
  br i1 %43, label %44, label %50

44:                                               ; preds = %40
  %45 = mul i32 %41, %19
  %46 = zext i32 %45 to i64
  %47 = getelementptr inbounds half, half addrspace(1)* %23, i64 %46
  %48 = load half, half addrspace(1)* %47, align 2, !tbaa !225, !alias.scope !254, !noalias !255
  %49 = fpext half %48 to float
  br label %50

50:                                               ; preds = %40, %44
  %51 = phi float [ %49, %44 ], [ 0.000000e+00, %40 ]
  %52 = zext i32 %41 to i64
  %53 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %52
  store float %51, float* %53, align 4, !tbaa !99
  %54 = add nuw nsw i32 %41, 1
  %55 = icmp eq i32 %54, 4
  br i1 %55, label %56, label %40, !llvm.loop !257

56:                                               ; preds = %29, %50
  %57 = bitcast [4 x float]* %16 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %57) #7
  %58 = bitcast [4 x float]* %17 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %58) #7
  %59 = bitcast [4 x float]* %18 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %59) #7
  br label %82

60:                                               ; preds = %82
  %61 = load i32, i32 addrspace(2)* %9, align 4, !tbaa !84, !alias.scope !258, !noalias !259
  %62 = mul i32 %61, %10
  %63 = add i32 %62, %61
  %64 = load i32, i32 addrspace(2)* %8, align 4, !tbaa !84, !alias.scope !260, !noalias !261
  %65 = tail call i32 @llvm.umin.i32(i32 %63, i32 %64)
  %66 = icmp ult i32 %62, %65
  br i1 %66, label %69, label %67

67:                                               ; preds = %60
  %68 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1, !tbaa !137, !range !139
  br label %88

69:                                               ; preds = %60
  %70 = zext i32 %25 to i64
  %71 = icmp eq i32 %13, 0
  %72 = zext i32 %12 to i64
  %73 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx, i64 0, i64 %72
  %74 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2, i64 0, i64 %72
  %75 = icmp eq i32 %12, 0
  %76 = zext i32 %13 to i64
  %77 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx, i64 0, i64 %76
  %78 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2, i64 0, i64 %76
  %79 = getelementptr inbounds half, half addrspace(1)* %0, i64 %70
  %80 = getelementptr inbounds half, half addrspace(1)* %2, i64 %70
  %81 = getelementptr inbounds half, half addrspace(1)* %3, i64 %70
  br label %92

82:                                               ; preds = %56, %82
  %83 = phi i32 [ 0, %56 ], [ %86, %82 ]
  %84 = zext i32 %83 to i64
  %85 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %84
  store float 0.000000e+00, float* %85, align 4, !tbaa !99
  %86 = add nuw nsw i32 %83, 1
  %87 = icmp eq i32 %86, 4
  br i1 %87, label %60, label %82, !llvm.loop !262

88:                                               ; preds = %232, %67
  %89 = phi i32 [ %27, %67 ], [ %174, %232 ]
  %90 = phi i8 [ %68, %67 ], [ %179, %232 ]
  %91 = icmp eq i8 %90, 0
  br i1 %91, label %265, label %235

92:                                               ; preds = %69, %232
  %93 = phi i32 [ %27, %69 ], [ %174, %232 ]
  %94 = phi i32 [ %62, %69 ], [ %233, %232 ]
  %95 = zext i32 %94 to i64
  %96 = zext i32 %93 to i64
  %97 = mul nuw i64 %96, %95
  %98 = getelementptr inbounds half, half addrspace(1)* %79, i64 %97
  %99 = getelementptr inbounds half, half addrspace(1)* %80, i64 %97
  %100 = icmp ugt i32 %26, %93
  br i1 %100, label %121, label %101

101:                                              ; preds = %92, %101
  %102 = phi i32 [ %119, %101 ], [ 0, %92 ]
  %103 = phi float [ %118, %101 ], [ 0.000000e+00, %92 ]
  %104 = phi float [ %114, %101 ], [ 0.000000e+00, %92 ]
  %105 = zext i32 %102 to i64
  %106 = getelementptr inbounds half, half addrspace(1)* %98, i64 %105
  %107 = load half, half addrspace(1)* %106, align 2, !tbaa !225, !alias.scope !263, !noalias !264
  %108 = fpext half %107 to float
  %109 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %105
  store float %108, float* %109, align 4, !tbaa !99
  %110 = getelementptr inbounds half, half addrspace(1)* %99, i64 %105
  %111 = load half, half addrspace(1)* %110, align 2, !tbaa !225, !alias.scope !265, !noalias !266
  %112 = fpext half %111 to float
  %113 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %105
  store float %112, float* %113, align 4, !tbaa !99
  %114 = tail call float @llvm.fmuladd.f32(float %108, float %108, float %104)
  %115 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %105
  %116 = load float, float* %115, align 4, !tbaa !99
  %117 = fmul float %116, %108
  %118 = tail call float @llvm.fmuladd.f32(float %117, float %112, float %103)
  %119 = add nuw nsw i32 %102, 1
  %120 = icmp eq i32 %119, 4
  br i1 %120, label %147, label %101, !llvm.loop !267

121:                                              ; preds = %92, %142
  %122 = phi i32 [ %145, %142 ], [ 0, %92 ]
  %123 = phi float [ %144, %142 ], [ 0.000000e+00, %92 ]
  %124 = phi float [ %143, %142 ], [ 0.000000e+00, %92 ]
  %125 = add nuw nsw i32 %122, %25
  %126 = icmp ult i32 %125, %93
  br i1 %126, label %127, label %142

127:                                              ; preds = %121
  %128 = zext i32 %122 to i64
  %129 = getelementptr inbounds half, half addrspace(1)* %98, i64 %128
  %130 = load half, half addrspace(1)* %129, align 2, !tbaa !225, !alias.scope !263, !noalias !264
  %131 = fpext half %130 to float
  %132 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %128
  store float %131, float* %132, align 4, !tbaa !99
  %133 = getelementptr inbounds half, half addrspace(1)* %99, i64 %128
  %134 = load half, half addrspace(1)* %133, align 2, !tbaa !225, !alias.scope !265, !noalias !266
  %135 = fpext half %134 to float
  %136 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %128
  store float %135, float* %136, align 4, !tbaa !99
  %137 = tail call float @llvm.fmuladd.f32(float %131, float %131, float %124)
  %138 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %128
  %139 = load float, float* %138, align 4, !tbaa !99
  %140 = fmul float %139, %131
  %141 = tail call float @llvm.fmuladd.f32(float %140, float %135, float %123)
  br label %142

142:                                              ; preds = %121, %127
  %143 = phi float [ %137, %127 ], [ %124, %121 ]
  %144 = phi float [ %141, %127 ], [ %123, %121 ]
  %145 = add nuw nsw i32 %122, 1
  %146 = icmp eq i32 %145, 4
  br i1 %146, label %147, label %121, !llvm.loop !268

147:                                              ; preds = %101, %142
  %148 = phi float [ %143, %142 ], [ %114, %101 ]
  %149 = phi float [ %144, %142 ], [ %118, %101 ]
  %150 = tail call float @air.simd_sum.f32(float %148) #8
  %151 = tail call float @air.simd_sum.f32(float %149) #8
  br i1 %71, label %152, label %153

152:                                              ; preds = %147
  store float 0.000000e+00, float addrspace(3)* %74, align 4, !tbaa !99
  store float 0.000000e+00, float addrspace(3)* %73, align 4, !tbaa !99
  br label %153

153:                                              ; preds = %152, %147
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %75, label %154, label %155

154:                                              ; preds = %153
  store float %150, float addrspace(3)* %78, align 4, !tbaa !99
  store float %151, float addrspace(3)* %77, align 4, !tbaa !99
  br label %155

155:                                              ; preds = %154, %153
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %71, label %156, label %169

156:                                              ; preds = %155
  %157 = load float, float addrspace(3)* %74, align 4, !tbaa !99
  %158 = tail call float @air.simd_sum.f32(float %157) #8
  %159 = load float, float addrspace(3)* %73, align 4, !tbaa !99
  %160 = tail call float @air.simd_sum.f32(float %159) #8
  br i1 %75, label %161, label %169

161:                                              ; preds = %156
  %162 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !252, !noalias !253
  %163 = tail call float @air.convert.f.f32.u.i32(i32 %162) #9
  %164 = fdiv float %160, %163
  store float %164, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0, align 4, !tbaa !99
  %165 = fdiv float %158, %163
  %166 = load float, float addrspace(2)* %5, align 4, !tbaa !99, !alias.scope !269, !noalias !270
  %167 = fadd float %165, %166
  %168 = tail call float @air.rsqrt.f32(float %167) #9
  store float %168, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0, align 4, !tbaa !99
  br label %169

169:                                              ; preds = %156, %161, %155
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %170 = load float, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0, align 4, !tbaa !99
  %171 = load float, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0, align 4, !tbaa !99
  %172 = fmul float %171, %171
  %173 = fmul float %171, %172
  %174 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !252, !noalias !253
  %175 = zext i32 %174 to i64
  %176 = mul nuw i64 %175, %95
  %177 = getelementptr inbounds half, half addrspace(1)* %81, i64 %176
  %178 = icmp ugt i32 %26, %174
  %179 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1
  %180 = icmp eq i8 %179, 0
  br i1 %178, label %205, label %181

181:                                              ; preds = %169, %202
  %182 = phi i32 [ %203, %202 ], [ 0, %169 ]
  %183 = zext i32 %182 to i64
  %184 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %183
  %185 = load float, float* %184, align 4, !tbaa !99
  %186 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %183
  %187 = load float, float* %186, align 4, !tbaa !99
  %188 = fmul float %185, %187
  %189 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %183
  %190 = load float, float* %189, align 4, !tbaa !99
  %191 = fneg float %190
  %192 = fmul float %170, %191
  %193 = fmul float %173, %192
  %194 = tail call float @llvm.fmuladd.f32(float %188, float %171, float %193)
  %195 = fptrunc float %194 to half
  %196 = getelementptr inbounds half, half addrspace(1)* %177, i64 %183
  store half %195, half addrspace(1)* %196, align 2, !tbaa !225, !alias.scope !271, !noalias !272
  br i1 %180, label %202, label %197

197:                                              ; preds = %181
  %198 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %183
  %199 = fmul float %185, %190
  %200 = load float, float* %198, align 4, !tbaa !99
  %201 = tail call float @llvm.fmuladd.f32(float %199, float %171, float %200)
  store float %201, float* %198, align 4, !tbaa !99
  br label %202

202:                                              ; preds = %181, %197
  %203 = add nuw nsw i32 %182, 1
  %204 = icmp eq i32 %203, 4
  br i1 %204, label %232, label %181, !llvm.loop !273

205:                                              ; preds = %169, %229
  %206 = phi i32 [ %230, %229 ], [ 0, %169 ]
  %207 = add nuw nsw i32 %206, %25
  %208 = icmp ult i32 %207, %174
  br i1 %208, label %209, label %229

209:                                              ; preds = %205
  %210 = zext i32 %206 to i64
  %211 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %210
  %212 = load float, float* %211, align 4, !tbaa !99
  %213 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %210
  %214 = load float, float* %213, align 4, !tbaa !99
  %215 = fmul float %212, %214
  %216 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %210
  %217 = load float, float* %216, align 4, !tbaa !99
  %218 = fneg float %217
  %219 = fmul float %170, %218
  %220 = fmul float %173, %219
  %221 = tail call float @llvm.fmuladd.f32(float %215, float %171, float %220)
  %222 = fptrunc float %221 to half
  %223 = getelementptr inbounds half, half addrspace(1)* %177, i64 %210
  store half %222, half addrspace(1)* %223, align 2, !tbaa !225, !alias.scope !271, !noalias !272
  br i1 %180, label %229, label %224

224:                                              ; preds = %209
  %225 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %210
  %226 = fmul float %212, %217
  %227 = load float, float* %225, align 4, !tbaa !99
  %228 = tail call float @llvm.fmuladd.f32(float %226, float %171, float %227)
  store float %228, float* %225, align 4, !tbaa !99
  br label %229

229:                                              ; preds = %205, %224, %209
  %230 = add nuw nsw i32 %206, 1
  %231 = icmp eq i32 %230, 4
  br i1 %231, label %232, label %205, !llvm.loop !274

232:                                              ; preds = %202, %229
  %233 = add nuw i32 %94, 1
  %234 = icmp eq i32 %233, %65
  br i1 %234, label %88, label %92, !llvm.loop !275

235:                                              ; preds = %88
  %236 = zext i32 %10 to i64
  %237 = zext i32 %89 to i64
  %238 = mul nuw i64 %237, %236
  %239 = zext i32 %25 to i64
  %240 = add nuw i64 %238, %239
  %241 = getelementptr inbounds half, half addrspace(1)* %4, i64 %240
  %242 = icmp ugt i32 %26, %89
  br i1 %242, label %252, label %243

243:                                              ; preds = %235, %243
  %244 = phi i32 [ %250, %243 ], [ 0, %235 ]
  %245 = zext i32 %244 to i64
  %246 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %245
  %247 = load float, float* %246, align 4, !tbaa !99
  %248 = fptrunc float %247 to half
  %249 = getelementptr inbounds half, half addrspace(1)* %241, i64 %245
  store half %248, half addrspace(1)* %249, align 2, !tbaa !225, !alias.scope !276, !noalias !277
  %250 = add nuw nsw i32 %244, 1
  %251 = icmp eq i32 %250, 4
  br i1 %251, label %265, label %243, !llvm.loop !278

252:                                              ; preds = %235, %262
  %253 = phi i32 [ %263, %262 ], [ 0, %235 ]
  %254 = add nuw nsw i32 %253, %25
  %255 = icmp ult i32 %254, %89
  br i1 %255, label %256, label %262

256:                                              ; preds = %252
  %257 = zext i32 %253 to i64
  %258 = getelementptr inbounds half, half addrspace(1)* %241, i64 %257
  %259 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %257
  %260 = load float, float* %259, align 4, !tbaa !99
  %261 = fptrunc float %260 to half
  store half %261, half addrspace(1)* %258, align 2, !tbaa !225, !alias.scope !276, !noalias !277
  br label %262

262:                                              ; preds = %252, %256
  %263 = add nuw nsw i32 %253, 1
  %264 = icmp eq i32 %263, 4
  br i1 %264, label %265, label %252, !llvm.loop !279

265:                                              ; preds = %243, %262, %88
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %59) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %58) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %57) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %24) #7
  ret void
}

; Function Attrs: convergent mustprogress nounwind
define void @rms_loopedfloat16(half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, half addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %2, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %3, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %4, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9, i32 noundef %10) local_unnamed_addr #0 {
  %12 = zext i32 %6 to i64
  %13 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !280, !noalias !283
  %14 = zext i32 %13 to i64
  %15 = mul nuw i64 %14, %12
  %16 = shl i32 %7, 2
  %17 = zext i32 %16 to i64
  %18 = add nuw i64 %15, %17
  %19 = getelementptr inbounds half, half addrspace(1)* %0, i64 %18
  %20 = load i32, i32 addrspace(2)* %5, align 4, !tbaa !84, !alias.scope !289, !noalias !290
  %21 = shl i32 %7, 2
  %22 = mul i32 %21, %20
  %23 = zext i32 %22 to i64
  %24 = getelementptr inbounds half, half addrspace(1)* %1, i64 %23
  %25 = icmp eq i32 %13, 0
  br i1 %25, label %28, label %26

26:                                               ; preds = %11
  %27 = shl i32 %8, 2
  br label %32

28:                                               ; preds = %65, %11
  %29 = phi float [ 0.000000e+00, %11 ], [ %66, %65 ]
  %30 = tail call float @air.simd_sum.f32(float %29) #8
  %31 = icmp eq i32 %10, 0
  br i1 %31, label %69, label %72

32:                                               ; preds = %26, %65
  %33 = phi i32 [ 0, %26 ], [ %67, %65 ]
  %34 = phi float [ 0.000000e+00, %26 ], [ %66, %65 ]
  %35 = add i32 %33, %16
  %36 = add i32 %35, 4
  %37 = icmp ugt i32 %36, %13
  br i1 %37, label %49, label %38

38:                                               ; preds = %32, %38
  %39 = phi i32 [ %47, %38 ], [ 0, %32 ]
  %40 = phi float [ %46, %38 ], [ %34, %32 ]
  %41 = add nuw nsw i32 %39, %33
  %42 = zext i32 %41 to i64
  %43 = getelementptr inbounds half, half addrspace(1)* %19, i64 %42
  %44 = load half, half addrspace(1)* %43, align 2, !tbaa !225, !alias.scope !291, !noalias !292
  %45 = fpext half %44 to float
  %46 = tail call float @llvm.fmuladd.f32(float %45, float %45, float %40)
  %47 = add nuw nsw i32 %39, 1
  %48 = icmp eq i32 %47, 4
  br i1 %48, label %65, label %38, !llvm.loop !293

49:                                               ; preds = %32, %61
  %50 = phi i32 [ %63, %61 ], [ 0, %32 ]
  %51 = phi float [ %62, %61 ], [ %34, %32 ]
  %52 = add i32 %50, %35
  %53 = icmp ult i32 %52, %13
  br i1 %53, label %54, label %61

54:                                               ; preds = %49
  %55 = add nuw nsw i32 %50, %33
  %56 = zext i32 %55 to i64
  %57 = getelementptr inbounds half, half addrspace(1)* %19, i64 %56
  %58 = load half, half addrspace(1)* %57, align 2, !tbaa !225, !alias.scope !291, !noalias !292
  %59 = fpext half %58 to float
  %60 = tail call float @llvm.fmuladd.f32(float %59, float %59, float %51)
  br label %61

61:                                               ; preds = %49, %54
  %62 = phi float [ %60, %54 ], [ %51, %49 ]
  %63 = add nuw nsw i32 %50, 1
  %64 = icmp eq i32 %63, 4
  br i1 %64, label %65, label %49, !llvm.loop !294

65:                                               ; preds = %38, %61
  %66 = phi float [ %62, %61 ], [ %46, %38 ]
  %67 = add i32 %33, %27
  %68 = icmp ult i32 %67, %13
  br i1 %68, label %32, label %28, !llvm.loop !295

69:                                               ; preds = %28
  %70 = zext i32 %9 to i64
  %71 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %70
  store float 0.000000e+00, float addrspace(3)* %71, align 4, !tbaa !99
  br label %72

72:                                               ; preds = %69, %28
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %73 = icmp eq i32 %9, 0
  br i1 %73, label %74, label %77

74:                                               ; preds = %72
  %75 = zext i32 %10 to i64
  %76 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %75
  store float %30, float addrspace(3)* %76, align 4, !tbaa !99
  br label %77

77:                                               ; preds = %74, %72
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %31, label %78, label %90

78:                                               ; preds = %77
  %79 = zext i32 %9 to i64
  %80 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %79
  %81 = load float, float addrspace(3)* %80, align 4, !tbaa !99
  %82 = tail call float @air.simd_sum.f32(float %81) #8
  br i1 %73, label %83, label %90

83:                                               ; preds = %78
  %84 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !280, !noalias !283
  %85 = tail call float @air.convert.f.f32.u.i32(i32 %84) #9
  %86 = fdiv float %82, %85
  %87 = load float, float addrspace(2)* %3, align 4, !tbaa !99, !alias.scope !296, !noalias !297
  %88 = fadd float %86, %87
  %89 = tail call float @air.rsqrt.f32(float %88) #9
  store float %89, float addrspace(3)* @_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0, align 4, !tbaa !99
  br label %90

90:                                               ; preds = %78, %83, %77
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %91 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !280, !noalias !283
  %92 = zext i32 %91 to i64
  %93 = mul nuw i64 %92, %12
  %94 = add i64 %93, %17
  %95 = getelementptr inbounds half, half addrspace(1)* %2, i64 %94
  %96 = icmp eq i32 %91, 0
  br i1 %96, label %101, label %97

97:                                               ; preds = %90
  %98 = load i32, i32 addrspace(2)* %5, align 4
  %99 = load float, float addrspace(3)* @_ZZ10rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0, align 4
  %100 = shl i32 %8, 2
  br label %102

101:                                              ; preds = %145, %90
  ret void

102:                                              ; preds = %97, %145
  %103 = phi i32 [ 0, %97 ], [ %146, %145 ]
  %104 = add i32 %103, %16
  %105 = add i32 %104, 4
  %106 = icmp ugt i32 %105, %91
  br i1 %106, label %124, label %107

107:                                              ; preds = %102, %107
  %108 = phi i32 [ %122, %107 ], [ 0, %102 ]
  %109 = add nuw nsw i32 %108, %103
  %110 = mul i32 %109, %98
  %111 = zext i32 %110 to i64
  %112 = getelementptr inbounds half, half addrspace(1)* %24, i64 %111
  %113 = load half, half addrspace(1)* %112, align 2, !tbaa !225, !alias.scope !298, !noalias !299
  %114 = zext i32 %109 to i64
  %115 = getelementptr inbounds half, half addrspace(1)* %19, i64 %114
  %116 = load half, half addrspace(1)* %115, align 2, !tbaa !225, !alias.scope !291, !noalias !292
  %117 = fpext half %116 to float
  %118 = fmul float %99, %117
  %119 = fptrunc float %118 to half
  %120 = fmul half %113, %119
  %121 = getelementptr inbounds half, half addrspace(1)* %95, i64 %114
  store half %120, half addrspace(1)* %121, align 2, !tbaa !225, !alias.scope !300, !noalias !301
  %122 = add nuw nsw i32 %108, 1
  %123 = icmp eq i32 %122, 4
  br i1 %123, label %145, label %107, !llvm.loop !302

124:                                              ; preds = %102, %142
  %125 = phi i32 [ %143, %142 ], [ 0, %102 ]
  %126 = add i32 %125, %104
  %127 = icmp ult i32 %126, %91
  br i1 %127, label %128, label %142

128:                                              ; preds = %124
  %129 = add nuw nsw i32 %125, %103
  %130 = mul i32 %129, %98
  %131 = zext i32 %130 to i64
  %132 = getelementptr inbounds half, half addrspace(1)* %24, i64 %131
  %133 = load half, half addrspace(1)* %132, align 2, !tbaa !225, !alias.scope !298, !noalias !299
  %134 = zext i32 %129 to i64
  %135 = getelementptr inbounds half, half addrspace(1)* %19, i64 %134
  %136 = load half, half addrspace(1)* %135, align 2, !tbaa !225, !alias.scope !291, !noalias !292
  %137 = fpext half %136 to float
  %138 = fmul float %99, %137
  %139 = fptrunc float %138 to half
  %140 = fmul half %133, %139
  %141 = getelementptr inbounds half, half addrspace(1)* %95, i64 %134
  store half %140, half addrspace(1)* %141, align 2, !tbaa !225, !alias.scope !300, !noalias !301
  br label %142

142:                                              ; preds = %124, %128
  %143 = add nuw nsw i32 %125, 1
  %144 = icmp eq i32 %143, 4
  br i1 %144, label %145, label %124, !llvm.loop !303

145:                                              ; preds = %107, %142
  %146 = add i32 %103, %100
  %147 = icmp ult i32 %146, %91
  br i1 %147, label %102, label %101, !llvm.loop !304
}

; Function Attrs: convergent mustprogress nounwind
define void @vjp_rms_loopedfloat16(half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, half addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %2, half addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %3, half addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %4, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %6, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %7, i32 noundef %8, i32 noundef %9, i32 noundef %10, i32 noundef %11, i32 noundef %12) local_unnamed_addr #0 {
  %14 = zext i32 %8 to i64
  %15 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !305, !noalias !308
  %16 = zext i32 %15 to i64
  %17 = mul nuw i64 %16, %14
  %18 = shl i32 %9, 2
  %19 = zext i32 %18 to i64
  %20 = add nuw i64 %17, %19
  %21 = getelementptr inbounds half, half addrspace(1)* %0, i64 %20
  %22 = getelementptr inbounds half, half addrspace(1)* %2, i64 %20
  %23 = load i32, i32 addrspace(2)* %7, align 4, !tbaa !84, !alias.scope !316, !noalias !317
  %24 = shl i32 %9, 2
  %25 = mul i32 %24, %23
  %26 = zext i32 %25 to i64
  %27 = getelementptr inbounds half, half addrspace(1)* %1, i64 %26
  %28 = icmp eq i32 %15, 0
  br i1 %28, label %31, label %29

29:                                               ; preds = %13
  %30 = shl i32 %10, 2
  br label %37

31:                                               ; preds = %94, %13
  %32 = phi float [ 0.000000e+00, %13 ], [ %95, %94 ]
  %33 = phi float [ 0.000000e+00, %13 ], [ %96, %94 ]
  %34 = tail call float @air.simd_sum.f32(float %33) #8
  %35 = tail call float @air.simd_sum.f32(float %32) #8
  %36 = icmp eq i32 %12, 0
  br i1 %36, label %99, label %103

37:                                               ; preds = %29, %94
  %38 = phi float [ 0.000000e+00, %29 ], [ %96, %94 ]
  %39 = phi float [ 0.000000e+00, %29 ], [ %95, %94 ]
  %40 = phi i32 [ 0, %29 ], [ %97, %94 ]
  %41 = add i32 %40, %18
  %42 = add i32 %41, 4
  %43 = icmp ugt i32 %42, %15
  br i1 %43, label %66, label %44

44:                                               ; preds = %37, %44
  %45 = phi float [ %61, %44 ], [ %38, %37 ]
  %46 = phi float [ %63, %44 ], [ %39, %37 ]
  %47 = phi i32 [ %64, %44 ], [ 0, %37 ]
  %48 = add nuw nsw i32 %47, %40
  %49 = zext i32 %48 to i64
  %50 = getelementptr inbounds half, half addrspace(1)* %21, i64 %49
  %51 = load half, half addrspace(1)* %50, align 2, !tbaa !225, !alias.scope !318, !noalias !319
  %52 = fpext half %51 to float
  %53 = mul i32 %48, %23
  %54 = zext i32 %53 to i64
  %55 = getelementptr inbounds half, half addrspace(1)* %27, i64 %54
  %56 = load half, half addrspace(1)* %55, align 2, !tbaa !225, !alias.scope !320, !noalias !321
  %57 = fpext half %56 to float
  %58 = getelementptr inbounds half, half addrspace(1)* %22, i64 %49
  %59 = load half, half addrspace(1)* %58, align 2, !tbaa !225, !alias.scope !322, !noalias !323
  %60 = fpext half %59 to float
  %61 = tail call float @llvm.fmuladd.f32(float %52, float %52, float %45)
  %62 = fmul float %52, %57
  %63 = tail call float @llvm.fmuladd.f32(float %62, float %60, float %46)
  %64 = add nuw nsw i32 %47, 1
  %65 = icmp eq i32 %64, 4
  br i1 %65, label %94, label %44, !llvm.loop !324

66:                                               ; preds = %37, %89
  %67 = phi float [ %91, %89 ], [ %38, %37 ]
  %68 = phi float [ %90, %89 ], [ %39, %37 ]
  %69 = phi i32 [ %92, %89 ], [ 0, %37 ]
  %70 = add i32 %69, %41
  %71 = icmp ult i32 %70, %15
  br i1 %71, label %72, label %89

72:                                               ; preds = %66
  %73 = add nuw nsw i32 %69, %40
  %74 = zext i32 %73 to i64
  %75 = getelementptr inbounds half, half addrspace(1)* %21, i64 %74
  %76 = load half, half addrspace(1)* %75, align 2, !tbaa !225, !alias.scope !318, !noalias !319
  %77 = fpext half %76 to float
  %78 = mul i32 %73, %23
  %79 = zext i32 %78 to i64
  %80 = getelementptr inbounds half, half addrspace(1)* %27, i64 %79
  %81 = load half, half addrspace(1)* %80, align 2, !tbaa !225, !alias.scope !320, !noalias !321
  %82 = fpext half %81 to float
  %83 = getelementptr inbounds half, half addrspace(1)* %22, i64 %74
  %84 = load half, half addrspace(1)* %83, align 2, !tbaa !225, !alias.scope !322, !noalias !323
  %85 = fpext half %84 to float
  %86 = tail call float @llvm.fmuladd.f32(float %77, float %77, float %67)
  %87 = fmul float %77, %82
  %88 = tail call float @llvm.fmuladd.f32(float %87, float %85, float %68)
  br label %89

89:                                               ; preds = %66, %72
  %90 = phi float [ %88, %72 ], [ %68, %66 ]
  %91 = phi float [ %86, %72 ], [ %67, %66 ]
  %92 = add nuw nsw i32 %69, 1
  %93 = icmp eq i32 %92, 4
  br i1 %93, label %94, label %66, !llvm.loop !325

94:                                               ; preds = %44, %89
  %95 = phi float [ %90, %89 ], [ %63, %44 ]
  %96 = phi float [ %91, %89 ], [ %61, %44 ]
  %97 = add i32 %40, %30
  %98 = icmp ult i32 %97, %15
  br i1 %98, label %37, label %31, !llvm.loop !326

99:                                               ; preds = %31
  %100 = zext i32 %11 to i64
  %101 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %100
  %102 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %100
  store float 0.000000e+00, float addrspace(3)* %102, align 4, !tbaa !99
  store float 0.000000e+00, float addrspace(3)* %101, align 4, !tbaa !99
  br label %103

103:                                              ; preds = %99, %31
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %104 = icmp eq i32 %11, 0
  br i1 %104, label %105, label %109

105:                                              ; preds = %103
  %106 = zext i32 %12 to i64
  %107 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %106
  %108 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %106
  store float %34, float addrspace(3)* %108, align 4, !tbaa !99
  store float %35, float addrspace(3)* %107, align 4, !tbaa !99
  br label %109

109:                                              ; preds = %105, %103
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %36, label %110, label %126

110:                                              ; preds = %109
  %111 = zext i32 %11 to i64
  %112 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %111
  %113 = load float, float addrspace(3)* %112, align 4, !tbaa !99
  %114 = tail call float @air.simd_sum.f32(float %113) #8
  %115 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %111
  %116 = load float, float addrspace(3)* %115, align 4, !tbaa !99
  %117 = tail call float @air.simd_sum.f32(float %116) #8
  br i1 %104, label %118, label %126

118:                                              ; preds = %110
  %119 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !305, !noalias !308
  %120 = tail call float @air.convert.f.f32.u.i32(i32 %119) #9
  %121 = fdiv float %117, %120
  store float %121, float addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0, align 4, !tbaa !99
  %122 = fdiv float %114, %120
  %123 = load float, float addrspace(2)* %5, align 4, !tbaa !99, !alias.scope !327, !noalias !328
  %124 = fadd float %122, %123
  %125 = tail call float @air.rsqrt.f32(float %124) #9
  store float %125, float addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0, align 4, !tbaa !99
  br label %126

126:                                              ; preds = %110, %118, %109
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %127 = load float, float addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0, align 4, !tbaa !99
  %128 = fmul float %127, %127
  %129 = fmul float %127, %128
  %130 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !305, !noalias !308
  %131 = zext i32 %130 to i64
  %132 = mul nuw i64 %131, %14
  %133 = add i64 %132, %19
  %134 = getelementptr inbounds half, half addrspace(1)* %3, i64 %133
  %135 = getelementptr inbounds half, half addrspace(1)* %4, i64 %133
  %136 = icmp eq i32 %130, 0
  br i1 %136, label %144, label %137

137:                                              ; preds = %126
  %138 = load float, float addrspace(3)* @_ZZ14vjp_rms_loopedIDhLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0, align 4, !tbaa !99
  %139 = load i32, i32 addrspace(2)* %7, align 4
  %140 = fneg float %138
  %141 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1
  %142 = icmp eq i8 %141, 0
  %143 = shl i32 %10, 2
  br label %145

144:                                              ; preds = %211, %126
  ret void

145:                                              ; preds = %137, %211
  %146 = phi i32 [ 0, %137 ], [ %212, %211 ]
  %147 = add i32 %146, %18
  %148 = add i32 %147, 4
  %149 = icmp ugt i32 %148, %130
  br i1 %149, label %179, label %150

150:                                              ; preds = %145, %176
  %151 = phi i32 [ %177, %176 ], [ 0, %145 ]
  %152 = add nuw nsw i32 %151, %146
  %153 = zext i32 %152 to i64
  %154 = getelementptr inbounds half, half addrspace(1)* %21, i64 %153
  %155 = load half, half addrspace(1)* %154, align 2, !tbaa !225, !alias.scope !318, !noalias !319
  %156 = fpext half %155 to float
  %157 = mul i32 %152, %139
  %158 = zext i32 %157 to i64
  %159 = getelementptr inbounds half, half addrspace(1)* %27, i64 %158
  %160 = load half, half addrspace(1)* %159, align 2, !tbaa !225, !alias.scope !320, !noalias !321
  %161 = fpext half %160 to float
  %162 = getelementptr inbounds half, half addrspace(1)* %22, i64 %153
  %163 = load half, half addrspace(1)* %162, align 2, !tbaa !225, !alias.scope !322, !noalias !323
  %164 = fpext half %163 to float
  %165 = fmul float %161, %164
  %166 = fmul float %140, %156
  %167 = fmul float %129, %166
  %168 = tail call float @llvm.fmuladd.f32(float %165, float %127, float %167)
  %169 = fptrunc float %168 to half
  %170 = getelementptr inbounds half, half addrspace(1)* %134, i64 %153
  store half %169, half addrspace(1)* %170, align 2, !tbaa !225, !alias.scope !329, !noalias !330
  br i1 %142, label %176, label %171

171:                                              ; preds = %150
  %172 = getelementptr inbounds half, half addrspace(1)* %135, i64 %153
  %173 = fmul float %156, %164
  %174 = fmul float %127, %173
  %175 = fptrunc float %174 to half
  store half %175, half addrspace(1)* %172, align 2, !tbaa !225, !alias.scope !331, !noalias !332
  br label %176

176:                                              ; preds = %171, %150
  %177 = add nuw nsw i32 %151, 1
  %178 = icmp eq i32 %177, 4
  br i1 %178, label %211, label %150, !llvm.loop !333

179:                                              ; preds = %145, %208
  %180 = phi i32 [ %209, %208 ], [ 0, %145 ]
  %181 = add i32 %180, %147
  %182 = icmp ult i32 %181, %130
  br i1 %182, label %183, label %208

183:                                              ; preds = %179
  %184 = add nuw nsw i32 %180, %146
  %185 = zext i32 %184 to i64
  %186 = getelementptr inbounds half, half addrspace(1)* %21, i64 %185
  %187 = load half, half addrspace(1)* %186, align 2, !tbaa !225, !alias.scope !318, !noalias !319
  %188 = fpext half %187 to float
  %189 = mul i32 %184, %139
  %190 = zext i32 %189 to i64
  %191 = getelementptr inbounds half, half addrspace(1)* %27, i64 %190
  %192 = load half, half addrspace(1)* %191, align 2, !tbaa !225, !alias.scope !320, !noalias !321
  %193 = fpext half %192 to float
  %194 = getelementptr inbounds half, half addrspace(1)* %22, i64 %185
  %195 = load half, half addrspace(1)* %194, align 2, !tbaa !225, !alias.scope !322, !noalias !323
  %196 = fpext half %195 to float
  %197 = fmul float %193, %196
  %198 = fmul float %140, %188
  %199 = fmul float %129, %198
  %200 = tail call float @llvm.fmuladd.f32(float %197, float %127, float %199)
  %201 = fptrunc float %200 to half
  %202 = getelementptr inbounds half, half addrspace(1)* %134, i64 %185
  store half %201, half addrspace(1)* %202, align 2, !tbaa !225, !alias.scope !329, !noalias !330
  br i1 %142, label %208, label %203

203:                                              ; preds = %183
  %204 = getelementptr inbounds half, half addrspace(1)* %135, i64 %185
  %205 = fmul float %188, %196
  %206 = fmul float %127, %205
  %207 = fptrunc float %206 to half
  store half %207, half addrspace(1)* %204, align 2, !tbaa !225, !alias.scope !331, !noalias !332
  br label %208

208:                                              ; preds = %183, %203, %179
  %209 = add nuw nsw i32 %180, 1
  %210 = icmp eq i32 %209, 4
  br i1 %210, label %211, label %179, !llvm.loop !334

211:                                              ; preds = %176, %208
  %212 = add i32 %146, %143
  %213 = icmp ult i32 %212, %130
  br i1 %213, label %145, label %144, !llvm.loop !335
}

; Function Attrs: convergent mustprogress nounwind
define void @rmsbfloat16(bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, bfloat addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %2, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %3, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %4, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9) local_unnamed_addr #0 {
  %11 = alloca [4 x float], align 4
  %12 = bitcast [4 x float]* %11 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %12) #7
  %13 = zext i32 %6 to i64
  %14 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !336, !noalias !339
  %15 = zext i32 %14 to i64
  %16 = mul nuw i64 %15, %13
  %17 = shl i32 %7, 2
  %18 = zext i32 %17 to i64
  %19 = add nuw i64 %16, %18
  %20 = getelementptr inbounds bfloat, bfloat addrspace(1)* %0, i64 %19
  %21 = load i32, i32 addrspace(2)* %5, align 4, !tbaa !84, !alias.scope !345, !noalias !346
  %22 = shl i32 %7, 2
  %23 = mul i32 %22, %21
  %24 = zext i32 %23 to i64
  %25 = getelementptr inbounds bfloat, bfloat addrspace(1)* %1, i64 %24
  %26 = add i32 %17, 4
  %27 = icmp ugt i32 %26, %14
  br i1 %27, label %39, label %28

28:                                               ; preds = %10, %28
  %29 = phi i32 [ %37, %28 ], [ 0, %10 ]
  %30 = phi float [ %36, %28 ], [ 0.000000e+00, %10 ]
  %31 = zext i32 %29 to i64
  %32 = getelementptr inbounds bfloat, bfloat addrspace(1)* %20, i64 %31
  %33 = load bfloat, bfloat addrspace(1)* %32, align 2, !tbaa !347, !alias.scope !349, !noalias !350
  %34 = fpext bfloat %33 to float
  %35 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %31
  store float %34, float* %35, align 4, !tbaa !99
  %36 = tail call float @llvm.fmuladd.f32(float %34, float %34, float %30)
  %37 = add nuw nsw i32 %29, 1
  %38 = icmp eq i32 %37, 4
  br i1 %38, label %55, label %28, !llvm.loop !351

39:                                               ; preds = %10, %49
  %40 = phi i32 [ %53, %49 ], [ 0, %10 ]
  %41 = phi float [ %52, %49 ], [ 0.000000e+00, %10 ]
  %42 = add nuw nsw i32 %40, %17
  %43 = icmp ult i32 %42, %14
  %44 = zext i32 %40 to i64
  br i1 %43, label %45, label %49

45:                                               ; preds = %39
  %46 = getelementptr inbounds bfloat, bfloat addrspace(1)* %20, i64 %44
  %47 = load bfloat, bfloat addrspace(1)* %46, align 2, !tbaa !347, !alias.scope !349, !noalias !350
  %48 = fpext bfloat %47 to float
  br label %49

49:                                               ; preds = %39, %45
  %50 = phi float [ %48, %45 ], [ 0.000000e+00, %39 ]
  %51 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %44
  store float %50, float* %51, align 4, !tbaa !99
  %52 = tail call float @llvm.fmuladd.f32(float %50, float %50, float %41)
  %53 = add nuw nsw i32 %40, 1
  %54 = icmp eq i32 %53, 4
  br i1 %54, label %55, label %39, !llvm.loop !352

55:                                               ; preds = %28, %49
  %56 = phi float [ %52, %49 ], [ %36, %28 ]
  %57 = tail call float @air.simd_sum.f32(float %56) #8
  %58 = icmp eq i32 %9, 0
  br i1 %58, label %59, label %62

59:                                               ; preds = %55
  %60 = zext i32 %8 to i64
  %61 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %60
  store float 0.000000e+00, float addrspace(3)* %61, align 4, !tbaa !99
  br label %62

62:                                               ; preds = %59, %55
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %63 = icmp eq i32 %8, 0
  br i1 %63, label %64, label %67

64:                                               ; preds = %62
  %65 = zext i32 %9 to i64
  %66 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %65
  store float %57, float addrspace(3)* %66, align 4, !tbaa !99
  br label %67

67:                                               ; preds = %64, %62
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %58, label %68, label %80

68:                                               ; preds = %67
  %69 = zext i32 %8 to i64
  %70 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums, i64 0, i64 %69
  %71 = load float, float addrspace(3)* %70, align 4, !tbaa !99
  %72 = tail call float @air.simd_sum.f32(float %71) #8
  br i1 %63, label %73, label %80

73:                                               ; preds = %68
  %74 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !336, !noalias !339
  %75 = tail call float @air.convert.f.f32.u.i32(i32 %74) #9
  %76 = fdiv float %72, %75
  %77 = load float, float addrspace(2)* %3, align 4, !tbaa !99, !alias.scope !353, !noalias !354
  %78 = fadd float %76, %77
  %79 = tail call float @air.rsqrt.f32(float %78) #9
  store float %79, float addrspace(3)* @_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0, align 4, !tbaa !99
  br label %80

80:                                               ; preds = %68, %73, %67
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %81 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !336, !noalias !339
  %82 = zext i32 %81 to i64
  %83 = mul nuw i64 %82, %13
  %84 = add i64 %83, %18
  %85 = getelementptr inbounds bfloat, bfloat addrspace(1)* %2, i64 %84
  %86 = icmp ugt i32 %26, %81
  %87 = load i32, i32 addrspace(2)* %5, align 4
  %88 = load float, float addrspace(3)* @_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0, align 4
  br i1 %86, label %104, label %89

89:                                               ; preds = %80, %89
  %90 = phi i32 [ %102, %89 ], [ 0, %80 ]
  %91 = mul i32 %90, %87
  %92 = zext i32 %91 to i64
  %93 = getelementptr inbounds bfloat, bfloat addrspace(1)* %25, i64 %92
  %94 = load bfloat, bfloat addrspace(1)* %93, align 2, !tbaa !347, !alias.scope !355, !noalias !356
  %95 = zext i32 %90 to i64
  %96 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %95
  %97 = load float, float* %96, align 4, !tbaa !99
  %98 = fmul float %88, %97
  %99 = fptrunc float %98 to bfloat
  %100 = fmul bfloat %94, %99
  %101 = getelementptr inbounds bfloat, bfloat addrspace(1)* %85, i64 %95
  store bfloat %100, bfloat addrspace(1)* %101, align 2, !tbaa !347, !alias.scope !357, !noalias !358
  %102 = add nuw nsw i32 %90, 1
  %103 = icmp eq i32 %102, 4
  br i1 %103, label %123, label %89, !llvm.loop !359

104:                                              ; preds = %80, %120
  %105 = phi i32 [ %121, %120 ], [ 0, %80 ]
  %106 = add nuw nsw i32 %105, %17
  %107 = icmp ult i32 %106, %81
  br i1 %107, label %108, label %120

108:                                              ; preds = %104
  %109 = mul i32 %105, %87
  %110 = zext i32 %109 to i64
  %111 = getelementptr inbounds bfloat, bfloat addrspace(1)* %25, i64 %110
  %112 = load bfloat, bfloat addrspace(1)* %111, align 2, !tbaa !347, !alias.scope !355, !noalias !356
  %113 = zext i32 %105 to i64
  %114 = getelementptr inbounds [4 x float], [4 x float]* %11, i64 0, i64 %113
  %115 = load float, float* %114, align 4, !tbaa !99
  %116 = fmul float %88, %115
  %117 = fptrunc float %116 to bfloat
  %118 = fmul bfloat %112, %117
  %119 = getelementptr inbounds bfloat, bfloat addrspace(1)* %85, i64 %113
  store bfloat %118, bfloat addrspace(1)* %119, align 2, !tbaa !347, !alias.scope !357, !noalias !358
  br label %120

120:                                              ; preds = %104, %108
  %121 = add nuw nsw i32 %105, 1
  %122 = icmp eq i32 %121, 4
  br i1 %122, label %123, label %104, !llvm.loop !360

123:                                              ; preds = %89, %120
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %12) #7
  ret void
}

; Function Attrs: convergent mustprogress nounwind
define void @vjp_rmsbfloat16(bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %2, bfloat addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %3, bfloat addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %4, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %6, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %7, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %8, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %9, i32 noundef %10, i32 noundef %11, i32 noundef %12, i32 noundef %13) local_unnamed_addr #0 {
  %15 = alloca [4 x float], align 4
  %16 = alloca [4 x float], align 4
  %17 = alloca [4 x float], align 4
  %18 = alloca [4 x float], align 4
  %19 = load i32, i32 addrspace(2)* %7, align 4, !tbaa !84, !alias.scope !361, !noalias !364
  %20 = shl i32 %11, 2
  %21 = mul i32 %20, %19
  %22 = zext i32 %21 to i64
  %23 = getelementptr inbounds bfloat, bfloat addrspace(1)* %1, i64 %22
  %24 = bitcast [4 x float]* %15 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %24) #7
  %25 = shl i32 %11, 2
  %26 = add i32 %25, 4
  %27 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !374, !noalias !375
  %28 = icmp ugt i32 %26, %27
  br i1 %28, label %40, label %29

29:                                               ; preds = %14, %29
  %30 = phi i32 [ %38, %29 ], [ 0, %14 ]
  %31 = mul i32 %30, %19
  %32 = zext i32 %31 to i64
  %33 = getelementptr inbounds bfloat, bfloat addrspace(1)* %23, i64 %32
  %34 = load bfloat, bfloat addrspace(1)* %33, align 2, !tbaa !347, !alias.scope !376, !noalias !377
  %35 = fpext bfloat %34 to float
  %36 = zext i32 %30 to i64
  %37 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %36
  store float %35, float* %37, align 4, !tbaa !99
  %38 = add nuw nsw i32 %30, 1
  %39 = icmp eq i32 %38, 4
  br i1 %39, label %56, label %29, !llvm.loop !378

40:                                               ; preds = %14, %50
  %41 = phi i32 [ %54, %50 ], [ 0, %14 ]
  %42 = add nuw nsw i32 %41, %25
  %43 = icmp ult i32 %42, %27
  br i1 %43, label %44, label %50

44:                                               ; preds = %40
  %45 = mul i32 %41, %19
  %46 = zext i32 %45 to i64
  %47 = getelementptr inbounds bfloat, bfloat addrspace(1)* %23, i64 %46
  %48 = load bfloat, bfloat addrspace(1)* %47, align 2, !tbaa !347, !alias.scope !376, !noalias !377
  %49 = fpext bfloat %48 to float
  br label %50

50:                                               ; preds = %40, %44
  %51 = phi float [ %49, %44 ], [ 0.000000e+00, %40 ]
  %52 = zext i32 %41 to i64
  %53 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %52
  store float %51, float* %53, align 4, !tbaa !99
  %54 = add nuw nsw i32 %41, 1
  %55 = icmp eq i32 %54, 4
  br i1 %55, label %56, label %40, !llvm.loop !379

56:                                               ; preds = %29, %50
  %57 = bitcast [4 x float]* %16 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %57) #7
  %58 = bitcast [4 x float]* %17 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %58) #7
  %59 = bitcast [4 x float]* %18 to i8*
  call void @llvm.lifetime.start.p0i8(i64 16, i8* nonnull %59) #7
  br label %82

60:                                               ; preds = %82
  %61 = load i32, i32 addrspace(2)* %9, align 4, !tbaa !84, !alias.scope !380, !noalias !381
  %62 = mul i32 %61, %10
  %63 = add i32 %62, %61
  %64 = load i32, i32 addrspace(2)* %8, align 4, !tbaa !84, !alias.scope !382, !noalias !383
  %65 = tail call i32 @llvm.umin.i32(i32 %63, i32 %64)
  %66 = icmp ult i32 %62, %65
  br i1 %66, label %69, label %67

67:                                               ; preds = %60
  %68 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1, !tbaa !137, !range !139
  br label %88

69:                                               ; preds = %60
  %70 = zext i32 %25 to i64
  %71 = icmp eq i32 %13, 0
  %72 = zext i32 %12 to i64
  %73 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx, i64 0, i64 %72
  %74 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2, i64 0, i64 %72
  %75 = icmp eq i32 %12, 0
  %76 = zext i32 %13 to i64
  %77 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE12local_sumgwx, i64 0, i64 %76
  %78 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE11local_sumx2, i64 0, i64 %76
  %79 = getelementptr inbounds bfloat, bfloat addrspace(1)* %0, i64 %70
  %80 = getelementptr inbounds bfloat, bfloat addrspace(1)* %2, i64 %70
  %81 = getelementptr inbounds bfloat, bfloat addrspace(1)* %3, i64 %70
  br label %92

82:                                               ; preds = %56, %82
  %83 = phi i32 [ 0, %56 ], [ %86, %82 ]
  %84 = zext i32 %83 to i64
  %85 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %84
  store float 0.000000e+00, float* %85, align 4, !tbaa !99
  %86 = add nuw nsw i32 %83, 1
  %87 = icmp eq i32 %86, 4
  br i1 %87, label %60, label %82, !llvm.loop !384

88:                                               ; preds = %232, %67
  %89 = phi i32 [ %27, %67 ], [ %174, %232 ]
  %90 = phi i8 [ %68, %67 ], [ %179, %232 ]
  %91 = icmp eq i8 %90, 0
  br i1 %91, label %265, label %235

92:                                               ; preds = %69, %232
  %93 = phi i32 [ %27, %69 ], [ %174, %232 ]
  %94 = phi i32 [ %62, %69 ], [ %233, %232 ]
  %95 = zext i32 %94 to i64
  %96 = zext i32 %93 to i64
  %97 = mul nuw i64 %96, %95
  %98 = getelementptr inbounds bfloat, bfloat addrspace(1)* %79, i64 %97
  %99 = getelementptr inbounds bfloat, bfloat addrspace(1)* %80, i64 %97
  %100 = icmp ugt i32 %26, %93
  br i1 %100, label %121, label %101

101:                                              ; preds = %92, %101
  %102 = phi i32 [ %119, %101 ], [ 0, %92 ]
  %103 = phi float [ %118, %101 ], [ 0.000000e+00, %92 ]
  %104 = phi float [ %114, %101 ], [ 0.000000e+00, %92 ]
  %105 = zext i32 %102 to i64
  %106 = getelementptr inbounds bfloat, bfloat addrspace(1)* %98, i64 %105
  %107 = load bfloat, bfloat addrspace(1)* %106, align 2, !tbaa !347, !alias.scope !385, !noalias !386
  %108 = fpext bfloat %107 to float
  %109 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %105
  store float %108, float* %109, align 4, !tbaa !99
  %110 = getelementptr inbounds bfloat, bfloat addrspace(1)* %99, i64 %105
  %111 = load bfloat, bfloat addrspace(1)* %110, align 2, !tbaa !347, !alias.scope !387, !noalias !388
  %112 = fpext bfloat %111 to float
  %113 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %105
  store float %112, float* %113, align 4, !tbaa !99
  %114 = tail call float @llvm.fmuladd.f32(float %108, float %108, float %104)
  %115 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %105
  %116 = load float, float* %115, align 4, !tbaa !99
  %117 = fmul float %116, %108
  %118 = tail call float @llvm.fmuladd.f32(float %117, float %112, float %103)
  %119 = add nuw nsw i32 %102, 1
  %120 = icmp eq i32 %119, 4
  br i1 %120, label %147, label %101, !llvm.loop !389

121:                                              ; preds = %92, %142
  %122 = phi i32 [ %145, %142 ], [ 0, %92 ]
  %123 = phi float [ %144, %142 ], [ 0.000000e+00, %92 ]
  %124 = phi float [ %143, %142 ], [ 0.000000e+00, %92 ]
  %125 = add nuw nsw i32 %122, %25
  %126 = icmp ult i32 %125, %93
  br i1 %126, label %127, label %142

127:                                              ; preds = %121
  %128 = zext i32 %122 to i64
  %129 = getelementptr inbounds bfloat, bfloat addrspace(1)* %98, i64 %128
  %130 = load bfloat, bfloat addrspace(1)* %129, align 2, !tbaa !347, !alias.scope !385, !noalias !386
  %131 = fpext bfloat %130 to float
  %132 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %128
  store float %131, float* %132, align 4, !tbaa !99
  %133 = getelementptr inbounds bfloat, bfloat addrspace(1)* %99, i64 %128
  %134 = load bfloat, bfloat addrspace(1)* %133, align 2, !tbaa !347, !alias.scope !387, !noalias !388
  %135 = fpext bfloat %134 to float
  %136 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %128
  store float %135, float* %136, align 4, !tbaa !99
  %137 = tail call float @llvm.fmuladd.f32(float %131, float %131, float %124)
  %138 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %128
  %139 = load float, float* %138, align 4, !tbaa !99
  %140 = fmul float %139, %131
  %141 = tail call float @llvm.fmuladd.f32(float %140, float %135, float %123)
  br label %142

142:                                              ; preds = %121, %127
  %143 = phi float [ %137, %127 ], [ %124, %121 ]
  %144 = phi float [ %141, %127 ], [ %123, %121 ]
  %145 = add nuw nsw i32 %122, 1
  %146 = icmp eq i32 %145, 4
  br i1 %146, label %147, label %121, !llvm.loop !390

147:                                              ; preds = %101, %142
  %148 = phi float [ %143, %142 ], [ %114, %101 ]
  %149 = phi float [ %144, %142 ], [ %118, %101 ]
  %150 = tail call float @air.simd_sum.f32(float %148) #8
  %151 = tail call float @air.simd_sum.f32(float %149) #8
  br i1 %71, label %152, label %153

152:                                              ; preds = %147
  store float 0.000000e+00, float addrspace(3)* %74, align 4, !tbaa !99
  store float 0.000000e+00, float addrspace(3)* %73, align 4, !tbaa !99
  br label %153

153:                                              ; preds = %152, %147
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %75, label %154, label %155

154:                                              ; preds = %153
  store float %150, float addrspace(3)* %78, align 4, !tbaa !99
  store float %151, float addrspace(3)* %77, align 4, !tbaa !99
  br label %155

155:                                              ; preds = %154, %153
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %71, label %156, label %169

156:                                              ; preds = %155
  %157 = load float, float addrspace(3)* %74, align 4, !tbaa !99
  %158 = tail call float @air.simd_sum.f32(float %157) #8
  %159 = load float, float addrspace(3)* %73, align 4, !tbaa !99
  %160 = tail call float @air.simd_sum.f32(float %159) #8
  br i1 %75, label %161, label %169

161:                                              ; preds = %156
  %162 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !374, !noalias !375
  %163 = tail call float @air.convert.f.f32.u.i32(i32 %162) #9
  %164 = fdiv float %160, %163
  store float %164, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0, align 4, !tbaa !99
  %165 = fdiv float %158, %163
  %166 = load float, float addrspace(2)* %5, align 4, !tbaa !99, !alias.scope !391, !noalias !392
  %167 = fadd float %165, %166
  %168 = tail call float @air.rsqrt.f32(float %167) #9
  store float %168, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0, align 4, !tbaa !99
  br label %169

169:                                              ; preds = %156, %161, %155
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %170 = load float, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE13local_meangwx.0, align 4, !tbaa !99
  %171 = load float, float addrspace(3)* @_ZZ18vjp_rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_S8_S8_jjjjE16local_normalizer.0, align 4, !tbaa !99
  %172 = fmul float %171, %171
  %173 = fmul float %171, %172
  %174 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !374, !noalias !375
  %175 = zext i32 %174 to i64
  %176 = mul nuw i64 %175, %95
  %177 = getelementptr inbounds bfloat, bfloat addrspace(1)* %81, i64 %176
  %178 = icmp ugt i32 %26, %174
  %179 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1
  %180 = icmp eq i8 %179, 0
  br i1 %178, label %205, label %181

181:                                              ; preds = %169, %202
  %182 = phi i32 [ %203, %202 ], [ 0, %169 ]
  %183 = zext i32 %182 to i64
  %184 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %183
  %185 = load float, float* %184, align 4, !tbaa !99
  %186 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %183
  %187 = load float, float* %186, align 4, !tbaa !99
  %188 = fmul float %185, %187
  %189 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %183
  %190 = load float, float* %189, align 4, !tbaa !99
  %191 = fneg float %190
  %192 = fmul float %170, %191
  %193 = fmul float %173, %192
  %194 = tail call float @llvm.fmuladd.f32(float %188, float %171, float %193)
  %195 = fptrunc float %194 to bfloat
  %196 = getelementptr inbounds bfloat, bfloat addrspace(1)* %177, i64 %183
  store bfloat %195, bfloat addrspace(1)* %196, align 2, !tbaa !347, !alias.scope !393, !noalias !394
  br i1 %180, label %202, label %197

197:                                              ; preds = %181
  %198 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %183
  %199 = fmul float %185, %190
  %200 = load float, float* %198, align 4, !tbaa !99
  %201 = tail call float @llvm.fmuladd.f32(float %199, float %171, float %200)
  store float %201, float* %198, align 4, !tbaa !99
  br label %202

202:                                              ; preds = %181, %197
  %203 = add nuw nsw i32 %182, 1
  %204 = icmp eq i32 %203, 4
  br i1 %204, label %232, label %181, !llvm.loop !395

205:                                              ; preds = %169, %229
  %206 = phi i32 [ %230, %229 ], [ 0, %169 ]
  %207 = add nuw nsw i32 %206, %25
  %208 = icmp ult i32 %207, %174
  br i1 %208, label %209, label %229

209:                                              ; preds = %205
  %210 = zext i32 %206 to i64
  %211 = getelementptr inbounds [4 x float], [4 x float]* %17, i64 0, i64 %210
  %212 = load float, float* %211, align 4, !tbaa !99
  %213 = getelementptr inbounds [4 x float], [4 x float]* %15, i64 0, i64 %210
  %214 = load float, float* %213, align 4, !tbaa !99
  %215 = fmul float %212, %214
  %216 = getelementptr inbounds [4 x float], [4 x float]* %16, i64 0, i64 %210
  %217 = load float, float* %216, align 4, !tbaa !99
  %218 = fneg float %217
  %219 = fmul float %170, %218
  %220 = fmul float %173, %219
  %221 = tail call float @llvm.fmuladd.f32(float %215, float %171, float %220)
  %222 = fptrunc float %221 to bfloat
  %223 = getelementptr inbounds bfloat, bfloat addrspace(1)* %177, i64 %210
  store bfloat %222, bfloat addrspace(1)* %223, align 2, !tbaa !347, !alias.scope !393, !noalias !394
  br i1 %180, label %229, label %224

224:                                              ; preds = %209
  %225 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %210
  %226 = fmul float %212, %217
  %227 = load float, float* %225, align 4, !tbaa !99
  %228 = tail call float @llvm.fmuladd.f32(float %226, float %171, float %227)
  store float %228, float* %225, align 4, !tbaa !99
  br label %229

229:                                              ; preds = %205, %224, %209
  %230 = add nuw nsw i32 %206, 1
  %231 = icmp eq i32 %230, 4
  br i1 %231, label %232, label %205, !llvm.loop !396

232:                                              ; preds = %202, %229
  %233 = add nuw i32 %94, 1
  %234 = icmp eq i32 %233, %65
  br i1 %234, label %88, label %92, !llvm.loop !397

235:                                              ; preds = %88
  %236 = zext i32 %10 to i64
  %237 = zext i32 %89 to i64
  %238 = mul nuw i64 %237, %236
  %239 = zext i32 %25 to i64
  %240 = add nuw i64 %238, %239
  %241 = getelementptr inbounds bfloat, bfloat addrspace(1)* %4, i64 %240
  %242 = icmp ugt i32 %26, %89
  br i1 %242, label %252, label %243

243:                                              ; preds = %235, %243
  %244 = phi i32 [ %250, %243 ], [ 0, %235 ]
  %245 = zext i32 %244 to i64
  %246 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %245
  %247 = load float, float* %246, align 4, !tbaa !99
  %248 = fptrunc float %247 to bfloat
  %249 = getelementptr inbounds bfloat, bfloat addrspace(1)* %241, i64 %245
  store bfloat %248, bfloat addrspace(1)* %249, align 2, !tbaa !347, !alias.scope !398, !noalias !399
  %250 = add nuw nsw i32 %244, 1
  %251 = icmp eq i32 %250, 4
  br i1 %251, label %265, label %243, !llvm.loop !400

252:                                              ; preds = %235, %262
  %253 = phi i32 [ %263, %262 ], [ 0, %235 ]
  %254 = add nuw nsw i32 %253, %25
  %255 = icmp ult i32 %254, %89
  br i1 %255, label %256, label %262

256:                                              ; preds = %252
  %257 = zext i32 %253 to i64
  %258 = getelementptr inbounds bfloat, bfloat addrspace(1)* %241, i64 %257
  %259 = getelementptr inbounds [4 x float], [4 x float]* %18, i64 0, i64 %257
  %260 = load float, float* %259, align 4, !tbaa !99
  %261 = fptrunc float %260 to bfloat
  store bfloat %261, bfloat addrspace(1)* %258, align 2, !tbaa !347, !alias.scope !398, !noalias !399
  br label %262

262:                                              ; preds = %252, %256
  %263 = add nuw nsw i32 %253, 1
  %264 = icmp eq i32 %263, 4
  br i1 %264, label %265, label %252, !llvm.loop !401

265:                                              ; preds = %243, %262, %88
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %59) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %58) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %57) #7
  call void @llvm.lifetime.end.p0i8(i64 16, i8* nonnull %24) #7
  ret void
}

; Function Attrs: convergent mustprogress nounwind
define void @rms_loopedbfloat16(bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, bfloat addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %2, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %3, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %4, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9, i32 noundef %10) local_unnamed_addr #0 {
  %12 = zext i32 %6 to i64
  %13 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !402, !noalias !405
  %14 = zext i32 %13 to i64
  %15 = mul nuw i64 %14, %12
  %16 = shl i32 %7, 2
  %17 = zext i32 %16 to i64
  %18 = add nuw i64 %15, %17
  %19 = getelementptr inbounds bfloat, bfloat addrspace(1)* %0, i64 %18
  %20 = load i32, i32 addrspace(2)* %5, align 4, !tbaa !84, !alias.scope !411, !noalias !412
  %21 = shl i32 %7, 2
  %22 = mul i32 %21, %20
  %23 = zext i32 %22 to i64
  %24 = getelementptr inbounds bfloat, bfloat addrspace(1)* %1, i64 %23
  %25 = icmp eq i32 %13, 0
  br i1 %25, label %28, label %26

26:                                               ; preds = %11
  %27 = shl i32 %8, 2
  br label %32

28:                                               ; preds = %65, %11
  %29 = phi float [ 0.000000e+00, %11 ], [ %66, %65 ]
  %30 = tail call float @air.simd_sum.f32(float %29) #8
  %31 = icmp eq i32 %10, 0
  br i1 %31, label %69, label %72

32:                                               ; preds = %26, %65
  %33 = phi i32 [ 0, %26 ], [ %67, %65 ]
  %34 = phi float [ 0.000000e+00, %26 ], [ %66, %65 ]
  %35 = add i32 %33, %16
  %36 = add i32 %35, 4
  %37 = icmp ugt i32 %36, %13
  br i1 %37, label %49, label %38

38:                                               ; preds = %32, %38
  %39 = phi i32 [ %47, %38 ], [ 0, %32 ]
  %40 = phi float [ %46, %38 ], [ %34, %32 ]
  %41 = add nuw nsw i32 %39, %33
  %42 = zext i32 %41 to i64
  %43 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %42
  %44 = load bfloat, bfloat addrspace(1)* %43, align 2, !tbaa !347, !alias.scope !413, !noalias !414
  %45 = fpext bfloat %44 to float
  %46 = tail call float @llvm.fmuladd.f32(float %45, float %45, float %40)
  %47 = add nuw nsw i32 %39, 1
  %48 = icmp eq i32 %47, 4
  br i1 %48, label %65, label %38, !llvm.loop !415

49:                                               ; preds = %32, %61
  %50 = phi i32 [ %63, %61 ], [ 0, %32 ]
  %51 = phi float [ %62, %61 ], [ %34, %32 ]
  %52 = add i32 %50, %35
  %53 = icmp ult i32 %52, %13
  br i1 %53, label %54, label %61

54:                                               ; preds = %49
  %55 = add nuw nsw i32 %50, %33
  %56 = zext i32 %55 to i64
  %57 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %56
  %58 = load bfloat, bfloat addrspace(1)* %57, align 2, !tbaa !347, !alias.scope !413, !noalias !414
  %59 = fpext bfloat %58 to float
  %60 = tail call float @llvm.fmuladd.f32(float %59, float %59, float %51)
  br label %61

61:                                               ; preds = %49, %54
  %62 = phi float [ %60, %54 ], [ %51, %49 ]
  %63 = add nuw nsw i32 %50, 1
  %64 = icmp eq i32 %63, 4
  br i1 %64, label %65, label %49, !llvm.loop !416

65:                                               ; preds = %38, %61
  %66 = phi float [ %62, %61 ], [ %46, %38 ]
  %67 = add i32 %33, %27
  %68 = icmp ult i32 %67, %13
  br i1 %68, label %32, label %28, !llvm.loop !417

69:                                               ; preds = %28
  %70 = zext i32 %9 to i64
  %71 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %70
  store float 0.000000e+00, float addrspace(3)* %71, align 4, !tbaa !99
  br label %72

72:                                               ; preds = %69, %28
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %73 = icmp eq i32 %9, 0
  br i1 %73, label %74, label %77

74:                                               ; preds = %72
  %75 = zext i32 %10 to i64
  %76 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %75
  store float %30, float addrspace(3)* %76, align 4, !tbaa !99
  br label %77

77:                                               ; preds = %74, %72
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %31, label %78, label %90

78:                                               ; preds = %77
  %79 = zext i32 %9 to i64
  %80 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums, i64 0, i64 %79
  %81 = load float, float addrspace(3)* %80, align 4, !tbaa !99
  %82 = tail call float @air.simd_sum.f32(float %81) #8
  br i1 %73, label %83, label %90

83:                                               ; preds = %78
  %84 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !402, !noalias !405
  %85 = tail call float @air.convert.f.f32.u.i32(i32 %84) #9
  %86 = fdiv float %82, %85
  %87 = load float, float addrspace(2)* %3, align 4, !tbaa !99, !alias.scope !418, !noalias !419
  %88 = fadd float %86, %87
  %89 = tail call float @air.rsqrt.f32(float %88) #9
  store float %89, float addrspace(3)* @_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0, align 4, !tbaa !99
  br label %90

90:                                               ; preds = %78, %83, %77
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %91 = load i32, i32 addrspace(2)* %4, align 4, !tbaa !84, !alias.scope !402, !noalias !405
  %92 = zext i32 %91 to i64
  %93 = mul nuw i64 %92, %12
  %94 = add i64 %93, %17
  %95 = getelementptr inbounds bfloat, bfloat addrspace(1)* %2, i64 %94
  %96 = icmp eq i32 %91, 0
  br i1 %96, label %101, label %97

97:                                               ; preds = %90
  %98 = load i32, i32 addrspace(2)* %5, align 4
  %99 = load float, float addrspace(3)* @_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0, align 4
  %100 = shl i32 %8, 2
  br label %102

101:                                              ; preds = %145, %90
  ret void

102:                                              ; preds = %97, %145
  %103 = phi i32 [ 0, %97 ], [ %146, %145 ]
  %104 = add i32 %103, %16
  %105 = add i32 %104, 4
  %106 = icmp ugt i32 %105, %91
  br i1 %106, label %124, label %107

107:                                              ; preds = %102, %107
  %108 = phi i32 [ %122, %107 ], [ 0, %102 ]
  %109 = add nuw nsw i32 %108, %103
  %110 = mul i32 %109, %98
  %111 = zext i32 %110 to i64
  %112 = getelementptr inbounds bfloat, bfloat addrspace(1)* %24, i64 %111
  %113 = load bfloat, bfloat addrspace(1)* %112, align 2, !tbaa !347, !alias.scope !420, !noalias !421
  %114 = zext i32 %109 to i64
  %115 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %114
  %116 = load bfloat, bfloat addrspace(1)* %115, align 2, !tbaa !347, !alias.scope !413, !noalias !414
  %117 = fpext bfloat %116 to float
  %118 = fmul float %99, %117
  %119 = fptrunc float %118 to bfloat
  %120 = fmul bfloat %113, %119
  %121 = getelementptr inbounds bfloat, bfloat addrspace(1)* %95, i64 %114
  store bfloat %120, bfloat addrspace(1)* %121, align 2, !tbaa !347, !alias.scope !422, !noalias !423
  %122 = add nuw nsw i32 %108, 1
  %123 = icmp eq i32 %122, 4
  br i1 %123, label %145, label %107, !llvm.loop !424

124:                                              ; preds = %102, %142
  %125 = phi i32 [ %143, %142 ], [ 0, %102 ]
  %126 = add i32 %125, %104
  %127 = icmp ult i32 %126, %91
  br i1 %127, label %128, label %142

128:                                              ; preds = %124
  %129 = add nuw nsw i32 %125, %103
  %130 = mul i32 %129, %98
  %131 = zext i32 %130 to i64
  %132 = getelementptr inbounds bfloat, bfloat addrspace(1)* %24, i64 %131
  %133 = load bfloat, bfloat addrspace(1)* %132, align 2, !tbaa !347, !alias.scope !420, !noalias !421
  %134 = zext i32 %129 to i64
  %135 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %134
  %136 = load bfloat, bfloat addrspace(1)* %135, align 2, !tbaa !347, !alias.scope !413, !noalias !414
  %137 = fpext bfloat %136 to float
  %138 = fmul float %99, %137
  %139 = fptrunc float %138 to bfloat
  %140 = fmul bfloat %133, %139
  %141 = getelementptr inbounds bfloat, bfloat addrspace(1)* %95, i64 %134
  store bfloat %140, bfloat addrspace(1)* %141, align 2, !tbaa !347, !alias.scope !422, !noalias !423
  br label %142

142:                                              ; preds = %124, %128
  %143 = add nuw nsw i32 %125, 1
  %144 = icmp eq i32 %143, 4
  br i1 %144, label %145, label %124, !llvm.loop !425

145:                                              ; preds = %107, %142
  %146 = add i32 %103, %100
  %147 = icmp ult i32 %146, %91
  br i1 %147, label %102, label %101, !llvm.loop !426
}

; Function Attrs: convergent mustprogress nounwind
define void @vjp_rms_loopedbfloat16(bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %0, bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %1, bfloat addrspace(1)* nocapture noundef readonly "air-buffer-no-alias" %2, bfloat addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %3, bfloat addrspace(1)* nocapture noundef writeonly "air-buffer-no-alias" %4, float addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %5, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %6, i32 addrspace(2)* nocapture noundef readonly align 4 dereferenceable(4) "air-buffer-no-alias" %7, i32 noundef %8, i32 noundef %9, i32 noundef %10, i32 noundef %11, i32 noundef %12) local_unnamed_addr #0 {
  %14 = zext i32 %8 to i64
  %15 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !427, !noalias !430
  %16 = zext i32 %15 to i64
  %17 = mul nuw i64 %16, %14
  %18 = shl i32 %9, 2
  %19 = zext i32 %18 to i64
  %20 = add nuw i64 %17, %19
  %21 = getelementptr inbounds bfloat, bfloat addrspace(1)* %0, i64 %20
  %22 = getelementptr inbounds bfloat, bfloat addrspace(1)* %2, i64 %20
  %23 = load i32, i32 addrspace(2)* %7, align 4, !tbaa !84, !alias.scope !438, !noalias !439
  %24 = shl i32 %9, 2
  %25 = mul i32 %24, %23
  %26 = zext i32 %25 to i64
  %27 = getelementptr inbounds bfloat, bfloat addrspace(1)* %1, i64 %26
  %28 = icmp eq i32 %15, 0
  br i1 %28, label %31, label %29

29:                                               ; preds = %13
  %30 = shl i32 %10, 2
  br label %37

31:                                               ; preds = %94, %13
  %32 = phi float [ 0.000000e+00, %13 ], [ %95, %94 ]
  %33 = phi float [ 0.000000e+00, %13 ], [ %96, %94 ]
  %34 = tail call float @air.simd_sum.f32(float %33) #8
  %35 = tail call float @air.simd_sum.f32(float %32) #8
  %36 = icmp eq i32 %12, 0
  br i1 %36, label %99, label %103

37:                                               ; preds = %29, %94
  %38 = phi float [ 0.000000e+00, %29 ], [ %96, %94 ]
  %39 = phi float [ 0.000000e+00, %29 ], [ %95, %94 ]
  %40 = phi i32 [ 0, %29 ], [ %97, %94 ]
  %41 = add i32 %40, %18
  %42 = add i32 %41, 4
  %43 = icmp ugt i32 %42, %15
  br i1 %43, label %66, label %44

44:                                               ; preds = %37, %44
  %45 = phi float [ %61, %44 ], [ %38, %37 ]
  %46 = phi float [ %63, %44 ], [ %39, %37 ]
  %47 = phi i32 [ %64, %44 ], [ 0, %37 ]
  %48 = add nuw nsw i32 %47, %40
  %49 = zext i32 %48 to i64
  %50 = getelementptr inbounds bfloat, bfloat addrspace(1)* %21, i64 %49
  %51 = load bfloat, bfloat addrspace(1)* %50, align 2, !tbaa !347, !alias.scope !440, !noalias !441
  %52 = fpext bfloat %51 to float
  %53 = mul i32 %48, %23
  %54 = zext i32 %53 to i64
  %55 = getelementptr inbounds bfloat, bfloat addrspace(1)* %27, i64 %54
  %56 = load bfloat, bfloat addrspace(1)* %55, align 2, !tbaa !347, !alias.scope !442, !noalias !443
  %57 = fpext bfloat %56 to float
  %58 = getelementptr inbounds bfloat, bfloat addrspace(1)* %22, i64 %49
  %59 = load bfloat, bfloat addrspace(1)* %58, align 2, !tbaa !347, !alias.scope !444, !noalias !445
  %60 = fpext bfloat %59 to float
  %61 = tail call float @llvm.fmuladd.f32(float %52, float %52, float %45)
  %62 = fmul float %52, %57
  %63 = tail call float @llvm.fmuladd.f32(float %62, float %60, float %46)
  %64 = add nuw nsw i32 %47, 1
  %65 = icmp eq i32 %64, 4
  br i1 %65, label %94, label %44, !llvm.loop !446

66:                                               ; preds = %37, %89
  %67 = phi float [ %91, %89 ], [ %38, %37 ]
  %68 = phi float [ %90, %89 ], [ %39, %37 ]
  %69 = phi i32 [ %92, %89 ], [ 0, %37 ]
  %70 = add i32 %69, %41
  %71 = icmp ult i32 %70, %15
  br i1 %71, label %72, label %89

72:                                               ; preds = %66
  %73 = add nuw nsw i32 %69, %40
  %74 = zext i32 %73 to i64
  %75 = getelementptr inbounds bfloat, bfloat addrspace(1)* %21, i64 %74
  %76 = load bfloat, bfloat addrspace(1)* %75, align 2, !tbaa !347, !alias.scope !440, !noalias !441
  %77 = fpext bfloat %76 to float
  %78 = mul i32 %73, %23
  %79 = zext i32 %78 to i64
  %80 = getelementptr inbounds bfloat, bfloat addrspace(1)* %27, i64 %79
  %81 = load bfloat, bfloat addrspace(1)* %80, align 2, !tbaa !347, !alias.scope !442, !noalias !443
  %82 = fpext bfloat %81 to float
  %83 = getelementptr inbounds bfloat, bfloat addrspace(1)* %22, i64 %74
  %84 = load bfloat, bfloat addrspace(1)* %83, align 2, !tbaa !347, !alias.scope !444, !noalias !445
  %85 = fpext bfloat %84 to float
  %86 = tail call float @llvm.fmuladd.f32(float %77, float %77, float %67)
  %87 = fmul float %77, %82
  %88 = tail call float @llvm.fmuladd.f32(float %87, float %85, float %68)
  br label %89

89:                                               ; preds = %66, %72
  %90 = phi float [ %88, %72 ], [ %68, %66 ]
  %91 = phi float [ %86, %72 ], [ %67, %66 ]
  %92 = add nuw nsw i32 %69, 1
  %93 = icmp eq i32 %92, 4
  br i1 %93, label %94, label %66, !llvm.loop !447

94:                                               ; preds = %44, %89
  %95 = phi float [ %90, %89 ], [ %63, %44 ]
  %96 = phi float [ %91, %89 ], [ %61, %44 ]
  %97 = add i32 %40, %30
  %98 = icmp ult i32 %97, %15
  br i1 %98, label %37, label %31, !llvm.loop !448

99:                                               ; preds = %31
  %100 = zext i32 %11 to i64
  %101 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %100
  %102 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %100
  store float 0.000000e+00, float addrspace(3)* %102, align 4, !tbaa !99
  store float 0.000000e+00, float addrspace(3)* %101, align 4, !tbaa !99
  br label %103

103:                                              ; preds = %99, %31
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %104 = icmp eq i32 %11, 0
  br i1 %104, label %105, label %109

105:                                              ; preds = %103
  %106 = zext i32 %12 to i64
  %107 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %106
  %108 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %106
  store float %34, float addrspace(3)* %108, align 4, !tbaa !99
  store float %35, float addrspace(3)* %107, align 4, !tbaa !99
  br label %109

109:                                              ; preds = %105, %103
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  br i1 %36, label %110, label %126

110:                                              ; preds = %109
  %111 = zext i32 %11 to i64
  %112 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE11local_sumx2, i64 0, i64 %111
  %113 = load float, float addrspace(3)* %112, align 4, !tbaa !99
  %114 = tail call float @air.simd_sum.f32(float %113) #8
  %115 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE12local_sumgwx, i64 0, i64 %111
  %116 = load float, float addrspace(3)* %115, align 4, !tbaa !99
  %117 = tail call float @air.simd_sum.f32(float %116) #8
  br i1 %104, label %118, label %126

118:                                              ; preds = %110
  %119 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !427, !noalias !430
  %120 = tail call float @air.convert.f.f32.u.i32(i32 %119) #9
  %121 = fdiv float %117, %120
  store float %121, float addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0, align 4, !tbaa !99
  %122 = fdiv float %114, %120
  %123 = load float, float addrspace(2)* %5, align 4, !tbaa !99, !alias.scope !449, !noalias !450
  %124 = fadd float %122, %123
  %125 = tail call float @air.rsqrt.f32(float %124) #9
  store float %125, float addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0, align 4, !tbaa !99
  br label %126

126:                                              ; preds = %110, %118, %109
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #8
  %127 = load float, float addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE16local_normalizer.0, align 4, !tbaa !99
  %128 = fmul float %127, %127
  %129 = fmul float %127, %128
  %130 = load i32, i32 addrspace(2)* %6, align 4, !tbaa !84, !alias.scope !427, !noalias !430
  %131 = zext i32 %130 to i64
  %132 = mul nuw i64 %131, %14
  %133 = add i64 %132, %19
  %134 = getelementptr inbounds bfloat, bfloat addrspace(1)* %3, i64 %133
  %135 = getelementptr inbounds bfloat, bfloat addrspace(1)* %4, i64 %133
  %136 = icmp eq i32 %130, 0
  br i1 %136, label %144, label %137

137:                                              ; preds = %126
  %138 = load float, float addrspace(3)* @_ZZ14vjp_rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_S2_PU9MTLdeviceS0_S4_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE13local_meangwx.0, align 4, !tbaa !99
  %139 = load i32, i32 addrspace(2)* %7, align 4
  %140 = fneg float %138
  %141 = load i8, i8 addrspace(2)* @_ZL5has_w, align 1
  %142 = icmp eq i8 %141, 0
  %143 = shl i32 %10, 2
  br label %145

144:                                              ; preds = %211, %126
  ret void

145:                                              ; preds = %137, %211
  %146 = phi i32 [ 0, %137 ], [ %212, %211 ]
  %147 = add i32 %146, %18
  %148 = add i32 %147, 4
  %149 = icmp ugt i32 %148, %130
  br i1 %149, label %179, label %150

150:                                              ; preds = %145, %176
  %151 = phi i32 [ %177, %176 ], [ 0, %145 ]
  %152 = add nuw nsw i32 %151, %146
  %153 = zext i32 %152 to i64
  %154 = getelementptr inbounds bfloat, bfloat addrspace(1)* %21, i64 %153
  %155 = load bfloat, bfloat addrspace(1)* %154, align 2, !tbaa !347, !alias.scope !440, !noalias !441
  %156 = fpext bfloat %155 to float
  %157 = mul i32 %152, %139
  %158 = zext i32 %157 to i64
  %159 = getelementptr inbounds bfloat, bfloat addrspace(1)* %27, i64 %158
  %160 = load bfloat, bfloat addrspace(1)* %159, align 2, !tbaa !347, !alias.scope !442, !noalias !443
  %161 = fpext bfloat %160 to float
  %162 = getelementptr inbounds bfloat, bfloat addrspace(1)* %22, i64 %153
  %163 = load bfloat, bfloat addrspace(1)* %162, align 2, !tbaa !347, !alias.scope !444, !noalias !445
  %164 = fpext bfloat %163 to float
  %165 = fmul float %161, %164
  %166 = fmul float %140, %156
  %167 = fmul float %129, %166
  %168 = tail call float @llvm.fmuladd.f32(float %165, float %127, float %167)
  %169 = fptrunc float %168 to bfloat
  %170 = getelementptr inbounds bfloat, bfloat addrspace(1)* %134, i64 %153
  store bfloat %169, bfloat addrspace(1)* %170, align 2, !tbaa !347, !alias.scope !451, !noalias !452
  br i1 %142, label %176, label %171

171:                                              ; preds = %150
  %172 = getelementptr inbounds bfloat, bfloat addrspace(1)* %135, i64 %153
  %173 = fmul float %156, %164
  %174 = fmul float %127, %173
  %175 = fptrunc float %174 to bfloat
  store bfloat %175, bfloat addrspace(1)* %172, align 2, !tbaa !347, !alias.scope !453, !noalias !454
  br label %176

176:                                              ; preds = %171, %150
  %177 = add nuw nsw i32 %151, 1
  %178 = icmp eq i32 %177, 4
  br i1 %178, label %211, label %150, !llvm.loop !455

179:                                              ; preds = %145, %208
  %180 = phi i32 [ %209, %208 ], [ 0, %145 ]
  %181 = add i32 %180, %147
  %182 = icmp ult i32 %181, %130
  br i1 %182, label %183, label %208

183:                                              ; preds = %179
  %184 = add nuw nsw i32 %180, %146
  %185 = zext i32 %184 to i64
  %186 = getelementptr inbounds bfloat, bfloat addrspace(1)* %21, i64 %185
  %187 = load bfloat, bfloat addrspace(1)* %186, align 2, !tbaa !347, !alias.scope !440, !noalias !441
  %188 = fpext bfloat %187 to float
  %189 = mul i32 %184, %139
  %190 = zext i32 %189 to i64
  %191 = getelementptr inbounds bfloat, bfloat addrspace(1)* %27, i64 %190
  %192 = load bfloat, bfloat addrspace(1)* %191, align 2, !tbaa !347, !alias.scope !442, !noalias !443
  %193 = fpext bfloat %192 to float
  %194 = getelementptr inbounds bfloat, bfloat addrspace(1)* %22, i64 %185
  %195 = load bfloat, bfloat addrspace(1)* %194, align 2, !tbaa !347, !alias.scope !444, !noalias !445
  %196 = fpext bfloat %195 to float
  %197 = fmul float %193, %196
  %198 = fmul float %140, %188
  %199 = fmul float %129, %198
  %200 = tail call float @llvm.fmuladd.f32(float %197, float %127, float %199)
  %201 = fptrunc float %200 to bfloat
  %202 = getelementptr inbounds bfloat, bfloat addrspace(1)* %134, i64 %185
  store bfloat %201, bfloat addrspace(1)* %202, align 2, !tbaa !347, !alias.scope !451, !noalias !452
  br i1 %142, label %208, label %203

203:                                              ; preds = %183
  %204 = getelementptr inbounds bfloat, bfloat addrspace(1)* %135, i64 %185
  %205 = fmul float %188, %196
  %206 = fmul float %127, %205
  %207 = fptrunc float %206 to bfloat
  store bfloat %207, bfloat addrspace(1)* %204, align 2, !tbaa !347, !alias.scope !453, !noalias !454
  br label %208

208:                                              ; preds = %183, %203, %179
  %209 = add nuw nsw i32 %180, 1
  %210 = icmp eq i32 %209, 4
  br i1 %210, label %211, label %179, !llvm.loop !456

211:                                              ; preds = %176, %208
  %212 = add i32 %146, %143
  %213 = icmp ult i32 %212, %130
  br i1 %213, label %145, label %144, !llvm.loop !457
}

; Function Attrs: convergent mustprogress nounwind willreturn
declare void @air.wg.barrier(i32, i32, i32) local_unnamed_addr #4

; Function Attrs: mustprogress nofree nosync nounwind readnone willreturn
declare float @air.rsqrt.f32(float) local_unnamed_addr #3

; Function Attrs: convergent mustprogress nounwind willreturn
declare float @air.simd_sum.f32(float) local_unnamed_addr #4

; Function Attrs: mustprogress nofree norecurse nosync nounwind willreturn writeonly
define internal void @_GLOBAL__sub_I_rms_norm.metal() #5 section "air.static_init" {
  %1 = load i8, i8 addrspace(2)* @_Z5has_w.MTL_FC_INIT_20_b, align 1, !tbaa !137, !range !139
  store i8 %1, i8 addrspace(2)* @_ZL5has_w, align 1, !tbaa !137
  ret void
}

; Function Attrs: nocallback nofree nosync nounwind readnone speculatable willreturn
declare i32 @llvm.umin.i32(i32, i32) #6

attributes #0 = { convergent mustprogress nounwind "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" }
attributes #1 = { argmemonly mustprogress nocallback nofree nosync nounwind willreturn }
attributes #2 = { mustprogress nocallback nofree nosync nounwind readnone speculatable willreturn }
attributes #3 = { mustprogress nofree nosync nounwind readnone willreturn }
attributes #4 = { convergent mustprogress nounwind willreturn }
attributes #5 = { mustprogress nofree norecurse nosync nounwind willreturn writeonly "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" }
attributes #6 = { nocallback nofree nosync nounwind readnone speculatable willreturn }
attributes #7 = { nounwind }
attributes #8 = { convergent nounwind willreturn }
attributes #9 = { nounwind readnone willreturn }

!llvm.module.flags = !{!0, !1, !2, !3, !4, !5, !6, !7, !8}
!air.kernel = !{!9, !22, !36, !41, !48, !53, !58, !60, !62, !67, !72, !74}
!air.compile_options = !{!76, !77, !78}
!air.function_constants = !{!79}
!llvm.ident = !{!80}
!air.version = !{!81}
!air.language_version = !{!82}
!air.source_file_name = !{!83}

!0 = !{i32 2, !"SDK Version", [2 x i32] [i32 27, i32 2]}
!1 = !{i32 1, !"wchar_size", i32 4}
!2 = !{i32 7, !"frame-pointer", i32 2}
!3 = !{i32 7, !"air.max_device_buffers", i32 31}
!4 = !{i32 7, !"air.max_constant_buffers", i32 31}
!5 = !{i32 7, !"air.max_threadgroup_buffers", i32 31}
!6 = !{i32 7, !"air.max_textures", i32 128}
!7 = !{i32 7, !"air.max_read_write_textures", i32 8}
!8 = !{i32 7, !"air.max_samplers", i32 16}
!9 = !{void (float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @rmsfloat32, !10, !11}
!10 = !{}
!11 = !{!12, !13, !14, !15, !16, !17, !18, !19, !20, !21}
!12 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"x"}
!13 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"w"}
!14 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"out"}
!15 = !{i32 3, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 3, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"eps"}
!16 = !{i32 4, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 4, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"axis_size"}
!17 = !{i32 5, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 5, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"w_stride"}
!18 = !{i32 6, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"gid"}
!19 = !{i32 7, !"air.thread_position_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lid"}
!20 = !{i32 8, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!21 = !{i32 9, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!22 = !{void (float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @vjp_rmsfloat32, !10, !23}
!23 = !{!12, !13, !24, !25, !26, !27, !28, !29, !30, !31, !32, !33, !34, !35}
!24 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"g"}
!25 = !{i32 3, !"air.buffer", !"air.location_index", i32 3, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"gx"}
!26 = !{i32 4, !"air.buffer", !"air.location_index", i32 4, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"gw"}
!27 = !{i32 5, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 5, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"eps"}
!28 = !{i32 6, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 6, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"axis_size"}
!29 = !{i32 7, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 7, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"w_stride"}
!30 = !{i32 8, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 8, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"n_rows"}
!31 = !{i32 9, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 9, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"rows_per_group"}
!32 = !{i32 10, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"gid"}
!33 = !{i32 11, !"air.thread_position_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lid"}
!34 = !{i32 12, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!35 = !{i32 13, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!36 = !{void (float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @rms_loopedfloat32, !10, !37}
!37 = !{!12, !13, !14, !15, !16, !17, !18, !19, !38, !39, !40}
!38 = !{i32 8, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lsize"}
!39 = !{i32 9, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!40 = !{i32 10, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!41 = !{void (float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @vjp_rms_loopedfloat32, !10, !42}
!42 = !{!12, !13, !24, !25, !26, !27, !28, !29, !43, !44, !45, !46, !47}
!43 = !{i32 8, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"gid"}
!44 = !{i32 9, !"air.thread_position_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lid"}
!45 = !{i32 10, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lsize"}
!46 = !{i32 11, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!47 = !{i32 12, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!48 = !{void (half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @rmsfloat16, !10, !49}
!49 = !{!50, !51, !52, !15, !16, !17, !18, !19, !20, !21}
!50 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"half", !"air.arg_name", !"x"}
!51 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"half", !"air.arg_name", !"w"}
!52 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"half", !"air.arg_name", !"out"}
!53 = !{void (half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @vjp_rmsfloat16, !10, !54}
!54 = !{!50, !51, !55, !56, !57, !27, !28, !29, !30, !31, !32, !33, !34, !35}
!55 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"half", !"air.arg_name", !"g"}
!56 = !{i32 3, !"air.buffer", !"air.location_index", i32 3, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"half", !"air.arg_name", !"gx"}
!57 = !{i32 4, !"air.buffer", !"air.location_index", i32 4, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"half", !"air.arg_name", !"gw"}
!58 = !{void (half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @rms_loopedfloat16, !10, !59}
!59 = !{!50, !51, !52, !15, !16, !17, !18, !19, !38, !39, !40}
!60 = !{void (half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, half addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @vjp_rms_loopedfloat16, !10, !61}
!61 = !{!50, !51, !55, !56, !57, !27, !28, !29, !43, !44, !45, !46, !47}
!62 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @rmsbfloat16, !10, !63}
!63 = !{!64, !65, !66, !15, !16, !17, !18, !19, !20, !21}
!64 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"x"}
!65 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"w"}
!66 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"out"}
!67 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @vjp_rmsbfloat16, !10, !68}
!68 = !{!64, !65, !69, !70, !71, !27, !28, !29, !30, !31, !32, !33, !34, !35}
!69 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"g"}
!70 = !{i32 3, !"air.buffer", !"air.location_index", i32 3, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"gx"}
!71 = !{i32 4, !"air.buffer", !"air.location_index", i32 4, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"gw"}
!72 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @rms_loopedbfloat16, !10, !73}
!73 = !{!64, !65, !66, !15, !16, !17, !18, !19, !38, !39, !40}
!74 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @vjp_rms_loopedbfloat16, !10, !75}
!75 = !{!64, !65, !69, !70, !71, !27, !28, !29, !43, !44, !45, !46, !47}
!76 = !{!"air.compile.denorms_disable"}
!77 = !{!"air.compile.fast_math_disable"}
!78 = !{!"air.compile.framebuffer_fetch_enable"}
!79 = !{i8 addrspace(2)* @_Z5has_w.MTL_FC_INIT_20_b, !"bool", !"has_w", i32 20}
!80 = !{!"Apple metal version 32023.921 (metalfe-32023.921.6)"}
!81 = !{i32 2, i32 9, i32 0}
!82 = !{!"Metal", i32 4, i32 1, i32 0}
!83 = !{!"/private/tmp/qsair/mlx/mlx/backend/metal/kernels/rms_norm.metal"}
!84 = !{!85, !85, i64 0}
!85 = !{!"int", !86, i64 0}
!86 = !{!"omnipotent char", !87, i64 0}
!87 = !{!"Simple C++ TBAA"}
!88 = !{!89}
!89 = distinct !{!89, !90, !"air-alias-scope-arg(4)"}
!90 = distinct !{!90, !"air-alias-scopes(rmsfloat32)"}
!91 = !{!92, !93, !94, !95, !96}
!92 = distinct !{!92, !90, !"air-alias-scope-arg(0)"}
!93 = distinct !{!93, !90, !"air-alias-scope-arg(1)"}
!94 = distinct !{!94, !90, !"air-alias-scope-arg(2)"}
!95 = distinct !{!95, !90, !"air-alias-scope-arg(3)"}
!96 = distinct !{!96, !90, !"air-alias-scope-arg(5)"}
!97 = !{!96}
!98 = !{!92, !93, !94, !95, !89}
!99 = !{!100, !100, i64 0}
!100 = !{!"float", !86, i64 0}
!101 = !{!92}
!102 = !{!93, !94, !95, !89, !96}
!103 = distinct !{!103, !104}
!104 = !{!"llvm.loop.mustprogress"}
!105 = distinct !{!105, !104}
!106 = !{!95}
!107 = !{!92, !93, !94, !89, !96}
!108 = !{!93}
!109 = !{!92, !94, !95, !89, !96}
!110 = !{!94}
!111 = !{!92, !93, !95, !89, !96}
!112 = distinct !{!112, !104}
!113 = distinct !{!113, !104}
!114 = !{!115}
!115 = distinct !{!115, !116, !"air-alias-scope-arg(7)"}
!116 = distinct !{!116, !"air-alias-scopes(vjp_rmsfloat32)"}
!117 = !{!118, !119, !120, !121, !122, !123, !124, !125, !126}
!118 = distinct !{!118, !116, !"air-alias-scope-arg(0)"}
!119 = distinct !{!119, !116, !"air-alias-scope-arg(1)"}
!120 = distinct !{!120, !116, !"air-alias-scope-arg(2)"}
!121 = distinct !{!121, !116, !"air-alias-scope-arg(3)"}
!122 = distinct !{!122, !116, !"air-alias-scope-arg(4)"}
!123 = distinct !{!123, !116, !"air-alias-scope-arg(5)"}
!124 = distinct !{!124, !116, !"air-alias-scope-arg(6)"}
!125 = distinct !{!125, !116, !"air-alias-scope-arg(8)"}
!126 = distinct !{!126, !116, !"air-alias-scope-arg(9)"}
!127 = !{!124}
!128 = !{!118, !119, !120, !121, !122, !123, !115, !125, !126}
!129 = !{!119}
!130 = !{!118, !120, !121, !122, !123, !124, !115, !125, !126}
!131 = distinct !{!131, !104}
!132 = distinct !{!132, !104}
!133 = !{!126}
!134 = !{!118, !119, !120, !121, !122, !123, !124, !115, !125}
!135 = !{!125}
!136 = !{!118, !119, !120, !121, !122, !123, !124, !115, !126}
!137 = !{!138, !138, i64 0}
!138 = !{!"bool", !86, i64 0}
!139 = !{i8 0, i8 2}
!140 = distinct !{!140, !104}
!141 = !{!118}
!142 = !{!119, !120, !121, !122, !123, !124, !115, !125, !126}
!143 = !{!120}
!144 = !{!118, !119, !121, !122, !123, !124, !115, !125, !126}
!145 = distinct !{!145, !104}
!146 = distinct !{!146, !104}
!147 = !{!123}
!148 = !{!118, !119, !120, !121, !122, !124, !115, !125, !126}
!149 = !{!121}
!150 = !{!118, !119, !120, !122, !123, !124, !115, !125, !126}
!151 = distinct !{!151, !104}
!152 = distinct !{!152, !104}
!153 = distinct !{!153, !104}
!154 = !{!122}
!155 = !{!118, !119, !120, !121, !123, !124, !115, !125, !126}
!156 = distinct !{!156, !104}
!157 = distinct !{!157, !104}
!158 = !{!159}
!159 = distinct !{!159, !160, !"air-alias-scope-arg(4)"}
!160 = distinct !{!160, !"air-alias-scopes(rms_loopedfloat32)"}
!161 = !{!162, !163, !164, !165, !166}
!162 = distinct !{!162, !160, !"air-alias-scope-arg(0)"}
!163 = distinct !{!163, !160, !"air-alias-scope-arg(1)"}
!164 = distinct !{!164, !160, !"air-alias-scope-arg(2)"}
!165 = distinct !{!165, !160, !"air-alias-scope-arg(3)"}
!166 = distinct !{!166, !160, !"air-alias-scope-arg(5)"}
!167 = !{!166}
!168 = !{!162, !163, !164, !165, !159}
!169 = !{!162}
!170 = !{!163, !164, !165, !159, !166}
!171 = distinct !{!171, !104}
!172 = distinct !{!172, !104}
!173 = distinct !{!173, !104}
!174 = !{!165}
!175 = !{!162, !163, !164, !159, !166}
!176 = !{!163}
!177 = !{!162, !164, !165, !159, !166}
!178 = !{!164}
!179 = !{!162, !163, !165, !159, !166}
!180 = distinct !{!180, !104}
!181 = distinct !{!181, !104}
!182 = distinct !{!182, !104}
!183 = !{!184}
!184 = distinct !{!184, !185, !"air-alias-scope-arg(6)"}
!185 = distinct !{!185, !"air-alias-scopes(vjp_rms_loopedfloat32)"}
!186 = !{!187, !188, !189, !190, !191, !192, !193}
!187 = distinct !{!187, !185, !"air-alias-scope-arg(0)"}
!188 = distinct !{!188, !185, !"air-alias-scope-arg(1)"}
!189 = distinct !{!189, !185, !"air-alias-scope-arg(2)"}
!190 = distinct !{!190, !185, !"air-alias-scope-arg(3)"}
!191 = distinct !{!191, !185, !"air-alias-scope-arg(4)"}
!192 = distinct !{!192, !185, !"air-alias-scope-arg(5)"}
!193 = distinct !{!193, !185, !"air-alias-scope-arg(7)"}
!194 = !{!193}
!195 = !{!187, !188, !189, !190, !191, !192, !184}
!196 = !{!187}
!197 = !{!188, !189, !190, !191, !192, !184, !193}
!198 = !{!188}
!199 = !{!187, !189, !190, !191, !192, !184, !193}
!200 = !{!189}
!201 = !{!187, !188, !190, !191, !192, !184, !193}
!202 = distinct !{!202, !104}
!203 = distinct !{!203, !104}
!204 = distinct !{!204, !104}
!205 = !{!192}
!206 = !{!187, !188, !189, !190, !191, !184, !193}
!207 = !{!190}
!208 = !{!187, !188, !189, !191, !192, !184, !193}
!209 = !{!191}
!210 = !{!187, !188, !189, !190, !192, !184, !193}
!211 = distinct !{!211, !104}
!212 = distinct !{!212, !104}
!213 = distinct !{!213, !104}
!214 = !{!215}
!215 = distinct !{!215, !216, !"air-alias-scope-arg(4)"}
!216 = distinct !{!216, !"air-alias-scopes(rmsfloat16)"}
!217 = !{!218, !219, !220, !221, !222}
!218 = distinct !{!218, !216, !"air-alias-scope-arg(0)"}
!219 = distinct !{!219, !216, !"air-alias-scope-arg(1)"}
!220 = distinct !{!220, !216, !"air-alias-scope-arg(2)"}
!221 = distinct !{!221, !216, !"air-alias-scope-arg(3)"}
!222 = distinct !{!222, !216, !"air-alias-scope-arg(5)"}
!223 = !{!222}
!224 = !{!218, !219, !220, !221, !215}
!225 = !{!226, !226, i64 0}
!226 = !{!"half", !86, i64 0}
!227 = !{!218}
!228 = !{!219, !220, !221, !215, !222}
!229 = distinct !{!229, !104}
!230 = distinct !{!230, !104}
!231 = !{!221}
!232 = !{!218, !219, !220, !215, !222}
!233 = !{!219}
!234 = !{!218, !220, !221, !215, !222}
!235 = !{!220}
!236 = !{!218, !219, !221, !215, !222}
!237 = distinct !{!237, !104}
!238 = distinct !{!238, !104}
!239 = !{!240}
!240 = distinct !{!240, !241, !"air-alias-scope-arg(7)"}
!241 = distinct !{!241, !"air-alias-scopes(vjp_rmsfloat16)"}
!242 = !{!243, !244, !245, !246, !247, !248, !249, !250, !251}
!243 = distinct !{!243, !241, !"air-alias-scope-arg(0)"}
!244 = distinct !{!244, !241, !"air-alias-scope-arg(1)"}
!245 = distinct !{!245, !241, !"air-alias-scope-arg(2)"}
!246 = distinct !{!246, !241, !"air-alias-scope-arg(3)"}
!247 = distinct !{!247, !241, !"air-alias-scope-arg(4)"}
!248 = distinct !{!248, !241, !"air-alias-scope-arg(5)"}
!249 = distinct !{!249, !241, !"air-alias-scope-arg(6)"}
!250 = distinct !{!250, !241, !"air-alias-scope-arg(8)"}
!251 = distinct !{!251, !241, !"air-alias-scope-arg(9)"}
!252 = !{!249}
!253 = !{!243, !244, !245, !246, !247, !248, !240, !250, !251}
!254 = !{!244}
!255 = !{!243, !245, !246, !247, !248, !249, !240, !250, !251}
!256 = distinct !{!256, !104}
!257 = distinct !{!257, !104}
!258 = !{!251}
!259 = !{!243, !244, !245, !246, !247, !248, !249, !240, !250}
!260 = !{!250}
!261 = !{!243, !244, !245, !246, !247, !248, !249, !240, !251}
!262 = distinct !{!262, !104}
!263 = !{!243}
!264 = !{!244, !245, !246, !247, !248, !249, !240, !250, !251}
!265 = !{!245}
!266 = !{!243, !244, !246, !247, !248, !249, !240, !250, !251}
!267 = distinct !{!267, !104}
!268 = distinct !{!268, !104}
!269 = !{!248}
!270 = !{!243, !244, !245, !246, !247, !249, !240, !250, !251}
!271 = !{!246}
!272 = !{!243, !244, !245, !247, !248, !249, !240, !250, !251}
!273 = distinct !{!273, !104}
!274 = distinct !{!274, !104}
!275 = distinct !{!275, !104}
!276 = !{!247}
!277 = !{!243, !244, !245, !246, !248, !249, !240, !250, !251}
!278 = distinct !{!278, !104}
!279 = distinct !{!279, !104}
!280 = !{!281}
!281 = distinct !{!281, !282, !"air-alias-scope-arg(4)"}
!282 = distinct !{!282, !"air-alias-scopes(rms_loopedfloat16)"}
!283 = !{!284, !285, !286, !287, !288}
!284 = distinct !{!284, !282, !"air-alias-scope-arg(0)"}
!285 = distinct !{!285, !282, !"air-alias-scope-arg(1)"}
!286 = distinct !{!286, !282, !"air-alias-scope-arg(2)"}
!287 = distinct !{!287, !282, !"air-alias-scope-arg(3)"}
!288 = distinct !{!288, !282, !"air-alias-scope-arg(5)"}
!289 = !{!288}
!290 = !{!284, !285, !286, !287, !281}
!291 = !{!284}
!292 = !{!285, !286, !287, !281, !288}
!293 = distinct !{!293, !104}
!294 = distinct !{!294, !104}
!295 = distinct !{!295, !104}
!296 = !{!287}
!297 = !{!284, !285, !286, !281, !288}
!298 = !{!285}
!299 = !{!284, !286, !287, !281, !288}
!300 = !{!286}
!301 = !{!284, !285, !287, !281, !288}
!302 = distinct !{!302, !104}
!303 = distinct !{!303, !104}
!304 = distinct !{!304, !104}
!305 = !{!306}
!306 = distinct !{!306, !307, !"air-alias-scope-arg(6)"}
!307 = distinct !{!307, !"air-alias-scopes(vjp_rms_loopedfloat16)"}
!308 = !{!309, !310, !311, !312, !313, !314, !315}
!309 = distinct !{!309, !307, !"air-alias-scope-arg(0)"}
!310 = distinct !{!310, !307, !"air-alias-scope-arg(1)"}
!311 = distinct !{!311, !307, !"air-alias-scope-arg(2)"}
!312 = distinct !{!312, !307, !"air-alias-scope-arg(3)"}
!313 = distinct !{!313, !307, !"air-alias-scope-arg(4)"}
!314 = distinct !{!314, !307, !"air-alias-scope-arg(5)"}
!315 = distinct !{!315, !307, !"air-alias-scope-arg(7)"}
!316 = !{!315}
!317 = !{!309, !310, !311, !312, !313, !314, !306}
!318 = !{!309}
!319 = !{!310, !311, !312, !313, !314, !306, !315}
!320 = !{!310}
!321 = !{!309, !311, !312, !313, !314, !306, !315}
!322 = !{!311}
!323 = !{!309, !310, !312, !313, !314, !306, !315}
!324 = distinct !{!324, !104}
!325 = distinct !{!325, !104}
!326 = distinct !{!326, !104}
!327 = !{!314}
!328 = !{!309, !310, !311, !312, !313, !306, !315}
!329 = !{!312}
!330 = !{!309, !310, !311, !313, !314, !306, !315}
!331 = !{!313}
!332 = !{!309, !310, !311, !312, !314, !306, !315}
!333 = distinct !{!333, !104}
!334 = distinct !{!334, !104}
!335 = distinct !{!335, !104}
!336 = !{!337}
!337 = distinct !{!337, !338, !"air-alias-scope-arg(4)"}
!338 = distinct !{!338, !"air-alias-scopes(rmsbfloat16)"}
!339 = !{!340, !341, !342, !343, !344}
!340 = distinct !{!340, !338, !"air-alias-scope-arg(0)"}
!341 = distinct !{!341, !338, !"air-alias-scope-arg(1)"}
!342 = distinct !{!342, !338, !"air-alias-scope-arg(2)"}
!343 = distinct !{!343, !338, !"air-alias-scope-arg(3)"}
!344 = distinct !{!344, !338, !"air-alias-scope-arg(5)"}
!345 = !{!344}
!346 = !{!340, !341, !342, !343, !337}
!347 = !{!348, !348, i64 0}
!348 = !{!"bfloat", !86, i64 0}
!349 = !{!340}
!350 = !{!341, !342, !343, !337, !344}
!351 = distinct !{!351, !104}
!352 = distinct !{!352, !104}
!353 = !{!343}
!354 = !{!340, !341, !342, !337, !344}
!355 = !{!341}
!356 = !{!340, !342, !343, !337, !344}
!357 = !{!342}
!358 = !{!340, !341, !343, !337, !344}
!359 = distinct !{!359, !104}
!360 = distinct !{!360, !104}
!361 = !{!362}
!362 = distinct !{!362, !363, !"air-alias-scope-arg(7)"}
!363 = distinct !{!363, !"air-alias-scopes(vjp_rmsbfloat16)"}
!364 = !{!365, !366, !367, !368, !369, !370, !371, !372, !373}
!365 = distinct !{!365, !363, !"air-alias-scope-arg(0)"}
!366 = distinct !{!366, !363, !"air-alias-scope-arg(1)"}
!367 = distinct !{!367, !363, !"air-alias-scope-arg(2)"}
!368 = distinct !{!368, !363, !"air-alias-scope-arg(3)"}
!369 = distinct !{!369, !363, !"air-alias-scope-arg(4)"}
!370 = distinct !{!370, !363, !"air-alias-scope-arg(5)"}
!371 = distinct !{!371, !363, !"air-alias-scope-arg(6)"}
!372 = distinct !{!372, !363, !"air-alias-scope-arg(8)"}
!373 = distinct !{!373, !363, !"air-alias-scope-arg(9)"}
!374 = !{!371}
!375 = !{!365, !366, !367, !368, !369, !370, !362, !372, !373}
!376 = !{!366}
!377 = !{!365, !367, !368, !369, !370, !371, !362, !372, !373}
!378 = distinct !{!378, !104}
!379 = distinct !{!379, !104}
!380 = !{!373}
!381 = !{!365, !366, !367, !368, !369, !370, !371, !362, !372}
!382 = !{!372}
!383 = !{!365, !366, !367, !368, !369, !370, !371, !362, !373}
!384 = distinct !{!384, !104}
!385 = !{!365}
!386 = !{!366, !367, !368, !369, !370, !371, !362, !372, !373}
!387 = !{!367}
!388 = !{!365, !366, !368, !369, !370, !371, !362, !372, !373}
!389 = distinct !{!389, !104}
!390 = distinct !{!390, !104}
!391 = !{!370}
!392 = !{!365, !366, !367, !368, !369, !371, !362, !372, !373}
!393 = !{!368}
!394 = !{!365, !366, !367, !369, !370, !371, !362, !372, !373}
!395 = distinct !{!395, !104}
!396 = distinct !{!396, !104}
!397 = distinct !{!397, !104}
!398 = !{!369}
!399 = !{!365, !366, !367, !368, !370, !371, !362, !372, !373}
!400 = distinct !{!400, !104}
!401 = distinct !{!401, !104}
!402 = !{!403}
!403 = distinct !{!403, !404, !"air-alias-scope-arg(4)"}
!404 = distinct !{!404, !"air-alias-scopes(rms_loopedbfloat16)"}
!405 = !{!406, !407, !408, !409, !410}
!406 = distinct !{!406, !404, !"air-alias-scope-arg(0)"}
!407 = distinct !{!407, !404, !"air-alias-scope-arg(1)"}
!408 = distinct !{!408, !404, !"air-alias-scope-arg(2)"}
!409 = distinct !{!409, !404, !"air-alias-scope-arg(3)"}
!410 = distinct !{!410, !404, !"air-alias-scope-arg(5)"}
!411 = !{!410}
!412 = !{!406, !407, !408, !409, !403}
!413 = !{!406}
!414 = !{!407, !408, !409, !403, !410}
!415 = distinct !{!415, !104}
!416 = distinct !{!416, !104}
!417 = distinct !{!417, !104}
!418 = !{!409}
!419 = !{!406, !407, !408, !403, !410}
!420 = !{!407}
!421 = !{!406, !408, !409, !403, !410}
!422 = !{!408}
!423 = !{!406, !407, !409, !403, !410}
!424 = distinct !{!424, !104}
!425 = distinct !{!425, !104}
!426 = distinct !{!426, !104}
!427 = !{!428}
!428 = distinct !{!428, !429, !"air-alias-scope-arg(6)"}
!429 = distinct !{!429, !"air-alias-scopes(vjp_rms_loopedbfloat16)"}
!430 = !{!431, !432, !433, !434, !435, !436, !437}
!431 = distinct !{!431, !429, !"air-alias-scope-arg(0)"}
!432 = distinct !{!432, !429, !"air-alias-scope-arg(1)"}
!433 = distinct !{!433, !429, !"air-alias-scope-arg(2)"}
!434 = distinct !{!434, !429, !"air-alias-scope-arg(3)"}
!435 = distinct !{!435, !429, !"air-alias-scope-arg(4)"}
!436 = distinct !{!436, !429, !"air-alias-scope-arg(5)"}
!437 = distinct !{!437, !429, !"air-alias-scope-arg(7)"}
!438 = !{!437}
!439 = !{!431, !432, !433, !434, !435, !436, !428}
!440 = !{!431}
!441 = !{!432, !433, !434, !435, !436, !428, !437}
!442 = !{!432}
!443 = !{!431, !433, !434, !435, !436, !428, !437}
!444 = !{!433}
!445 = !{!431, !432, !434, !435, !436, !428, !437}
!446 = distinct !{!446, !104}
!447 = distinct !{!447, !104}
!448 = distinct !{!448, !104}
!449 = !{!436}
!450 = !{!431, !432, !433, !434, !435, !428, !437}
!451 = !{!434}
!452 = !{!431, !432, !433, !435, !436, !428, !437}
!453 = !{!435}
!454 = !{!431, !432, !433, !434, !436, !428, !437}
!455 = distinct !{!455, !104}
!456 = distinct !{!456, !104}
!457 = distinct !{!457, !104}
