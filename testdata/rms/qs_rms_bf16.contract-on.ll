; laptop fixture; !air.kernel hand-written from the dxmt/modular layout, not compiler output
; ModuleID = 'qs_rms_bf16.contract-on.cpp'
source_filename = "qs_rms_bf16.contract-on.cpp"
target datalayout = "e-m:o-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-n32:64-S128-Fn32"
target triple = "arm64-apple-macosx27.2.1-unknown"

@_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] zeroinitializer, align 4
@_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE13local_inv_rms.0 = internal unnamed_addr addrspace(3) global float 0.000000e+00, align 4

; Function Attrs: mustprogress nounwind uwtable
define void @_Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj(ptr addrspace(1) noundef %0, ptr addrspace(1) noundef %1, ptr addrspace(1) noundef %2, ptr addrspace(2) noundef readonly align 4 captures(none) dereferenceable(16) %3, i32 noundef %4, i32 noundef %5, i32 noundef %6, i32 noundef %7, i32 noundef %8) local_unnamed_addr #0 {
  %10 = load i32, ptr addrspace(2) %3, align 4, !tbaa !11
  %11 = icmp ult i32 %4, %10
  br i1 %11, label %12, label %326

12:                                               ; preds = %9
  %13 = zext i32 %4 to i64
  %14 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 4
  %15 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %16 = zext i32 %15 to i64
  %17 = mul nuw i64 %16, %13
  %18 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %0, i64 %17
  %19 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %2, i64 %17
  %20 = shl i32 %6, 2
  %21 = icmp ule i32 %15, %20
  %22 = and i32 %15, 3
  %23 = icmp eq i32 %22, 0
  %24 = and i1 %21, %23
  %25 = ptrtoint ptr addrspace(1) %18 to i64
  %26 = and i64 %25, 7
  %27 = icmp eq i64 %26, 0
  %28 = select i1 %24, i1 %27, i1 false
  %29 = ptrtoint ptr addrspace(1) %19 to i64
  %30 = and i64 %29, 7
  %31 = icmp eq i64 %30, 0
  %32 = select i1 %28, i1 %31, i1 false
  br i1 %32, label %33, label %60

33:                                               ; preds = %12
  %34 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 12
  %35 = load i32, ptr addrspace(2) %34, align 4, !tbaa !15
  %36 = icmp eq i32 %35, 0
  %37 = ptrtoint ptr addrspace(1) %1 to i64
  %38 = and i64 %37, 7
  %39 = icmp eq i64 %38, 0
  %40 = or i1 %39, %36
  br i1 %40, label %41, label %60

41:                                               ; preds = %33
  %42 = shl i32 %5, 2
  %43 = icmp ult i32 %42, %15
  br i1 %43, label %44, label %104

44:                                               ; preds = %41
  %45 = zext i32 %42 to i64
  %46 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %45
  %47 = load <4 x bfloat>, ptr addrspace(1) %46, align 8, !tbaa !16
  %48 = extractelement <4 x bfloat> %47, i64 0
  %49 = fpext bfloat %48 to float
  %50 = tail call float @llvm.fmuladd.f32(float %49, float %49, float 0.000000e+00)
  %51 = extractelement <4 x bfloat> %47, i64 1
  %52 = fpext bfloat %51 to float
  %53 = tail call float @llvm.fmuladd.f32(float %52, float %52, float %50)
  %54 = extractelement <4 x bfloat> %47, i64 2
  %55 = fpext bfloat %54 to float
  %56 = tail call float @llvm.fmuladd.f32(float %55, float %55, float %53)
  %57 = extractelement <4 x bfloat> %47, i64 3
  %58 = fpext bfloat %57 to float
  %59 = tail call float @llvm.fmuladd.f32(float %58, float %58, float %56)
  br label %104

60:                                               ; preds = %12, %33
  %61 = shl i32 %5, 2
  %62 = icmp ult i32 %61, %15
  br i1 %62, label %63, label %104

63:                                               ; preds = %60, %100
  %64 = phi float [ %101, %100 ], [ 0.000000e+00, %60 ]
  %65 = phi i32 [ %102, %100 ], [ %61, %60 ]
  %66 = zext i32 %65 to i64
  %67 = icmp ult i32 %65, %15
  br i1 %67, label %68, label %73

68:                                               ; preds = %63
  %69 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %66
  %70 = load bfloat, ptr addrspace(1) %69, align 2, !tbaa !17
  %71 = fpext bfloat %70 to float
  %72 = tail call float @llvm.fmuladd.f32(float %71, float %71, float %64)
  br label %73

