const std = @import("std");
const parser = @import("cli");
const cli = @import("cli.zig");

pub fn main(init: std.process.Init) !void {
    const result = try parser.parse(cli.Schema, init.minimal.args);

    switch (result) {
        .action => |action| switch (action) {
            .help => try cli.printHelp(init.io),
            .version => try cli.printVersion(init.io),
        },
        .arguments => |args| {
            if (args.grpc_max_request_size == 0) {
                std.debug.print("error: --grpc-max-request-size: expected a positive integer byte count\n", .{});
                return error.InvalidRequestSize;
            }
        },
    }
}
