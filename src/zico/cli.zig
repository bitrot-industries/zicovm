const std = @import("std");
const options = @import("options");

pub const RunOptions = struct {
    api_sock: []const u8,
    id: ?[]const u8 = null,
    config_file: ?[]const u8 = null,
    grpc_max_request_size: usize,
};

pub const Action = union(enum) {
    run: RunOptions,
    help,
    version,
};

pub const ParseError = error{ UnknownArgument, DuplicateOption, MissingValue, EmptyValue, MissingOption, InvalidRequestSize };

pub const Diagnostic = struct {
    argument: []const u8 = "",

    pub fn report(self: Diagnostic, io: std.Io, err: ParseError) !void {
        const message = switch (err) {
            error.UnknownArgument => "unknown argument; use --help for usage",
            error.DuplicateOption => "option supplied more than once",
            error.MissingValue => "requires a value",
            error.EmptyValue => "requires a non-empty value",
            error.MissingOption => "required for startup; use --help for usage",
            error.InvalidRequestSize => "expected a valid positive integer byte count",
        };
        var buffer: [256]u8 = undefined;
        var output: std.Io.File.Writer = .init(.stderr(), io, &buffer);
        try output.interface.print("{s}: {s}\n", .{ self.argument, message });
        try output.interface.flush();
    }
};

const ParsedArgs = struct {
    api_sock: ?[]const u8 = null,
    id: ?[]const u8 = null,
    config_file: ?[]const u8 = null,
    request_size: ?[]const u8 = null,
    help: bool = false,
    version: bool = false,
};

pub fn parse(args: anytype, diagnostic: *Diagnostic) ParseError!Action {
    var parsed: ParsedArgs = .{};
    while (args.next()) |argument| {
        if (std.mem.eql(u8, argument, "--help") or std.mem.eql(u8, argument, "-h")) {
            parsed.help = true;
            continue;
        }
        if (std.mem.eql(u8, argument, "--version") or std.mem.eql(u8, argument, "-V")) {
            parsed.version = true;
            continue;
        }

        diagnostic.argument = argument;
        const destination = if (std.mem.eql(u8, argument, "--api-sock"))
            &parsed.api_sock
        else if (std.mem.eql(u8, argument, "--id"))
            &parsed.id
        else if (std.mem.eql(u8, argument, "--config-file"))
            &parsed.config_file
        else if (std.mem.eql(u8, argument, "--grpc-max-request-size"))
            &parsed.request_size
        else
            return error.UnknownArgument;

        if (destination.* != null) return error.DuplicateOption;

        const value = args.next() orelse return error.MissingValue;
        if (value.len > 1 and value[0] == '-') return error.MissingValue;
        if (value.len == 0) return error.EmptyValue;
        destination.* = value;
    }
    const grpc_max_request_size = if (parsed.request_size) |value| size: {
        diagnostic.argument = "--grpc-max-request-size";
        const bytes = std.fmt.parseUnsigned(usize, value, 10) catch return error.InvalidRequestSize;
        if (bytes == 0) return error.InvalidRequestSize;
        break :size bytes;
    } else 51200;

    if (parsed.help) return .help;
    if (parsed.version) return .version;
    diagnostic.argument = "--api-sock";
    return .{ .run = .{
        .api_sock = parsed.api_sock orelse return error.MissingOption,
        .id = parsed.id,
        .config_file = parsed.config_file,
        .grpc_max_request_size = grpc_max_request_size,
    } };
}

pub fn printHelp(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io,
        \\Usage: zico --api-sock <path> [options]
        \\
        \\  -h, --help                        Show help and exit.
        \\  -V, --version                     Show version and exit.
        \\  --api-sock <path>                 gRPC Unix socket path (required for startup).
        \\  --id <id>                         MicroVM instance ID.
        \\  --config-file <path>              JSON configuration file path.
        \\  --grpc-max-request-size <bytes>    Maximum incoming message size (default: 51200).
        \\
        \\API serving, configuration loading and VM startup are not implemented yet.
        \\
    );
}

pub fn printVersion(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io, "zico " ++ options.version ++ "\n");
}
