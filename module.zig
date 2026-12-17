// SPDX-License-Identifier: Apache-2.0
//! The parser: tokens to a module, with one symbol table per namespace under LLVM's rules.
//!
//! Only this file and `lex.zig` read IR text. Functions and global variables share one module
//! namespace; a second definition, or a `declare` plus a `define`, is an error. In a function,
//! arguments, values and labels share one namespace, and unnamed values are numbered in order.
//! Repeated `attributes #N` lines merge (a repeated string key takes the last value), metadata
//! ids are defined once, and repeated named-metadata lines append. Everything else in llvmlean
//! reads only what this file builds.

const std = @import("std");
const lex = @import("lex.zig");
const Allocator = std.mem.Allocator;
const S = []const u8;
pub const Tok = lex.Tok;
pub const Name = lex.Name;

pub const Error = error{ BadToken, Syntax, Redefinition, Undefined, Unsupported, OutOfMemory };

/// Where and why parsing failed.
pub const Failure = struct {
    line: u32 = 0,
    col: u32 = 0,
    reason: S = "",
};

/// A source location from `!dbg`.
pub const SourceLoc = struct {
    file: S = "<unknown>",
    line: u32 = 0,
    column: u32 = 0,
};

/// A cursor over tokens, used by this parser and by the instruction translators.
pub const Cur = struct {
    toks: []const Tok,
    i: usize = 0,

    pub fn atEnd(self: *const Cur) bool {
        return self.i >= self.toks.len;
    }

    pub fn peek(self: *const Cur) ?Tok {
        return if (self.i < self.toks.len) self.toks[self.i] else null;
    }

    pub fn peekAt(self: *const Cur, k: usize) ?Tok {
        return if (self.i + k < self.toks.len) self.toks[self.i + k] else null;
    }

    pub fn next(self: *Cur) Error!Tok {
        const t = self.peek() orelse return error.Syntax;
        self.i += 1;
        return t;
    }

    pub fn isPunct(self: *const Cur, c: u8) bool {
        const t = self.peek() orelse return false;
        return t.kind == .punct and t.text[0] == c;
    }

    pub fn eatPunct(self: *Cur, c: u8) bool {
        if (!self.isPunct(c)) return false;
        self.i += 1;
        return true;
    }

    pub fn expectPunct(self: *Cur, c: u8) Error!void {
        if (!self.eatPunct(c)) return error.Syntax;
    }

    pub fn isWord(self: *const Cur, w: S) bool {
        const t = self.peek() orelse return false;
        return t.is(.word, w);
    }

    pub fn eatWord(self: *Cur, w: S) bool {
        if (!self.isWord(w)) return false;
        self.i += 1;
        return true;
    }

    pub fn expectWord(self: *Cur, w: S) Error!void {
        if (!self.eatWord(w)) return error.Syntax;
    }

    pub fn expectKind(self: *Cur, kind: lex.Kind) Error!Tok {
        const t = try self.next();
        if (t.kind != kind) return error.Syntax;
        return t;
    }

    /// A non-negative integer literal.
    pub fn uint(self: *Cur) Error!u64 {
        const t = try self.expectKind(.int);
        if (t.text[0] == '-') return error.Syntax;
        return std.fmt.parseInt(u64, t.text, 10) catch error.Syntax;
    }

    /// The tokens from the cursor to the end of a balanced region: stops before a top-level
    /// token for which `stop` is true.
    pub fn until(self: *Cur, stop: fn (Tok) bool) Error![]const Tok {
        const start = self.i;
        var depth: usize = 0;
        while (self.peek()) |t| {
            if (depth == 0 and stop(t)) break;
            if (t.kind == .punct) switch (t.text[0]) {
                '(', '[', '{', '<' => depth += 1,
                ')', ']', '}', '>' => {
                    if (depth == 0) break;
                    depth -= 1;
                },
                else => {},
            };
            self.i += 1;
        }
        if (depth != 0) return error.Syntax;
        return self.toks[start..self.i];
    }
};

/// One item of an attribute group: a word (`nounwind`, `memory(none)`), or a string key with an
/// optional string value (`"no-trapping-math"="true"`), both unescaped.
pub const Attr = struct {
    key: S,
    value: ?S = null,
    is_string: bool,
    /// Tokens of a word attribute's parenthesized argument, if any.
    args: []const Tok = &.{},
};

/// A metadata attachment such as `!dbg !12`.
pub const Attach = struct {
    kind: S,
    node: Tok,
};

pub const MdField = struct { key: S, value: []const Tok };

pub const MdNode = struct {
    distinct: bool,
    /// For `!DIName(...)` nodes, the name; empty for tuples.
    di: S = "",
    /// Tuple elements, each a token slice.
    elems: []const []const Tok = &.{},
    fields: []const MdField = &.{},

    pub fn field(self: MdNode, key: S) ?[]const Tok {
        for (self.fields) |f| if (std.mem.eql(u8, f.key, key)) return f.value;
        return null;
    }
};

pub const Inst = struct {
    /// The defined value, if the instruction has a result. For an unnamed instruction that
    /// produces a value, a `%N` token made by the parser (`implicit`).
    result: ?Tok,
    implicit: bool = false,
    /// The tokens after `%x =` (or of the whole instruction), without metadata attachments.
    toks: []const Tok,
    attach: []const Attach,
    first: Tok,
    loc: SourceLoc,
};

pub const Block = struct {
    /// The label token, or null for an unlabelled entry block.
    label: ?Tok,
    insts: []const Inst,
};

pub const Param = struct {
    ty: []const Tok,
    attrs: []const Tok,
    name: ?Tok,
};

/// What a local name denotes.
pub const Local = union(enum) {
    param: u32,
    /// The register number: parameters first, then instruction results in order.
    value: u32,
    block: u32,
};

pub const Function = struct {
    name: Tok,
    /// The unescaped name.
    ident: Name,
    defined: bool,
    /// Tokens between `define`/`declare` and the return type (linkage, visibility, ...).
    prefix: []const Tok,
    ret: []const Tok,
    params: []const Param,
    varargs: bool,
    /// Tokens after `)`: `unnamed_addr`, attribute group references, words.
    post: []const Tok,
    attach: []const Attach,
    blocks: []const Block = &.{},
    /// The number an unlabelled entry block takes (`%N`), or null if it has a label.
    entry_number: ?u32 = null,
    /// Name keys (see `Name.key`) to what they denote.
    locals: std.StringHashMapUnmanaged(Local) = .empty,
    /// Number of registers: parameters plus instruction results.
    nregs: u32 = 0,
    first: Tok,
    loc: SourceLoc = .{},

    pub fn local(self: *const Function, a: Allocator, t: Tok) Error!?Local {
        return self.locals.get(try (try lex.name(a, t)).key(a));
    }
};

/// `@name = PREFIX* [addrspace(N)] global|constant TYPE [INIT] (, ITEM)*`.
pub const GlobalVar = struct {
    name: Tok,
    ident: Name,
    /// Linkage, visibility, `unnamed_addr` and similar words.
    prefix: []const Tok,
    /// The address space, `addrspace(N)`.
    space: u32,
    constant: bool,
    ty: []const Tok,
    /// The initializer; empty for an `external` or `extern_weak` declaration.
    init: []const Tok,
    alignment: ?u64,
    /// Trailing items other than `align` (`section`, `comdat`, `partition`, attachments).
    extra: []const Tok,
};

/// A parsed `target datalayout`, following LLVM's grammar. The translator decides what it models.
pub const DataLayout = struct {
    big_endian: bool = false,
    /// `iN:abi[:pref]`, `fN:...`, `vN:...`: (N in bits, ABI alignment in bytes), in spec order.
    ints: []const [2]u32 = &.{},
    floats: []const [2]u32 = &.{},
    vecs: []const [2]u32 = &.{},
    /// `p[AS]:size:abi[:pref[:idx]]`: (address space, size in bytes, ABI alignment in bytes).
    ptrs: []const [3]u32 = &.{},
    /// The first spec that sets more than alignments, sizes or endianness (`A`, `P`, `G`, `ni`).
    other: ?S = null,
};

pub const Symbol = union(enum) {
    function: u32,
    global: u32,
};

