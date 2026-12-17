; laptop fixture; !air.kernel hand-written from the dxmt/modular layout, not compiler output
; ModuleID = 'mlx_rms_bf16.contract-off.cpp'
source_filename = "mlx_rms_bf16.contract-off.cpp"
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
  br i1 %24, label %44, label %25

25:                                               ; preds = %10
  %26 = load bfloat, ptr addrspace(1) %18, align 2, !tbaa !11
  %27 = fpext bfloat %26 to float
  %28 = fmul float %27, %27
  %29 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 2
  %30 = load bfloat, ptr addrspace(1) %29, align 2, !tbaa !11
  %31 = fpext bfloat %30 to float
  %32 = fmul float %31, %31
  %33 = fadd float %28, %32
  %34 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 4
  %35 = load bfloat, ptr addrspace(1) %34, align 2, !tbaa !11
  %36 = fpext bfloat %35 to float
  %37 = fmul float %36, %36
  %38 = fadd float %33, %37
  %39 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 6
  %40 = load bfloat, ptr addrspace(1) %39, align 2, !tbaa !11
  %41 = fpext bfloat %40 to float
  %42 = fmul float %41, %41
  %43 = fadd float %38, %42
  br label %82

44:                                               ; preds = %10
  %45 = icmp ult i32 %15, %12
  br i1 %45, label %46, label %49

46:                                               ; preds = %44
  %47 = load bfloat, ptr addrspace(1) %18, align 2, !tbaa !11
  %48 = fpext bfloat %47 to float
  br label %49

49:                                               ; preds = %44, %46
  %50 = phi float [ %48, %46 ], [ 0.000000e+00, %44 ]
  %51 = fmul float %50, %50
  %52 = or disjoint i64 %16, 1
  %53 = icmp samesign ult i64 %52, %13
  br i1 %53, label %54, label %58

54:                                               ; preds = %49
  %55 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 2
  %56 = load bfloat, ptr addrspace(1) %55, align 2, !tbaa !11
  %57 = fpext bfloat %56 to float
  br label %58

58:                                               ; preds = %54, %49
  %59 = phi float [ %57, %54 ], [ 0.000000e+00, %49 ]
  %60 = fmul float %59, %59
  %61 = fadd float %51, %60
  %62 = or disjoint i64 %16, 2
  %63 = icmp samesign ult i64 %62, %13
  br i1 %63, label %64, label %68

64:                                               ; preds = %58
  %65 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 4
  %66 = load bfloat, ptr addrspace(1) %65, align 2, !tbaa !11
  %67 = fpext bfloat %66 to float
  br label %68

68:                                               ; preds = %64, %58
  %69 = phi float [ %67, %64 ], [ 0.000000e+00, %58 ]
  %70 = fmul float %69, %69
  %71 = fadd float %61, %70
  %72 = or disjoint i64 %16, 3
  %73 = icmp samesign ult i64 %72, %13
  br i1 %73, label %74, label %78

74:                                               ; preds = %68
  %75 = getelementptr inbounds nuw i8, ptr addrspace(1) %18, i64 6
  %76 = load bfloat, ptr addrspace(1) %75, align 2, !tbaa !11
  %77 = fpext bfloat %76 to float
  br label %78

78:                                               ; preds = %74, %68
  %79 = phi float [ %77, %74 ], [ 0.000000e+00, %68 ]
  %80 = fmul float %79, %79
  %81 = fadd float %71, %80
  br label %82

82:                                               ; preds = %25, %78
  %83 = phi float [ %79, %78 ], [ %41, %25 ]
  %84 = phi float [ %69, %78 ], [ %36, %25 ]
  %85 = phi float [ %59, %78 ], [ %31, %25 ]
  %86 = phi float [ %50, %78 ], [ %27, %25 ]
  %87 = phi float [ %81, %78 ], [ %43, %25 ]
  %88 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %87) #2
  %89 = icmp eq i32 %9, 0
  br i1 %89, label %90, label %93

90:                                               ; preds = %82
  %91 = zext i32 %8 to i64
  %92 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums, i64 %91
  store float 0.000000e+00, ptr addrspace(3) %92, align 4, !tbaa !13
  br label %93

93:                                               ; preds = %90, %82
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  %94 = icmp eq i32 %8, 0
  br i1 %94, label %95, label %98

