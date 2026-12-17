; laptop fixture; !air.kernel hand-written from the dxmt/modular layout, not compiler output
; ModuleID = 'mlx_rms_bf16.contract-on.cpp'
source_filename = "mlx_rms_bf16.contract-on.cpp"
target datalayout = "e-m:o-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-n32:64-S128-Fn32"
target triple = "arm64-apple-macosx27.2.1-unknown"

@has_w = local_unnamed_addr addrspace(2) global i8 0, align 1
@_ZL31qs_emit_mlx_rms_single_row_bf16 = internal global ptr @_Z14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjj, align 8
@_ZL27qs_emit_mlx_rms_looped_bf16 = internal global ptr @_Z10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjj, align 8
@_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE14local_inv_mean = linkonce_odr local_unnamed_addr addrspace(3) global [1 x float] zeroinitializer, align 4
@_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums = linkonce_odr local_unnamed_addr addrspace(3) global [32 x float] zeroinitializer, align 4
@_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean = linkonce_odr local_unnamed_addr addrspace(3) global [1 x float] zeroinitializer, align 4
@_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums = linkonce_odr local_unnamed_addr addrspace(3) global [32 x float] zeroinitializer, align 4
@llvm.used = appending global [2 x ptr] [ptr @_ZL27qs_emit_mlx_rms_looped_bf16, ptr @_ZL31qs_emit_mlx_rms_single_row_bf16], section "llvm.metadata"

; Function Attrs: mustprogress nounwind uwtable
define linkonce_odr void @_Z14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjj(ptr addrspace(1) noundef %0, ptr addrspace(1) noundef %1, ptr addrspace(1) noundef %2, ptr addrspace(2) noundef align 4 dereferenceable(4) %3, ptr addrspace(2) noundef align 4 dereferenceable(4) %4, ptr addrspace(2) noundef align 4 dereferenceable(4) %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9) #0 {
  %11 = zext i32 %6 to i64
  %12 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %13 = zext i32 %12 to i64
  %14 = mul nuw i64 %13, %11
  %15 = shl i32 %7, 2
  %16 = zext i32 %15 to i64
  %17 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %0, i64 %14
  %18 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %17, i64 %16
  %19 = load i32, ptr addrspace(2) %5, align 4, !tbaa !7
  %20 = mul i32 %15, %19
  %21 = zext i32 %20 to i64
  %22 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %21
  %23 = add i32 %15, 4
  %24 = icmp ugt i32 %23, %12
  br i1 %24, label %41, label %25

25:                                               ; preds = %10
  %26 = load bfloat, ptr addrspace(1) %18, align 2, !tbaa !11
  %27 = fpext bfloat %26 to float
  %28 = tail call float @llvm.fmuladd.f32(float %27, float %27, float 0.000000e+00)
  %29 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 2
  %30 = load bfloat, ptr addrspace(1) %29, align 2, !tbaa !11
  %31 = fpext bfloat %30 to float
  %32 = tail call float @llvm.fmuladd.f32(float %31, float %31, float %28)
  %33 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 4
  %34 = load bfloat, ptr addrspace(1) %33, align 2, !tbaa !11
  %35 = fpext bfloat %34 to float
  %36 = tail call float @llvm.fmuladd.f32(float %35, float %35, float %32)
  %37 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 6
  %38 = load bfloat, ptr addrspace(1) %37, align 2, !tbaa !11
  %39 = fpext bfloat %38 to float
  %40 = tail call float @llvm.fmuladd.f32(float %39, float %39, float %36)
  br label %76

41:                                               ; preds = %10
  %42 = icmp ult i32 %15, %12
  br i1 %42, label %43, label %46

43:                                               ; preds = %41
  %44 = load bfloat, ptr addrspace(1) %18, align 2, !tbaa !11
  %45 = fpext bfloat %44 to float
  br label %46

46:                                               ; preds = %41, %43
  %47 = phi float [ %45, %43 ], [ 0.000000e+00, %41 ]
  %48 = tail call float @llvm.fmuladd.f32(float %47, float %47, float 0.000000e+00)
  %49 = or disjoint i64 %16, 1
  %50 = icmp samesign ult i64 %49, %13
  br i1 %50, label %51, label %55

51:                                               ; preds = %46
  %52 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 2
  %53 = load bfloat, ptr addrspace(1) %52, align 2, !tbaa !11
  %54 = fpext bfloat %53 to float
  br label %55

55:                                               ; preds = %51, %46
  %56 = phi float [ %54, %51 ], [ 0.000000e+00, %46 ]
  %57 = tail call float @llvm.fmuladd.f32(float %56, float %56, float %48)
  %58 = or disjoint i64 %16, 2
  %59 = icmp samesign ult i64 %58, %13
  br i1 %59, label %60, label %64

60:                                               ; preds = %55
  %61 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 4
  %62 = load bfloat, ptr addrspace(1) %61, align 2, !tbaa !11
  %63 = fpext bfloat %62 to float
  br label %64

