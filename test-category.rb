require_relative 'category'
def check(a, b)
  abort "expected #{a.inspect}, got #{b.inspect}" unless a == b
end

check '.ll', LLVMLean::EXTENSION
check 'arithmetic', LLVMLean.classify('fmul', 'fmul', '%y = fmul float %a, %b')
check 'arithmetic', LLVMLean.classify('fadd', 'fadd', '%y = fadd float %a, %b')
check 'predicate', LLVMLean.classify('fcmp', 'fcmp', '%c = fcmp ogt float %a, 0.0')
check 'cast', LLVMLean.classify('fptrunc', 'fptrunc', '%b = fptrunc float %x to bfloat')
check 'cast', LLVMLean.classify('fpext', 'fpext', '%f = fpext bfloat %b to float')
check 'call', LLVMLean.classify('call', 'call', '%r = call float @air.rsqrt.f32(float %v)')
check 'cast', LLVMLean.classify('call', 'call', '%c = call half @air.convert.f.f16.f32(float %v)')
check 'control', LLVMLean.classify('br', 'br', 'br i1 %c, label %t, label %f')
check 'memory', LLVMLean.classify('load', 'load', '%v = load float, ptr %p')
check 'vector', LLVMLean.classify('shufflevector', 'shufflevector', '%v = shufflevector <4 x float> %a, <4 x float> %b, <4 x i32> zeroinitializer')
check 'unknown', LLVMLean.classify('custom_op', 'custom_op', 'custom_op')
puts 'LLVMLean category checks passed'
