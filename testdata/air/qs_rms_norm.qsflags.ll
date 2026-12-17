; Extracted from compiled AIR by testdata/air/extract.rb (qs_ops.qsflags.ll): qs_rms_norm_mlx_bf16.
; ModuleID = 'qs_ops.qsflags.ll'
source_filename = "qs_ops.qsflags.ll"
target datalayout = "e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32"
target triple = "air64_v29-apple-macosx27.2.0"

%struct.QsRmsNormParams = type { i32, i32, float, i32 }
@_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] undef, align 4
@_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE13local_inv_rms.0 = internal unnamed_addr addrspace(3) global float undef, align 4

define void @qs_rms_norm_mlx_bf16(bfloat addrspace(1)* noundef "air-buffer-no-alias" %0, bfloat addrspace(1)* noundef "air-buffer-no-alias" %1, bfloat addrspace(1)* noundef "air-buffer-no-alias" %2, %struct.QsRmsNormParams addrspace(2)* nocapture noundef readonly align 4 dereferenceable(16) "air-buffer-no-alias" %3, i32 noundef %4, i32 noundef %5, i32 noundef %6, i32 noundef %7, i32 noundef %8) local_unnamed_addr #4 {
  %10 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 0
  %11 = load i32, i32 addrspace(2)* %10, align 4, !tbaa !474, !alias.scope !501, !noalias !504
  %12 = icmp ugt i32 %11, %4
  br i1 %12, label %13, label %215

13:                                               ; preds = %9
  %14 = zext i32 %4 to i64
  %15 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 1
  %16 = load i32, i32 addrspace(2)* %15, align 4, !tbaa !483, !alias.scope !501, !noalias !504
  %17 = zext i32 %16 to i64
  %18 = mul nuw i64 %17, %14
  %19 = getelementptr inbounds bfloat, bfloat addrspace(1)* %0, i64 %18
  %20 = getelementptr inbounds bfloat, bfloat addrspace(1)* %2, i64 %18
  %21 = shl i32 %6, 2
  %22 = icmp ule i32 %16, %21
  %23 = and i32 %16, 3
  %24 = icmp eq i32 %23, 0
  %25 = and i1 %22, %24
  br i1 %25, label %26, label %42

26:                                               ; preds = %13
  %27 = ptrtoint bfloat addrspace(1)* %19 to i64
  %28 = and i64 %27, 7
  %29 = icmp eq i64 %28, 0
  br i1 %29, label %30, label %42

30:                                               ; preds = %26
  %31 = ptrtoint bfloat addrspace(1)* %20 to i64
  %32 = and i64 %31, 7
  %33 = icmp eq i64 %32, 0
  br i1 %33, label %34, label %42

34:                                               ; preds = %30
  %35 = ptrtoint bfloat addrspace(1)* %1 to i64
  %36 = and i64 %35, 7
  %37 = icmp eq i64 %36, 0
  %38 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 3
  %39 = load i32, i32 addrspace(2)* %38, align 4, !tbaa !484, !alias.scope !501, !noalias !504
  %40 = icmp eq i32 %39, 0
  %41 = or i1 %37, %40
  br label %42

42:                                               ; preds = %34, %30, %26, %13
  %43 = phi i1 [ false, %30 ], [ false, %26 ], [ false, %13 ], [ %41, %34 ]
  %44 = shl i32 %5, 2
  %45 = icmp ult i32 %44, %16
  br i1 %43, label %46, label %60

46:                                               ; preds = %42
  br i1 %45, label %47, label %82

47:                                               ; preds = %46
  %48 = zext i32 %44 to i64
  %49 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %48
  %50 = bitcast bfloat addrspace(1)* %49 to <4 x bfloat> addrspace(1)*
  %51 = load <4 x bfloat>, <4 x bfloat> addrspace(1)* %50, align 8, !tbaa !431, !alias.scope !508, !noalias !509
  br label %52

