; Extracted from compiled AIR by testdata/air/extract.rb (mlx_rms_norm.mlxflags.ll): rmsbfloat16, rms_loopedbfloat16.
; ModuleID = 'mlx_rms_norm.mlxflags.ll'
source_filename = "mlx_rms_norm.mlxflags.ll"
target datalayout = "e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32"
target triple = "air64_v29-apple-macosx27.2.0"

@_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ14rms_single_rowIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4
@_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ10rms_loopedIDF16bLi4EEvPU9MTLdeviceKT_S2_PU9MTLdeviceS0_RU11MTLconstantKfRU11MTLconstantKjS8_jjjjjE14local_inv_mean.0 = internal unnamed_addr addrspace(3) global float undef, align 4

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

declare void @llvm.lifetime.start.p0i8(i64 immarg, i8* nocapture) #1
declare float @llvm.fmuladd.f32(float, float, float) #2
declare void @llvm.lifetime.end.p0i8(i64 immarg, i8* nocapture) #1
declare float @air.convert.f.f32.u.i32(i32) local_unnamed_addr #3
declare void @air.wg.barrier(i32, i32, i32) local_unnamed_addr #4
declare float @air.rsqrt.f32(float) local_unnamed_addr #3
declare float @air.simd_sum.f32(float) local_unnamed_addr #4

attributes #0 = { convergent mustprogress nounwind "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" }
attributes #1 = { argmemonly mustprogress nocallback nofree nosync nounwind willreturn }
attributes #2 = { mustprogress nocallback nofree nosync nounwind readnone speculatable willreturn }
attributes #3 = { mustprogress nofree nosync nounwind readnone willreturn }
attributes #4 = { convergent mustprogress nounwind willreturn }
attributes #7 = { nounwind }
attributes #8 = { convergent nounwind willreturn }
attributes #9 = { nounwind readnone willreturn }

!air.kernel = !{!62, !72}
!air.compile_options = !{!76, !77, !78}
!air.version = !{!81}
!air.language_version = !{!82}
!10 = !{}
!15 = !{i32 3, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 3, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"eps"}
!16 = !{i32 4, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 4, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"axis_size"}
!17 = !{i32 5, !"air.buffer", !"air.buffer_size", i32 4, !"air.location_index", i32 5, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"w_stride"}
!18 = !{i32 6, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"gid"}
!19 = !{i32 7, !"air.thread_position_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lid"}
!20 = !{i32 8, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!21 = !{i32 9, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!38 = !{i32 8, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lsize"}
!39 = !{i32 9, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!40 = !{i32 10, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!62 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32)* @rmsbfloat16, !10, !63}
!63 = !{!64, !65, !66, !15, !16, !17, !18, !19, !20, !21}
!64 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"x"}
!65 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"w"}
!66 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"out"}
!72 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, float addrspace(2)*, i32 addrspace(2)*, i32 addrspace(2)*, i32, i32, i32, i32, i32)* @rms_loopedbfloat16, !10, !73}
!73 = !{!64, !65, !66, !15, !16, !17, !18, !19, !38, !39, !40}
!76 = !{!"air.compile.denorms_disable"}
!77 = !{!"air.compile.fast_math_disable"}
!78 = !{!"air.compile.framebuffer_fetch_enable"}
!81 = !{i32 2, i32 9, i32 0}
!82 = !{!"Metal", i32 4, i32 1, i32 0}
!84 = !{!85, !85, i64 0}
!85 = !{!"int", !86, i64 0}
!86 = !{!"omnipotent char", !87, i64 0}
!87 = !{!"Simple C++ TBAA"}
!99 = !{!100, !100, i64 0}
!100 = !{!"float", !86, i64 0}
!104 = !{!"llvm.loop.mustprogress"}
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