pub const Module = struct {
    toks: []const Tok,
    layout: ?DataLayout = null,
    triple: ?S = null,
    functions: []const Function = &.{},
    globals: []const GlobalVar = &.{},
    symbols: std.StringHashMapUnmanaged(Symbol) = .empty,
    attr_groups: std.AutoHashMapUnmanaged(u32, []const Attr) = .empty,
    md: std.AutoHashMapUnmanaged(u32, MdNode) = .empty,
    named_md: std.StringHashMapUnmanaged([]const Tok) = .empty,

    /// The function or global a `@name` token denotes.
    pub fn symbol(self: *const Module, a: Allocator, t: Tok) Error!?Symbol {
        return self.symbols.get(try (try lex.name(a, t)).key(a));
    }

    /// The metadata node a `!N` token denotes.
    pub fn node(self: *const Module, t: Tok) ?MdNode {
        if (t.kind != .meta) return null;
        const id = std.fmt.parseInt(u32, t.text[1..], 10) catch return null;
        return self.md.get(id);
    }

    /// The source location of a `!dbg` attachment, through the parsed `DILocation` fields and
    /// its scope chain to a `DIFile`.
    pub fn location(self: *const Module, a: Allocator, attach: []const Attach) SourceLoc {
        for (attach) |at| {
            if (!std.mem.eql(u8, at.kind, "!dbg")) continue;
            const loc = self.node(at.node) orelse return .{};
            var out: SourceLoc = .{ .line = fieldInt(loc, "line"), .column = fieldInt(loc, "column") };
            var scope: ?MdNode = loc;
            var hops: usize = 0;
            while (scope) |sc| : (hops += 1) {
                if (hops > 64) break;
                if (std.mem.eql(u8, sc.di, "DIFile")) {
                    if (sc.field("filename")) |v| if (v.len == 1 and v[0].kind == .string) {
                        out.file = lex.unescape(a, v[0].text) catch out.file;
                    };
                    break;
                }
                const next = sc.field("file") orelse sc.field("scope") orelse break;
                scope = if (next.len == 1) self.node(next[0]) else null;
            }
            return out;
        }
        return .{};
    }
};

fn fieldInt(n: MdNode, key: S) u32 {
    const v = n.field(key) orelse return 0;
    if (v.len != 1 or v[0].kind != .int) return 0;
    return std.fmt.parseInt(u32, v[0].text, 10) catch 0;
}

const LINKAGE = [_]S{
    "private",     "internal",     "available_externally", "linkonce", "weak",      "common", "appending",
    "extern_weak", "linkonce_odr", "weak_odr",             "external", "dso_local", "hidden", "protected",
    "default",
};

/// Words that may come before `addrspace`/`global`/`constant` in a global variable.
const GLOBAL_PREFIX = LINKAGE ++ [_]S{ "unnamed_addr", "local_unnamed_addr", "externally_initialized", "dllimport", "dllexport", "dso_preemptable" };

/// Return attributes and calling conventions before a function's return type.
const RET_WORDS = [_]S{
    "noundef",    "zeroext",          "signext",   "inreg",   "noalias",  "nonnull",          "dereferenceable",  "dereferenceable_or_null",
    "align",      "range",            "nofpclass", "noext",   "ccc",      "fastcc",           "coldcc",           "cc",
    "swiftcc",    "swifttailcc",      "tailcc",    "ghccc",   "anyregcc", "preserve_mostcc",  "preserve_allcc",   "preserve_nonecc",
    "dllimport",  "dllexport",        "spir_func", "spir_kernel",
};

/// Parameter attributes after a parameter's type.
const PARAM_WORDS = [_]S{
    "noundef",        "zeroext",    "signext",    "inreg",          "noalias",     "nonnull",       "readonly",      "readnone",
    "writeonly",      "nocapture",  "captures",   "align",          "dereferenceable", "dereferenceable_or_null", "byval", "byref",
    "sret",           "inalloca",   "preallocated", "elementtype",  "immarg",      "returned",      "swiftself",     "swifterror",
    "swiftasync",     "nofree",     "nest",       "range",          "initializes", "nofpclass",     "dead_on_unwind", "writable",
    "noext",          "allocalign", "allocptr",   "dead_on_return",
};

/// Attribute words that take a parenthesized argument.
const PAREN_WORDS = [_]S{ "dereferenceable", "dereferenceable_or_null", "captures", "byval", "byref", "sret", "inalloca", "preallocated", "elementtype", "range", "initializes", "nofpclass" };

/// Debug-info node kinds the front end knows; another is outside the subset.
const DI_NODES = [_]S{
    "DIFile",                 "DICompileUnit",            "DISubprogram",          "DILocation",           "DILexicalBlock",
    "DILexicalBlockFile",     "DISubroutineType",         "DIBasicType",           "DIDerivedType",        "DICompositeType",
    "DILocalVariable",        "DIGlobalVariable",         "DIGlobalVariableExpression", "DIExpression",    "DISubrange",
    "DIEnumerator",           "DINamespace",              "DITemplateTypeParameter", "DITemplateValueParameter", "DIImportedEntity",
    "DILabel",                "DIArgList",                "DIModule",
};

const DiKind = enum { unsigned, signed, string, boolean, md, md_or_int, tag, flags, emission, name_table, checksum };

/// Debug-info field names by the kind of value LLVM expects (`flags` of `DICompileUnit` and
/// `value` are special-cased in `checkDiField`).
const DI_FIELDS = [_]struct { kind: DiKind, keys: []const S }{
    .{ .kind = .unsigned, .keys = &.{ "line", "column", "scopeLine", "size", "align", "offset", "arg", "discriminator", "runtimeLang", "runtimeVersion", "dwoId", "virtualIndex", "exportSymbols", "dwarfAddressSpace", "num_extra_inhabitants" } },
    .{ .kind = .signed, .keys = &.{"thisAdjustment"} },
    .{ .kind = .string, .keys = &.{ "name", "linkageName", "filename", "directory", "producer", "splitDebugFilename", "sysroot", "sdk", "includePath", "configMacros", "apinotes", "identifier", "source", "checksum", "targetFuncName" } },
    .{ .kind = .boolean, .keys = &.{ "isOptimized", "isLocal", "isDefinition", "isUnsigned", "splitDebugInlining", "debugInfoForProfiling", "rangesBaseAddress", "isDecl", "isImplicitCode", "defaulted" } },
    .{ .kind = .md, .keys = &.{ "file", "scope", "type", "unit", "baseType", "elements", "retainedNodes", "templateParams", "declaration", "inlinedAt", "enums", "retainedTypes", "globals", "imports", "macros", "containingType", "vtableHolder", "entity", "variable", "expr", "annotations", "types", "extraData", "dataLocation", "associated", "allocated", "rank", "thrownTypes" } },
    .{ .kind = .md_or_int, .keys = &.{ "count", "lowerBound", "upperBound", "stride" } },
    .{ .kind = .tag, .keys = &.{ "tag", "language", "encoding", "cc", "virtuality" } },
    .{ .kind = .flags, .keys = &.{ "flags", "spFlags" } },
    .{ .kind = .emission, .keys = &.{"emissionKind"} },
    .{ .kind = .name_table, .keys = &.{"nameTableKind"} },
    .{ .kind = .checksum, .keys = &.{"checksumkind"} },
};

/// Constant-expression opcodes.
const CONST_EXPRS = [_]S{ "getelementptr", "bitcast", "addrspacecast", "ptrtoint", "inttoptr", "trunc", "add", "sub", "mul", "xor", "shl", "extractelement", "insertelement", "shufflevector", "blockaddress", "dso_local_equivalent", "no_cfi", "ptrauth" };

fn inList(w: S, list: []const S) bool {
    for (list) |x| if (std.mem.eql(u8, w, x)) return true;
    return false;
}

/// True for a token that begins a top-level entity.
fn isTopStart(c: *const Cur) bool {
    const t = c.peek() orelse return true;
    if (t.kind == .word) return inList(t.text, &.{ "define", "declare", "attributes", "target", "source_filename" });
    if (t.kind == .global or t.kind == .meta) {
        const n = c.peekAt(1) orelse return false;
        return n.kind == .punct and n.text[0] == '=';
    }
    return false;
}

pub const FLOAT_TYPES = [_]S{ "half", "bfloat", "float", "double", "fp128", "x86_fp80", "ppc_fp128" };

/// A type, as the front end checks constants against it.
pub const Type = union(enum) {
    int: u32,
    /// One of `FLOAT_TYPES`.
    float: S,
    /// The address space.
    ptr: u32,
    array: Agg,
    vector: Agg,
    structure: Struct,
    /// `void`, `label`, `metadata`, `token`, `x86_amx`.
    other: S,

    pub const Agg = struct { n: u64, elem: *const Type };
    pub const Struct = struct { fields: []const Type, packed_: bool = false };

    pub fn eql(x: Type, y: Type) bool {
        return switch (x) {
            .int => |w| y == .int and y.int == w,
            .float => |k| y == .float and std.mem.eql(u8, k, y.float),
            .ptr => |s| y == .ptr and y.ptr == s,
            .array => |g| y == .array and g.n == y.array.n and g.elem.eql(y.array.elem.*),
            .vector => |g| y == .vector and g.n == y.vector.n and g.elem.eql(y.vector.elem.*),
            .structure => |s| y == .structure and s.packed_ == y.structure.packed_ and s.fields.len == y.structure.fields.len and for (s.fields, y.structure.fields) |f, g| {
                if (!f.eql(g)) break false;
            } else true,
            .other => |o| y == .other and std.mem.eql(u8, o, y.other),
        };
    }
};

/// What a float literal token denotes for a float type: its bits (for `half`, `bfloat`,
/// `float` and `double`; 0 for the wider types, whose bits llvmlean does not use), a NaN, a
/// hex literal wider than its form, or a literal invalid for the type. LLVM's rule: a decimal
/// literal or `0x` plus up to 16 hex digits (IEEE double bits) is valid if it converts to the
/// type exactly; `0xH`, `0xR`, `0xK`, `0xL`, `0xM` name `half`, `bfloat`, `x86_fp80`, `fp128`
/// and `ppc_fp128`. This is the one literal rule; the parser and the translator use it.
pub const FloatLit = union(enum) { bits: u64, nan, wide, invalid };