52:                                               ; preds = %47, %52
  %53 = phi float [ 0.000000e+00, %47 ], [ %57, %52 ]
  %54 = phi i32 [ 0, %47 ], [ %58, %52 ]
  %55 = extractelement <4 x bfloat> %51, i32 %54
  %56 = fpext bfloat %55 to float
  %57 = tail call float @llvm.fmuladd.f32(float %56, float %56, float %53)
  %58 = add nuw nsw i32 %54, 1
  %59 = icmp eq i32 %58, 4
  br i1 %59, label %82, label %52, !llvm.loop !510

60:                                               ; preds = %42
  br i1 %45, label %61, label %82

61:                                               ; preds = %60, %64
  %62 = phi float [ %79, %64 ], [ 0.000000e+00, %60 ]
  %63 = phi i32 [ %65, %64 ], [ %44, %60 ]
  br label %67

64:                                               ; preds = %78
  %65 = add i32 %63, %21
  %66 = icmp ult i32 %65, %16
  br i1 %66, label %61, label %82, !llvm.loop !512

67:                                               ; preds = %61, %78
  %68 = phi float [ %62, %61 ], [ %79, %78 ]
  %69 = phi i32 [ 0, %61 ], [ %80, %78 ]
  %70 = add i32 %69, %63
  %71 = icmp ult i32 %70, %16
  br i1 %71, label %72, label %78

72:                                               ; preds = %67
  %73 = zext i32 %70 to i64
  %74 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %73
  %75 = load bfloat, bfloat addrspace(1)* %74, align 2, !tbaa !438, !alias.scope !508, !noalias !509
  %76 = fpext bfloat %75 to float
  %77 = tail call float @llvm.fmuladd.f32(float %76, float %76, float %68)
  br label %78

78:                                               ; preds = %72, %67
  %79 = phi float [ %77, %72 ], [ %68, %67 ]
  %80 = add nuw nsw i32 %69, 1
  %81 = icmp eq i32 %80, 4
  br i1 %81, label %64, label %67, !llvm.loop !513

82:                                               ; preds = %64, %52, %60, %46
  %83 = phi float [ 0.000000e+00, %46 ], [ 0.000000e+00, %60 ], [ %57, %52 ], [ %79, %64 ]
  %84 = phi <4 x bfloat> [ zeroinitializer, %46 ], [ zeroinitializer, %60 ], [ %51, %52 ], [ zeroinitializer, %64 ]
  %85 = tail call float @air.simd_sum.f32(float %83) #39
  %86 = icmp ult i32 %6, 33
  br i1 %86, label %87, label %96

87:                                               ; preds = %82
  %88 = tail call float @air.convert.f.f32.u.i32(i32 %16) #38
  %89 = fdiv float %85, %88
  %90 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 2
  %91 = load float, float addrspace(2)* %90, align 4, !tbaa !487, !alias.scope !501, !noalias !504
  %92 = fadd float %89, %91
  %93 = tail call float @air.rsqrt.f32(float %92) #38
  %94 = freeze float %93
  %95 = tail call float @air.simd_broadcast.f32(float %94, i16 0) #39
  br label %121

96:                                               ; preds = %82
  %97 = icmp eq i32 %8, 0
  br i1 %97, label %98, label %101

98:                                               ; preds = %96
  %99 = zext i32 %7 to i64
  %100 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE10local_sums, i64 0, i64 %99
  store float 0.000000e+00, float addrspace(3)* %100, align 4, !tbaa !451
  br label %101

101:                                              ; preds = %98, %96
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #39
  %102 = icmp eq i32 %7, 0
  br i1 %102, label %103, label %106

103:                                              ; preds = %101
  %104 = zext i32 %8 to i64
  %105 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE10local_sums, i64 0, i64 %104
  store float %85, float addrspace(3)* %105, align 4, !tbaa !451
  br label %106

106:                                              ; preds = %103, %101
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #39
  br i1 %97, label %107, label %119

107:                                              ; preds = %106
  %108 = zext i32 %7 to i64
  %109 = getelementptr inbounds [32 x float], [32 x float] addrspace(3)* @_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE10local_sums, i64 0, i64 %108
  %110 = load float, float addrspace(3)* %109, align 4, !tbaa !451
  %111 = tail call float @air.simd_sum.f32(float %110) #39
  br i1 %102, label %112, label %119

