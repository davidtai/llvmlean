; laptop fixture; !air.kernel hand-written from the dxmt/modular layout, not compiler output
; ModuleID = 'qs_rms_bf16.contract-off.cpp'
source_filename = "qs_rms_bf16.contract-off.cpp"
target datalayout = "e-m:o-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-n32:64-S128-Fn32"
target triple = "arm64-apple-macosx27.2.1-unknown"

@_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums = internal unnamed_addr addrspace(3) global [32 x float] zeroinitializer, align 4
@_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE13local_inv_rms.0 = internal unnamed_addr addrspace(3) global float 0.000000e+00, align 4

; Function Attrs: mustprogress nounwind uwtable
define void @_Z20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjj(ptr addrspace(1) noundef %0, ptr addrspace(1) noundef %1, ptr addrspace(1) noundef %2, ptr addrspace(2) noundef readonly align 4 captures(none) dereferenceable(16) %3, i32 noundef %4, i32 noundef %5, i32 noundef %6, i32 noundef %7, i32 noundef %8) local_unnamed_addr #0 {
  %10 = load i32, ptr addrspace(2) %3, align 4, !tbaa !11
  %11 = icmp ult i32 %4, %10
  br i1 %11, label %12, label %333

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
  br i1 %32, label %33, label %63

33:                                               ; preds = %12
  %34 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 12
  %35 = load i32, ptr addrspace(2) %34, align 4, !tbaa !15
  %36 = icmp eq i32 %35, 0
  %37 = ptrtoint ptr addrspace(1) %1 to i64
  %38 = and i64 %37, 7
  %39 = icmp eq i64 %38, 0
  %40 = or i1 %39, %36
  br i1 %40, label %41, label %63

41:                                               ; preds = %33
  %42 = shl i32 %5, 2
  %43 = icmp ult i32 %42, %15
  br i1 %43, label %44, label %111

44:                                               ; preds = %41
  %45 = zext i32 %42 to i64
  %46 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %45
  %47 = load <4 x bfloat>, ptr addrspace(1) %46, align 8, !tbaa !16
  %48 = extractelement <4 x bfloat> %47, i64 0
  %49 = fpext bfloat %48 to float
  %50 = fmul float %49, %49
  %51 = extractelement <4 x bfloat> %47, i64 1
  %52 = fpext bfloat %51 to float
  %53 = fmul float %52, %52
  %54 = fadd float %50, %53
  %55 = extractelement <4 x bfloat> %47, i64 2
  %56 = fpext bfloat %55 to float
  %57 = fmul float %56, %56
  %58 = fadd float %54, %57
  %59 = extractelement <4 x bfloat> %47, i64 3
  %60 = fpext bfloat %59 to float
  %61 = fmul float %60, %60
  %62 = fadd float %58, %61
  br label %111

63:                                               ; preds = %12, %33
  %64 = shl i32 %5, 2
  %65 = icmp ult i32 %64, %15
  br i1 %65, label %66, label %111

66:                                               ; preds = %63, %107
  %67 = phi float [ %108, %107 ], [ 0.000000e+00, %63 ]
  %68 = phi i32 [ %109, %107 ], [ %64, %63 ]
  %69 = zext i32 %68 to i64
  %70 = icmp ult i32 %68, %15
  br i1 %70, label %71, label %77

71:                                               ; preds = %66
  %72 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %69
  %73 = load bfloat, ptr addrspace(1) %72, align 2, !tbaa !17
  %74 = fpext bfloat %73 to float
  %75 = fmul float %74, %74
  %76 = fadd float %67, %75
  br label %77

77:                                               ; preds = %71, %66
  %78 = phi float [ %76, %71 ], [ %67, %66 ]
  %79 = or disjoint i64 %69, 1
  %80 = icmp samesign ult i64 %79, %16
  br i1 %80, label %81, label %87