95:                                               ; preds = %93
  %96 = zext i32 %9 to i64
  %97 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums, i64 %96
  store float %88, ptr addrspace(3) %97, align 4, !tbaa !13
  br label %98

98:                                               ; preds = %95, %93
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  br i1 %89, label %99, label %111

99:                                               ; preds = %98
  %100 = zext i32 %8 to i64
  %101 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE10local_sums, i64 %100
  %102 = load float, ptr addrspace(3) %101, align 4, !tbaa !13
  %103 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %102) #2
  br i1 %94, label %104, label %111

104:                                              ; preds = %99
  %105 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %106 = uitofp i32 %105 to float
  %107 = fdiv float %103, %106
  %108 = load float, ptr addrspace(2) %3, align 4, !tbaa !13
  %109 = fadd float %108, %107
  %110 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %109) #2
  store float %110, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE14local_inv_mean, align 4, !tbaa !13
  br label %111

111:                                              ; preds = %99, %104, %98
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  %112 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %113 = zext i32 %112 to i64
  %114 = mul nuw i64 %113, %11
  %115 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %2, i64 %114
  %116 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %115, i64 %16
  %117 = icmp ugt i32 %23, %112
  %118 = load i32, ptr addrspace(2) %5, align 4
  %119 = load float, ptr addrspace(3) @_ZZ14rms_single_rowIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjE14local_inv_mean, align 4
  br i1 %117, label %140, label %120

120:                                              ; preds = %111
  %121 = load bfloat, ptr addrspace(1) %22, align 2, !tbaa !11
  %122 = fmul float %86, %119
  %123 = fptrunc float %122 to bfloat
  %124 = fmul bfloat %121, %123
  store bfloat %124, ptr addrspace(1) %116, align 2, !tbaa !11
  %125 = zext i32 %118 to i64
  %126 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %125
  %127 = load bfloat, ptr addrspace(1) %126, align 2, !tbaa !11
  %128 = fmul float %85, %119
  %129 = fptrunc float %128 to bfloat
  %130 = fmul bfloat %127, %129
  %131 = getelementptr inbounds nuw i8, ptr addrspace(1) %116, i64 2
  store bfloat %130, ptr addrspace(1) %131, align 2, !tbaa !11
  %132 = shl i32 %118, 1
  %133 = zext i32 %132 to i64
  %134 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %133
  %135 = load bfloat, ptr addrspace(1) %134, align 2, !tbaa !11
  %136 = fmul float %84, %119
  %137 = fptrunc float %136 to bfloat
  %138 = fmul bfloat %135, %137
  %139 = getelementptr inbounds nuw i8, ptr addrspace(1) %116, i64 4
  store bfloat %138, ptr addrspace(1) %139, align 2, !tbaa !11
  br label %173

140:                                              ; preds = %111
  %141 = icmp ult i32 %15, %112
  br i1 %141, label %142, label %147

142:                                              ; preds = %140
  %143 = load bfloat, ptr addrspace(1) %22, align 2, !tbaa !11
  %144 = fmul float %86, %119
  %145 = fptrunc float %144 to bfloat
  %146 = fmul bfloat %143, %145
  store bfloat %146, ptr addrspace(1) %116, align 2, !tbaa !11
  br label %147

147:                                              ; preds = %140, %142
  %148 = or disjoint i64 %16, 1
  %149 = icmp samesign ult i64 %148, %113
  br i1 %149, label %150, label %158

150:                                              ; preds = %147
  %151 = zext i32 %118 to i64
  %152 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %151
  %153 = load bfloat, ptr addrspace(1) %152, align 2, !tbaa !11
  %154 = fmul float %85, %119
  %155 = fptrunc float %154 to bfloat
  %156 = fmul bfloat %153, %155
  %157 = getelementptr inbounds nuw i8, ptr addrspace(1) %116, i64 2
  store bfloat %156, ptr addrspace(1) %157, align 2, !tbaa !11
  br label %158

158:                                              ; preds = %150, %147
  %159 = or disjoint i64 %16, 2
  %160 = icmp samesign ult i64 %159, %113
  br i1 %160, label %161, label %170