73:                                               ; preds = %68, %63
  %74 = phi float [ %72, %68 ], [ %64, %63 ]
  %75 = or disjoint i64 %66, 1
  %76 = icmp samesign ult i64 %75, %16
  br i1 %76, label %77, label %82

77:                                               ; preds = %73
  %78 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %75
  %79 = load bfloat, ptr addrspace(1) %78, align 2, !tbaa !17
  %80 = fpext bfloat %79 to float
  %81 = tail call float @llvm.fmuladd.f32(float %80, float %80, float %74)
  br label %82

82:                                               ; preds = %77, %73
  %83 = phi float [ %81, %77 ], [ %74, %73 ]
  %84 = or disjoint i64 %66, 2
  %85 = icmp samesign ult i64 %84, %16
  br i1 %85, label %86, label %91

86:                                               ; preds = %82
  %87 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %84
  %88 = load bfloat, ptr addrspace(1) %87, align 2, !tbaa !17
  %89 = fpext bfloat %88 to float
  %90 = tail call float @llvm.fmuladd.f32(float %89, float %89, float %83)
  br label %91

91:                                               ; preds = %86, %82
  %92 = phi float [ %90, %86 ], [ %83, %82 ]
  %93 = or disjoint i64 %66, 3
  %94 = icmp samesign ult i64 %93, %16
  br i1 %94, label %95, label %100

95:                                               ; preds = %91
  %96 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %93
  %97 = load bfloat, ptr addrspace(1) %96, align 2, !tbaa !17
  %98 = fpext bfloat %97 to float
  %99 = tail call float @llvm.fmuladd.f32(float %98, float %98, float %92)
  br label %100

100:                                              ; preds = %95, %91
  %101 = phi float [ %99, %95 ], [ %92, %91 ]
  %102 = add i32 %65, %20
  %103 = icmp ult i32 %102, %15
  br i1 %103, label %63, label %104, !llvm.loop !19

104:                                              ; preds = %100, %44, %60, %41
  %105 = phi i1 [ false, %60 ], [ true, %41 ], [ true, %44 ], [ false, %100 ]
  %106 = phi float [ 0.000000e+00, %60 ], [ 0.000000e+00, %41 ], [ %59, %44 ], [ %101, %100 ]
  %107 = phi <4 x bfloat> [ zeroinitializer, %60 ], [ zeroinitializer, %41 ], [ %47, %44 ], [ zeroinitializer, %100 ]
  %108 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %106) #3
  %109 = icmp ult i32 %6, 33
  br i1 %109, label %110, label %119

110:                                              ; preds = %104
  %111 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %112 = uitofp i32 %111 to float
  %113 = fdiv float %108, %112
  %114 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 8
  %115 = load float, ptr addrspace(2) %114, align 4, !tbaa !21
  %116 = fadd float %115, %113
  %117 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %116) #3
  %118 = tail call noundef float @"\01air.simd_broadcast.f32"(float noundef %117, i16 noundef zeroext 0) #3
  br label %145

119:                                              ; preds = %104
  %120 = icmp eq i32 %8, 0
  br i1 %120, label %121, label %124

121:                                              ; preds = %119
  %122 = zext i32 %7 to i64
  %123 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums, i64 %122
  store float 0.000000e+00, ptr addrspace(3) %123, align 4, !tbaa !22
  br label %124

124:                                              ; preds = %121, %119
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  %125 = icmp eq i32 %7, 0
  br i1 %125, label %126, label %129

126:                                              ; preds = %124
  %127 = zext i32 %8 to i64
  %128 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums, i64 %127
  store float %108, ptr addrspace(3) %128, align 4, !tbaa !22
  br label %129

129:                                              ; preds = %126, %124
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  br i1 %120, label %130, label %143

130:                                              ; preds = %129
  %131 = zext i32 %7 to i64
  %132 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums, i64 %131
  %133 = load float, ptr addrspace(3) %132, align 4, !tbaa !22
  %134 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %133) #3
  br i1 %125, label %135, label %143

135:                                              ; preds = %130
  %136 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %137 = uitofp i32 %136 to float
  %138 = fdiv float %134, %137
  %139 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 8
  %140 = load float, ptr addrspace(2) %139, align 4, !tbaa !21
  %141 = fadd float %140, %138
  %142 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %141) #3
  store float %142, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE13local_inv_rms.0, align 4, !tbaa !22
  br label %143

