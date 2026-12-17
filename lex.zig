// SPDX-License-Identifier: Apache-2.0
//! The lexer: LLVM IR text to tokens, following LLVM's token grammar (LLLexer). Whitespace and
//! line breaks carry no meaning, `;` starts a comment, and an unknown character is an error with
//! its line and column. Only this file and `module.zig` read IR text.

const std = @import("std");
const Allocator = std.mem.Allocator;
const S = []const u8;

pub const Kind = enum {
    /// A keyword or type word: `define`, `i32`, `float`, `nuw`, `x` (in `<4 x float>`).
    word,
    /// `%name`, `%"name"` or `%12`.
    local,
    /// `@name`, `@"name"` or `@12`.
    global,
    /// `!name` or `!12` (metadata variable).
    meta,
    /// A lone `!` (before `{` or a string).
    exclaim,
    /// `#12`.
    attr,
    /// `"..."`, with escapes kept as written.
    string,
    /// `[-]?[0-9]+`.
    int,
    /// A decimal float with a `.` or a hex float (`0x`, `0xK`, `0xL`, `0xM`, `0xH`, `0xR`).
    float,
    /// `name:`, `12:` or `"name":`, a block label; the text excludes the `:`.
    label,
    /// One of `= , * [ ] { } < > ( ) : |`.
    punct,
    /// `...`
    ellipsis,
};

pub const Tok = struct {
    kind: Kind,
    text: S,
    line: u32,
    col: u32,

    pub fn is(self: Tok, kind: Kind, text: S) bool {
        return self.kind == kind and std.mem.eql(u8, self.text, text);
    }
};

pub const Error = error{ BadToken, OutOfMemory };

/// Where lexing failed.
pub const Failure = struct { line: u32 = 0, col: u32 = 0 };

fn isNameChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '-' or c == '$' or c == '.' or c == '_';
}

fn isNameStart(c: u8) bool {
    return std.ascii.isAlphabetic(c) or c == '-' or c == '$' or c == '.' or c == '_';
}

fn isWordChar(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '$' or c == '.' or c == '_';
}

const Lexer = struct {
    s: S,
    i: usize = 0,
    line: u32 = 1,
    line_start: usize = 0,

    fn col(self: *const Lexer, at: usize) u32 {
        return @intCast(at - self.line_start + 1);
    }

    fn peekAt(self: *const Lexer, k: usize) u8 {
        return if (self.i + k < self.s.len) self.s[self.i + k] else 0;
    }

    /// End of a `"..."` starting at `self.i` (which is the opening quote), or an error.
    fn quoted(self: *Lexer) Error!usize {
        var j = self.i + 1;
        while (j < self.s.len and self.s[j] != '"') : (j += 1) {
            if (self.s[j] == '\n') return error.BadToken;
        }
        if (j >= self.s.len) return error.BadToken;
        return j + 1;
    }
};