161:                                              ; preds = %158
  %162 = shl i32 %118, 1
  %163 = zext i32 %162 to i64
  %164 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %163
  %165 = load bfloat, ptr addrspace(1) %164, align 2, !tbaa !11
  %166 = fmul float %84, %119
  %167 = fptrunc float %166 to bfloat
  %168 = fmul bfloat %165, %167
  %169 = getelementptr inbounds nuw i8, ptr addrspace(1) %116, i64 4
  store bfloat %168, ptr addrspace(1) %169, align 2, !tbaa !11
  br label %170

170:                                              ; preds = %161, %158
  %171 = or disjoint i64 %16, 3
  %172 = icmp samesign ult i64 %171, %113
  br i1 %172, label %173, label %182

173:                                              ; preds = %170, %120
  %174 = mul i32 %118, 3
  %175 = zext i32 %174 to i64
  %176 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %22, i64 %175
  %177 = load bfloat, ptr addrspace(1) %176, align 2, !tbaa !11
  %178 = fmul float %83, %119
  %179 = fptrunc float %178 to bfloat
  %180 = fmul bfloat %177, %179
  %181 = getelementptr inbounds nuw i8, ptr addrspace(1) %116, i64 6
  store bfloat %180, ptr addrspace(1) %181, align 2, !tbaa !11
  br label %182

182:                                              ; preds = %173, %170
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

27:                                               ; preds = %99, %11
  %28 = phi float [ 0.000000e+00, %11 ], [ %100, %99 ]
  %29 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %28) #2
  %30 = icmp eq i32 %10, 0
  br i1 %30, label %103, label %106

31:                                               ; preds = %25, %99
  %32 = phi i32 [ 0, %25 ], [ %101, %99 ]
  %33 = phi float [ 0.000000e+00, %25 ], [ %100, %99 ]
  %34 = add i32 %32, %16
  %35 = add i32 %34, 4
  %36 = icmp ugt i32 %35, %13
  %37 = zext i32 %32 to i64
  br i1 %36, label %56, label %38

38:                                               ; preds = %31
  %39 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %40 = load bfloat, ptr addrspace(1) %39, align 2, !tbaa !11
  %41 = fpext bfloat %40 to float
  %42 = fmul float %41, %41
  %43 = fadd float %33, %42
  %44 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %45 = getelementptr inbounds nuw i8, ptr addrspace(1) %44, i64 2
  %46 = load bfloat, ptr addrspace(1) %45, align 2, !tbaa !11
  %47 = fpext bfloat %46 to float
  %48 = fmul float %47, %47
  %49 = fadd float %43, %48
  %50 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %51 = getelementptr inbounds nuw i8, ptr addrspace(1) %50, i64 4
  %52 = load bfloat, ptr addrspace(1) %51, align 2, !tbaa !11
  %53 = fpext bfloat %52 to float
  %54 = fmul float %53, %53
  %55 = fadd float %49, %54
  br label %91

56:                                               ; preds = %31
  %57 = zext i32 %34 to i64
  %58 = icmp ult i32 %34, %13
  br i1 %58, label %59, label %65

59:                                               ; preds = %56
  %60 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %61 = load bfloat, ptr addrspace(1) %60, align 2, !tbaa !11
  %62 = fpext bfloat %61 to float
  %63 = fmul float %62, %62
  %64 = fadd float %33, %63
  br label %65

65:                                               ; preds = %56, %59
  %66 = phi float [ %64, %59 ], [ %33, %56 ]
  %67 = or disjoint i64 %57, 1
  %68 = icmp samesign ult i64 %67, %14
  br i1 %68, label %69, label %76

69:                                               ; preds = %65
  %70 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %71 = getelementptr inbounds nuw i8, ptr addrspace(1) %70, i64 2
  %72 = load bfloat, ptr addrspace(1) %71, align 2, !tbaa !11
  %73 = fpext bfloat %72 to float
  %74 = fmul float %73, %73
  %75 = fadd float %66, %74
  br label %76

76:                                               ; preds = %69, %65
  %77 = phi float [ %75, %69 ], [ %66, %65 ]
  %78 = or disjoint i64 %57, 2
  %79 = icmp samesign ult i64 %78, %14
  br i1 %79, label %80, label %87