64:                                               ; preds = %60, %55
  %65 = phi float [ %63, %60 ], [ 0.000000e+00, %55 ]
  %66 = tail call float @llvm.fmuladd.f32(float %65, float %65, float %57)
  %67 = or disjoint i64 %16, 3
  %68 = icmp samesign ult i64 %67, %13
  br i1 %68, label %69, label %73

69:                                               ; preds = %64
  %70 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 6
  %71 = load bfloat, ptr addrspace(1) %70, align 2, !tbaa !11
  %72 = fpext bfloat %71 to float
  br label %73

73:                                               ; preds = %69, %64
  %74 = phi float [ %72, %69 ], [ 0.000000e+00, %64 ]
  %75 = tail call float @llvm.fmuladd.f32(float %74, float %74, float %66)
  br label %76

76:                                               ; preds = %25, %73
  %77 = phi float [ %74, %73 ], [ %39, %25 ]
  %78 = phi float [ %65, %73 ], [ %35, %25 ]
  %79 = phi float [ %56, %73 ], [ %31, %25 ]
  %80 = phi float [ %47, %73 ], [ %27, %25 ]
  %81 = phi float [ %75, %73 ], [ %40, %25 ]
  %82 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %81) #3
  %83 = icmp eq i32 %9, 0
  br i1 %83, label %84, label %87

84:                                               ; preds = %76
  %85 = zext i32 %8 to i64
  %86 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums, i64 %85
  store float 0.000000e+00, ptr addrspace(3) %86, align 4, !tbaa !13
  br label %87

87:                                               ; preds = %84, %76
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  %88 = icmp eq i32 %8, 0
  br i1 %88, label %89, label %92

89:                                               ; preds = %87
  %90 = zext i32 %9 to i64
  %91 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums, i64 %90
  store float %82, ptr addrspace(3) %91, align 4, !tbaa !13
  br label %92

92:                                               ; preds = %89, %87
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  br i1 %83, label %93, label %105

93:                                               ; preds = %92
  %94 = zext i32 %8 to i64
  %95 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums, i64 %94
  %96 = load float, ptr addrspace(3) %95, align 4, !tbaa !13
  %97 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %96) #3
  br i1 %88, label %98, label %105

98:                                               ; preds = %93
  %99 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %100 = uitofp i32 %99 to float
  %101 = fdiv float %97, %100
  %102 = load float, ptr addrspace(2) %3, align 4, !tbaa !13
  %103 = fadd float %102, %101
  %104 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %103) #3
  store float %104, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE14local_inv_mean, align 4, !tbaa !13
  br label %105

105:                                              ; preds = %93, %98, %92
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  %106 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %107 = zext i32 %106 to i64
  %108 = mul nuw i64 %107, %11
  %109 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %2, i64 %108
  %110 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %109, i64 %16
  %111 = icmp ugt i32 %23, %106
  %112 = load i32, ptr addrspace(2) %5, align 4
  %113 = load float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE14local_inv_mean, align 4
  br i1 %111, label %134, label %114

114:                                              ; preds = %105
  %115 = load bfloat, ptr addrspace(1) %22, align 2, !tbaa !11
  %116 = fmul float %80, %113
  %117 = fptrunc float %116 to bfloat
  %118 = fmul bfloat %115, %117
  store bfloat %118, ptr addrspace(1) %110, align 2, !tbaa !11
  %119 = zext i32 %112 to i64
  %120 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %119
  %121 = load bfloat, ptr addrspace(1) %120, align 2, !tbaa !11
  %122 = fmul float %79, %113
  %123 = fptrunc float %122 to bfloat
  %124 = fmul bfloat %121, %123
  %125 = getelementptr inbounds nuw i8, ptr addrspace(1) %110, i64 2
  store bfloat %124, ptr addrspace(1) %125, align 2, !tbaa !11
  %126 = shl i32 %112, 1
  %127 = zext i32 %126 to i64
  %128 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %127
  %129 = load bfloat, ptr addrspace(1) %128, align 2, !tbaa !11
  %130 = fmul float %78, %113
  %131 = fptrunc float %130 to bfloat
  %132 = fmul bfloat %129, %131
  %133 = getelementptr inbounds nuw i8, ptr addrspace(1) %110, i64 4
  store bfloat %132, ptr addrspace(1) %133, align 2, !tbaa !11
  br label %167

134:                                              ; preds = %105
  %135 = icmp ult i32 %15, %106
  br i1 %135, label %136, label %141

136:                                              ; preds = %134
  %137 = load bfloat, ptr addrspace(1) %22, align 2, !tbaa !11
  %138 = fmul float %80, %113
  %139 = fptrunc float %138 to bfloat
  %140 = fmul bfloat %137, %139
  store bfloat %140, ptr addrspace(1) %110, align 2, !tbaa !11
  br label %141

141:                                              ; preds = %134, %136
  %142 = or disjoint i64 %16, 1
  %143 = icmp samesign ult i64 %142, %107
  br i1 %143, label %144, label %152