112:                                              ; preds = %107
  %113 = tail call float @air.convert.f.f32.u.i32(i32 %16) #38
  %114 = fdiv float %111, %113
  %115 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 2
  %116 = load float, float addrspace(2)* %115, align 4, !tbaa !487, !alias.scope !501, !noalias !504
  %117 = fadd float %114, %116
  %118 = tail call float @air.rsqrt.f32(float %117) #38
  store float %118, float addrspace(3)* @_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE13local_inv_rms.0, align 4, !tbaa !451
  br label %119

119:                                              ; preds = %107, %112, %106
  tail call void @air.wg.barrier(i32 2, i32 5, i32 1) #39
  %120 = load float, float addrspace(3)* @_ZZ20qs_rms_norm_mlx_bf16PU9MTLdeviceKDF16bS0_PU9MTLdeviceDF16bRU11MTLconstantK15QsRmsNormParamsjjjjjE13local_inv_rms.0, align 4, !tbaa !451
  br label %121

121:                                              ; preds = %119, %87
  %122 = phi float [ %95, %87 ], [ %120, %119 ]
  br i1 %43, label %123, label %164

123:                                              ; preds = %121
  %124 = shl i32 %5, 2
  %125 = icmp ult i32 %124, %16
  br i1 %125, label %126, label %215

126:                                              ; preds = %123
  %127 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 3
  %128 = load i32, i32 addrspace(2)* %127, align 4, !tbaa !484, !alias.scope !501, !noalias !504
  %129 = icmp eq i32 %128, 0
  br i1 %129, label %147, label %130

130:                                              ; preds = %126
  %131 = zext i32 %124 to i64
  %132 = getelementptr inbounds bfloat, bfloat addrspace(1)* %1, i64 %131
  %133 = bitcast bfloat addrspace(1)* %132 to <4 x bfloat> addrspace(1)*
  %134 = load <4 x bfloat>, <4 x bfloat> addrspace(1)* %133, align 8, !tbaa !431, !alias.scope !515, !noalias !516
  br label %135

135:                                              ; preds = %130, %135
  %136 = phi i32 [ 0, %130 ], [ %145, %135 ]
  %137 = phi <4 x bfloat> [ undef, %130 ], [ %144, %135 ]
  %138 = extractelement <4 x bfloat> %134, i32 %136
  %139 = extractelement <4 x bfloat> %84, i32 %136
  %140 = fpext bfloat %139 to float
  %141 = fmul float %122, %140
  %142 = fptrunc float %141 to bfloat
  %143 = fmul bfloat %138, %142
  %144 = insertelement <4 x bfloat> %137, bfloat %143, i32 %136
  %145 = add nuw nsw i32 %136, 1
  %146 = icmp eq i32 %145, 4
  br i1 %146, label %159, label %135, !llvm.loop !517

147:                                              ; preds = %126, %147
  %148 = phi i32 [ %155, %147 ], [ 0, %126 ]
  %149 = phi <4 x bfloat> [ %154, %147 ], [ undef, %126 ]
  %150 = extractelement <4 x bfloat> %84, i32 %148
  %151 = fpext bfloat %150 to float
  %152 = fmul float %122, %151
  %153 = fptrunc float %152 to bfloat
  %154 = insertelement <4 x bfloat> %149, bfloat %153, i32 %148
  %155 = add nuw nsw i32 %148, 1
  %156 = icmp eq i32 %155, 4
  br i1 %156, label %157, label %147, !llvm.loop !518

157:                                              ; preds = %147
  %158 = zext i32 %124 to i64
  br label %159

159:                                              ; preds = %135, %157
  %160 = phi i64 [ %158, %157 ], [ %131, %135 ]
  %161 = phi <4 x bfloat> [ %154, %157 ], [ %144, %135 ]
  %162 = getelementptr inbounds bfloat, bfloat addrspace(1)* %20, i64 %160
  %163 = bitcast bfloat addrspace(1)* %162 to <4 x bfloat> addrspace(1)*
  store <4 x bfloat> %161, <4 x bfloat> addrspace(1)* %163, align 8, !tbaa !431, !alias.scope !519, !noalias !520
  br label %215

