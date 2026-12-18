// SPDX-License-Identifier: Apache-2.0
//! The input rule of the run path: llvmlean translates only bytes whose sha256 the admission
//! manifest (`admission/manifest.tsv`, compiled in) records with LLVM 16.0.4's `pass` verdict.
//! LLVM decides validity once, at admission, and CI re-checks every row (`admission.sh check`);
//! LLVM never runs here. The caller hashes and translates the same buffer.

const std = @import("std");
const S = []const u8;

pub const MANIFEST = @embedFile("admission/manifest.tsv");

pub const Error = error{
    /// No manifest row has the input's sha256.
    NotAdmitted,
    /// The manifest records that LLVM 16.0.4 rejects the input.
    RejectedByLlvm,
    /// A manifest row is not `sha256 TAB verdict TAB path TAB expected`.
    BadManifest,
};

pub const Verdict = enum { pass, fail };

/// The verdict `manifest` records for `bytes`, or null when no row has their sha256. Every row
/// is read and must be well formed, before and after the matching one; a second row with the
/// same sha256 is malformed too.
pub fn verdictOf(manifest: S, bytes: S) Error!?Verdict {
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    const hex = std.fmt.bytesToHex(digest, .lower);
    var found: ?Verdict = null;
    var lines = std.mem.splitScalar(u8, manifest, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] == '#') continue;
        var cols = std.mem.splitScalar(u8, line, '\t');
        const sha = cols.next().?;
        const v = cols.next() orelse return error.BadManifest;
        _ = cols.next() orelse return error.BadManifest;
        _ = cols.next() orelse return error.BadManifest;
        if (cols.next() != null or sha.len != 64) return error.BadManifest;
        for (sha) |c| if (!std.ascii.isDigit(c) and (c < 'a' or c > 'f')) return error.BadManifest;
        const verdict = std.meta.stringToEnum(Verdict, v) orelse return error.BadManifest;
        if (!std.mem.eql(u8, sha, &hex)) continue;
        if (found != null) return error.BadManifest;
        found = verdict;
    }
    return found;
}

/// Succeeds only when `manifest` admits `bytes` with a `pass` verdict.
pub fn require(manifest: S, bytes: S) Error!void {
    return switch ((try verdictOf(manifest, bytes)) orelse return error.NotAdmitted) {
        .pass => {},
        .fail => error.RejectedByLlvm,
    };
}