80:                                               ; preds = %76
  %81 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %82 = getelementptr inbounds nuw i8, ptr addrspace(1) %81, i64 4
  %83 = load bfloat, ptr addrspace(1) %82, align 2, !tbaa !11
  %84 = fpext bfloat %83 to float
  %85 = fmul float %84, %84
  %86 = fadd float %77, %85
  br label %87

87:                                               ; preds = %80, %76
  %88 = phi float [ %86, %80 ], [ %77, %76 ]
  %89 = or disjoint i64 %57, 3
  %90 = icmp samesign ult i64 %89, %14
  br i1 %90, label %91, label %99

91:                                               ; preds = %87, %38
  %92 = phi float [ %55, %38 ], [ %88, %87 ]
  %93 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %37
  %94 = getelementptr inbounds nuw i8, ptr addrspace(1) %93, i64 6
  %95 = load bfloat, ptr addrspace(1) %94, align 2, !tbaa !11
  %96 = fpext bfloat %95 to float
  %97 = fmul float %96, %96
  %98 = fadd float %92, %97
  br label %99

99:                                               ; preds = %91, %87
  %100 = phi float [ %88, %87 ], [ %98, %91 ]
  %101 = add i32 %32, %26
  %102 = icmp ult i32 %101, %13
  br i1 %102, label %31, label %27, !llvm.loop !15

103:                                              ; preds = %27
  %104 = zext i32 %9 to i64
  %105 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums, i64 %104
  store float 0.000000e+00, ptr addrspace(3) %105, align 4, !tbaa !13
  br label %106

106:                                              ; preds = %103, %27
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  %107 = icmp eq i32 %9, 0
  br i1 %107, label %108, label %111

108:                                              ; preds = %106
  %109 = zext i32 %10 to i64
  %110 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums, i64 %109
  store float %29, ptr addrspace(3) %110, align 4, !tbaa !13
  br label %111

111:                                              ; preds = %108, %106
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  br i1 %30, label %112, label %124

112:                                              ; preds = %111
  %113 = zext i32 %9 to i64
  %114 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE10local_sums, i64 %113
  %115 = load float, ptr addrspace(3) %114, align 4, !tbaa !13
  %116 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %115) #2
  br i1 %107, label %117, label %124

117:                                              ; preds = %112
  %118 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %119 = uitofp i32 %118 to float
  %120 = fdiv float %116, %119
  %121 = load float, ptr addrspace(2) %3, align 4, !tbaa !13
  %122 = fadd float %121, %120
  %123 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %122) #2
  store float %123, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean, align 4, !tbaa !13
  br label %124

124:                                              ; preds = %112, %117, %111
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  %125 = load i32, ptr addrspace(2) %4, align 4, !tbaa !7
  %126 = zext i32 %125 to i64
  %127 = mul nuw i64 %126, %12
  %128 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %2, i64 %127
  %129 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %128, i64 %17
  %130 = icmp eq i32 %125, 0
  br i1 %130, label %135, label %131

131:                                              ; preds = %124
  %132 = load i32, ptr addrspace(2) %5, align 4
  %133 = load float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean, align 4
  %134 = shl i32 %8, 2
  br label %136

135:                                              ; preds = %252, %124
  ret void

136:                                              ; preds = %131, %252
  %137 = phi i32 [ 0, %131 ], [ %253, %252 ]
  %138 = add i32 %137, %16
  %139 = add i32 %138, 4
  %140 = icmp ugt i32 %139, %125
  br i1 %140, label %180, label %141