pub fn floatLiteral(t: Tok, kind: S) FloatLit {
    const w = t.text;
    if (w.len > 2 and w[0] == '0' and w[1] == 'x' and !std.ascii.isHex(w[2])) {
        const named: S = switch (w[2]) {
            'K' => "x86_fp80",
            'L' => "fp128",
            'M' => "ppc_fp128",
            'H' => "half",
            'R' => "bfloat",
            else => return .invalid,
        };
        if (!std.mem.eql(u8, kind, named)) return .invalid;
        const digits = w[3..];
        if (w[2] != 'H' and w[2] != 'R') return if (digits.len > 32) .wide else .{ .bits = 0 };
        if (digits.len > 4) return .wide;
        const b = std.fmt.parseInt(u16, digits, 16) catch return .invalid;
        const nan = if (w[2] == 'H') (b & 0x7C00 == 0x7C00 and b & 0x3FF != 0) else (b & 0x7F80 == 0x7F80 and b & 0x7F != 0);
        return if (nan) .nan else .{ .bits = b };
    }
    const d: f64 = if (std.mem.startsWith(u8, w, "0x")) blk: {
        if (w.len - 2 > 16) return .wide;
        break :blk @bitCast(std.fmt.parseInt(u64, w[2..], 16) catch return .invalid);
    } else std.fmt.parseFloat(f64, w) catch return .invalid;
    if (std.math.isNan(d)) return .nan;
    if (std.mem.eql(u8, kind, "double")) return .{ .bits = @bitCast(d) };
    if (std.mem.eql(u8, kind, "float") or std.mem.eql(u8, kind, "bfloat")) {
        const f: f32 = @floatCast(d);
        if (@as(f64, f) != d) return .invalid;
        const fb: u32 = @bitCast(f);
        if (std.mem.eql(u8, kind, "float")) return .{ .bits = fb };
        return if (fb & 0xFFFF != 0) .invalid else .{ .bits = fb >> 16 };
    }
    if (std.mem.eql(u8, kind, "half")) {
        const h: f16 = @floatCast(d);
        if (@as(f64, h) != d) return .invalid;
        return .{ .bits = @as(u16, @bitCast(h)) };
    }
    // fp128, x86_fp80, ppc_fp128 hold every double exactly.
    return .{ .bits = 0 };
}

/// The largest alignment LLVM accepts (`Value::MaximumAlignment`, 2^32).
pub const MAX_ALIGN: u64 = 1 << 32;

/// The value of an `align N` operand: a power of two up to `MAX_ALIGN`, or null. This is the one
/// alignment rule; the parser (globals) and the translator (loads, stores, parameters) use it.
pub fn alignValue(t: Tok) ?u64 {
    if (t.kind != .int or t.text[0] == '-') return null;
    const v = std.fmt.parseInt(u64, t.text, 10) catch return null;
    if (v == 0 or v > MAX_ALIGN or !std.math.isPowerOfTwo(v)) return null;
    return v;
}

/// A word that LLVM's lexer reads as a type: `iN` (decimal N, 1 to 2^23) or a type keyword.
fn isTypeWord(w: S) bool {
    if (w.len > 1 and w[0] == 'i') {
        for (w[1..]) |c| if (!std.ascii.isDigit(c)) return false;
        const n = std.fmt.parseInt(u32, w[1..], 10) catch return false;
        return n >= 1 and n <= 1 << 23;
    }
    return inList(w, &.{ "void", "half", "bfloat", "float", "double", "fp128", "x86_fp80", "ppc_fp128", "ptr", "label", "metadata", "token", "x86_amx" });
}

/// Every LLVM instruction opcode, plus the `tail` markers that come before `call`.
const OPCODES = [_]S{
    "ret",           "br",             "switch",        "indirectbr",  "invoke",      "resume",      "unreachable", "cleanupret",
    "catchret",      "catchswitch",    "callbr",        "fneg",        "add",         "fadd",        "sub",         "fsub",
    "mul",           "fmul",           "udiv",          "sdiv",        "fdiv",        "urem",        "srem",        "frem",
    "shl",           "lshr",           "ashr",          "and",         "or",          "xor",         "extractelement",
    "insertelement", "shufflevector",  "extractvalue",  "insertvalue", "alloca",      "load",        "store",       "fence",
    "cmpxchg",       "atomicrmw",      "getelementptr", "trunc",       "zext",        "sext",        "fptrunc",     "fpext",
    "fptoui",        "fptosi",         "uitofp",        "sitofp",      "ptrtoint",    "inttoptr",    "bitcast",     "addrspacecast",
    "icmp",          "fcmp",           "phi",           "select",      "call",        "va_arg",      "landingpad",  "catchpad",
    "cleanuppad",    "freeze",         "tail",          "musttail",    "notail",
};

/// Instructions that never produce a value (a `call` produces one unless it returns `void`).
const NO_VALUE = [_]S{ "store", "fence", "ret", "br", "switch", "indirectbr", "resume", "unreachable", "cleanupret", "catchret" };

/// Terminators.
pub const TERMINATORS = [_]S{ "br", "ret", "unreachable", "switch", "indirectbr", "invoke", "resume", "callbr", "cleanupret", "catchret", "catchswitch" };

