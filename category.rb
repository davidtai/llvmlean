# Classify textual LLVM IR / AIR instruction opcodes emitted by extract.zig --inventory.
module LLVMLean
  EXTENSION = '.ll'
  EXTENSIONS = %w[.ll].freeze

  def self.category(kind, _op)
    case kind
    when 'fadd', 'fsub', 'fmul', 'fdiv', 'frem', 'fneg',
         'add', 'sub', 'mul', 'udiv', 'sdiv', 'urem', 'srem',
         'and', 'or', 'xor', 'shl', 'lshr', 'ashr'
      'arithmetic'
    when 'fcmp', 'icmp', 'select'
      'predicate'
    when 'fptrunc', 'fpext', 'sitofp', 'uitofp', 'fptosi', 'fptoui',
         'trunc', 'zext', 'sext', 'bitcast', 'inttoptr', 'ptrtoint', 'addrspacecast'
      'cast'
    when 'call', 'invoke'
      'call'
    when 'br', 'switch', 'ret', 'unreachable', 'phi'
      'control'
    when 'load', 'store', 'getelementptr', 'alloca', 'atomicrmw', 'cmpxchg', 'fence'
      'memory'
    when 'extractelement', 'insertelement', 'shufflevector', 'extractvalue', 'insertvalue', 'freeze'
      'vector'
    else
      'unknown'
    end
  end

  def self.classify(kind, op, text)
    group = category(kind, op)
    return group unless group == 'call'
    return 'cast' if text.include?('@llvm.convert.') || text.include?('@air.convert.')
    group
  end
end
