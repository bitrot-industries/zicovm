const std = @import("std");
const options = @import("options");

pub const RunOptions = struct {
    api_sock: ?[]const u8 = null,
    config_file: ?[]const u8 = null,
};

pub const Action = union(enum) {
    run: RunOptions,
    help,
    version,
};

pub const ParseError = error{ UnknownArgument, DuplicateOption, MissingPath, EmptyPath };

pub const Diagnostic = struct {
    argument: []const u8 = "",

    pub fn report(self: Diagnostic, io: std.Io, err: ParseError) !void {
        const message = switch (err) {
            error.UnknownArgument => "unknown argument; use --help for usage",
            error.DuplicateOption => "option supplied more than once",
            error.MissingPath => "requires a path",
            error.EmptyPath => "requires a non-empty path",
        };
        var buffer: [256]u8 = undefined;
        var output: std.Io.File.Writer = .init(.stderr(), io, &buffer);
        try output.interface.print("{s}: {s}\n", .{ self.argument, message });
        try output.interface.flush();
    }
};

pub fn parse(args: []const []const u8, diagnostic: *Diagnostic) ParseError!Action {
    var run: RunOptions = .{};
    var help = false;
    var version = false;
    var index: usize = 0;
    while (index < args.len) : (index += 1) {
        const argument = args[index];
        if (std.mem.eql(u8, argument, "--help") or std.mem.eql(u8, argument, "-h")) {
            help = true;
            continue;
        }
        if (std.mem.eql(u8, argument, "--version") or std.mem.eql(u8, argument, "-V")) {
            version = true;
            continue;
        }

        const separator = std.mem.indexOfScalar(u8, argument, '=');
        const name = argument[0 .. separator orelse argument.len];
        diagnostic.argument = argument;
        const destination = if (std.mem.eql(u8, name, "--api-sock"))
            &run.api_sock
        else if (std.mem.eql(u8, name, "--config-file"))
            &run.config_file
        else
            return error.UnknownArgument;

        diagnostic.argument = name;
        if (destination.* != null) return error.DuplicateOption;

        const value = if (separator) |offset|
            argument[offset + 1 ..]
        else value: {
            index += 1;
            if (index == args.len) return error.MissingPath;
            const next = args[index];
            if (next.len > 1 and next[0] == '-') return error.MissingPath;
            break :value next;
        };

        if (value.len == 0) return error.EmptyPath;
        destination.* = value;
    }
    if (help) return .help;
    if (version) return .version;
    return .{ .run = run };
}

pub fn printHelp(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io,
        \\Usage: zico [options]
        \\
        \\  -h, --help            Show help and exit.
        \\  -V, --version         Show version and exit.
        \\  --api-sock <path>     Unix socket path (server not implemented yet).
        \\  --config-file <path>  Configuration file path (loading not implemented yet).
        \\
    );
}

pub fn printVersion(io: std.Io) !void {
    try std.Io.File.stdout().writeStreamingAll(io, "zico " ++ options.version ++ "\n");
}