141:                                              ; preds = %136
  %142 = zext i32 %137 to i64
  %143 = mul i32 %132, %137
  %144 = zext i32 %143 to i64
  %145 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %144
  %146 = load bfloat, ptr addrspace(1) %145, align 2, !tbaa !11
  %147 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %142
  %148 = load bfloat, ptr addrspace(1) %147, align 2, !tbaa !11
  %149 = fpext bfloat %148 to float
  %150 = fmul float %133, %149
  %151 = fptrunc float %150 to bfloat
  %152 = fmul bfloat %146, %151
  %153 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %142
  store bfloat %152, ptr addrspace(1) %153, align 2, !tbaa !11
  %154 = or disjoint i64 %142, 1
  %155 = trunc nuw i64 %154 to i32
  %156 = mul i32 %132, %155
  %157 = zext i32 %156 to i64
  %158 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %157
  %159 = load bfloat, ptr addrspace(1) %158, align 2, !tbaa !11
  %160 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %154
  %161 = load bfloat, ptr addrspace(1) %160, align 2, !tbaa !11
  %162 = fpext bfloat %161 to float
  %163 = fmul float %133, %162
  %164 = fptrunc float %163 to bfloat
  %165 = fmul bfloat %159, %164
  %166 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %154
  store bfloat %165, ptr addrspace(1) %166, align 2, !tbaa !11
  %167 = or disjoint i64 %142, 2
  %168 = trunc nuw i64 %167 to i32
  %169 = mul i32 %132, %168
  %170 = zext i32 %169 to i64
  %171 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %170
  %172 = load bfloat, ptr addrspace(1) %171, align 2, !tbaa !11
  %173 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %167
  %174 = load bfloat, ptr addrspace(1) %173, align 2, !tbaa !11
  %175 = fpext bfloat %174 to float
  %176 = fmul float %133, %175
  %177 = fptrunc float %176 to bfloat
  %178 = fmul bfloat %172, %177
  %179 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %167
  store bfloat %178, ptr addrspace(1) %179, align 2, !tbaa !11
  br label %235

180:                                              ; preds = %136
  %181 = load i32, ptr addrspace(2) %5, align 4
  %182 = load float, ptr addrspace(3) @_ZZ10rms_loopedIu6__bf16Li4EEvPU3AS1KT_S2_PU3AS1S0_RU3AS2fRU3AS2jS8_jjjjjE14local_inv_mean, align 4
  %183 = zext i32 %137 to i64
  %184 = zext i32 %138 to i64
  %185 = icmp ult i32 %138, %125
  br i1 %185, label %186, label %198

186:                                              ; preds = %180
  %187 = mul i32 %181, %137
  %188 = zext i32 %187 to i64
  %189 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %188
  %190 = load bfloat, ptr addrspace(1) %189, align 2, !tbaa !11
  %191 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %183
  %192 = load bfloat, ptr addrspace(1) %191, align 2, !tbaa !11
  %193 = fpext bfloat %192 to float
  %194 = fmul float %182, %193
  %195 = fptrunc float %194 to bfloat
  %196 = fmul bfloat %190, %195
  %197 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %183
  store bfloat %196, ptr addrspace(1) %197, align 2, !tbaa !11
  br label %198

198:                                              ; preds = %180, %186
  %199 = or disjoint i64 %184, 1
  %200 = icmp samesign ult i64 %199, %126
  br i1 %200, label %201, label %215

201:                                              ; preds = %198
  %202 = or disjoint i64 %183, 1
  %203 = trunc nuw i64 %202 to i32
  %204 = mul i32 %181, %203
  %205 = zext i32 %204 to i64
  %206 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %205
  %207 = load bfloat, ptr addrspace(1) %206, align 2, !tbaa !11
  %208 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %202
  %209 = load bfloat, ptr addrspace(1) %208, align 2, !tbaa !11
  %210 = fpext bfloat %209 to float
  %211 = fmul float %182, %210
  %212 = fptrunc float %211 to bfloat
  %213 = fmul bfloat %207, %212
  %214 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %202
  store bfloat %213, ptr addrspace(1) %214, align 2, !tbaa !11
  br label %215

215:                                              ; preds = %201, %198
  %216 = or disjoint i64 %184, 2
  %217 = icmp samesign ult i64 %216, %126
  br i1 %217, label %218, label %232

218:                                              ; preds = %215
  %219 = or disjoint i64 %183, 2
  %220 = trunc nuw i64 %219 to i32
  %221 = mul i32 %181, %220
  %222 = zext i32 %221 to i64
  %223 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %222
  %224 = load bfloat, ptr addrspace(1) %223, align 2, !tbaa !11
  %225 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %219
  %226 = load bfloat, ptr addrspace(1) %225, align 2, !tbaa !11
  %227 = fpext bfloat %226 to float
  %228 = fmul float %182, %227
  %229 = fptrunc float %228 to bfloat
  %230 = fmul bfloat %224, %229
  %231 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %219
  store bfloat %230, ptr addrspace(1) %231, align 2, !tbaa !11
  br label %232