144:                                              ; preds = %141
  %145 = zext i32 %112 to i64
  %146 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %145
  %147 = load bfloat, ptr addrspace(1) %146, align 2, !tbaa !11
  %148 = fmul float %79, %113
  %149 = fptrunc float %148 to bfloat
  %150 = fmul bfloat %147, %149
  %151 = getelementptr inbounds nuw i8, ptr addrspace(1) %110, i64 2
  store bfloat %150, ptr addrspace(1) %151, align 2, !tbaa !11
  br label %152

152:                                              ; preds = %144, %141
  %153 = or disjoint i64 %16, 2
  %154 = icmp samesign ult i64 %153, %107
  br i1 %154, label %155, label %164

155:                                              ; preds = %152
  %156 = shl i32 %112, 1
  %157 = zext i32 %156 to i64
  %158 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %157
  %159 = load bfloat, ptr addrspace(1) %158, align 2, !tbaa !11
  %160 = fmul float %78, %113
  %161 = fptrunc float %160 to bfloat
  %162 = fmul bfloat %159, %161
  %163 = getelementptr inbounds nuw i8, ptr addrspace(1) %110, i64 4
  store bfloat %162, ptr addrspace(1) %163, align 2, !tbaa !11
  br label %164

164:                                              ; preds = %155, %152
  %165 = or disjoint i64 %16, 3
  %166 = icmp samesign ult i64 %165, %107
  br i1 %166, label %167, label %176

167:                                              ; preds = %164, %114
  %168 = mul i32 %112, 3
  %169 = zext i32 %168 to i64
  %170 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %169
  %171 = load bfloat, ptr addrspace(1) %170, align 2, !tbaa !11
  %172 = fmul float %77, %113
  %173 = fptrunc float %172 to bfloat
  %174 = fmul bfloat %171, %173
  %175 = getelementptr inbounds nuw i8, ptr addrspace(1) %110, i64 6
  store bfloat %174, ptr addrspace(1) %175, align 2, !tbaa !11
  br label %176

176:                                              ; preds = %167, %164
  ret void
}

; Function Attrs: mustprogress nounwind uwtable
define linkonce_odr void @_Z10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjj(ptr addrspace(1) noundef %0, ptr addrspace(1) noundef %1, ptr addrspace(1) noundef %2, ptr addrspace(2) noundef align 4 dereferenceable(4) %3, ptr addrspace(2) noundef align 4 dereferenceable(4) %4, ptr addrspace(2) noundef align 4 dereferenceable(4) %5, i32 noundef %6, i32 noundef %7, i32 noundef %8, i32 noundef %9, i32 noundef %10) #0 {
  %12 = zext i32 %6 to i64
  %13 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %14 = zext i32 %13 to i64
  %15 = mul nuw i64 %14, %12
  %16 = shl i32 %7, 2
  %17 = zext i32 %16 to i64
  %18 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %0, i64 %15
  %19 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %17
  %20 = load i32, ptr addrspace(2) %5, align 4, !tbaa !7
  %21 = mul i32 %16, %20
  %22 = zext i32 %21 to i64
  %23 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %22
  %24 = icmp eq i32 %13, 0
  br i1 %24, label %27, label %25

25:                                               ; preds = %11
  %26 = shl i32 %8, 2
  br label %31

27:                                               ; preds = %92, %11
  %28 = phi float [ 0.000000e+00, %11 ], [ %93, %92 ]
  %29 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %28) #3
  %30 = icmp eq i32 %10, 0
  br i1 %30, label %96, label %99

31:                                               ; preds = %25, %92
  %32 = phi i32 [ 0, %25 ], [ %94, %92 ]
  %33 = phi float [ 0.000000e+00, %25 ], [ %93, %92 ]
  %34 = add i32 %32, %16
  %35 = add i32 %34, 4
  %36 = icmp ugt i32 %35, %13
  %37 = zext i32 %32 to i64
  br i1 %36, label %53, label %38

38:                                               ; preds = %31
  %39 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %40 = load bfloat, ptr addrspace(1) %39, align 2, !tbaa !11
  %41 = fpext bfloat %40 to float
  %42 = tail call float @llvm.fmuladd.f32(float %41, float %41, float %33)
  %43 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %44 = getelementptr inbounds nuw i8, ptr addrspace(1) %43, i64 2
  %45 = load bfloat, ptr addrspace(1) %44, align 2, !tbaa !11
  %46 = fpext bfloat %45 to float
  %47 = tail call float @llvm.fmuladd.f32(float %46, float %46, float %42)
  %48 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %49 = getelementptr inbounds nuw i8, ptr addrspace(1) %48, i64 4
  %50 = load bfloat, ptr addrspace(1) %49, align 2, !tbaa !11
  %51 = fpext bfloat %50 to float
  %52 = tail call float @llvm.fmuladd.f32(float %51, float %51, float %47)
  br label %85

