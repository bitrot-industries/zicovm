const std = @import("std");
const cli = @import("cli.zig");
const log = std.log.scoped(.startup);

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var diagnostic: cli.Diagnostic = .{};
    const action = cli.parse(args[@min(1, args.len)..], &diagnostic) catch |err| {
        try diagnostic.report(init.io, err);
        std.process.exit(2);
    };

    switch (action) {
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
        .help => try cli.printHelp(init.io),
        .version => try cli.printVersion(init.io),
    }
}
