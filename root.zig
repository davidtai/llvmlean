// SPDX-License-Identifier: Apache-2.0
//! Generic textual LLVM IR / Apple AIR (`.ll`) module scanner and `!dbg` source-location
//! resolver. `translate.zig` translates one function to Lean; it is the only gate on what
//! the IR may contain.

const std = @import("std");
const Allocator = std.mem.Allocator;
const S = []const u8;

pub const ExtractError = error{
    EmptyIr,
    /// The input ends inside a function body (a truncated file).
    UnclosedFunction,
    OutOfMemory,
};

pub const SourceLoc = struct {
    file: S = "<unknown>",
    line: u32 = 0,
    column: u32 = 0,
};

pub const Instruction = struct {
    lhs: S,
    rhs: S,
    raw: S,
    opcode: S,
    block: u32,
    loc: SourceLoc,
    start: usize,
    stop: usize,
};

pub const BlockInfo = struct {
    id: u32,
    label: S,
};

pub const Function = struct {
    name: S,
    header: S,
    attr_group: S,
    insts: []const Instruction,
    blocks: []const BlockInfo,
    loc: SourceLoc,
    start: usize,
    stop: usize,
};

fn eq(a: S, b: S) bool {
    return std.mem.eql(u8, a, b);
}

pub fn stripCallPrefix(rhs: S) S {
    if (std.mem.startsWith(u8, rhs, "tail ")) return rhs["tail ".len..];
    if (std.mem.startsWith(u8, rhs, "musttail ")) return rhs["musttail ".len..];
    if (std.mem.startsWith(u8, rhs, "notail ")) return rhs["notail ".len..];
    return rhs;
}

fn stripLineComment(line: S) S {
    var in_quotes = false;
    for (line, 0..) |ch, i| {
        if (ch == '"') in_quotes = !in_quotes;
        if (ch == ';' and !in_quotes) return std.mem.trim(u8, line[0..i], " \t");
    }
    return line;
}

fn parseBlockLabel(line: S) ?S {
    const code = stripLineComment(line);
    if (code.len < 2 or code[code.len - 1] != ':') return null;
    if (std.mem.indexOfAny(u8, code[0 .. code.len - 1], " \t=") != null) return null;
    return code[0 .. code.len - 1];
}

fn firstToken(s: S) S {
    const t = std.mem.trim(u8, s, " \t");
    const sp = std.mem.indexOfAny(u8, t, " \t,(") orelse return t;
    return t[0..sp];
}

fn parseFieldU32(text: S, field: S) u32 {
    const idx = std.mem.indexOf(u8, text, field) orelse return 0;
    const rest = text[idx + field.len ..];
    var end: usize = 0;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return std.fmt.parseInt(u32, rest[0..end], 10) catch 0;
}

fn parseMetaRef(text: S, field: S) ?S {
    const idx = std.mem.indexOf(u8, text, field) orelse return null;
    const rest = text[idx + field.len ..];
    if (rest.len < 2 or rest[0] != '!') return null;
    var end: usize = 1;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return rest[0..end];
}

fn parseQuoted(text: S, field: S) ?S {
    const idx = std.mem.indexOf(u8, text, field) orelse return null;
    const rest = text[idx + field.len ..];
    const close = std.mem.indexOfScalar(u8, rest, '"') orelse return null;
    return rest[0..close];
}

fn extractDbgRef(line: S) ?S {
    const idx = std.mem.indexOf(u8, line, "!dbg !") orelse return null;
    const rest = line[idx + 5 ..];
    var end: usize = 1;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return rest[0..end];
}

pub const DebugTable = struct {
    entries: std.StringHashMapUnmanaged(S) = .empty,

    pub fn parse(self: *DebugTable, a: Allocator, ir: S) Allocator.Error!void {
        var it = std.mem.splitScalar(u8, ir, '\n');
        while (it.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \t\r");
            if (!std.mem.startsWith(u8, line, "!")) continue;
            const eq_idx = std.mem.indexOf(u8, line, " = ") orelse continue;
            const key = std.mem.trim(u8, line[0..eq_idx], " \t");
            if (key.len < 2 or key[1] < '0' or key[1] > '9') continue;
            try self.entries.put(a, key, line[eq_idx + 3 ..]);
        }
    }

    pub fn resolveLoc(self: *const DebugTable, dbg_ref: S) SourceLoc {
        const loc_md = self.entries.get(dbg_ref) orelse return .{};
        var out: SourceLoc = .{
            .line = parseFieldU32(loc_md, "line: "),
            .column = parseFieldU32(loc_md, "column: "),
        };
        var cur_md: ?S = loc_md;
        var hops: usize = 0;
        while (cur_md != null and hops < 12) : (hops += 1) {
            const smd = cur_md.?;
            if (parseMetaRef(smd, "file: ")) |file_ref| {
                if (self.entries.get(file_ref)) |fmd| {
                    if (parseQuoted(fmd, "filename: \"")) |fname| {
                        out.file = fname;
                        break;
                    }
                }
            }
            const next_ref = parseMetaRef(smd, "scope: ") orelse break;
            cur_md = self.entries.get(next_ref);
        }
        return out;
    }
};