53:                                               ; preds = %31
  %54 = zext i32 %34 to i64
  %55 = icmp ult i32 %34, %13
  br i1 %55, label %56, label %61

56:                                               ; preds = %53
  %57 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %58 = load bfloat, ptr addrspace(1) %57, align 2, !tbaa !11
  %59 = fpext bfloat %58 to float
  %60 = tail call float @llvm.fmuladd.f32(float %59, float %59, float %33)
  br label %61

61:                                               ; preds = %53, %56
  %62 = phi float [ %60, %56 ], [ %33, %53 ]
  %63 = or disjoint i64 %54, 1
  %64 = icmp samesign ult i64 %63, %14
  br i1 %64, label %65, label %71

65:                                               ; preds = %61
  %66 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %67 = getelementptr inbounds nuw i8, ptr addrspace(1) %66, i64 2
  %68 = load bfloat, ptr addrspace(1) %67, align 2, !tbaa !11
  %69 = fpext bfloat %68 to float
  %70 = tail call float @llvm.fmuladd.f32(float %69, float %69, float %62)
  br label %71

71:                                               ; preds = %65, %61
  %72 = phi float [ %70, %65 ], [ %62, %61 ]
  %73 = or disjoint i64 %54, 2
  %74 = icmp samesign ult i64 %73, %14
  br i1 %74, label %75, label %81

75:                                               ; preds = %71
  %76 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %77 = getelementptr inbounds nuw i8, ptr addrspace(1) %76, i64 4
  %78 = load bfloat, ptr addrspace(1) %77, align 2, !tbaa !11
  %79 = fpext bfloat %78 to float
  %80 = tail call float @llvm.fmuladd.f32(float %79, float %79, float %72)
  br label %81

81:                                               ; preds = %75, %71
  %82 = phi float [ %80, %75 ], [ %72, %71 ]
  %83 = or disjoint i64 %54, 3
  %84 = icmp samesign ult i64 %83, %14
  br i1 %84, label %85, label %92

85:                                               ; preds = %81, %38
  %86 = phi float [ %52, %38 ], [ %82, %81 ]
  %87 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %88 = getelementptr inbounds nuw i8, ptr addrspace(1) %87, i64 6
  %89 = load bfloat, ptr addrspace(1) %88, align 2, !tbaa !11
  %90 = fpext bfloat %89 to float
  %91 = tail call float @llvm.fmuladd.f32(float %90, float %90, float %86)
  br label %92

92:                                               ; preds = %85, %81
  %93 = phi float [ %82, %81 ], [ %91, %85 ]
  %94 = add i32 %32, %26
  %95 = icmp ult i32 %94, %13
  br i1 %95, label %31, label %27, !llvm.loop !15

96:                                               ; preds = %27
  %97 = zext i32 %9 to i64
  %98 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums, i64 %97
  store float 0.000000e+00, ptr addrspace(3) %98, align 4, !tbaa !13
  br label %99

99:                                               ; preds = %96, %27
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  %100 = icmp eq i32 %9, 0
  br i1 %100, label %101, label %104

101:                                              ; preds = %99
  %102 = zext i32 %10 to i64
  %103 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums, i64 %102
  store float %29, ptr addrspace(3) %103, align 4, !tbaa !13
  br label %104

104:                                              ; preds = %101, %99
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  br i1 %30, label %105, label %117

105:                                              ; preds = %104
  %106 = zext i32 %9 to i64
  %107 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums, i64 %106
  %108 = load float, ptr addrspace(3) %107, align 4, !tbaa !13
  %109 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %108) #3
  br i1 %100, label %110, label %117

110:                                              ; preds = %105
  %111 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %112 = uitofp i32 %111 to float
  %113 = fdiv float %109, %112
  %114 = load float, ptr addrspace(2) %3, align 4, !tbaa !13
  %115 = fadd float %114, %113
  %116 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %115) #3
  store float %116, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean, align 4, !tbaa !13
  br label %117

117:                                              ; preds = %105, %110, %104
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  %118 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %119 = zext i32 %118 to i64
  %120 = mul nuw i64 %119, %12
  %121 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %2, i64 %120
  %122 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %121, i64 %17
  %123 = icmp eq i32 %118, 0
  br i1 %123, label %128, label %124

124:                                              ; preds = %117
  %125 = load i32, ptr addrspace(2) %5, align 4
  %126 = load float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean, align 4
  %127 = shl i32 %8, 2
  br label %129

128:                                              ; preds = %245, %117
  ret void

129:                                              ; preds = %124, %245
  %130 = phi i32 [ 0, %124 ], [ %246, %245 ]
  %131 = add i32 %130, %16
  %132 = add i32 %131, 4
  %133 = icmp ugt i32 %132, %118
  br i1 %133, label %173, label %134