81:                                               ; preds = %77
  %82 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %79
  %83 = load bfloat, ptr addrspace(1) %82, align 2, !tbaa !17
  %84 = fpext bfloat %83 to float
  %85 = fmul float %84, %84
  %86 = fadd float %78, %85
  br label %87

87:                                               ; preds = %81, %77
  %88 = phi float [ %86, %81 ], [ %78, %77 ]
  %89 = or disjoint i64 %69, 2
  %90 = icmp samesign ult i64 %89, %16
  br i1 %90, label %91, label %97

91:                                               ; preds = %87
  %92 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %89
  %93 = load bfloat, ptr addrspace(1) %92, align 2, !tbaa !17
  %94 = fpext bfloat %93 to float
  %95 = fmul float %94, %94
  %96 = fadd float %88, %95
  br label %97

97:                                               ; preds = %91, %87
  %98 = phi float [ %96, %91 ], [ %88, %87 ]
  %99 = or disjoint i64 %69, 3
  %100 = icmp samesign ult i64 %99, %16
  br i1 %100, label %101, label %107

101:                                              ; preds = %97
  %102 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %99
  %103 = load bfloat, ptr addrspace(1) %102, align 2, !tbaa !17
  %104 = fpext bfloat %103 to float
  %105 = fmul float %104, %104
  %106 = fadd float %98, %105
  br label %107

107:                                              ; preds = %101, %97
  %108 = phi float [ %106, %101 ], [ %98, %97 ]
  %109 = add i32 %68, %20
  %110 = icmp ult i32 %109, %15
  br i1 %110, label %66, label %111, !llvm.loop !19

111:                                              ; preds = %107, %44, %63, %41
  %112 = phi i1 [ false, %63 ], [ true, %41 ], [ true, %44 ], [ false, %107 ]
  %113 = phi float [ 0.000000e+00, %63 ], [ 0.000000e+00, %41 ], [ %62, %44 ], [ %108, %107 ]
  %114 = phi <4 x bfloat> [ zeroinitializer, %63 ], [ zeroinitializer, %41 ], [ %47, %44 ], [ zeroinitializer, %107 ]
  %115 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %113) #2
  %116 = icmp ult i32 %6, 33
  br i1 %116, label %117, label %126

117:                                              ; preds = %111
  %118 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %119 = uitofp i32 %118 to float
  %120 = fdiv float %115, %119
  %121 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 8
  %122 = load float, ptr addrspace(2) %121, align 4, !tbaa !21
  %123 = fadd float %122, %120
  %124 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %123) #2
  %125 = tail call noundef float @"\01air.simd_broadcast.f32"(float noundef %124, i16 noundef zeroext 0) #2
  br label %152

126:                                              ; preds = %111
  %127 = icmp eq i32 %8, 0
  br i1 %127, label %128, label %131

128:                                              ; preds = %126
  %129 = zext i32 %7 to i64
  %130 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums, i64 %129
  store float 0.000000e+00, ptr addrspace(3) %130, align 4, !tbaa !22
  br label %131

131:                                              ; preds = %128, %126
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  %132 = icmp eq i32 %7, 0
  br i1 %132, label %133, label %136

133:                                              ; preds = %131
  %134 = zext i32 %8 to i64
  %135 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums, i64 %134
  store float %115, ptr addrspace(3) %135, align 4, !tbaa !22
  br label %136

136:                                              ; preds = %133, %131
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  br i1 %127, label %137, label %150

137:                                              ; preds = %136
  %138 = zext i32 %7 to i64
  %139 = getelementptr inbounds nuw float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE10local_sums, i64 %138
  %140 = load float, ptr addrspace(3) %139, align 4, !tbaa !22
  %141 = tail call noundef float @"\01air.simd_sum.f32"(float noundef %140) #2
  br i1 %132, label %142, label %150