232:                                              ; preds = %218, %215
  %233 = or disjoint i64 %184, 3
  %234 = icmp samesign ult i64 %233, %126
  br i1 %234, label %235, label %252

235:                                              ; preds = %232, %141
  %236 = phi i64 [ %142, %141 ], [ %183, %232 ]
  %237 = phi i32 [ %132, %141 ], [ %181, %232 ]
  %238 = phi float [ %133, %141 ], [ %182, %232 ]
  %239 = or disjoint i64 %236, 3
  %240 = trunc nuw i64 %239 to i32
  %241 = mul i32 %237, %240
  %242 = zext i32 %241 to i64
  %243 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %23, i64 %242
  %244 = load bfloat, ptr addrspace(1) %243, align 2, !tbaa !11
  %245 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %239
  %246 = load bfloat, ptr addrspace(1) %245, align 2, !tbaa !11
  %247 = fpext bfloat %246 to float
  %248 = fmul float %238, %247
  %249 = fptrunc float %248 to bfloat
  %250 = fmul bfloat %244, %249
  %251 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %129, i64 %239
  store bfloat %250, ptr addrspace(1) %251, align 2, !tbaa !11
  br label %252

252:                                              ; preds = %235, %232
  %253 = add i32 %137, %134
  %254 = icmp ult i32 %253, %125
  br i1 %254, label %136, label %135, !llvm.loop !17
}

declare noundef float @"\01air.simd_sum.f32"(float noundef) local_unnamed_addr #1

declare void @"\01air.wg.barrier"(i32 noundef) local_unnamed_addr #1

declare noundef float @"\01air.rsqrt.f32"(float noundef) local_unnamed_addr #1

