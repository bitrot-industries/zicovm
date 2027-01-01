const std = @import("std");
const options = @import("options");

pub const Schema = struct {
    pub const Action = enum { help, version };

    pub const Args = struct {
        api_sock: []const u8,
        id: ?[]const u8 = null,
        config_file: ?[]const u8 = null,
        grpc_max_request_size: usize = 51200,
    };
};

pub fn printHelp(io: std.Io) !void {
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
    );
}

pub fn printVersion(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io, "zico " ++ options.version ++ "\n");
}