142:                                              ; preds = %137
  %143 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %144 = uitofp i32 %143 to float
  %145 = fdiv float %141, %144
  %146 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 8
  %147 = load float, ptr addrspace(2) %146, align 4, !tbaa !21
  %148 = fadd float %147, %145
  %149 = tail call noundef float @"\01air.rsqrt.f32"(float noundef %148) #2
  store float %149, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE13local_inv_rms.0, align 4, !tbaa !22
  br label %150

150:                                              ; preds = %137, %142, %136
  tail call void @"\01air.wg.barrier"(i32 noundef 2) #2
  %151 = load float, ptr addrspace(3) @_ZZ20qs_rms_norm_mlx_bf16PU3AS1Ku6__bf16S0_PU3AS1u6__bf16RU3AS215QsRmsNormParamsjjjjjE13local_inv_rms.0, align 4, !tbaa !22
  br label %152

152:                                              ; preds = %150, %117
  %153 = phi float [ %125, %117 ], [ %151, %150 ]
  br i1 %112, label %154, label %220

154:                                              ; preds = %152
  %155 = shl i32 %5, 2
  %156 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %157 = icmp ult i32 %155, %156
  br i1 %157, label %158, label %333

158:                                              ; preds = %154
  %159 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 12
  %160 = load i32, ptr addrspace(2) %159, align 4, !tbaa !15
  %161 = icmp eq i32 %160, 0
  br i1 %161, label %162, label %184

162:                                              ; preds = %158
  %163 = extractelement <4 x bfloat> %114, i64 0
  %164 = fpext bfloat %163 to float
  %165 = fmul float %153, %164
  %166 = fptrunc float %165 to bfloat
  %167 = insertelement <4 x bfloat> poison, bfloat %166, i64 0
  %168 = extractelement <4 x bfloat> %114, i64 1
  %169 = fpext bfloat %168 to float
  %170 = fmul float %153, %169
  %171 = fptrunc float %170 to bfloat
  %172 = insertelement <4 x bfloat> %167, bfloat %171, i64 1
  %173 = extractelement <4 x bfloat> %114, i64 2
  %174 = fpext bfloat %173 to float
  %175 = fmul float %153, %174
  %176 = fptrunc float %175 to bfloat
  %177 = insertelement <4 x bfloat> %172, bfloat %176, i64 2
  %178 = extractelement <4 x bfloat> %114, i64 3
  %179 = fpext bfloat %178 to float
  %180 = fmul float %153, %179
  %181 = fptrunc float %180 to bfloat
  %182 = insertelement <4 x bfloat> %177, bfloat %181, i64 3
  %183 = zext i32 %155 to i64
  br label %216

184:                                              ; preds = %158
  %185 = zext i32 %155 to i64
  %186 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %185
  %187 = load <4 x bfloat>, ptr addrspace(1) %186, align 8, !tbaa !16
  %188 = extractelement <4 x bfloat> %187, i64 0
  %189 = extractelement <4 x bfloat> %114, i64 0
  %190 = fpext bfloat %189 to float
  %191 = fmul float %153, %190
  %192 = fptrunc float %191 to bfloat
  %193 = fmul bfloat %188, %192
  %194 = insertelement <4 x bfloat> poison, bfloat %193, i64 0
  %195 = extractelement <4 x bfloat> %187, i64 1
  %196 = extractelement <4 x bfloat> %114, i64 1
  %197 = fpext bfloat %196 to float
  %198 = fmul float %153, %197
  %199 = fptrunc float %198 to bfloat
  %200 = fmul bfloat %195, %199
  %201 = insertelement <4 x bfloat> %194, bfloat %200, i64 1
  %202 = extractelement <4 x bfloat> %187, i64 2
  %203 = extractelement <4 x bfloat> %114, i64 2
  %204 = fpext bfloat %203 to float
  %205 = fmul float %153, %204
  %206 = fptrunc float %205 to bfloat
  %207 = fmul bfloat %202, %206
  %208 = insertelement <4 x bfloat> %201, bfloat %207, i64 2
  %209 = extractelement <4 x bfloat> %187, i64 3
  %210 = extractelement <4 x bfloat> %114, i64 3
  %211 = fpext bfloat %210 to float
  %212 = fmul float %153, %211
  %213 = fptrunc float %212 to bfloat
  %214 = fmul bfloat %209, %213
  %215 = insertelement <4 x bfloat> %208, bfloat %214, i64 3
  br label %216