attributes #0 = { mustprogress nounwind uwtable "frame-pointer"="non-leaf-no-reserve" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="apple-m5" "target-features"="+CONTEXTIDREL2,+aes,+alternate-sextload-cvt-f32-pattern,+altnzcv,+am,+amvs,+arith-bcc-fusion,+arith-cbz-fusion,+bf16,+bti,+ccdp,+ccidx,+ccpp,+complxnum,+crc,+cssc,+disable-latency-sched-heuristic,+dit,+dotprod,+ecv,+el2vmsa,+el3,+fgt,+flagm,+fp-armv8,+fp16fml,+fpac,+fptoint,+fullfp16,+fuse-address,+fuse-adrp-add,+fuse-arith-logic,+fuse-crypto-eor,+fuse-csel,+fuse-literals,+hbc,+hcx,+i8mm,+jsconv,+lor,+lse,+lse2,+max-interleave-factor-4,+mpam,+mte,+neon,+no-zcz-fpr64,+nv,+pan,+pan-rwv,+pauth,+perfmon,+predres,+ras,+rcpc,+rcpc-immo,+rdm,+sb,+sel2,+sha2,+sha3,+sme,+sme-b16b16,+sme-f16f16,+sme-f64f64,+sme-i16i64,+sme2,+sme2p1,+spe-eef,+specres2,+specrestrict,+ssbs,+sve-b16b16,+tlb-rmi,+tracev8.4,+uaops,+v8.1a,+v8.2a,+v8.3a,+v8.4a,+v8.5a,+v8.6a,+v8.7a,+v8a,+vh,+wfxt,+xs,+zcm-fpr128,+zcm-gpr64,+zcz-fpr128,+zcz-gpr32,+zcz-gpr64,-a320,-addr-lsl-slow-14,-aggressive-fma,-aggressive-interleaving,-alu-lsl-fast,-ascend-store-address,-avoid-ldapur,-balance-fp-ops,-brbe,-btie,-call-saved-x10,-call-saved-x11,-call-saved-x12,-call-saved-x13,-call-saved-x14,-call-saved-x15,-call-saved-x18,-call-saved-x8,-call-saved-x9,-chk,-clrbhb,-cmh,-cmp-bcc-fusion,-cmpbr,-cpa,-crypto,-d128,-disable-fast-inc-vl,-disable-ldp,-disable-maximize-scalable-bandwidth,-disable-stp,-disable-unpredicated-ld-st-lower,-enable-select-opt,-ete,-execute-only,-exynos-cheap-as-move,-f16f32dot,-f16f32mm,-f16mm,-f32mm,-f64mm,-f8f16mm,-f8f32mm,-faminmax,-fix-cortex-a53-835769,-fmv,-force-32bit-jump-tables,-fp8,-fp8dot2,-fp8dot4,-fp8fma,-fprcvt,-fujitsu-monaka,-fuse-addsub-2reg-const1,-fuse-aes,-fuse-cset,-gcie,-gcs,-harden-sls-blr,-harden-sls-nocomdat,-harden-sls-retbr,-ite,-ldp-aligned-only,-ls64,-lscp,-lse128,-lsfe,-lsui,-lut,-mec,-mops,-mops-go,-mpamv2,-mtetc,-nmi,-no-bti-at-return-twice,-no-neg-immediates,-no-sve-fp-ld1r,-occmo,-olympus,-outline-atomics,-pauth-lr,-pcdphint,-poe2,-pops,-predictable-select-expensive,-prfm-slc-target,-rand,-rasv2,-rcpc3,-reserve-lr-for-ra,-reserve-x1,-reserve-x10,-reserve-x11,-reserve-x12,-reserve-x13,-reserve-x14,-reserve-x15,-reserve-x18,-reserve-x2,-reserve-x20,-reserve-x21,-reserve-x22,-reserve-x23,-reserve-x24,-reserve-x25,-reserve-x26,-reserve-x27,-reserve-x28,-reserve-x3,-reserve-x4,-reserve-x5,-reserve-x6,-reserve-x7,-reserve-x9,-rme,-slow-misaligned-128store,-slow-paired-128,-slow-strqro-store,-sm4,-sme-f8f16,-sme-f8f32,-sme-fa64,-sme-lutv2,-sme-mop4,-sme-tmop,-sme2p2,-sme2p3,-spe,-ssve-aes,-ssve-bitperm,-ssve-fexpa,-ssve-fp8dot2,-ssve-fp8dot4,-ssve-fp8fma,-store-pair-suppress,-stp-aligned-only,-strict-align,-sve,-sve-aes,-sve-aes2,-sve-b16mm,-sve-bfscale,-sve-bitperm,-sve-f16f32mm,-sve-sha3,-sve-sm4,-sve2,-sve2-aes,-sve2-bitperm,-sve2-sha3,-sve2-sm4,-sve2p1,-sve2p2,-sve2p3,-tagged-globals,-tev,-the,-tlbid,-tlbiw,-tpidr-el1,-tpidr-el2,-tpidr-el3,-tpidrro-el0,-trbe,-use-experimental-zeroing-pseudos,-use-fixed-over-scalable-if-equal-cost,-use-postra-scheduler,-use-reciprocal-square-root,-use-wzr-to-vec-move,-v8.8a,-v8.9a,-v8r,-v9.1a,-v9.2a,-v9.3a,-v9.4a,-v9.5a,-v9.6a,-v9.7a,-v9a,-zcm-fpr32,-zcm-fpr64,-zcm-gpr32,-zcz-fp-workaround" }
attributes #1 = { "frame-pointer"="non-leaf-no-reserve" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="apple-m5" "target-features"="+CONTEXTIDREL2,+aes,+alternate-sextload-cvt-f32-pattern,+altnzcv,+am,+amvs,+arith-bcc-fusion,+arith-cbz-fusion,+bf16,+bti,+ccdp,+ccidx,+ccpp,+complxnum,+crc,+cssc,+disable-latency-sched-heuristic,+dit,+dotprod,+ecv,+el2vmsa,+el3,+fgt,+flagm,+fp-armv8,+fp16fml,+fpac,+fptoint,+fullfp16,+fuse-address,+fuse-adrp-add,+fuse-arith-logic,+fuse-crypto-eor,+fuse-csel,+fuse-literals,+hbc,+hcx,+i8mm,+jsconv,+lor,+lse,+lse2,+max-interleave-factor-4,+mpam,+mte,+neon,+no-zcz-fpr64,+nv,+pan,+pan-rwv,+pauth,+perfmon,+predres,+ras,+rcpc,+rcpc-immo,+rdm,+sb,+sel2,+sha2,+sha3,+sme,+sme-b16b16,+sme-f16f16,+sme-f64f64,+sme-i16i64,+sme2,+sme2p1,+spe-eef,+specres2,+specrestrict,+ssbs,+sve-b16b16,+tlb-rmi,+tracev8.4,+uaops,+v8.1a,+v8.2a,+v8.3a,+v8.4a,+v8.5a,+v8.6a,+v8.7a,+v8a,+vh,+wfxt,+xs,+zcm-fpr128,+zcm-gpr64,+zcz-fpr128,+zcz-gpr32,+zcz-gpr64,-a320,-addr-lsl-slow-14,-aggressive-fma,-aggressive-interleaving,-alu-lsl-fast,-ascend-store-address,-avoid-ldapur,-balance-fp-ops,-brbe,-btie,-call-saved-x10,-call-saved-x11,-call-saved-x12,-call-saved-x13,-call-saved-x14,-call-saved-x15,-call-saved-x18,-call-saved-x8,-call-saved-x9,-chk,-clrbhb,-cmh,-cmp-bcc-fusion,-cmpbr,-cpa,-crypto,-d128,-disable-fast-inc-vl,-disable-ldp,-disable-maximize-scalable-bandwidth,-disable-stp,-disable-unpredicated-ld-st-lower,-enable-select-opt,-ete,-execute-only,-exynos-cheap-as-move,-f16f32dot,-f16f32mm,-f16mm,-f32mm,-f64mm,-f8f16mm,-f8f32mm,-faminmax,-fix-cortex-a53-835769,-fmv,-force-32bit-jump-tables,-fp8,-fp8dot2,-fp8dot4,-fp8fma,-fprcvt,-fujitsu-monaka,-fuse-addsub-2reg-const1,-fuse-aes,-fuse-cset,-gcie,-gcs,-harden-sls-blr,-harden-sls-nocomdat,-harden-sls-retbr,-ite,-ldp-aligned-only,-ls64,-lscp,-lse128,-lsfe,-lsui,-lut,-mec,-mops,-mops-go,-mpamv2,-mtetc,-nmi,-no-bti-at-return-twice,-no-neg-immediates,-no-sve-fp-ld1r,-occmo,-olympus,-outline-atomics,-pauth-lr,-pcdphint,-poe2,-pops,-predictable-select-expensive,-prfm-slc-target,-rand,-rasv2,-rcpc3,-reserve-lr-for-ra,-reserve-x1,-reserve-x10,-reserve-x11,-reserve-x12,-reserve-x13,-reserve-x14,-reserve-x15,-reserve-x18,-reserve-x2,-reserve-x20,-reserve-x21,-reserve-x22,-reserve-x23,-reserve-x24,-reserve-x25,-reserve-x26,-reserve-x27,-reserve-x28,-reserve-x3,-reserve-x4,-reserve-x5,-reserve-x6,-reserve-x7,-reserve-x9,-rme,-slow-misaligned-128store,-slow-paired-128,-slow-strqro-store,-sm4,-sme-f8f16,-sme-f8f32,-sme-fa64,-sme-lutv2,-sme-mop4,-sme-tmop,-sme2p2,-sme2p3,-spe,-ssve-aes,-ssve-bitperm,-ssve-fexpa,-ssve-fp8dot2,-ssve-fp8dot4,-ssve-fp8fma,-store-pair-suppress,-stp-aligned-only,-strict-align,-sve,-sve-aes,-sve-aes2,-sve-b16mm,-sve-bfscale,-sve-bitperm,-sve-f16f32mm,-sve-sha3,-sve-sm4,-sve2,-sve2-aes,-sve2-bitperm,-sve2-sha3,-sve2-sm4,-sve2p1,-sve2p2,-sve2p3,-tagged-globals,-tev,-the,-tlbid,-tlbiw,-tpidr-el1,-tpidr-el2,-tpidr-el3,-tpidrro-el0,-trbe,-use-experimental-zeroing-pseudos,-use-fixed-over-scalable-if-equal-cost,-use-postra-scheduler,-use-reciprocal-square-root,-use-wzr-to-vec-move,-v8.8a,-v8.9a,-v8r,-v9.1a,-v9.2a,-v9.3a,-v9.4a,-v9.5a,-v9.6a,-v9.7a,-v9a,-zcm-fpr32,-zcm-fpr64,-zcm-gpr32,-zcz-fp-workaround" }
attributes #2 = { nounwind }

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
