const std = @import("std");
const parser = @import("cli");
const options = @import("options");

const Schema = struct {
    pub const Action = enum { help, version };

    pub const Args = struct {
        @"api-sock": []const u8,
        id: ?[]const u8 = null,
        @"config-file": ?[]const u8 = null,
        @"grpc-max-request-size": usize = 51200,
    };
};

pub fn prepare(init: std.process.Init) !?Schema.Args {
    if (init.minimal.args.vector.len <= 1) {
        try printHelp(init.io);
        return null;
    }

    const parsed = parser.parse(Schema, init.minimal.args) catch return error.InvalidArguments;

    switch (parsed) {
        .action => |action| {
            switch (action) {
                .help => try printHelp(init.io),
                .version => try printVersion(init.io),
            }
            return null;
        },
        .arguments => |args| {
            if (args.@"grpc-max-request-size" == 0) {
                std.debug.print("error: --grpc-max-request-size: expected a positive integer byte count\n", .{});
                return error.InvalidArguments;
            }
            return args;
        },
    }
}

fn printHelp(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io,
        \\Usage: zico --help
        \\       zico --version
        \\       zico --api-sock <path> [options]
        \\
        \\  --help                            Show help.
        \\  --version                         Show version.
        \\  --api-sock <path>                  gRPC Unix socket path.
        \\  --id <id>                          MicroVM instance ID.
        \\  --config-file <path>               Path to the VM configuration JSON file.
        \\  --grpc-max-request-size <bytes>    Maximum incoming gRPC message size in bytes (default: 51200).
        \\
        \\API serving, configuration loading and VM startup are not implemented yet.
        \\
    );
}

fn printVersion(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io, "zico " ++ options.version ++ "\n");
}