134:                                              ; preds = %129
  %135 = zext i32 %130 to i64
  %136 = mul i32 %125, %130
  %137 = zext i32 %136 to i64
  %138 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %137
  %139 = load bfloat, ptr addrspace(1) %138, align 2, !tbaa !11
  %140 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %135
  %141 = load bfloat, ptr addrspace(1) %140, align 2, !tbaa !11
  %142 = fpext bfloat %141 to float
  %143 = fmul float %126, %142
  %144 = fptrunc float %143 to bfloat
  %145 = fmul bfloat %139, %144
  %146 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %135
  store bfloat %145, ptr addrspace(1) %146, align 2, !tbaa !11
  %147 = or disjoint i64 %135, 1
  %148 = trunc nuw i64 %147 to i32
  %149 = mul i32 %125, %148
  %150 = zext i32 %149 to i64
  %151 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %150
  %152 = load bfloat, ptr addrspace(1) %151, align 2, !tbaa !11
  %153 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %147
  %154 = load bfloat, ptr addrspace(1) %153, align 2, !tbaa !11
  %155 = fpext bfloat %154 to float
  %156 = fmul float %126, %155
  %157 = fptrunc float %156 to bfloat
  %158 = fmul bfloat %152, %157
  %159 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %147
  store bfloat %158, ptr addrspace(1) %159, align 2, !tbaa !11
  %160 = or disjoint i64 %135, 2
  %161 = trunc nuw i64 %160 to i32
  %162 = mul i32 %125, %161
  %163 = zext i32 %162 to i64
  %164 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %163
  %165 = load bfloat, ptr addrspace(1) %164, align 2, !tbaa !11
  %166 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %160
  %167 = load bfloat, ptr addrspace(1) %166, align 2, !tbaa !11
  %168 = fpext bfloat %167 to float
  %169 = fmul float %126, %168
  %170 = fptrunc float %169 to bfloat
  %171 = fmul bfloat %165, %170
  %172 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %160
  store bfloat %171, ptr addrspace(1) %172, align 2, !tbaa !11
  br label %228

173:                                              ; preds = %129
  %174 = load i32, ptr addrspace(2) %5, align 4
  %175 = load float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean, align 4
  %176 = zext i32 %130 to i64
  %177 = zext i32 %131 to i64
  %178 = icmp ult i32 %131, %118
  br i1 %178, label %179, label %191

179:                                              ; preds = %173
  %180 = mul i32 %174, %130
  %181 = zext i32 %180 to i64
  %182 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %181
  %183 = load bfloat, ptr addrspace(1) %182, align 2, !tbaa !11
  %184 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %176
  %185 = load bfloat, ptr addrspace(1) %184, align 2, !tbaa !11
  %186 = fpext bfloat %185 to float
  %187 = fmul float %175, %186
  %188 = fptrunc float %187 to bfloat
  %189 = fmul bfloat %183, %188
  %190 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %176
  store bfloat %189, ptr addrspace(1) %190, align 2, !tbaa !11
  br label %191

191:                                              ; preds = %173, %179
  %192 = or disjoint i64 %177, 1
  %193 = icmp samesign ult i64 %192, %119
  br i1 %193, label %194, label %208

194:                                              ; preds = %191
  %195 = or disjoint i64 %176, 1
  %196 = trunc nuw i64 %195 to i32
  %197 = mul i32 %174, %196
  %198 = zext i32 %197 to i64
  %199 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %198
  %200 = load bfloat, ptr addrspace(1) %199, align 2, !tbaa !11
  %201 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %195
  %202 = load bfloat, ptr addrspace(1) %201, align 2, !tbaa !11
  %203 = fpext bfloat %202 to float
  %204 = fmul float %175, %203
  %205 = fptrunc float %204 to bfloat
  %206 = fmul bfloat %200, %205
  %207 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %195
  store bfloat %206, ptr addrspace(1) %207, align 2, !tbaa !11
  br label %208

208:                                              ; preds = %194, %191
  %209 = or disjoint i64 %177, 2
  %210 = icmp samesign ult i64 %209, %119
  br i1 %210, label %211, label %225

211:                                              ; preds = %208
  %212 = or disjoint i64 %176, 2
  %213 = trunc nuw i64 %212 to i32
  %214 = mul i32 %174, %213
  %215 = zext i32 %214 to i64
  %216 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %215
  %217 = load bfloat, ptr addrspace(1) %216, align 2, !tbaa !11
  %218 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %212
  %219 = load bfloat, ptr addrspace(1) %218, align 2, !tbaa !11
  %220 = fpext bfloat %219 to float
  %221 = fmul float %175, %220
  %222 = fptrunc float %221 to bfloat
  %223 = fmul bfloat %217, %222
  %224 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %212
  store bfloat %223, ptr addrspace(1) %224, align 2, !tbaa !11
  br label %225

225:                                              ; preds = %211, %208
  %226 = or disjoint i64 %177, 3
  %227 = icmp samesign ult i64 %226, %119
  br i1 %227, label %228, label %245