164:                                              ; preds = %121
  %165 = getelementptr inbounds %struct.QsRmsNormParams, %struct.QsRmsNormParams addrspace(2)* %3, i64 0, i32 3
  %166 = load i32, i32 addrspace(2)* %165, align 4, !tbaa !484, !alias.scope !501, !noalias !504
  %167 = icmp eq i32 %166, 0
  %168 = shl i32 %5, 2
  %169 = icmp ult i32 %168, %16
  br i1 %167, label %194, label %170

170:                                              ; preds = %164
  br i1 %169, label %171, label %215

171:                                              ; preds = %170, %173
  %172 = phi i32 [ %174, %173 ], [ %168, %170 ]
  br label %176

173:                                              ; preds = %191
  %174 = add i32 %172, %21
  %175 = icmp ult i32 %174, %16
  br i1 %175, label %171, label %215, !llvm.loop !521

176:                                              ; preds = %171, %191
  %177 = phi i32 [ 0, %171 ], [ %192, %191 ]
  %178 = add i32 %177, %172
  %179 = icmp ult i32 %178, %16
  br i1 %179, label %180, label %191

180:                                              ; preds = %176
  %181 = zext i32 %178 to i64
  %182 = getelementptr inbounds bfloat, bfloat addrspace(1)* %1, i64 %181
  %183 = load bfloat, bfloat addrspace(1)* %182, align 2, !tbaa !438, !alias.scope !515, !noalias !516
  %184 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %181
  %185 = load bfloat, bfloat addrspace(1)* %184, align 2, !tbaa !438, !alias.scope !508, !noalias !509
  %186 = fpext bfloat %185 to float
  %187 = fmul float %122, %186
  %188 = fptrunc float %187 to bfloat
  %189 = fmul bfloat %183, %188
  %190 = getelementptr inbounds bfloat, bfloat addrspace(1)* %20, i64 %181
  store bfloat %189, bfloat addrspace(1)* %190, align 2, !tbaa !438, !alias.scope !519, !noalias !520
  br label %191

191:                                              ; preds = %180, %176
  %192 = add nuw nsw i32 %177, 1
  %193 = icmp eq i32 %192, 4
  br i1 %193, label %173, label %176, !llvm.loop !522

194:                                              ; preds = %164
  br i1 %169, label %195, label %215

195:                                              ; preds = %194, %197
  %196 = phi i32 [ %198, %197 ], [ %168, %194 ]
  br label %200

197:                                              ; preds = %212
  %198 = add i32 %196, %21
  %199 = icmp ult i32 %198, %16
  br i1 %199, label %195, label %215, !llvm.loop !523

200:                                              ; preds = %195, %212
  %201 = phi i32 [ 0, %195 ], [ %213, %212 ]
  %202 = add i32 %201, %196
  %203 = icmp ult i32 %202, %16
  br i1 %203, label %204, label %212

204:                                              ; preds = %200
  %205 = zext i32 %202 to i64
  %206 = getelementptr inbounds bfloat, bfloat addrspace(1)* %19, i64 %205
  %207 = load bfloat, bfloat addrspace(1)* %206, align 2, !tbaa !438, !alias.scope !508, !noalias !509
  %208 = fpext bfloat %207 to float
  %209 = fmul float %122, %208
  %210 = fptrunc float %209 to bfloat
  %211 = getelementptr inbounds bfloat, bfloat addrspace(1)* %20, i64 %205
  store bfloat %210, bfloat addrspace(1)* %211, align 2, !tbaa !438, !alias.scope !519, !noalias !520
  br label %212

212:                                              ; preds = %204, %200
  %213 = add nuw nsw i32 %201, 1
  %214 = icmp eq i32 %213, 4
  br i1 %214, label %197, label %200, !llvm.loop !524

215:                                              ; preds = %173, %197, %170, %194, %159, %123, %9
  ret void
}

declare float @air.convert.f.f32.u.i32(i32) local_unnamed_addr #3
declare float @llvm.fmuladd.f32(float, float, float) #5
declare void @air.wg.barrier(i32, i32, i32) local_unnamed_addr #34
declare float @air.rsqrt.f32(float) local_unnamed_addr #3
declare float @air.simd_sum.f32(float) local_unnamed_addr #34
declare float @air.simd_broadcast.f32(float, i16) local_unnamed_addr #34