143:                                              ; preds = %130, %135, %129
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #3
  %144 = load float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE13local_inv_rms.0, align 4, !tbaa !22
  br label %145

145:                                              ; preds = %143, %110
  %146 = phi float [ %118, %110 ], [ %144, %143 ]
  br i1 %105, label %147, label %213

147:                                              ; preds = %145
  %148 = shl i32 %5, 2
  %149 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %150 = icmp ult i32 %148, %149
  br i1 %150, label %151, label %326

151:                                              ; preds = %147
  %152 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 12
  %153 = load i32, ptr addrspace(2) %152, align 4, !tbaa !15
  %154 = icmp eq i32 %153, 0
  br i1 %154, label %155, label %177

155:                                              ; preds = %151
  %156 = extractelement <4 x bfloat> %107, i64 0
  %157 = fpext bfloat %156 to float
  %158 = fmul float %146, %157
  %159 = fptrunc float %158 to bfloat
  %160 = insertelement <4 x bfloat> poison, bfloat %159, i64 0
  %161 = extractelement <4 x bfloat> %107, i64 1
  %162 = fpext bfloat %161 to float
  %163 = fmul float %146, %162
  %164 = fptrunc float %163 to bfloat
  %165 = insertelement <4 x bfloat> %160, bfloat %164, i64 1
  %166 = extractelement <4 x bfloat> %107, i64 2
  %167 = fpext bfloat %166 to float
  %168 = fmul float %146, %167
  %169 = fptrunc float %168 to bfloat
  %170 = insertelement <4 x bfloat> %165, bfloat %169, i64 2
  %171 = extractelement <4 x bfloat> %107, i64 3
  %172 = fpext bfloat %171 to float
  %173 = fmul float %146, %172
  %174 = fptrunc float %173 to bfloat
  %175 = insertelement <4 x bfloat> %170, bfloat %174, i64 3
  %176 = zext i32 %148 to i64
  br label %209

177:                                              ; preds = %151
  %178 = zext i32 %148 to i64
  %179 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %178
  %180 = load <4 x bfloat>, ptr addrspace(1) %179, align 8, !tbaa !16
  %181 = extractelement <4 x bfloat> %180, i64 0
  %182 = extractelement <4 x bfloat> %107, i64 0
  %183 = fpext bfloat %182 to float
  %184 = fmul float %146, %183
  %185 = fptrunc float %184 to bfloat
  %186 = fmul bfloat %181, %185
  %187 = insertelement <4 x bfloat> poison, bfloat %186, i64 0
  %188 = extractelement <4 x bfloat> %180, i64 1
  %189 = extractelement <4 x bfloat> %107, i64 1
  %190 = fpext bfloat %189 to float
  %191 = fmul float %146, %190
  %192 = fptrunc float %191 to bfloat
  %193 = fmul bfloat %188, %192
  %194 = insertelement <4 x bfloat> %187, bfloat %193, i64 1
  %195 = extractelement <4 x bfloat> %180, i64 2
  %196 = extractelement <4 x bfloat> %107, i64 2
  %197 = fpext bfloat %196 to float
  %198 = fmul float %146, %197
  %199 = fptrunc float %198 to bfloat
  %200 = fmul bfloat %195, %199
  %201 = insertelement <4 x bfloat> %194, bfloat %200, i64 2
  %202 = extractelement <4 x bfloat> %180, i64 3
  %203 = extractelement <4 x bfloat> %107, i64 3
  %204 = fpext bfloat %203 to float
  %205 = fmul float %146, %204
  %206 = fptrunc float %205 to bfloat
  %207 = fmul bfloat %202, %206
  %208 = insertelement <4 x bfloat> %201, bfloat %207, i64 3
  br label %209

209:                                              ; preds = %177, %155
  %210 = phi i64 [ %178, %177 ], [ %176, %155 ]
  %211 = phi <4 x bfloat> [ %208, %177 ], [ %175, %155 ]
  %212 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %210
  store <4 x bfloat> %211, ptr addrspace(1) %212, align 8, !tbaa !16
  br label %326

213:                                              ; preds = %145
  %214 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 12
  %215 = load i32, ptr addrspace(2) %214, align 4, !tbaa !15
  %216 = icmp eq i32 %215, 0
  %217 = shl i32 %5, 2
  %218 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %219 = icmp ult i32 %217, %218
  br i1 %216, label %279, label %220