/// Lexes `src` completely; on a bad character, `fail` holds its position.
pub fn lex(a: Allocator, src: S, fail: *Failure) Error![]Tok {
    var out: std.ArrayList(Tok) = .empty;
    var lx: Lexer = .{ .s = src };
    while (lx.i < src.len) {
        const c = src[lx.i];
        if (c == '\n') {
            lx.i += 1;
            lx.line += 1;
            lx.line_start = lx.i;
            continue;
        }
        if (c == ' ' or c == '\t' or c == '\r') {
            lx.i += 1;
            continue;
        }
        if (c == ';') {
            while (lx.i < src.len and src[lx.i] != '\n') lx.i += 1;
            continue;
        }
        const start = lx.i;
        fail.* = .{ .line = lx.line, .col = lx.col(start) };
        const kind: Kind = switch (c) {
            '%', '@' => blk: {
                lx.i += 1;
                if (lx.peekAt(0) == '"') {
                    lx.i = try lx.quoted();
                } else if (std.ascii.isDigit(lx.peekAt(0))) {
                    while (std.ascii.isDigit(lx.peekAt(0))) lx.i += 1;
                    if (isNameChar(lx.peekAt(0))) return error.BadToken;
                } else if (isNameStart(lx.peekAt(0))) {
                    while (isNameChar(lx.peekAt(0))) lx.i += 1;
                } else return error.BadToken;
                break :blk if (c == '%') .local else .global;
            },
            '!' => blk: {
                lx.i += 1;
                if (isNameChar(lx.peekAt(0)) or lx.peekAt(0) == '\\') {
                    while (isNameChar(lx.peekAt(0)) or lx.peekAt(0) == '\\') lx.i += 1;
                    break :blk .meta;
                }
                break :blk .exclaim;
            },
            '#' => blk: {
                lx.i += 1;
                if (!std.ascii.isDigit(lx.peekAt(0))) return error.BadToken;
                while (std.ascii.isDigit(lx.peekAt(0))) lx.i += 1;
                break :blk .attr;
            },
            '"' => blk: {
                lx.i = try lx.quoted();
                if (lx.peekAt(0) == ':') {
                    lx.i += 1;
                    try out.append(a, .{ .kind = .label, .text = src[start .. lx.i - 1], .line = lx.line, .col = lx.col(start) });
                    continue;
                }
                break :blk .string;
            },
            '.' => blk: {
                if (lx.peekAt(1) != '.' or lx.peekAt(2) != '.') return error.BadToken;
                lx.i += 3;
                break :blk .ellipsis;
            },
            '=', ',', '*', '[', ']', '{', '}', '<', '>', '(', ')', ':', '|' => blk: {
                lx.i += 1;
                break :blk .punct;
            },
            '-', '+', '0'...'9' => blk: {
                // Hex floats: 0x, 0xK, 0xL, 0xM, 0xH, 0xR followed by hex digits.
                if (c == '0' and lx.peekAt(1) == 'x') {
                    lx.i += 2;
                    if (std.mem.indexOfScalar(u8, "KLMHR", lx.peekAt(0)) != null) lx.i += 1;
                    const digits = lx.i;
                    while (std.ascii.isHex(lx.peekAt(0))) lx.i += 1;
                    if (lx.i == digits or isWordChar(lx.peekAt(0))) return error.BadToken;
                    break :blk .float;
                }
                if (c == '-' or c == '+') lx.i += 1;
                const digits = lx.i;
                while (std.ascii.isDigit(lx.peekAt(0))) lx.i += 1;
                if (lx.i == digits) {
                    // `-name:` style labels start with '-'.
                    if (c == '-' and isNameChar(lx.peekAt(0))) {
                        while (isNameChar(lx.peekAt(0))) lx.i += 1;
                        if (lx.peekAt(0) != ':') return error.BadToken;
                        lx.i += 1;
                        try out.append(a, .{ .kind = .label, .text = src[start .. lx.i - 1], .line = lx.line, .col = lx.col(start) });
                        continue;
                    }
                    return error.BadToken;
                }
                if (lx.peekAt(0) == '.') {
                    lx.i += 1;
                    while (std.ascii.isDigit(lx.peekAt(0))) lx.i += 1;
                    if (lx.peekAt(0) == 'e' or lx.peekAt(0) == 'E') {
                        lx.i += 1;
                        if (lx.peekAt(0) == '-' or lx.peekAt(0) == '+') lx.i += 1;
                        const exp = lx.i;
                        while (std.ascii.isDigit(lx.peekAt(0))) lx.i += 1;
                        if (lx.i == exp) return error.BadToken;
                    }
                    if (isNameChar(lx.peekAt(0))) return error.BadToken;
                    break :blk .float;
                }
                if (c == '+') return error.BadToken;
                // `12:` is a numbered label.
                if (c != '-' and lx.peekAt(0) == ':') {
                    lx.i += 1;
                    try out.append(a, .{ .kind = .label, .text = src[start .. lx.i - 1], .line = lx.line, .col = lx.col(start) });
                    continue;
                }
                if (isNameChar(lx.peekAt(0))) return error.BadToken;
                break :blk .int;
            },
            else => blk: {
                if (!isNameStart(c) or c == '-') return error.BadToken;
                while (isWordChar(lx.peekAt(0))) lx.i += 1;
                // `name:` with the name characters of a label.
                var j = lx.i;
                while (j < src.len and isNameChar(src[j])) j += 1;
                if (j < src.len and src[j] == ':') {
                    lx.i = j + 1;
                    try out.append(a, .{ .kind = .label, .text = src[start .. lx.i - 1], .line = lx.line, .col = lx.col(start) });
                    continue;
                }
                break :blk .word;
            },
        };
        try out.append(a, .{ .kind = kind, .text = src[start..lx.i], .line = lx.line, .col = lx.col(start) });
    }
    fail.* = .{};
    return out.toOwnedSlice(a);
}