const Parser = struct {
    a: Allocator,
    c: Cur,
    fail: *Failure,
    m: Module,
    functions: std.ArrayList(Function) = .empty,
    globals: std.ArrayList(GlobalVar) = .empty,
    /// String-keyed attributes of each group, to apply "last value wins" on merge.
    attr_lists: std.AutoHashMapUnmanaged(u32, std.ArrayList(Attr)) = .empty,
    named_lists: std.StringHashMapUnmanaged(std.ArrayList(Tok)) = .empty,
    /// `@name` constants in global initializers, with the address space their type states;
    /// checked once every global is known.
    global_refs: std.ArrayList(struct { Tok, u32 }) = .empty,

    fn reject(self: *Parser, err: Error, at: ?Tok, reason: S) Error {
        if (self.fail.reason.len == 0) {
            const t = at orelse self.c.peek() orelse (if (self.c.toks.len > 0) self.c.toks[self.c.toks.len - 1] else Tok{ .kind = .word, .text = "", .line = 0, .col = 0 });
            self.fail.* = .{ .line = t.line, .col = t.col, .reason = reason };
        }
        return err;
    }

    fn syntax(self: *Parser, reason: S) Error {
        return self.reject(error.Syntax, null, reason);
    }

    fn defineSymbol(self: *Parser, t: Tok, sym: Symbol) Error!void {
        const key = try (lex.name(self.a, t) catch return self.reject(error.BadToken, t, "bad name")).key(self.a);
        if (self.m.symbols.contains(key)) return self.reject(error.Redefinition, t, "redefinition of a global name");
        try self.m.symbols.put(self.a, key, sym);
    }

    fn stringValue(self: *Parser) Error!S {
        const t = self.c.next() catch return self.syntax("expected a string");
        if (t.kind != .string) return self.reject(error.Syntax, t, "expected a string");
        return lex.unescape(self.a, t.text) catch self.reject(error.BadToken, t, "bad string");
    }

    fn parseModule(self: *Parser) Error!void {
        while (!self.c.atEnd()) {
            const t = self.c.peek().?;
            if (t.is(.word, "source_filename")) {
                self.c.i += 1;
                self.c.expectPunct('=') catch return self.syntax("expected '='");
                _ = try self.stringValue();
            } else if (t.is(.word, "target")) {
                self.c.i += 1;
                const which = self.c.next() catch return self.syntax("expected datalayout or triple");
                self.c.expectPunct('=') catch return self.syntax("expected '='");
                const v = try self.stringValue();
                if (which.is(.word, "datalayout")) {
                    if (self.m.layout != null) return self.reject(error.Redefinition, which, "two target datalayout lines");
                    self.m.layout = try self.parseDataLayout(v, self.c.toks[self.c.i - 1]);
                } else if (which.is(.word, "triple")) {
                    if (self.m.triple != null) return self.reject(error.Redefinition, which, "two target triple lines");
                    self.m.triple = v;
                } else return self.reject(error.Syntax, which, "expected datalayout or triple");
            } else if (t.is(.word, "define") or t.is(.word, "declare")) {
                try self.parseFunction();
            } else if (t.is(.word, "attributes")) {
                try self.parseAttrGroup();
            } else if (t.kind == .global) {
                try self.parseGlobal();
            } else if (t.kind == .meta) {
                try self.parseMetadata();
            } else return self.reject(error.Unsupported, t, "top-level entity");
        }
        var it = self.attr_lists.iterator();
        while (it.next()) |e| try self.m.attr_groups.put(self.a, e.key_ptr.*, e.value_ptr.items);
        var nit = self.named_lists.iterator();
        while (nit.next()) |e| try self.m.named_md.put(self.a, e.key_ptr.*, e.value_ptr.items);
        self.m.functions = self.functions.items;
        self.m.globals = self.globals.items;
    }

    fn parseGlobal(self: *Parser) Error!void {
        const name = self.c.next() catch unreachable;
        self.c.expectPunct('=') catch return self.syntax("expected '='");
        const prefix_start = self.c.i;
        var declaration = false;
        while (self.c.peek()) |t| {
            if (t.kind != .word or inList(t.text, &.{ "global", "constant", "addrspace" })) break;
            if (inList(t.text, &.{ "alias", "ifunc" })) return self.reject(error.Unsupported, t, "global that is not a variable (alias or ifunc)");
            if (!inList(t.text, &GLOBAL_PREFIX)) return self.reject(error.Syntax, t, "global variable keyword");
            if (inList(t.text, &.{ "external", "extern_weak" })) declaration = true;
            self.c.i += 1;
        }
        const prefix = self.c.toks[prefix_start..self.c.i];
        var space: u32 = 0;
        if (self.c.eatWord("addrspace")) space = try self.parenUint();
        const constant = self.c.eatWord("constant");
        if (!constant) self.c.expectWord("global") catch return self.syntax("expected 'global' or 'constant'");
        const ty_start = self.c.i;
        const gty = try self.parseType();
        if (gty == .other) return self.reject(error.Syntax, self.c.toks[ty_start], "global variable of a type without values");
        const ty = self.c.toks[ty_start..self.c.i];
        // LLVM reads an initializer exactly when the linkage is not a declaration linkage.
        const init_start = self.c.i;
        if (!declaration) try self.parseConstant(gty);
        const init = self.c.toks[init_start..self.c.i];
        var alignment: ?u64 = null;
        var extra: std.ArrayList(Tok) = .empty;
        while (self.c.eatPunct(',')) {
            const t = self.c.peek() orelse return self.syntax("expected a global attribute");
            if (t.is(.word, "align")) {
                self.c.i += 1;
                if (alignment != null) return self.reject(error.Syntax, t, "align given twice");
                const n = self.c.next() catch return self.syntax("expected an alignment");
                alignment = alignValue(n) orelse return self.reject(error.Syntax, n, "alignment must be a power of two up to 2^32");
            } else if (t.is(.word, "section") or t.is(.word, "partition")) {
                self.c.i += 1;
                _ = try self.stringValue();
                try extra.appendSlice(self.a, self.c.toks[self.c.i - 2 .. self.c.i]);
            } else if (t.kind == .meta and !std.ascii.isDigit(t.text[1])) {
                self.c.i += 1;
                const n = self.c.expectKind(.meta) catch return self.syntax("attachment must be !N");
                if (!std.ascii.isDigit(n.text[1])) return self.reject(error.Syntax, n, "attachment must be !N");
                try extra.appendSlice(self.a, &.{ t, n });
            } else return self.reject(error.Unsupported, t, "global attribute");
        }
        if (!isTopStart(&self.c)) return self.syntax("unexpected token after a global variable");
        try self.defineSymbol(name, .{ .global = @intCast(self.globals.items.len) });
        try self.globals.append(self.a, .{
            .name = name,
            .ident = lex.name(self.a, name) catch unreachable,
            .prefix = prefix,
            .space = space,
            .constant = constant,
            .ty = ty,
            .init = init,
            .alignment = alignment,
            .extra = extra.items,
        });
    }

    /// `toks` is a type with attribute or calling-convention words before it (a return type) or
    /// after it (a parameter). A word not in `words` is outside the subset.
    fn checkTyped(self: *Parser, toks: []const Tok, words: []const S, before: bool) Error!void {
        const saved = self.c;
        defer self.c = saved;
        self.c = .{ .toks = toks };
        if (before) try self.attributeWords(words);
        _ = try self.parseType();
        if (!before) try self.attributeWords(words);
        if (self.c.peek()) |t| return self.reject(error.Syntax, t, "unexpected token after a type");
    }

    /// Attribute words: `w`, `w(...)` for `PAREN_WORDS`, `align N`, `cc N`.
    fn attributeWords(self: *Parser, words: []const S) Error!void {
        while (self.c.peek()) |t| {
            if (t.kind != .word or isTypeWord(t.text)) return;
            if (!inList(t.text, words)) return self.reject(error.Unsupported, t, "attribute or calling convention");
            self.c.i += 1;
            if (inList(t.text, &PAREN_WORDS)) {
                self.c.expectPunct('(') catch return self.syntax("expected '('");
                _ = self.c.until(struct {
                    fn f(_: Tok) bool {
                        return false;
                    }
                }.f) catch return self.syntax("unbalanced attribute argument");
                self.c.expectPunct(')') catch return self.syntax("expected ')'");
            } else if (t.is(.word, "align") or t.is(.word, "cc")) {
                const n = self.c.next() catch return self.syntax("expected an integer");
                if (t.is(.word, "align")) {
                    _ = alignValue(n) orelse return self.reject(error.Syntax, n, "alignment must be a power of two up to 2^32");
                } else if (n.kind != .int or n.text[0] == '-') return self.reject(error.Syntax, n, "expected an integer");
            }
        }
    }

    /// LLVM's datalayout grammar: specs separated by `-`; numbers are decimal digits only.
    fn parseDataLayout(self: *Parser, s: S, at: Tok) Error!DataLayout {
        var dl: DataLayout = .{};
        var ints: std.ArrayList([2]u32) = .empty;
        var floats: std.ArrayList([2]u32) = .empty;
        var vecs: std.ArrayList([2]u32) = .empty;
        var ptrs: std.ArrayList([3]u32) = .empty;
        if (s.len == 0) return dl;
        var specs = std.mem.splitScalar(u8, s, '-');
        while (specs.next()) |spec| {
            if (spec.len == 0) return self.reject(error.Syntax, at, "target datalayout: empty specification");
            var parts = std.mem.splitScalar(u8, spec[1..], ':');
            const head = parts.next().?;
            switch (spec[0]) {
                'e', 'E' => {
                    if (spec.len != 1) return self.reject(error.Syntax, at, "target datalayout: malformed endianness");
                    dl.big_endian = spec[0] == 'E';
                },
                'm' => if (spec.len != 3 or spec[1] != ':' or std.mem.indexOfScalar(u8, "elowxma", spec[2]) == null)
                    return self.reject(error.Syntax, at, "target datalayout: malformed mangling"),
                'i', 'f', 'v' => {
                    const size = try self.dlNumber(head, at, 1, 1 << 24);
                    const abi = try self.dlAlign(parts.next(), at, false);
                    if (parts.next()) |pref| if (try self.dlAlign(pref, at, false) < abi) return self.reject(error.Syntax, at, "target datalayout: preferred alignment below the ABI alignment");
                    if (parts.next() != null) return self.reject(error.Syntax, at, "target datalayout: too many fields");
                    if (spec[0] == 'i' and size == 8 and abi != 8) return self.reject(error.Syntax, at, "target datalayout: i8 must be 8-bit aligned");
                    const list = switch (spec[0]) {
                        'i' => &ints,
                        'f' => &floats,
                        else => &vecs,
                    };
                    try list.append(self.a, .{ size, abi / 8 });
                },
                'a' => {
                    // An aggregate size, if given, must be zero.
                    if (head.len != 0) _ = try self.dlNumber(head, at, 0, 1);
                    const abi = try self.dlAlign(parts.next(), at, true);
                    if (parts.next()) |pref| if (try self.dlAlign(pref, at, false) < abi) return self.reject(error.Syntax, at, "target datalayout: preferred alignment below the ABI alignment");
                    if (parts.next() != null) return self.reject(error.Syntax, at, "target datalayout: too many fields");
                },
                'p' => {
                    const space = if (head.len == 0) 0 else try self.dlNumber(head, at, 0, 1 << 24);
                    const size = try self.dlNumber(parts.next() orelse "", at, 1, 1 << 24);
                    if (size % 8 != 0) return self.reject(error.Syntax, at, "target datalayout: pointer size must be whole bytes");
                    const abi = try self.dlAlign(parts.next(), at, false);
                    if (parts.next()) |pref| if (try self.dlAlign(pref, at, false) < abi) return self.reject(error.Syntax, at, "target datalayout: preferred alignment below the ABI alignment");
                    if (parts.next()) |idx| if (try self.dlNumber(idx, at, 1, 1 << 24) > size) return self.reject(error.Syntax, at, "target datalayout: index size above the pointer size");
                    if (parts.next() != null) return self.reject(error.Syntax, at, "target datalayout: too many fields");
                    try ptrs.append(self.a, .{ space, size / 8, abi / 8 });
                },
                'n' => if (std.mem.startsWith(u8, spec, "ni:")) {
                    var as_it = std.mem.splitScalar(u8, spec[3..], ':');
                    while (as_it.next()) |n| _ = try self.dlNumber(n, at, 1, 1 << 24);
                    if (dl.other == null) dl.other = spec;
                } else {
                    _ = try self.dlNumber(head, at, 1, 1 << 24);
                    while (parts.next()) |n| _ = try self.dlNumber(n, at, 1, 1 << 24);
                },
                // Stack alignment; LLVM 22 rejects zero.
                'S' => _ = try self.dlAlign(spec[1..], at, false),
                'F' => {
                    if (spec.len < 2 or (spec[1] != 'i' and spec[1] != 'n')) return self.reject(error.Syntax, at, "target datalayout: malformed function pointer alignment");
                    _ = try self.dlAlign(spec[2..], at, false);
                },
                'A', 'P', 'G' => {
                    _ = try self.dlNumber(spec[1..], at, 0, 1 << 24);
                    if (dl.other == null) dl.other = spec;
                },
                else => return self.reject(error.Syntax, at, "target datalayout: unknown specifier"),
            }
        }
        dl.ints = ints.items;
        dl.floats = floats.items;
        dl.vecs = vecs.items;
        dl.ptrs = ptrs.items;
        return dl;
    }

    /// A datalayout number: decimal digits only, in `[min, max)`.
    fn dlNumber(self: *Parser, str: S, at: Tok, min: u32, max: u32) Error!u32 {
        if (str.len == 0) return self.reject(error.Syntax, at, "target datalayout: missing number");
        for (str) |ch| if (!std.ascii.isDigit(ch)) return self.reject(error.Syntax, at, "target datalayout: malformed number");
        const v = std.fmt.parseInt(u32, str, 10) catch return self.reject(error.Syntax, at, "target datalayout: number out of range");
        if (v < min or v >= max) return self.reject(error.Syntax, at, "target datalayout: number out of range");
        return v;
    }

    /// A datalayout alignment in bits: a power of two times 8 (zero only where allowed).
    fn dlAlign(self: *Parser, field: ?S, at: Tok, allow_zero: bool) Error!u32 {
        const v = try self.dlNumber(field orelse "", at, 0, 1 << 24);
        if (v == 0 and allow_zero) return 0;
        if (v == 0 or v % 8 != 0 or !std.math.isPowerOfTwo(v)) return self.reject(error.Syntax, at, "target datalayout: alignment must be a power of two bytes");
        return v;
    }

    /// `( N )`.
    fn parenUint(self: *Parser) Error!u32 {
        self.c.expectPunct('(') catch return self.syntax("expected '('");
        const n = self.c.uint() catch return self.syntax("expected an integer");
        self.c.expectPunct(')') catch return self.syntax("expected ')'");
        return std.math.cast(u32, n) orelse self.syntax("number too large");
    }

    /// A type: a type word (`ptr` with an optional address space), `[N x T]`, `<N x T>`,
    /// `<vscale x N x T>`, `{ T, ... }` or `<{ T, ... }>`. Named types are outside the subset.
    fn parseType(self: *Parser) Error!Type {
        const t = self.c.next() catch return self.syntax("expected a type");
        switch (t.kind) {
            .word => {
                if (!isTypeWord(t.text)) return self.reject(error.Syntax, t, "expected a type");
                if (t.text[0] == 'i' and t.text.len > 1 and std.ascii.isDigit(t.text[1])) return .{ .int = std.fmt.parseInt(u32, t.text[1..], 10) catch unreachable };
                if (t.is(.word, "ptr")) return .{ .ptr = if (self.c.eatWord("addrspace")) try self.parenUint() else 0 };
                if (inList(t.text, &FLOAT_TYPES)) return .{ .float = t.text };
                return .{ .other = t.text };
            },
            .local => return self.reject(error.Unsupported, t, "named type"),
            .punct => switch (t.text[0]) {
                '[', '<' => {
                    if (t.text[0] == '<' and self.c.isPunct('{')) {
                        var inner = try self.parseType();
                        self.c.expectPunct('>') catch return self.syntax("expected '>'");
                        inner.structure.packed_ = true;
                        return inner;
                    }
                    if (t.text[0] == '<' and self.c.eatWord("vscale")) self.c.expectWord("x") catch return self.syntax("expected 'x'");
                    const n = self.c.uint() catch return self.syntax("expected an element count");
                    self.c.expectWord("x") catch return self.syntax("expected 'x'");
                    const elem = try self.a.create(Type);
                    elem.* = try self.parseType();
                    self.c.expectPunct(if (t.text[0] == '[') ']' else '>') catch return self.syntax("unclosed aggregate type");
                    const agg: Type.Agg = .{ .n = n, .elem = elem };
                    return if (t.text[0] == '[') .{ .array = agg } else .{ .vector = agg };
                },
                '{' => {
                    var fields: std.ArrayList(Type) = .empty;
                    if (!self.c.eatPunct('}')) while (true) {
                        try fields.append(self.a, try self.parseType());
                        if (self.c.eatPunct('}')) break;
                        self.c.expectPunct(',') catch return self.syntax("expected ',' or '}'");
                    };
                    return .{ .structure = .{ .fields = fields.items } };
                },
                else => return self.reject(error.Syntax, t, "expected a type"),
            },
            else => return self.reject(error.Syntax, t, "expected a type"),
        }
    }

    /// A constant of type `ty`: a literal of that type, a global, `zeroinitializer`/`undef`/
    /// `poison`, `null` (pointers), `true`/`false` (`i1`), `c"..."` (`[N x i8]`), `splat`, or an
    /// aggregate of typed constants matching `ty`. Constant expressions are outside the subset.
    fn parseConstant(self: *Parser, ty: Type) Error!void {
        const t = self.c.next() catch return self.syntax("expected a constant");
        switch (t.kind) {
            .int => if (ty != .int) return self.reject(error.Syntax, t, "integer constant for a non-integer type"),
            .float => {
                if (ty != .float) return self.reject(error.Syntax, t, "float constant for a non-float type");
                if (floatLiteral(t, ty.float) == .invalid) return self.reject(error.Syntax, t, "float constant invalid for its type");
            },
            .global => {
                if (ty != .ptr) return self.reject(error.Syntax, t, "global reference of a non-pointer type");
                try self.global_refs.append(self.a, .{ t, ty.ptr });
            },
            .word => {
                if (inList(t.text, &.{ "zeroinitializer", "undef", "poison" })) return;
                if (t.is(.word, "true") or t.is(.word, "false")) {
                    if (!(ty == .int and ty.int == 1)) return self.reject(error.Syntax, t, "boolean constant of a non-i1 type");
                    return;
                }
                if (t.is(.word, "null")) {
                    if (ty != .ptr) return self.reject(error.Syntax, t, "null of a non-pointer type");
                    return;
                }
                if (t.is(.word, "c")) {
                    const s = self.c.peek() orelse return self.reject(error.Syntax, t, "expected a constant");
                    if (s.kind != .string or s.line != t.line or s.col != t.col + 1) return self.reject(error.Syntax, t, "expected a constant");
                    self.c.i += 1;
                    const bytes = lex.unescape(self.a, s.text) catch return self.reject(error.BadToken, s, "bad string");
                    if (!(ty == .array and ty.array.elem.* == .int and ty.array.elem.int == 8 and ty.array.n == bytes.len)) return self.reject(error.Syntax, s, "string constant of another type");
                    return;
                }
                if (t.is(.word, "splat")) {
                    if (ty != .vector) return self.reject(error.Syntax, t, "splat of a non-vector type");
                    self.c.expectPunct('(') catch return self.syntax("expected '('");
                    try self.typedConstant(ty.vector.elem.*);
                    self.c.expectPunct(')') catch return self.syntax("expected ')'");
                    return;
                }
                // LLVM type-checks constant expressions; llvmlean does not parse them.
                if (inList(t.text, &CONST_EXPRS)) return self.reject(error.Unsupported, t, "constant expression");
                return self.reject(error.Syntax, t, "expected a constant");
            },
            .punct => {
                // `[...]` (array), `<...>` (vector), `{...}` or `<{...}>` (struct).
                const packed_struct = t.text[0] == '<' and self.c.eatPunct('{');
                var close: u8 = '}';
                var elem: ?Type = null;
                var fields: []const Type = &.{};
                var want_n: u64 = 0;
                if (t.text[0] == '[' and ty == .array) {
                    close = ']';
                    elem = ty.array.elem.*;
                    want_n = ty.array.n;
                } else if (t.text[0] == '<' and !packed_struct and ty == .vector) {
                    close = '>';
                    elem = ty.vector.elem.*;
                    want_n = ty.vector.n;
                } else if ((t.text[0] == '{' or packed_struct) and ty == .structure and ty.structure.packed_ == packed_struct) {
                    fields = ty.structure.fields;
                    want_n = fields.len;
                } else return self.reject(error.Syntax, t, "aggregate constant of another type");
                var n: u64 = 0;
                if (!self.c.eatPunct(close)) while (true) {
                    const want = elem orelse (if (n < fields.len) fields[n] else return self.syntax("too many struct fields"));
                    try self.typedConstant(want);
                    n += 1;
                    if (self.c.eatPunct(close)) break;
                    self.c.expectPunct(',') catch return self.syntax("expected ',' in an aggregate constant");
                };
                if (packed_struct) self.c.expectPunct('>') catch return self.syntax("expected '>'");
                if (n != want_n) return self.reject(error.Syntax, t, "aggregate constant with the wrong number of elements");
            },
            else => return self.reject(error.Syntax, t, "expected a constant"),
        }
    }

    /// `T c` where `T` must be `want`.
    fn typedConstant(self: *Parser, want: Type) Error!void {
        const at = self.c.peek();
        const got = try self.parseType();
        if (!got.eql(want)) return self.reject(error.Syntax, at, "element of another type");
        try self.parseConstant(got);
    }

    fn parseAttrGroup(self: *Parser) Error!void {
        self.c.i += 1;
        const id_tok = self.c.expectKind(.attr) catch return self.syntax("expected #N");
        const id = std.fmt.parseInt(u32, id_tok.text[1..], 10) catch return self.reject(error.Syntax, id_tok, "bad attribute group id");
        self.c.expectPunct('=') catch return self.syntax("expected '='");
        self.c.expectPunct('{') catch return self.syntax("expected '{'");
        const gop = try self.attr_lists.getOrPut(self.a, id);
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        while (!self.c.eatPunct('}')) {
            const t = self.c.next() catch return self.syntax("unterminated attribute group");
            var attr: Attr = undefined;
            if (t.kind == .string) {
                const key = lex.unescape(self.a, t.text) catch return self.reject(error.BadToken, t, "bad string");
                var value: ?S = null;
                if (self.c.eatPunct('=')) value = try self.stringValue();
                attr = .{ .key = key, .value = value, .is_string = true };
                // A repeated string key takes the last value.
                var i: usize = 0;
                while (i < gop.value_ptr.items.len) {
                    const old = gop.value_ptr.items[i];
                    if (old.is_string and std.mem.eql(u8, old.key, key)) _ = gop.value_ptr.orderedRemove(i) else i += 1;
                }
            } else if (t.kind == .word) {
                attr = .{ .key = t.text, .is_string = false };
                if (self.c.isPunct('(')) {
                    self.c.i += 1;
                    const args = self.c.until(struct {
                        fn f(_: Tok) bool {
                            return false;
                        }
                    }.f) catch return self.syntax("unbalanced attribute argument");
                    self.c.expectPunct(')') catch return self.syntax("expected ')'");
                    attr.args = args;
                } else if (self.c.isPunct('=')) {
                    // `alignstack=8` and the like.
                    self.c.i += 1;
                    attr.args = self.c.toks[self.c.i .. self.c.i + 1];
                    _ = self.c.expectKind(.int) catch return self.syntax("expected an integer");
                }
            } else return self.reject(error.Syntax, t, "attribute");
            try gop.value_ptr.append(self.a, attr);
        }
    }

    fn parseMetadata(self: *Parser) Error!void {
        const name = self.c.next() catch unreachable;
        self.c.expectPunct('=') catch return self.syntax("expected '='");
        const label = name.text[1..];
        if (label.len > 0 and std.ascii.isDigit(label[0])) {
            const id = std.fmt.parseInt(u32, label, 10) catch return self.reject(error.Syntax, name, "bad metadata id");
            const distinct = self.c.eatWord("distinct");
            const n = try self.parseMdNode(distinct);
            if (self.m.md.contains(id)) return self.reject(error.Redefinition, name, "metadata id defined twice");
            try self.m.md.put(self.a, id, n);
            return;
        }
        // Named metadata: `!name = !{!1, !2}`; repeated lines append.
        if (self.c.peek() == null or self.c.peek().?.kind != .exclaim) return self.syntax("expected !{");
        self.c.i += 1;
        self.c.expectPunct('{') catch return self.syntax("expected !{");
        const gop = try self.named_lists.getOrPut(self.a, label);
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        if (!self.c.eatPunct('}')) while (true) {
            const r = self.c.next() catch return self.syntax("unterminated named metadata");
            if (r.kind != .meta or !std.ascii.isDigit(r.text[1])) return self.reject(error.Syntax, r, "named metadata operand must be !N");
            try gop.value_ptr.append(self.a, r);
            if (self.c.eatPunct('}')) break;
            self.c.expectPunct(',') catch return self.syntax("expected ','");
        };
    }

    fn isCommaOrClose(t: Tok) bool {
        return t.kind == .punct and (t.text[0] == ',' or t.text[0] == '}' or t.text[0] == ')');
    }

    fn parseMdNode(self: *Parser, distinct: bool) Error!MdNode {
        const t = self.c.peek() orelse return self.syntax("expected a metadata node");
        if (t.kind == .exclaim) {
            self.c.i += 1;
            self.c.expectPunct('{') catch return self.syntax("expected !{");
            var elems: std.ArrayList([]const Tok) = .empty;
            if (!self.c.eatPunct('}')) while (true) {
                const e = self.c.until(isCommaOrClose) catch return self.syntax("unbalanced metadata");
                if (e.len == 0) return self.syntax("empty metadata element");
                // An element is `!N`, `!"s"`, `null`, or a typed value starting with its type
                // (`i32 2`, `[2 x i32] [...]`, `<2 x i32> <...>`, `{ i32 } {...}`).
                const ok = switch (e[0].kind) {
                    .meta => e.len == 1,
                    .exclaim => e.len == 2 and e[1].kind == .string,
                    .word => (e.len >= 2 and isTypeWord(e[0].text)) or (e.len == 1 and e[0].is(.word, "null")),
                    .punct => e.len >= 2 and (e[0].text[0] == '[' or e[0].text[0] == '<' or e[0].text[0] == '{'),
                    else => false,
                };
                if (!ok) return self.reject(error.Syntax, e[0], "metadata element");
                try elems.append(self.a, e);
                if (self.c.eatPunct('}')) break;
                self.c.expectPunct(',') catch return self.syntax("expected ','");
            };
            return .{ .distinct = distinct, .elems = elems.items };
        }
        if (t.kind == .meta and t.text.len > 1 and std.ascii.isUpper(t.text[1])) {
            const di = t.text[1..];
            if (!inList(di, &DI_NODES)) return self.reject(error.Unsupported, t, "debug-info node kind");
            self.c.i += 1;
            self.c.expectPunct('(') catch return self.syntax("expected '('");
            if (inList(di, &.{ "DIExpression", "DIArgList" })) {
                // Positional operands: `DW_OP_*` words, integers and metadata.
                if (!self.c.eatPunct(')')) while (true) {
                    const v = self.c.next() catch return self.syntax("unterminated debug-info node");
                    const ok = (v.kind == .word and std.mem.startsWith(u8, v.text, "DW_")) or (v.kind == .int) or (v.kind == .meta and std.ascii.isDigit(v.text[1]));
                    if (!ok) return self.reject(error.Unsupported, v, "debug-info expression operand");
                    if (self.c.eatPunct(')')) break;
                    self.c.expectPunct(',') catch return self.syntax("expected ','");
                };
                return .{ .distinct = distinct, .di = di };
            }
            // `!DIName(key: value, ...)`; a repeated key is an error.
            var fields: std.ArrayList(MdField) = .empty;
            if (!self.c.eatPunct(')')) while (true) {
                const k = self.c.expectKind(.label) catch return self.syntax("expected a field name");
                for (fields.items) |f| if (std.mem.eql(u8, f.key, k.text)) return self.reject(error.Redefinition, k, "repeated debug-info field");
                const v = self.c.until(isCommaOrClose) catch return self.syntax("unbalanced debug-info field");
                if (v.len == 0) return self.reject(error.Syntax, k, "empty debug-info field");
                try self.checkDiField(di, k, v);
                try fields.append(self.a, .{ .key = k.text, .value = v });
                if (self.c.eatPunct(')')) break;
                self.c.expectPunct(',') catch return self.syntax("expected ','");
            };
            const required: []const S = if (std.mem.eql(u8, di, "DILocation"))
                &.{"scope"}
            else if (std.mem.eql(u8, di, "DIFile"))
                &.{ "filename", "directory" }
            else if (std.mem.eql(u8, di, "DICompileUnit"))
                &.{ "language", "file" }
            else
                &.{};
            for (required) |r| {
                for (fields.items) |f| {
                    if (std.mem.eql(u8, f.key, r)) break;
                } else return self.reject(error.Syntax, t, "missing a required debug-info field");
            }
            return .{ .distinct = distinct, .di = di, .fields = fields.items };
        }
        return self.reject(error.Unsupported, t, "metadata node form");
    }

    /// A debug-info field value of the kind LLVM expects for the field. An unknown field is
    /// outside the subset.
    fn checkDiField(self: *Parser, di: S, k: Tok, v: []const Tok) Error!void {
        const key = k.text;
        const kind: DiKind = if (std.mem.eql(u8, key, "flags") and std.mem.eql(u8, di, "DICompileUnit"))
            .string
        else if (std.mem.eql(u8, key, "value") and std.mem.eql(u8, di, "DIEnumerator"))
            .signed
        else for (DI_FIELDS) |f| {
            if (inList(key, f.keys)) break f.kind;
        } else return self.reject(error.Unsupported, k, "debug-info field");
        const one = v.len == 1;
        const x = v[0];
        const ok = switch (kind) {
            .unsigned => one and x.kind == .int and x.text[0] != '-',
            .signed => one and x.kind == .int,
            .string => one and x.kind == .string,
            .boolean => one and (x.is(.word, "true") or x.is(.word, "false")),
            .md, .md_or_int => (one and (x.is(.word, "null") or (x.kind == .meta and std.ascii.isDigit(x.text[1])))) or
                ((x.kind == .exclaim or (x.kind == .meta and !std.ascii.isDigit(x.text[1]))) and v.len > 1) or
                (kind == .md_or_int and one and x.kind == .int),
            .tag => one and ((x.kind == .word and std.mem.startsWith(u8, x.text, "DW_")) or (x.kind == .int and x.text[0] != '-')),
            .flags => blk: {
                // `A | B | ...` of flag words or unsigned integers.
                for (v, 0..) |y, i| {
                    const good = if (i % 2 == 0)
                        (y.kind == .word and (std.mem.startsWith(u8, y.text, "DIFlag") or std.mem.startsWith(u8, y.text, "DISPFlag"))) or (y.kind == .int and y.text[0] != '-')
                    else
                        y.is(.punct, "|");
                    if (!good) break :blk false;
                }
                break :blk v.len % 2 == 1;
            },
            .emission => one and (x.is(.word, "NoDebug") or x.is(.word, "FullDebug") or x.is(.word, "LineTablesOnly") or x.is(.word, "DebugDirectivesOnly")),
            .name_table => one and (x.is(.word, "Default") or x.is(.word, "GNU") or x.is(.word, "None") or x.is(.word, "Apple")),
            .checksum => one and (x.is(.word, "CSK_MD5") or x.is(.word, "CSK_SHA1") or x.is(.word, "CSK_SHA256")),
        };
        if (!ok) return self.reject(error.Syntax, x, "debug-info field value of the wrong kind");
        // An inline node is parsed like any other.
        if ((kind == .md or kind == .md_or_int) and v.len > 1) {
            const saved = self.c;
            self.c = .{ .toks = v };
            _ = try self.parseMdNode(false);
            if (self.c.peek()) |extra| return self.reject(error.Syntax, extra, "unexpected token after a metadata node");
            self.c = saved;
        }
    }

    /// Metadata attachments `!kind NODE` after a function header.
    fn parseAttachments(self: *Parser, out: *std.ArrayList(Attach)) Error!void {
        while (self.c.peek()) |t| {
            if (t.kind != .meta or std.ascii.isDigit(t.text[1])) break;
            self.c.i += 1;
            try out.append(self.a, .{ .kind = t.text, .node = try self.attachmentNode() });
        }
    }

    /// The node of an attachment: `!N`, or an inline node (`!{...}`, `!DIName(...)`), whose
    /// first token stands for it.
    fn attachmentNode(self: *Parser) Error!Tok {
        const n = self.c.peek() orelse return self.syntax("expected a metadata node");
        if (n.kind == .meta and std.ascii.isDigit(n.text[1])) {
            self.c.i += 1;
            return n;
        }
        if (n.kind != .exclaim and !(n.kind == .meta and std.ascii.isUpper(n.text[1]))) return self.reject(error.Syntax, n, "expected a metadata node");
        _ = try self.parseMdNode(false);
        return n;
    }

    fn parseFunction(self: *Parser) Error!void {
        const kw = self.c.next() catch unreachable;
        const defined = std.mem.eql(u8, kw.text, "define");
        // Prefix words, then the return type, then `@name`. The return type is every token up to
        // the global name; its grammar is checked by the consumer.
        const prefix_start = self.c.i;
        while (self.c.peek()) |t| {
            if (t.kind != .word or !inList(t.text, &LINKAGE)) break;
            self.c.i += 1;
        }
        const prefix = self.c.toks[prefix_start..self.c.i];
        const ret_start = self.c.i;
        while (self.c.peek()) |t| {
            if (t.kind == .global) break;
            if (t.kind != .word and !(t.kind == .punct and (t.text[0] == '<' or t.text[0] == '>' or t.text[0] == '[' or t.text[0] == ']' or t.text[0] == '(' or t.text[0] == ')' or t.text[0] == '*')) and t.kind != .int) return self.reject(error.Syntax, t, "return type");
            self.c.i += 1;
        }
        const ret = self.c.toks[ret_start..self.c.i];
        if (ret.len == 0) return self.syntax("expected a return type");
        try self.checkTyped(ret, &RET_WORDS, true);
        const name = self.c.expectKind(.global) catch return self.syntax("expected the function name");
        self.c.expectPunct('(') catch return self.syntax("expected '('");
        var params: std.ArrayList(Param) = .empty;
        var varargs = false;
        if (!self.c.eatPunct(')')) while (true) {
            if (self.c.peek()) |t| if (t.kind == .ellipsis) {
                self.c.i += 1;
                varargs = true;
                self.c.expectPunct(')') catch return self.syntax("expected ')' after '...'");
                break;
            };
            const p_start = self.c.i;
            const piece = self.c.until(struct {
                fn f(t: Tok) bool {
                    return t.kind == .punct and (t.text[0] == ',' or t.text[0] == ')');
                }
            }.f) catch return self.syntax("unbalanced parameter");
            _ = p_start;
            if (piece.len == 0) return self.syntax("empty parameter");
            var p: Param = .{ .ty = piece, .attrs = &.{}, .name = null };
            if (piece[piece.len - 1].kind == .local) {
                p.name = piece[piece.len - 1];
                p.ty = piece[0 .. piece.len - 1];
            } else if (defined) return self.reject(error.Unsupported, piece[0], "unnamed parameter in a definition");
            for (p.ty) |t| if (t.kind == .local) return self.reject(error.Syntax, t, "expected ',' between parameters");
            try self.checkTyped(p.ty, &PARAM_WORDS, false);
            try params.append(self.a, p);
            if (self.c.eatPunct(')')) break;
            self.c.expectPunct(',') catch return self.syntax("expected ','");
        };
        // After the parameters: words, `#N`, `addrspace(N)`, up to the metadata attachments.
        const post_start = self.c.i;
        while (self.c.peek()) |t| {
            if (isTopStart(&self.c)) break;
            if (t.kind == .word or t.kind == .attr) {
                self.c.i += 1;
                if (self.c.isPunct('(')) {
                    self.c.i += 1;
                    _ = self.c.until(struct {
                        fn f(_: Tok) bool {
                            return false;
                        }
                    }.f) catch return self.syntax("unbalanced");
                    self.c.expectPunct(')') catch return self.syntax("expected ')'");
                }
                continue;
            }
            if (t.kind == .string and defined) {
                // `section "..."`, `gc "..."`, `prefix`: string arguments of a preceding word.
                self.c.i += 1;
                continue;
            }
            break;
        }
        const post = self.c.toks[post_start..self.c.i];
        var attach: std.ArrayList(Attach) = .empty;
        try self.parseAttachments(&attach);
        var f: Function = .{
            .name = name,
            .ident = lex.name(self.a, name) catch return self.reject(error.BadToken, name, "bad name"),
            .defined = defined,
            .prefix = prefix,
            .ret = ret,
            .params = params.items,
            .varargs = varargs,
            .post = post,
            .attach = attach.items,
            .first = kw,
        };
        try self.defineSymbol(name, .{ .function = @intCast(self.functions.items.len) });
        if (defined) {
            self.c.expectPunct('{') catch return self.syntax("expected '{'");
            try self.parseBody(&f);
        } else if (!isTopStart(&self.c)) return self.syntax("unexpected token after a declaration");
        try self.functions.append(self.a, f);
    }

    /// True when the token at `i`, at bracket depth 0 inside an instruction, starts the next
    /// statement: a label, the closing `}`, `%x =`, or an opcode. An opcode word inside an
    /// instruction is a constant expression (its flags, then `(`) or the operation of
    /// `atomicrmw`, and does not start a statement.
    fn startsStatement(toks: []const Tok, i: usize) bool {
        if (i >= toks.len) return true;
        const t = toks[i];
        if (t.kind == .label) return true;
        if (t.kind == .punct and t.text[0] == '}') return true;
        if (t.kind == .local) return i + 1 < toks.len and toks[i + 1].kind == .punct and toks[i + 1].text[0] == '=';
        if (t.kind != .word or !inList(t.text, &OPCODES)) return false;
        var j = i + 1;
        while (j < toks.len and toks[j].kind == .word) j += 1;
        if (j < toks.len and toks[j].kind == .punct and toks[j].text[0] == '(' and (inList(t.text, &CONST_EXPRS) or inList(t.text, &.{ "icmp", "fcmp", "select" }))) return false;
        if (i > 0 and (toks[i - 1].is(.word, "atomicrmw") or (toks[i - 1].is(.word, "volatile") and i > 1 and toks[i - 2].is(.word, "atomicrmw")))) return false;
        return true;
    }

    /// True if an instruction (its tokens from the opcode on) produces a value: anything but
    /// `NO_VALUE` and a call whose return type, before the first `(` at depth 0, is `void`.
    fn producesValue(toks: []const Tok) bool {
        var i: usize = 0;
        if (inList(toks[0].text, &.{ "tail", "musttail", "notail" })) i = 1;
        const op = toks[i].text;
        if (inList(op, &NO_VALUE)) return false;
        if (!inList(op, &.{ "call", "invoke", "callbr" })) return true;
        for (toks[i + 1 ..]) |t| {
            if (t.kind == .punct and t.text[0] == '(') return true;
            if (t.is(.word, "void")) return false;
        }
        return true;
    }

    fn defineLocal(self: *Parser, f: *Function, t: Tok, what: Local, counter: *u32) Error!void {
        const n = lex.name(self.a, t) catch return self.reject(error.BadToken, t, "bad name");
        if (n.numbered) {
            // Numbers increase in definition order; LLVM 22 (the oracle) allows gaps.
            const v = std.fmt.parseInt(u32, n.bytes, 10) catch return self.reject(error.Syntax, t, "bad number");
            if (v < counter.*) return self.reject(error.Syntax, t, "unnamed value numbered out of order");
            counter.* = std.math.add(u32, v, 1) catch return self.reject(error.Syntax, t, "bad number");
        }
        const key = try n.key(self.a);
        if (f.locals.contains(key)) return self.reject(error.Redefinition, t, "redefinition of a local name");
        try f.locals.put(self.a, key, what);
    }

    fn parseBody(self: *Parser, f: *Function) Error!void {
        var counter: u32 = 0;
        var reg: u32 = 0;
        for (f.params, 0..) |p, i| {
            try self.defineLocal(f, p.name.?, .{ .param = @intCast(i) }, &counter);
            reg += 1;
        }
        var blocks: std.ArrayList(Block) = .empty;
        while (true) {
            const t = self.c.peek() orelse return self.reject(error.Syntax, f.name, "function body is not closed");
            if (t.kind == .punct and t.text[0] == '}') {
                self.c.i += 1;
                break;
            }
            var label: ?Tok = null;
            const bid: u32 = @intCast(blocks.items.len);
            if (t.kind == .label) {
                label = t;
                self.c.i += 1;
                try self.defineLocal(f, .{ .kind = .label, .text = t.text, .line = t.line, .col = t.col }, .{ .block = bid }, &counter);
            } else if (blocks.items.len == 0) {
                // The unlabelled entry block takes the next unnamed number.
                const key = try (Name{ .numbered = true, .bytes = try std.fmt.allocPrint(self.a, "{d}", .{counter}) }).key(self.a);
                if (f.locals.contains(key)) return self.reject(error.Redefinition, t, "redefinition of a local name");
                try f.locals.put(self.a, key, .{ .block = 0 });
                f.entry_number = counter;
                counter = std.math.add(u32, counter, 1) catch return self.reject(error.Syntax, t, "bad number");
            } else return self.reject(error.Syntax, t, "expected a block label");
            var insts: std.ArrayList(Inst) = .empty;
            var terminated = false;
            while (!terminated) {
                const s = self.c.peek() orelse return self.reject(error.Syntax, f.name, "function body is not closed");
                if (s.kind == .label or (s.kind == .punct and s.text[0] == '}')) return self.reject(error.Syntax, s, "block without terminator");
                var result: ?Tok = null;
                if (s.kind == .local) {
                    result = s;
                    self.c.i += 1;
                    self.c.expectPunct('=') catch return self.syntax("expected '='");
                }
                const first = self.c.peek() orelse return self.syntax("expected an instruction");
                if (first.kind != .word or !inList(first.text, &OPCODES)) return self.reject(error.Syntax, first, "expected an opcode");
                const start = self.c.i;
                self.c.i += 1;
                // `tail call`: the call belongs to this instruction.
                if (inList(first.text, &.{ "tail", "musttail", "notail" }) and self.c.isWord("call")) self.c.i += 1;
                var depth: usize = 0;
                while (self.c.peek()) |x| {
                    if (depth == 0 and startsStatement(self.c.toks, self.c.i)) break;
                    if (x.kind == .punct) switch (x.text[0]) {
                        '(', '[', '{', '<' => depth += 1,
                        ')', ']', '}', '>' => {
                            if (depth == 0) return self.reject(error.Syntax, x, "unbalanced brackets in an instruction");
                            depth -= 1;
                        },
                        else => {},
                    };
                    self.c.i += 1;
                }
                if (depth != 0) return self.reject(error.Syntax, first, "unbalanced brackets in an instruction");
                var toks = self.c.toks[start..self.c.i];
                // Split off trailing `, !kind !N` attachments.
                var attach: std.ArrayList(Attach) = .empty;
                var cut = toks.len;
                var k: usize = 0;
                depth = 0;
                while (k < toks.len) : (k += 1) {
                    const x = toks[k];
                    if (x.kind == .punct) switch (x.text[0]) {
                        '(', '[', '{', '<' => depth += 1,
                        ')', ']', '}', '>' => depth -= 1,
                        else => {},
                    };
                    if (depth == 0 and x.kind == .punct and x.text[0] == ',' and k + 1 < toks.len and toks[k + 1].kind == .meta and !std.ascii.isDigit(toks[k + 1].text[1])) {
                        cut = k;
                        break;
                    }
                }
                if (cut < toks.len) {
                    // `(, !kind NODE)*` to the end of the instruction.
                    const saved = self.c;
                    self.c = .{ .toks = toks[cut..] };
                    while (!self.c.atEnd()) {
                        self.c.expectPunct(',') catch return self.syntax("metadata attachment");
                        const kind = self.c.next() catch return self.syntax("metadata attachment");
                        if (kind.kind != .meta or std.ascii.isDigit(kind.text[1])) return self.reject(error.Syntax, kind, "metadata attachment");
                        try attach.append(self.a, .{ .kind = kind.text, .node = try self.attachmentNode() });
                    }
                    self.c = saved;
                    toks = toks[0..cut];
                }
                // An unnamed instruction that produces a value takes the next number.
                var implicit = false;
                if (result == null and producesValue(toks)) {
                    result = .{ .kind = .local, .text = try std.fmt.allocPrint(self.a, "%{d}", .{counter}), .line = first.line, .col = first.col };
                    implicit = true;
                }
                if (result) |r| {
                    try self.defineLocal(f, r, .{ .value = reg }, &counter);
                    reg += 1;
                }
                try insts.append(self.a, .{ .result = result, .implicit = implicit, .toks = toks, .attach = attach.items, .first = if (implicit) first else result orelse first, .loc = .{} });
                terminated = inList(first.text, &TERMINATORS);
            }
            try blocks.append(self.a, .{ .label = label, .insts = insts.items });
        }
        f.blocks = blocks.items;
        f.nregs = reg;
        // Every local name used in the body is defined in it (forward references included).
        for (f.blocks) |b| for (b.insts) |inst| for (inst.toks) |t| {
            if (t.kind != .local) continue;
            const key = try (lex.name(self.a, t) catch return self.reject(error.BadToken, t, "bad name")).key(self.a);
            if (!f.locals.contains(key)) return self.reject(error.Undefined, t, "use of an undefined local name");
        };
    }

    /// Every `@name`, `!N` and `#N` reference resolves to a definition in the module. An undefined
    /// `@name` or `!N` is an error in LLVM; an undefined `#N` is read as an empty group by LLVM and
    /// is outside the subset here.
    fn checkReferences(self: *Parser) Error!void {
        const toks = self.c.toks;
        for (toks, 0..) |t, i| switch (t.kind) {
            .global => if (self.m.symbols.get(try (lex.name(self.a, t) catch return self.reject(error.BadToken, t, "bad name")).key(self.a)) == null)
                return self.reject(error.Undefined, t, "use of an undefined global name"),
            .meta => if (std.ascii.isDigit(t.text[1])) {
                const id = std.fmt.parseInt(u32, t.text[1..], 10) catch return self.reject(error.Syntax, t, "bad metadata id");
                if (!self.m.md.contains(id)) return self.reject(error.Undefined, t, "use of undefined metadata");
            },
            .attr => if (i == 0 or !toks[i - 1].is(.word, "attributes")) {
                const id = std.fmt.parseInt(u32, t.text[1..], 10) catch return self.reject(error.Syntax, t, "bad attribute group id");
                // LLVM reads an undefined group as empty; llvmlean does not guess.
                if (!self.attr_lists.contains(id)) return self.reject(error.Unsupported, t, "reference to an undefined attribute group");
            },
            else => {},
        };
        // A global's address in a constant has its address space (functions are in space 0).
        for (self.global_refs.items) |r| {
            const space: u32 = switch (self.m.symbols.get(try (try lex.name(self.a, r[0])).key(self.a)).?) {
                .global => |g| self.globals.items[g].space,
                .function => 0,
            };
            if (space != r[1]) return self.reject(error.Syntax, r[0], "global reference of another address space");
        }
    }
};

/// Lexes and parses `src`. On failure, `fail` holds the position and reason.
pub fn parse(a: Allocator, src: S, fail: *Failure) Error!Module {
    var lf: lex.Failure = .{};
    const toks = lex.lex(a, src, &lf) catch |err| {
        fail.* = .{ .line = lf.line, .col = lf.col, .reason = "bad token" };
        return err;
    };
    var p: Parser = .{ .a = a, .c = .{ .toks = toks }, .fail = fail, .m = .{ .toks = toks } };
    try p.parseModule();
    try p.checkReferences();
    // Locations need the whole metadata graph, so they are resolved last.
    for (p.functions.items) |*f| {
        f.loc = p.m.location(a, f.attach);
        for (f.blocks) |b| for (b.insts) |*inst| {
            @constCast(inst).loc = p.m.location(a, inst.attach);
        };
    }
    p.m.functions = p.functions.items;
    return p.m;
}