fn parseDefinedFnName(line: S) ?S {
    const at = std.mem.indexOfScalar(u8, line, '@') orelse return null;
    const rest = line[at + 1 ..];
    if (rest.len == 0) return null;
    if (rest[0] == '"') {
        const close = std.mem.indexOfScalarPos(u8, rest, 1, '"') orelse return null;
        return rest[1..close];
    }
    const lp = std.mem.indexOfScalar(u8, rest, '(') orelse return null;
    return rest[0..lp];
}

fn parseAttrGroupRef(line: S) S {
    const hash_idx = std.mem.lastIndexOf(u8, line, " #") orelse return "";
    const rest = line[hash_idx + 1 ..];
    var end: usize = 1;
    while (end < rest.len and rest[end] >= '0' and rest[end] <= '9') : (end += 1) {}
    return if (end > 1) rest[0..end] else "";
}

pub const Module = struct {
    ir: S,
    dbg: DebugTable = .{},
    attr_groups: std.StringHashMapUnmanaged(S) = .empty,
    functions: []const Function = &.{},

    pub fn parse(a: Allocator, ir: S) ExtractError!Module {
        if (std.mem.trim(u8, ir, " \t\r\n").len == 0) return ExtractError.EmptyIr;
        var mod: Module = .{ .ir = ir };
        try mod.dbg.parse(a, ir);

        var fns: std.ArrayList(Function) = .empty;
        var cur_insts: std.ArrayList(Instruction) = .empty;
        var cur_blocks: std.ArrayList(BlockInfo) = .empty;
        var in_fn = false;
        var cur_name: S = "";
        var cur_header: S = "";
        var cur_attr: S = "";
        var cur_loc: SourceLoc = .{};
        var cur_start: usize = 0;
        var cur_block: u32 = 0;
        var block_has_insts = false;

        var offset: usize = 0;
        var it = std.mem.splitScalar(u8, ir, '\n');
        while (it.next()) |raw| {
            const line_start = offset;
            const line_stop = offset + raw.len;
            offset = line_stop + 1;

            const line = std.mem.trim(u8, raw, " \t\r");
            if (line.len == 0 or line[0] == ';') continue;

            if (!in_fn) {
                if (std.mem.startsWith(u8, line, "attributes #")) {
                    if (std.mem.indexOf(u8, line, " = ")) |eq_idx| {
                        const key = std.mem.trim(u8, line["attributes ".len..eq_idx], " \t");
                        try mod.attr_groups.put(a, key, line[eq_idx + 3 ..]);
                    }
                    continue;
                }
                if (std.mem.startsWith(u8, line, "define ")) {
                    if (parseDefinedFnName(line)) |fname| {
                        in_fn = true;
                        cur_name = fname;
                        cur_header = line;
                        cur_attr = parseAttrGroupRef(line);
                        cur_loc = if (extractDbgRef(line)) |r| mod.dbg.resolveLoc(r) else .{};
                        cur_start = line_start;
                        cur_insts = .empty;
                        cur_blocks = .empty;
                        cur_block = 0;
                        block_has_insts = false;
                    }
                }
                continue;
            }

            if (eq(line, "}")) {
                try fns.append(a, .{
                    .name = cur_name,
                    .header = cur_header,
                    .attr_group = cur_attr,
                    .insts = try cur_insts.toOwnedSlice(a),
                    .blocks = try cur_blocks.toOwnedSlice(a),
                    .loc = cur_loc,
                    .start = cur_start,
                    .stop = line_stop,
                });
                in_fn = false;
                continue;
            }

            if (parseBlockLabel(line)) |lbl| {
                if (block_has_insts or cur_blocks.items.len > 0) cur_block += 1;
                try cur_blocks.append(a, .{ .id = cur_block, .label = lbl });
                block_has_insts = false;
                continue;
            }

            var lhs: S = "";
            var rhs: S = line;
            if (line[0] == '%') {
                if (std.mem.indexOf(u8, line, " = ")) |eq_idx| {
                    lhs = std.mem.trim(u8, line[0..eq_idx], " \t");
                    rhs = std.mem.trim(u8, line[eq_idx + 3 ..], " \t");
                }
            }
            const opcode = firstToken(stripCallPrefix(rhs));
            const loc = if (extractDbgRef(line)) |r| mod.dbg.resolveLoc(r) else SourceLoc{};
            try cur_insts.append(a, .{
                .lhs = lhs,
                .rhs = rhs,
                .raw = line,
                .opcode = opcode,
                .block = cur_block,
                .loc = loc,
                .start = line_start,
                .stop = line_stop,
            });
            block_has_insts = true;
        }

        if (in_fn) return ExtractError.UnclosedFunction;
        mod.functions = try fns.toOwnedSlice(a);
        return mod;
    }
};

pub fn emitInventory(w: *std.Io.Writer, path: S, mod: *const Module) !void {
    for (mod.functions) |f| {
        for (f.insts) |inst| {
            try w.print("{s}\t{d}\t{d}\t{s}\t{s}\t{s}\n", .{
                path,
                inst.start,
                inst.stop,
                inst.opcode,
                inst.opcode,
                inst.raw,
            });
        }
    }
}
