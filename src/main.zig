const std = @import("std");
const cli = @import("cli.zig");
const log = std.log.scoped(.startup);

pub fn main(init: std.process.Init) !void {
    const command = cli.parse(init) catch |err| switch (err) {
        error.InvalidArguments => std.process.exit(2),
        else => return err,
    };

    switch (command) {
        .run => |run| {
            if (run.config_file) |path| {
                log.err("Configuration file loading is not implemented; cannot load {s}", .{path});
                std.process.exit(1);
            }
            if (run.api_sock) |path| {
                log.err("API server is not implemented; cannot listen on {s}", .{path});
                std.process.exit(1);
            }
            log.info("Startup arguments accepted", .{});
        },
        .help => |topic| try cli.printHelp(init.io, topic),
        .version => try cli.printVersion(init.io),
    }
}
