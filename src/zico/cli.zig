const std = @import("std");
const clap = @import("clap");
const options = @import("options");

pub const RunOptions = struct {
    api_sock: ?[]const u8 = null,
    config_file: ?[]const u8 = null,
};

pub const Command = union(enum) {
    run: RunOptions,
    help,
    version,
};

const params = clap.parseParamsComptime(
    \\-h, --help           Show help and exit.
    \\-V, --version        Show version and exit.
    \\--api-sock <path>    Unix socket path.
    \\--config-file <path> Configuration file path.
);

const parsers = .{
    .path = parsePath,
};

pub fn parse(init: std.process.Init) !Command {
    var diagnostic: clap.Diagnostic = .{};

    const result = clap.parse(
        clap.Help,
        &params,
        parsers,
        init.minimal.args,
        .{
            .allocator = init.arena.allocator(),
            .diagnostic = &diagnostic,
        },
    ) catch |err| {
        if (err == error.OutOfMemory) return err;

        try diagnostic.reportToFile(init.io, .stderr(), err);
        return error.InvalidArguments;
    };

    if (result.args.help != 0) return .help;
    if (result.args.version != 0) return .version;

    return .{
        .run = .{
            .api_sock = result.args.@"api-sock",
            .config_file = result.args.@"config-file",
        },
    };
}

fn parsePath(value: []const u8) error{EmptyPath}![]const u8 {
    if (value.len == 0) return error.EmptyPath;
    return value;
}

pub fn printHelp(io: std.Io) !void {
    var buffer: [512]u8 = undefined;
    var output: std.Io.File.Writer = .init(.stdout(), io, &buffer);

    try output.interface.writeAll("Usage: zico ");
    try clap.usage(&output.interface, clap.Help, &params);
    try output.interface.writeAll("\n\n");
    try clap.help(&output.interface, clap.Help, &params, .{});
    try output.interface.flush();
}

pub fn printVersion(io: std.Io) !void {
    var buffer: [128]u8 = undefined;
    var output: std.Io.File.Writer = .init(.stdout(), io, &buffer);

    try output.interface.print("zico {s}\n", .{options.version});
    try output.interface.flush();
}