228:                                              ; preds = %225, %134
  %229 = phi i64 [ %135, %134 ], [ %176, %225 ]
  %230 = phi i32 [ %125, %134 ], [ %174, %225 ]
  %231 = phi float [ %126, %134 ], [ %175, %225 ]
  %232 = or disjoint i64 %229, 3
  %233 = trunc nuw i64 %232 to i32
  %234 = mul i32 %230, %233
  %235 = zext i32 %234 to i64
  %236 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %235
  %237 = load bfloat, ptr addrspace(1) %236, align 2, !tbaa !11
  %238 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %232
  %239 = load bfloat, ptr addrspace(1) %238, align 2, !tbaa !11
  %240 = fpext bfloat %239 to float
  %241 = fmul float %231, %240
  %242 = fptrunc float %241 to bfloat
  %243 = fmul bfloat %237, %242
  %244 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %122, i64 %232
  store bfloat %243, ptr addrspace(1) %244, align 2, !tbaa !11
  br label %245

245:                                              ; preds = %228, %225
  %246 = add i32 %130, %127
  %247 = icmp ult i32 %246, %118
  br i1 %247, label %129, label %128, !llvm.loop !17
}

; Function Attrs: mustprogress nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare float @llvm.fmuladd.f32(float, float, float) #1

declare noundef float @"\01air.simd_sum.f32"(float noundef) local_unnamed_addr #2

declare void @"\01air.wg.barrier"(i32 noundef) local_unnamed_addr #2

declare noundef float @"\01air.rsqrt.f32"(float noundef) local_unnamed_addr #2