220:                                              ; preds = %213
  br i1 %219, label %221, label %326

221:                                              ; preds = %220
  %222 = zext i32 %218 to i64
  br label %223

223:                                              ; preds = %221, %276
  %224 = phi i32 [ %277, %276 ], [ %217, %221 ]
  %225 = zext i32 %224 to i64
  %226 = icmp ult i32 %224, %218
  br i1 %226, label %227, label %237

227:                                              ; preds = %223
  %228 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %225
  %229 = load bfloat, ptr addrspace(1) %228, align 2, !tbaa !17
  %230 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %225
  %231 = load bfloat, ptr addrspace(1) %230, align 2, !tbaa !17
  %232 = fpext bfloat %231 to float
  %233 = fmul float %146, %232
  %234 = fptrunc float %233 to bfloat
  %235 = fmul bfloat %229, %234
  %236 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %225
  store bfloat %235, ptr addrspace(1) %236, align 2, !tbaa !17
  br label %237

237:                                              ; preds = %227, %223
  %238 = or disjoint i64 %225, 1
  %239 = icmp samesign ult i64 %238, %222
  br i1 %239, label %240, label %250

240:                                              ; preds = %237
  %241 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %238
  %242 = load bfloat, ptr addrspace(1) %241, align 2, !tbaa !17
  %243 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %238
  %244 = load bfloat, ptr addrspace(1) %243, align 2, !tbaa !17
  %245 = fpext bfloat %244 to float
  %246 = fmul float %146, %245
  %247 = fptrunc float %246 to bfloat
  %248 = fmul bfloat %242, %247
  %249 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %238
  store bfloat %248, ptr addrspace(1) %249, align 2, !tbaa !17
  br label %250

250:                                              ; preds = %240, %237
  %251 = or disjoint i64 %225, 2
  %252 = icmp samesign ult i64 %251, %222
  br i1 %252, label %253, label %263

253:                                              ; preds = %250
  %254 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %251
  %255 = load bfloat, ptr addrspace(1) %254, align 2, !tbaa !17
  %256 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %251
  %257 = load bfloat, ptr addrspace(1) %256, align 2, !tbaa !17
  %258 = fpext bfloat %257 to float
  %259 = fmul float %146, %258
  %260 = fptrunc float %259 to bfloat
  %261 = fmul bfloat %255, %260
  %262 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %251
  store bfloat %261, ptr addrspace(1) %262, align 2, !tbaa !17
  br label %263

263:                                              ; preds = %253, %250
  %264 = or disjoint i64 %225, 3
  %265 = icmp samesign ult i64 %264, %222
  br i1 %265, label %266, label %276

266:                                              ; preds = %263
  %267 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %264
  %268 = load bfloat, ptr addrspace(1) %267, align 2, !tbaa !17
  %269 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %264
  %270 = load bfloat, ptr addrspace(1) %269, align 2, !tbaa !17
  %271 = fpext bfloat %270 to float
  %272 = fmul float %146, %271
  %273 = fptrunc float %272 to bfloat
  %274 = fmul bfloat %268, %273
  %275 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %264
  store bfloat %274, ptr addrspace(1) %275, align 2, !tbaa !17
  br label %276

276:                                              ; preds = %266, %263
  %277 = add i32 %224, %20
  %278 = icmp ult i32 %277, %218
  br i1 %278, label %223, label %326, !llvm.loop !23

279:                                              ; preds = %213
  br i1 %219, label %280, label %326

280:                                              ; preds = %279
  %281 = zext i32 %218 to i64
  br label %282

282:                                              ; preds = %280, %323
  %283 = phi i32 [ %324, %323 ], [ %217, %280 ]
  %284 = zext i32 %283 to i64
  %285 = icmp ult i32 %283, %218
  br i1 %285, label %286, label %293

286:                                              ; preds = %282
  %287 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %284
  %288 = load bfloat, ptr addrspace(1) %287, align 2, !tbaa !17
  %289 = fpext bfloat %288 to float
  %290 = fmul float %146, %289
  %291 = fptrunc float %290 to bfloat
  %292 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %284
  store bfloat %291, ptr addrspace(1) %292, align 2, !tbaa !17
  br label %293

293:                                              ; preds = %286, %282
  %294 = or disjoint i64 %284, 1
  %295 = icmp samesign ult i64 %294, %281
  br i1 %295, label %296, label %303

