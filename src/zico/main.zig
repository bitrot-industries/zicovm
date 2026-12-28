const std = @import("std");
const cli = @import("cli.zig");
const log = std.log.scoped(.startup);

pub fn main(init: std.process.Init) !void {
    var args = try init.minimal.args.iterateAllocator(init.gpa);
    defer args.deinit();
    _ = args.skip();

    var diagnostic: cli.Diagnostic = .{};
    const action = cli.parse(&args, &diagnostic) catch |err| {
        try diagnostic.report(init.io, err);
        std.process.exit(2);
    };

    switch (action) {
        .run => |run| {
            if (run.config_file) |path| {
                log.err("Configuration file loading is not implemented; cannot load {s}", .{path});
                std.process.exit(1);
            }
            log.err("API server is not implemented; cannot listen on {s}", .{run.api_sock});
            std.process.exit(1);
        },
        .help => try cli.printHelp(init.io),
        .version => try cli.printVersion(init.io),
    }
}
