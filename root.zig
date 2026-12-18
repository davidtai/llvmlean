// SPDX-License-Identifier: Apache-2.0
//! llvmlean: whole-function Apple AIR to Lean. `gate.zig` admits inputs (LLVM 16.0.4's recorded
//! verdict); `lex.zig` and `module.zig` own the IR text (tokens, grammar, symbol tables, the
//! meaning table); `translate.zig` prints one function as Lean.
//!
//! `translate` itself does not check admission: tests and the oracle call it on text no row
//! admits. A term that a proof uses comes only from `extract --lean`, which reads the input once,
//! requires its `pass` row and translates that same buffer.

const std = @import("std");
pub const gate = @import("gate.zig");
pub const lex = @import("lex.zig");
pub const module = @import("module.zig");
pub const translate = @import("translate.zig");

/// One line per instruction of every defined function: path, line, column, opcode (twice, for
/// `category.rb`), and the instruction's tokens.
pub fn emitInventory(w: *std.Io.Writer, path: []const u8, mod: *const module.Module) !void {
    for (mod.functions) |f| for (f.blocks) |b| for (b.insts) |inst| {
        var op = inst.toks[0].text;
        if (inst.toks.len > 1 and (std.mem.eql(u8, op, "tail") or std.mem.eql(u8, op, "musttail") or std.mem.eql(u8, op, "notail"))) op = inst.toks[1].text;
        try w.print("{s}\t{d}\t{d}\t{s}\t{s}\t", .{ path, inst.first.line, inst.first.col, op, op });
        if (inst.result) |r| if (!inst.implicit) try w.print("{s} = ", .{r.text});
        for (inst.toks, 0..) |t, i| try w.print("{s}{s}", .{ if (i > 0) " " else "", t.text });
        try w.writeByte('\n');
    };
}
