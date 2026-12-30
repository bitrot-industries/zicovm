const std = @import("std");
const cli = @import("cli.zig");
const log = std.log.scoped(.startup);

pub fn main(init: std.process.Init) !void {
    const args = (cli.prepare(init) catch |err| switch (err) {
        error.InvalidArguments => std.process.exit(2),
        else => return err,
    }) orelse return;

    if (args.@"config-file") |path| {
        log.err("Configuration file loading is not implemented; cannot load {s}", .{path});
        std.process.exit(1);
    }
    log.err("API server is not implemented; cannot listen on {s}", .{args.@"api-sock"});
    std.process.exit(1);
}