216:                                              ; preds = %184, %162
  %217 = phi i64 [ %185, %184 ], [ %183, %162 ]
  %218 = phi <4 x bfloat> [ %215, %184 ], [ %182, %162 ]
  %219 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %217
  store <4 x bfloat> %218, ptr addrspace(1) %219, align 8, !tbaa !16
  br label %333

220:                                              ; preds = %152
  %221 = getelementptr inbounds nuw i8, ptr addrspace(2) %3, i64 12
  %222 = load i32, ptr addrspace(2) %221, align 4, !tbaa !15
  %223 = icmp eq i32 %222, 0
  %224 = shl i32 %5, 2
  %225 = load i32, ptr addrspace(2) %14, align 4, !tbaa !14
  %226 = icmp ult i32 %224, %225
  br i1 %223, label %286, label %227

227:                                              ; preds = %220
  br i1 %226, label %228, label %333

228:                                              ; preds = %227
  %229 = zext i32 %225 to i64
  br label %230

230:                                              ; preds = %228, %283
  %231 = phi i32 [ %284, %283 ], [ %224, %228 ]
  %232 = zext i32 %231 to i64
  %233 = icmp ult i32 %231, %225
  br i1 %233, label %234, label %244

234:                                              ; preds = %230
  %235 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %232
  %236 = load bfloat, ptr addrspace(1) %235, align 2, !tbaa !17
  %237 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %232
  %238 = load bfloat, ptr addrspace(1) %237, align 2, !tbaa !17
  %239 = fpext bfloat %238 to float
  %240 = fmul float %153, %239
  %241 = fptrunc float %240 to bfloat
  %242 = fmul bfloat %236, %241
  %243 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %232
  store bfloat %242, ptr addrspace(1) %243, align 2, !tbaa !17
  br label %244

244:                                              ; preds = %234, %230
  %245 = or disjoint i64 %232, 1
  %246 = icmp samesign ult i64 %245, %229
  br i1 %246, label %247, label %257

247:                                              ; preds = %244
  %248 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %245
  %249 = load bfloat, ptr addrspace(1) %248, align 2, !tbaa !17
  %250 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %245
  %251 = load bfloat, ptr addrspace(1) %250, align 2, !tbaa !17
  %252 = fpext bfloat %251 to float
  %253 = fmul float %153, %252
  %254 = fptrunc float %253 to bfloat
  %255 = fmul bfloat %249, %254
  %256 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %245
  store bfloat %255, ptr addrspace(1) %256, align 2, !tbaa !17
  br label %257

257:                                              ; preds = %247, %244
  %258 = or disjoint i64 %232, 2
  %259 = icmp samesign ult i64 %258, %229
  br i1 %259, label %260, label %270

260:                                              ; preds = %257
  %261 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %258
  %262 = load bfloat, ptr addrspace(1) %261, align 2, !tbaa !17
  %263 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %258
  %264 = load bfloat, ptr addrspace(1) %263, align 2, !tbaa !17
  %265 = fpext bfloat %264 to float
  %266 = fmul float %153, %265
  %267 = fptrunc float %266 to bfloat
  %268 = fmul bfloat %262, %267
  %269 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %258
  store bfloat %268, ptr addrspace(1) %269, align 2, !tbaa !17
  br label %270

270:                                              ; preds = %260, %257
  %271 = or disjoint i64 %232, 3
  %272 = icmp samesign ult i64 %271, %229
  br i1 %272, label %273, label %283