attributes #0 = { mustprogress nounwind uwtable "frame-pointer"="non-leaf-no-reserve" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="apple-m5" "target-features"="+CONTEXTIDREL2,+aes,+alternate-sextload-cvt-f32-pattern,+altnzcv,+am,+amvs,+arith-bcc-fusion,+arith-cbz-fusion,+bf16,+bti,+ccdp,+ccidx,+ccpp,+complxnum,+crc,+cssc,+disable-latency-sched-heuristic,+dit,+dotprod,+ecv,+el2vmsa,+el3,+fgt,+flagm,+fp-armv8,+fp16fml,+fpac,+fptoint,+fullfp16,+fuse-address,+fuse-adrp-add,+fuse-arith-logic,+fuse-crypto-eor,+fuse-csel,+fuse-literals,+hbc,+hcx,+i8mm,+jsconv,+lor,+lse,+lse2,+max-interleave-factor-4,+mpam,+mte,+neon,+no-zcz-fpr64,+nv,+pan,+pan-rwv,+pauth,+perfmon,+predres,+ras,+rcpc,+rcpc-immo,+rdm,+sb,+sel2,+sha2,+sha3,+sme,+sme-b16b16,+sme-f16f16,+sme-f64f64,+sme-i16i64,+sme2,+sme2p1,+spe-eef,+specres2,+specrestrict,+ssbs,+sve-b16b16,+tlb-rmi,+tracev8.4,+uaops,+v8.1a,+v8.2a,+v8.3a,+v8.4a,+v8.5a,+v8.6a,+v8.7a,+v8a,+vh,+wfxt,+xs,+zcm-fpr128,+zcm-gpr64,+zcz-fpr128,+zcz-gpr32,+zcz-gpr64,-a320,-addr-lsl-slow-14,-aggressive-fma,-aggressive-interleaving,-alu-lsl-fast,-ascend-store-address,-avoid-ldapur,-balance-fp-ops,-brbe,-btie,-call-saved-x10,-call-saved-x11,-call-saved-x12,-call-saved-x13,-call-saved-x14,-call-saved-x15,-call-saved-x18,-call-saved-x8,-call-saved-x9,-chk,-clrbhb,-cmh,-cmp-bcc-fusion,-cmpbr,-cpa,-crypto,-d128,-disable-fast-inc-vl,-disable-ldp,-disable-maximize-scalable-bandwidth,-disable-stp,-disable-unpredicated-ld-st-lower,-enable-select-opt,-ete,-execute-only,-exynos-cheap-as-move,-f16f32dot,-f16f32mm,-f16mm,-f32mm,-f64mm,-f8f16mm,-f8f32mm,-faminmax,-fix-cortex-a53-835769,-fmv,-force-32bit-jump-tables,-fp8,-fp8dot2,-fp8dot4,-fp8fma,-fprcvt,-fujitsu-monaka,-fuse-addsub-2reg-const1,-fuse-aes,-fuse-cset,-gcie,-gcs,-harden-sls-blr,-harden-sls-nocomdat,-harden-sls-retbr,-ite,-ldp-aligned-only,-ls64,-lscp,-lse128,-lsfe,-lsui,-lut,-mec,-mops,-mops-go,-mpamv2,-mtetc,-nmi,-no-bti-at-return-twice,-no-neg-immediates,-no-sve-fp-ld1r,-occmo,-olympus,-outline-atomics,-pauth-lr,-pcdphint,-poe2,-pops,-predictable-select-expensive,-prfm-slc-target,-rand,-rasv2,-rcpc3,-reserve-lr-for-ra,-reserve-x1,-reserve-x10,-reserve-x11,-reserve-x12,-reserve-x13,-reserve-x14,-reserve-x15,-reserve-x18,-reserve-x2,-reserve-x20,-reserve-x21,-reserve-x22,-reserve-x23,-reserve-x24,-reserve-x25,-reserve-x26,-reserve-x27,-reserve-x28,-reserve-x3,-reserve-x4,-reserve-x5,-reserve-x6,-reserve-x7,-reserve-x9,-rme,-slow-misaligned-128store,-slow-paired-128,-slow-strqro-store,-sm4,-sme-f8f16,-sme-f8f32,-sme-fa64,-sme-lutv2,-sme-mop4,-sme-tmop,-sme2p2,-sme2p3,-spe,-ssve-aes,-ssve-bitperm,-ssve-fexpa,-ssve-fp8dot2,-ssve-fp8dot4,-ssve-fp8fma,-store-pair-suppress,-stp-aligned-only,-strict-align,-sve,-sve-aes,-sve-aes2,-sve-b16mm,-sve-bfscale,-sve-bitperm,-sve-f16f32mm,-sve-sha3,-sve-sm4,-sve2,-sve2-aes,-sve2-bitperm,-sve2-sha3,-sve2-sm4,-sve2p1,-sve2p2,-sve2p3,-tagged-globals,-tev,-the,-tlbid,-tlbiw,-tpidr-el1,-tpidr-el2,-tpidr-el3,-tpidrro-el0,-trbe,-use-experimental-zeroing-pseudos,-use-fixed-over-scalable-if-equal-cost,-use-postra-scheduler,-use-reciprocal-square-root,-use-wzr-to-vec-move,-v8.8a,-v8.9a,-v8r,-v9.1a,-v9.2a,-v9.3a,-v9.4a,-v9.5a,-v9.6a,-v9.7a,-v9a,-zcm-fpr32,-zcm-fpr64,-zcm-gpr32,-zcz-fp-workaround" }
attributes #1 = { mustprogress nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none) }
attributes #2 = { "frame-pointer"="non-leaf-no-reserve" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="apple-m5" "target-features"="+CONTEXTIDREL2,+aes,+alternate-sextload-cvt-f32-pattern,+altnzcv,+am,+amvs,+arith-bcc-fusion,+arith-cbz-fusion,+bf16,+bti,+ccdp,+ccidx,+ccpp,+complxnum,+crc,+cssc,+disable-latency-sched-heuristic,+dit,+dotprod,+ecv,+el2vmsa,+el3,+fgt,+flagm,+fp-armv8,+fp16fml,+fpac,+fptoint,+fullfp16,+fuse-address,+fuse-adrp-add,+fuse-arith-logic,+fuse-crypto-eor,+fuse-csel,+fuse-literals,+hbc,+hcx,+i8mm,+jsconv,+lor,+lse,+lse2,+max-interleave-factor-4,+mpam,+mte,+neon,+no-zcz-fpr64,+nv,+pan,+pan-rwv,+pauth,+perfmon,+predres,+ras,+rcpc,+rcpc-immo,+rdm,+sb,+sel2,+sha2,+sha3,+sme,+sme-b16b16,+sme-f16f16,+sme-f64f64,+sme-i16i64,+sme2,+sme2p1,+spe-eef,+specres2,+specrestrict,+ssbs,+sve-b16b16,+tlb-rmi,+tracev8.4,+uaops,+v8.1a,+v8.2a,+v8.3a,+v8.4a,+v8.5a,+v8.6a,+v8.7a,+v8a,+vh,+wfxt,+xs,+zcm-fpr128,+zcm-gpr64,+zcz-fpr128,+zcz-gpr32,+zcz-gpr64,-a320,-addr-lsl-slow-14,-aggressive-fma,-aggressive-interleaving,-alu-lsl-fast,-ascend-store-address,-avoid-ldapur,-balance-fp-ops,-brbe,-btie,-call-saved-x10,-call-saved-x11,-call-saved-x12,-call-saved-x13,-call-saved-x14,-call-saved-x15,-call-saved-x18,-call-saved-x8,-call-saved-x9,-chk,-clrbhb,-cmh,-cmp-bcc-fusion,-cmpbr,-cpa,-crypto,-d128,-disable-fast-inc-vl,-disable-ldp,-disable-maximize-scalable-bandwidth,-disable-stp,-disable-unpredicated-ld-st-lower,-enable-select-opt,-ete,-execute-only,-exynos-cheap-as-move,-f16f32dot,-f16f32mm,-f16mm,-f32mm,-f64mm,-f8f16mm,-f8f32mm,-faminmax,-fix-cortex-a53-835769,-fmv,-force-32bit-jump-tables,-fp8,-fp8dot2,-fp8dot4,-fp8fma,-fprcvt,-fujitsu-monaka,-fuse-addsub-2reg-const1,-fuse-aes,-fuse-cset,-gcie,-gcs,-harden-sls-blr,-harden-sls-nocomdat,-harden-sls-retbr,-ite,-ldp-aligned-only,-ls64,-lscp,-lse128,-lsfe,-lsui,-lut,-mec,-mops,-mops-go,-mpamv2,-mtetc,-nmi,-no-bti-at-return-twice,-no-neg-immediates,-no-sve-fp-ld1r,-occmo,-olympus,-outline-atomics,-pauth-lr,-pcdphint,-poe2,-pops,-predictable-select-expensive,-prfm-slc-target,-rand,-rasv2,-rcpc3,-reserve-lr-for-ra,-reserve-x1,-reserve-x10,-reserve-x11,-reserve-x12,-reserve-x13,-reserve-x14,-reserve-x15,-reserve-x18,-reserve-x2,-reserve-x20,-reserve-x21,-reserve-x22,-reserve-x23,-reserve-x24,-reserve-x25,-reserve-x26,-reserve-x27,-reserve-x28,-reserve-x3,-reserve-x4,-reserve-x5,-reserve-x6,-reserve-x7,-reserve-x9,-rme,-slow-misaligned-128store,-slow-paired-128,-slow-strqro-store,-sm4,-sme-f8f16,-sme-f8f32,-sme-fa64,-sme-lutv2,-sme-mop4,-sme-tmop,-sme2p2,-sme2p3,-spe,-ssve-aes,-ssve-bitperm,-ssve-fexpa,-ssve-fp8dot2,-ssve-fp8dot4,-ssve-fp8fma,-store-pair-suppress,-stp-aligned-only,-strict-align,-sve,-sve-aes,-sve-aes2,-sve-b16mm,-sve-bfscale,-sve-bitperm,-sve-f16f32mm,-sve-sha3,-sve-sm4,-sve2,-sve2-aes,-sve2-bitperm,-sve2-sha3,-sve2-sm4,-sve2p1,-sve2p2,-sve2p3,-tagged-globals,-tev,-the,-tlbid,-tlbiw,-tpidr-el1,-tpidr-el2,-tpidr-el3,-tpidrro-el0,-trbe,-use-experimental-zeroing-pseudos,-use-fixed-over-scalable-if-equal-cost,-use-postra-scheduler,-use-reciprocal-square-root,-use-wzr-to-vec-move,-v8.8a,-v8.9a,-v8r,-v9.1a,-v9.2a,-v9.3a,-v9.4a,-v9.5a,-v9.6a,-v9.7a,-v9a,-zcm-fpr32,-zcm-fpr64,-zcm-gpr32,-zcz-fp-workaround" }
attributes #3 = { nounwind }