/// The bytes a quoted string denotes: `\\` is a backslash and `\xx` is the byte with hex code xx.
/// `quoted` includes the quotes.
pub fn unescape(a: Allocator, quoted: S) Error!S {
    if (quoted.len < 2 or quoted[0] != '"' or quoted[quoted.len - 1] != '"') return error.BadToken;
    return unescapeBody(a, quoted[1 .. quoted.len - 1]);
}

/// The name a metadata name token (`!air.kernel`, `!\61ir.kernel`, `!dbg`) denotes: its bytes
/// after `!`, unescaped as LLVM unescapes them. Two spellings of one name are one name.
pub fn metaName(a: Allocator, t: Tok) Error!S {
    if (t.kind != .meta or t.text.len < 2 or std.ascii.isDigit(t.text[1])) return error.BadToken;
    return unescapeBody(a, t.text[1..]);
}

fn unescapeBody(a: Allocator, body: S) Error!S {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < body.len) {
        if (body[i] != '\\') {
            try out.append(a, body[i]);
            i += 1;
            continue;
        }
        if (i + 1 < body.len and body[i + 1] == '\\') {
            try out.append(a, '\\');
            i += 2;
            continue;
        }
        if (i + 2 >= body.len or !std.ascii.isHex(body[i + 1]) or !std.ascii.isHex(body[i + 2])) return error.BadToken;
        try out.append(a, std.fmt.parseInt(u8, body[i + 1 .. i + 3], 16) catch unreachable);
        i += 3;
    }
    return out.items;
}

/// The identity of a `%`/`@`/label name under LLVM's rules: a numbered name (`%5`) and a named
/// one (`%"5"`, `%x`, `%"x"`) live apart; a named one is its unescaped bytes.
pub const Name = struct {
    numbered: bool,
    bytes: S,

    pub fn eql(self: Name, other: Name) bool {
        return self.numbered == other.numbered and std.mem.eql(u8, self.bytes, other.bytes);
    }

    /// A single string key for hash maps: "#5" for numbered, "$" ++ bytes for named.
    pub fn key(self: Name, a: Allocator) Error!S {
        return std.fmt.allocPrint(a, "{s}{s}", .{ if (self.numbered) "#" else "$", self.bytes });
    }
};

/// The name a `local`, `global` or `label` token denotes.
pub fn name(a: Allocator, t: Tok) Error!Name {
    const body = switch (t.kind) {
        .local, .global => t.text[1..],
        .label => t.text,
        else => return error.BadToken,
    };
    if (body.len > 0 and body[0] == '"') {
        const bytes = try unescape(a, body);
        if (std.mem.indexOfScalar(u8, bytes, 0) != null) return error.BadToken;
        return .{ .numbered = false, .bytes = bytes };
    }
    if (body.len > 0 and std.ascii.isDigit(body[0])) {
        for (body) |c| if (!std.ascii.isDigit(c)) return .{ .numbered = false, .bytes = body };
        // LLVM reads the digits as a number, so `%05` is `%5`.
        var digits = body;
        while (digits.len > 1 and digits[0] == '0') digits = digits[1..];
        return .{ .numbered = true, .bytes = digits };
    }
    return .{ .numbered = false, .bytes = body };
}
