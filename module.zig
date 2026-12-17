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
    /// The defined value, if the instruction has a result.
    result: ?Tok,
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

pub const Symbol = union(enum) {
    function: u32,
    global: u32,
};

pub const Module = struct {
    toks: []const Tok,
    datalayout: ?S = null,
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

/// A word that LLVM's lexer reads as a type: `iN` (decimal N, 1 to 2^23) or a type keyword.
fn isTypeWord(w: S) bool {
    if (w.len > 1 and w[0] == 'i') {
        for (w[1..]) |c| if (!std.ascii.isDigit(c)) return false;
        const n = std.fmt.parseInt(u32, w[1..], 10) catch return false;
        return n >= 1 and n <= 1 << 23;
    }
    return inList(w, &.{ "void", "half", "bfloat", "float", "double", "fp128", "x86_fp80", "ppc_fp128", "ptr", "label", "metadata", "token", "x86_amx" });
}

/// Opcodes that start an instruction without a result.
const VOID_OPCODES = [_]S{ "store", "br", "ret", "call", "tail", "musttail", "notail", "unreachable", "switch", "indirectbr", "invoke", "resume", "fence", "callbr" };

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
                    if (self.m.datalayout != null) return self.reject(error.Redefinition, which, "two target datalayout lines");
                    self.m.datalayout = v;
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
        try self.parseType();
        const ty = self.c.toks[ty_start..self.c.i];
        // LLVM reads an initializer exactly when the linkage is not a declaration linkage.
        const init_start = self.c.i;
        if (!declaration) try self.parseConstant();
        const init = self.c.toks[init_start..self.c.i];
        var alignment: ?u64 = null;
        var extra: std.ArrayList(Tok) = .empty;
        while (self.c.eatPunct(',')) {
            const t = self.c.peek() orelse return self.syntax("expected a global attribute");
            if (t.is(.word, "align")) {
                self.c.i += 1;
                if (alignment != null) return self.reject(error.Syntax, t, "align given twice");
                alignment = self.c.uint() catch return self.syntax("expected an alignment");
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

    /// `( N )`.
    fn parenUint(self: *Parser) Error!u32 {
        self.c.expectPunct('(') catch return self.syntax("expected '('");
        const n = self.c.uint() catch return self.syntax("expected an integer");
        self.c.expectPunct(')') catch return self.syntax("expected ')'");
        return std.math.cast(u32, n) orelse self.syntax("number too large");
    }

    /// A type: a type word (`ptr` with an optional address space), `[N x T]`, `<N x T>`,
    /// `<vscale x N x T>`, `{ T, ... }` or `<{ T, ... }>`. Named types are outside the subset.
    fn parseType(self: *Parser) Error!void {
        const t = self.c.next() catch return self.syntax("expected a type");
        switch (t.kind) {
            .word => {
                if (!isTypeWord(t.text)) return self.reject(error.Syntax, t, "expected a type");
                if (t.is(.word, "ptr") and self.c.eatWord("addrspace")) _ = try self.parenUint();
            },
            .local => return self.reject(error.Unsupported, t, "named type"),
            .punct => switch (t.text[0]) {
                '[', '<' => {
                    if (t.text[0] == '<' and self.c.isPunct('{')) {
                        try self.parseType();
                        self.c.expectPunct('>') catch return self.syntax("expected '>'");
                        return;
                    }
                    if (t.text[0] == '<' and self.c.eatWord("vscale")) self.c.expectWord("x") catch return self.syntax("expected 'x'");
                    _ = self.c.uint() catch return self.syntax("expected an element count");
                    self.c.expectWord("x") catch return self.syntax("expected 'x'");
                    try self.parseType();
                    self.c.expectPunct(if (t.text[0] == '[') ']' else '>') catch return self.syntax("unclosed aggregate type");
                },
                '{' => if (!self.c.eatPunct('}')) while (true) {
                    try self.parseType();
                    if (self.c.eatPunct('}')) break;
                    self.c.expectPunct(',') catch return self.syntax("expected ',' or '}'");
                },
                else => return self.reject(error.Syntax, t, "expected a type"),
            },
            else => return self.reject(error.Syntax, t, "expected a type"),
        }
    }

    /// A constant: a literal, a global, `zeroinitializer`/`undef`/`poison`/`null`/`true`/
    /// `false`/`none`, `c"..."`, an aggregate of typed constants, or a constant expression
    /// `OP flags* (...)` whose operands are kept as a balanced group.
    fn parseConstant(self: *Parser) Error!void {
        const t = self.c.next() catch return self.syntax("expected a constant");
        switch (t.kind) {
            .int, .float, .global => {},
            .word => {
                if (inList(t.text, &.{ "zeroinitializer", "undef", "poison", "null", "true", "false", "none" })) return;
                if (t.is(.word, "c") and self.c.peek() != null and self.c.peek().?.kind == .string and self.c.peek().?.col == t.col + 1 and self.c.peek().?.line == t.line) {
                    self.c.i += 1;
                    return;
                }
                if (!inList(t.text, &CONST_EXPRS)) return self.reject(error.Syntax, t, "expected a constant");
                while (self.c.peek()) |w| {
                    if (w.kind != .word) break;
                    self.c.i += 1;
                }
                self.c.expectPunct('(') catch return self.syntax("expected '('");
                _ = self.c.until(struct {
                    fn f(_: Tok) bool {
                        return false;
                    }
                }.f) catch return self.syntax("unbalanced constant expression");
                self.c.expectPunct(')') catch return self.syntax("expected ')'");
            },
            .punct => {
                var close: u8 = switch (t.text[0]) {
                    '[' => ']',
                    '{' => '}',
                    '<' => '>',
                    else => return self.reject(error.Syntax, t, "expected a constant"),
                };
                // `<{ ... }>`: a packed struct.
                const packed_struct = t.text[0] == '<' and self.c.eatPunct('{');
                if (packed_struct) close = '}';
                if (!self.c.eatPunct(close)) while (true) {
                    try self.parseType();
                    try self.parseConstant();
                    if (self.c.eatPunct(close)) break;
                    self.c.expectPunct(',') catch return self.syntax("expected ',' in an aggregate constant");
                };
                if (packed_struct) self.c.expectPunct('>') catch return self.syntax("expected '>'");
            },
            else => return self.reject(error.Syntax, t, "expected a constant"),
        }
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
            // `!DIName(key: value, ...)`; a repeated key is an error.
            self.c.i += 1;
            self.c.expectPunct('(') catch return self.syntax("expected '('");
            var fields: std.ArrayList(MdField) = .empty;
            if (!self.c.eatPunct(')')) while (true) {
                const k = self.c.expectKind(.label) catch return self.syntax("expected a field name");
                for (fields.items) |f| if (std.mem.eql(u8, f.key, k.text)) return self.reject(error.Redefinition, k, "repeated debug-info field");
                const v = self.c.until(isCommaOrClose) catch return self.syntax("unbalanced debug-info field");
                if (v.len == 0) return self.reject(error.Syntax, k, "empty debug-info field");
                for (v) |x| if (x.kind == .label) return self.reject(error.Syntax, x, "expected ',' between debug-info fields");
                try fields.append(self.a, .{ .key = k.text, .value = v });
                if (self.c.eatPunct(')')) break;
                self.c.expectPunct(',') catch return self.syntax("expected ','");
            };
            return .{ .distinct = distinct, .di = t.text[1..], .fields = fields.items };
        }
        return self.reject(error.Unsupported, t, "metadata node form");
    }

    /// Metadata attachments `!kind !N` after a function header.
    fn parseAttachments(self: *Parser, out: *std.ArrayList(Attach)) Error!void {
        while (self.c.peek()) |t| {
            if (t.kind != .meta or std.ascii.isDigit(t.text[1])) break;
            self.c.i += 1;
            const n = self.c.next() catch return self.syntax("expected a metadata node");
            if (n.kind != .meta or !std.ascii.isDigit(n.text[1])) return self.reject(error.Syntax, n, "attachment must be !N");
            try out.append(self.a, .{ .kind = t.text, .node = n });
        }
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

    /// True for a token that starts a new instruction, a block label, or ends the body.
    fn startsStatement(c: *const Cur) bool {
        const t = c.peek() orelse return true;
        if (t.kind == .label) return true;
        if (t.kind == .punct and t.text[0] == '}') return true;
        if (t.kind == .local) {
            const n = c.peekAt(1) orelse return false;
            return n.kind == .punct and n.text[0] == '=';
        }
        return t.kind == .word and inList(t.text, &VOID_OPCODES);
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
                if (first.kind != .word) return self.reject(error.Syntax, first, "expected an opcode");
                const start = self.c.i;
                self.c.i += 1;
                // `tail call`: the call belongs to this instruction.
                if (inList(first.text, &.{ "tail", "musttail", "notail" }) and self.c.isWord("call")) self.c.i += 1;
                while (!startsStatement(&self.c)) self.c.i += 1;
                var toks = self.c.toks[start..self.c.i];
                // Split off trailing `, !kind !N` attachments.
                var attach: std.ArrayList(Attach) = .empty;
                var cut = toks.len;
                var k: usize = 0;
                var depth: usize = 0;
                while (k < toks.len) : (k += 1) {
                    const x = toks[k];
                    if (x.kind == .punct) switch (x.text[0]) {
                        '(', '[', '{', '<' => depth += 1,
                        ')', ']', '}', '>' => depth -|= 1,
                        else => {},
                    };
                    if (depth == 0 and x.kind == .punct and x.text[0] == ',' and k + 1 < toks.len and toks[k + 1].kind == .meta and !std.ascii.isDigit(toks[k + 1].text[1])) {
                        cut = k;
                        break;
                    }
                }
                if (cut < toks.len) {
                    var j = cut;
                    while (j < toks.len) {
                        if (j + 2 >= toks.len or !(toks[j].kind == .punct and toks[j].text[0] == ',')) return self.reject(error.Syntax, toks[j], "metadata attachment");
                        const kind = toks[j + 1];
                        const n = toks[j + 2];
                        if (kind.kind != .meta or std.ascii.isDigit(kind.text[1]) or n.kind != .meta or !std.ascii.isDigit(n.text[1])) return self.reject(error.Syntax, toks[j], "metadata attachment");
                        try attach.append(self.a, .{ .kind = kind.text, .node = n });
                        j += 3;
                    }
                    toks = toks[0..cut];
                }
                if (result) |r| {
                    try self.defineLocal(f, r, .{ .value = reg }, &counter);
                    reg += 1;
                }
                try insts.append(self.a, .{ .result = result, .toks = toks, .attach = attach.items, .first = result orelse first, .loc = .{} });
                terminated = inList(first.text, &.{ "br", "ret", "unreachable", "switch", "indirectbr", "invoke", "resume", "callbr" });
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