296:                                              ; preds = %293
  %297 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %294
  %298 = load bfloat, ptr addrspace(1) %297, align 2, !tbaa !17
  %299 = fpext bfloat %298 to float
  %300 = fmul float %146, %299
  %301 = fptrunc float %300 to bfloat
  %302 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %294
  store bfloat %301, ptr addrspace(1) %302, align 2, !tbaa !17
  br label %303

303:                                              ; preds = %296, %293
  %304 = or disjoint i64 %284, 2
  %305 = icmp samesign ult i64 %304, %281
  br i1 %305, label %306, label %313

306:                                              ; preds = %303
  %307 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %304
  %308 = load bfloat, ptr addrspace(1) %307, align 2, !tbaa !17
  %309 = fpext bfloat %308 to float
  %310 = fmul float %146, %309
  %311 = fptrunc float %310 to bfloat
  %312 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %304
  store bfloat %311, ptr addrspace(1) %312, align 2, !tbaa !17
  br label %313

313:                                              ; preds = %306, %303
  %314 = or disjoint i64 %284, 3
  %315 = icmp samesign ult i64 %314, %281
  br i1 %315, label %316, label %323

316:                                              ; preds = %313
  %317 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %314
  %318 = load bfloat, ptr addrspace(1) %317, align 2, !tbaa !17
  %319 = fpext bfloat %318 to float
  %320 = fmul float %146, %319
  %321 = fptrunc float %320 to bfloat
  %322 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %314
  store bfloat %321, ptr addrspace(1) %322, align 2, !tbaa !17
  br label %323

323:                                              ; preds = %316, %313
  %324 = add i32 %283, %20
  %325 = icmp ult i32 %324, %218
  br i1 %325, label %282, label %326, !llvm.loop !24

326:                                              ; preds = %276, %323, %220, %279, %209, %147, %9
  ret void
}

; Function Attrs: mustprogress nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare float @llvm.fmuladd.f32(float, float, float) #1

declare noundef float @"\01air.simd_sum.f32"(float noundef) local_unnamed_addr #2

declare noundef float @"\01air.simd_broadcast.f32"(float noundef, i16 noundef zeroext) local_unnamed_addr #2

declare noundef float @"\01air.rsqrt.f32"(float noundef) local_unnamed_addr #2

declare void @"\01air.wg.barrier"(i32 noundef) local_unnamed_addr #2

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
!11 = !{!12, !8, i64 0}
!12 = !{!"_ZTS15QsRmsNormParams", !8, i64 0, !8, i64 4, !13, i64 8, !8, i64 12}
!13 = !{!"float", !9, i64 0}
!14 = !{!12, !8, i64 4}
!15 = !{!12, !8, i64 12}
!16 = !{!9, !9, i64 0}
!17 = !{!18, !18, i64 0}
!18 = !{!"__bf16", !9, i64 0}
!19 = distinct !{!19, !20}
!20 = !{!"llvm.loop.mustprogress"}
!21 = !{!12, !13, i64 8}
!22 = !{!13, !13, i64 0}
!23 = distinct !{!23, !20}
!24 = distinct !{!24, !20}

; Hand-written kernel metadata (laptop fixture): the dxmt/modular AIR layout, not compiler output.
!air.kernel = !{!900}
!900 = !{ptr @_Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj, !901, !902}
!901 = !{}
!902 = !{!903, !904, !905, !906, !907, !908, !909, !910, !911}
!903 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"x"}
!904 = !{i32 1, !"air.buffer", !"air.location_index", i32 1, i32 1, !"air.read", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"w"}
!905 = !{i32 2, !"air.buffer", !"air.location_index", i32 2, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 2, !"air.arg_type_align_size", i32 2, !"air.arg_type_name", !"bfloat", !"air.arg_name", !"out"}
!906 = !{i32 3, !"air.buffer", !"air.location_index", i32 3, i32 1, !"air.read", !"air.address_space", i32 2, !"air.arg_type_size", i32 16, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"QsRmsNormParams", !"air.arg_name", !"p"}
!907 = !{i32 4, !"air.threadgroup_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"tgid"}
!908 = !{i32 5, !"air.thread_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"tid"}
!909 = !{i32 6, !"air.threads_per_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lsize"}
!910 = !{i32 7, !"air.thread_index_in_simdgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"lane"}
!911 = !{i32 8, !"air.simdgroup_index_in_threadgroup", !"air.arg_type_name", !"uint", !"air.arg_name", !"sgi"}