273:                                              ; preds = %270
  %274 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %1, i64 %271
  %275 = load bfloat, ptr addrspace(1) %274, align 2, !tbaa !17
  %276 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %271
  %277 = load bfloat, ptr addrspace(1) %276, align 2, !tbaa !17
  %278 = fpext bfloat %277 to float
  %279 = fmul float %153, %278
  %280 = fptrunc float %279 to bfloat
  %281 = fmul bfloat %275, %280
  %282 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %271
  store bfloat %281, ptr addrspace(1) %282, align 2, !tbaa !17
  br label %283

283:                                              ; preds = %273, %270
  %284 = add i32 %231, %20
  %285 = icmp ult i32 %284, %225
  br i1 %285, label %230, label %333, !llvm.loop !23

286:                                              ; preds = %220
  br i1 %226, label %287, label %333

287:                                              ; preds = %286
  %288 = zext i32 %225 to i64
  br label %289

289:                                              ; preds = %287, %330
  %290 = phi i32 [ %331, %330 ], [ %224, %287 ]
  %291 = zext i32 %290 to i64
  %292 = icmp ult i32 %290, %225
  br i1 %292, label %293, label %300

293:                                              ; preds = %289
  %294 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %291
  %295 = load bfloat, ptr addrspace(1) %294, align 2, !tbaa !17
  %296 = fpext bfloat %295 to float
  %297 = fmul float %153, %296
  %298 = fptrunc float %297 to bfloat
  %299 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %291
  store bfloat %298, ptr addrspace(1) %299, align 2, !tbaa !17
  br label %300

300:                                              ; preds = %293, %289
  %301 = or disjoint i64 %291, 1
  %302 = icmp samesign ult i64 %301, %288
  br i1 %302, label %303, label %310

303:                                              ; preds = %300
  %304 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %301
  %305 = load bfloat, ptr addrspace(1) %304, align 2, !tbaa !17
  %306 = fpext bfloat %305 to float
  %307 = fmul float %153, %306
  %308 = fptrunc float %307 to bfloat
  %309 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %301
  store bfloat %308, ptr addrspace(1) %309, align 2, !tbaa !17
  br label %310

310:                                              ; preds = %303, %300
  %311 = or disjoint i64 %291, 2
  %312 = icmp samesign ult i64 %311, %288
  br i1 %312, label %313, label %320

313:                                              ; preds = %310
  %314 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %311
  %315 = load bfloat, ptr addrspace(1) %314, align 2, !tbaa !17
  %316 = fpext bfloat %315 to float
  %317 = fmul float %153, %316
  %318 = fptrunc float %317 to bfloat
  %319 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %311
  store bfloat %318, ptr addrspace(1) %319, align 2, !tbaa !17
  br label %320

320:                                              ; preds = %313, %310
  %321 = or disjoint i64 %291, 3
  %322 = icmp samesign ult i64 %321, %288
  br i1 %322, label %323, label %330

323:                                              ; preds = %320
  %324 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %18, i64 %321
  %325 = load bfloat, ptr addrspace(1) %324, align 2, !tbaa !17
  %326 = fpext bfloat %325 to float
  %327 = fmul float %153, %326
  %328 = fptrunc float %327 to bfloat
  %329 = getelementptr inbounds nuw bfloat, ptr addrspace(1) %19, i64 %321
  store bfloat %328, ptr addrspace(1) %329, align 2, !tbaa !17
  br label %330

330:                                              ; preds = %323, %320
  %331 = add i32 %290, %20
  %332 = icmp ult i32 %331, %225
  br i1 %332, label %289, label %333, !llvm.loop !24

333:                                              ; preds = %283, %330, %227, %286, %216, %154, %9
  ret void
}

declare noundef float @"\01air.simd_sum.f32"(float noundef) local_unnamed_addr #1

declare noundef float @"\01air.simd_broadcast.f32"(float noundef, i16 noundef zeroext) local_unnamed_addr #1

declare noundef float @"\01air.rsqrt.f32"(float noundef) local_unnamed_addr #1

declare void @"\01air.wg.barrier"(i32 noundef) local_unnamed_addr #1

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