!llvm.module.flags = !{!0, !1, !2, !3, !4, !5}
!llvm.ident = !{!6}
!llvm.errno.tbaa = !{!7}

!0 = !{i32 2, !"SDK Version", [2 x i32] [i32 27, i32 2]}
!1 = !{i32 7, !"Dwarf Version", i32 4}
!2 = !{i32 1, !"wchar_size", i32 4}
!3 = !{i32 8, !"PIC Level", i32 2}
!4 = !{i32 7, !"uwtable", i32 2}
!5 = !{i32 7, !"frame-pointer", i32 4}
!6 = !{!"clang version 22.1.8"}
!7 = !{!8, !8, i64 0}
!8 = !{!"int", !9, i64 0}
!9 = !{!"omnipotent char", !10, i64 0}
!10 = !{!"Simple C++ TBAA"}
!11 = !{!12, !12, i64 0}
!12 = !{!"__bf16", !9, i64 0}
!13 = !{!14, !14, i64 0}
!14 = !{!"float", !9, i64 0}
!15 = distinct !{!15, !16}
!16 = !{!"llvm.loop.mustprogress"}
!17 = distinct !{!17, !16}

; Hand-written kernel metadata (laptop fixture): the dxmt/modular AIR layout, not compiler output.
!air.kernel = !{!900, !920}
!900 = !{ptr @_Z14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjj, !901, !902}
!901 = !{}
!902 = !{!903, !904, !905, !906, !907, !908, !909, !910, !911, !912}
!903 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"x"}
!904 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"w"}
!905 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"out"}
!906 = !{i32 3, !"air.buffer", !"air.location_index", i32 3, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"eps"}
!907 = !{i32 4, !"air.buffer", !"air.location_index", i32 4, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"axis_size"}
!908 = !{i32 5, !"air.buffer", !"air.location_index", i32 5, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"uint", !"air.arg_name", !"w_stride"}
!909 = !{i32 6, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"gid"}
!910 = !{i32 7, !"air.thread_position_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lid"}
!911 = !{i32 8, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!912 = !{i32 9, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
!920 = !{ptr @_Z10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjj, !901, !921}
!921 = !{!903, !904, !905, !906, !907, !908, !909, !910, !922, !923, !924}
!922 = !{i32 8, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lsize"}
!923 = !{i32 9, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_lane_id"}
!924 = !{i32 10, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"simd_group_id"}