attributes #3 = { mustprogress nofree nosync nounwind readnone willreturn }
attributes #4 = { convergent mustprogress nounwind "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" }
attributes #5 = { mustprogress nocallback nofree nosync nounwind readnone speculatable willreturn }
attributes #34 = { convergent mustprogress nounwind willreturn }
attributes #38 = { nounwind readnone willreturn }
attributes #39 = { convergent nounwind willreturn }

!air.kernel = !{!37}
!air.compile_options = !{!407, !408, !409}
!air.version = !{!411}
!air.language_version = !{!412}
!10 = !{}
!14 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"out"}
!29 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"x"}
!30 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"w"}
!31 = !{i32 3, !"air.buffer", !"air.buffer_size", i32 16, !"air.location_index", i32 3, i32 1, !"air.read", !"air.address_space", i32 2, !"air.struct_type_info", !32, !"air.arg_type_size", i32 16, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"QsRmsNormParams", !"air.arg_name", !"p"}
!32 = !{i32 0, i32 4, i32 0, !"uint", !"M", i32 4, i32 4, i32 0, !"uint", !"H", i32 8, i32 4, i32 0, !"float", !"eps", i32 12, i32 4, i32 0, !"uint", !"has_weight"}
!33 = !{i32 4, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"tgid"}
!34 = !{i32 5, !"air.thread_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"tid"}
!37 = !{void (bfloat addrspace(1)*, bfloat addrspace(1)*, bfloat addrspace(1)*, %struct.QsRmsNormParams addrspace(2)*, i32, i32, i32, i32, i32)* @qs_rms_norm_mlx_bf16, !10, !38}
!38 = !{!29, !30, !14, !31, !33, !34, !39, !40, !41}
!39 = !{i32 6, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lsize"}
!40 = !{i32 7, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lane"}
!41 = !{i32 8, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"sgi"}
!407 = !{!"air.compile.denorms_disable"}
!408 = !{!"air.compile.fast_math_disable"}
!409 = !{!"air.compile.framebuffer_fetch_enable"}
!411 = !{i32 2, i32 9, i32 0}
!412 = !{!"Metal", i32 3, i32 2, i32 0}
!416 = !{!"int", !417, i64 0}
!417 = !{!"omnipotent char", !418, i64 0}
!418 = !{!"Simple C++ TBAA"}
!431 = !{!417, !417, i64 0}
!437 = !{!"llvm.loop.mustprogress"}
!438 = !{!439, !439, i64 0}
!439 = !{!"bfloat", !417, i64 0}
!451 = !{!452, !452, i64 0}
!452 = !{!"float", !417, i64 0}
!474 = !{!475, !416, i64 0}
!475 = !{!"_ZTS15QsRmsNormParams", !416, i64 0, !416, i64 4, !452, i64 8, !416, i64 12}
!483 = !{!475, !416, i64 4}
!484 = !{!475, !416, i64 12}
!487 = !{!475, !452, i64 8}
!501 = !{!502}
!502 = distinct !{!502, !503, !"air-alias-scope-arg(3)"}
!503 = distinct !{!503, !"air-alias-scopes(qs_rms_norm_mlx_bf16)"}
!504 = !{!505, !506, !507}
!505 = distinct !{!505, !503, !"air-alias-scope-arg(0)"}
!506 = distinct !{!506, !503, !"air-alias-scope-arg(1)"}
!507 = distinct !{!507, !503, !"air-alias-scope-arg(2)"}
!508 = !{!505}
!509 = !{!506, !507, !502}
!510 = distinct !{!510, !437, !511}
!511 = !{!"llvm.loop.unroll.full"}
!512 = distinct !{!512, !437}
!513 = distinct !{!513, !437, !514}
!514 = !{!"llvm.loop.unroll.enable"}
!515 = !{!506}
!516 = !{!505, !507, !502}
!517 = distinct !{!517, !437, !511}
!518 = distinct !{!518, !437, !511}
!519 = !{!507}
!520 = !{!505, !506, !502}
!521 = distinct !{!521, !437}
!522 = distinct !{!522, !437, !514}
!523 = distinct !{!523, !437}
!524 = distinct !{!524, !437, !514}
