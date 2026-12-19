const std = @import("std");
const clap = @import("clap");
const options = @import("options");

pub const HelpTopic = enum { general, run };

pub const RunOptions = struct {
    api_sock: ?[]const u8 = null,
    config_file: ?[]const u8 = null,
};
pub const Command = union(enum) {
    run: RunOptions,
    help: HelpTopic,
    version,
};
const CommandName = enum { run };
const GlobalFlags = struct {
    help: bool = false,
    version: bool = false,
};
const Allocators = struct {
    scratch: std.mem.Allocator,
    result_arena: *std.heap.ArenaAllocator,
};
const Diagnostic = struct {
    clap_diag: clap.Diagnostic = .{},
    unknown_command: ?[]const u8 = null,
};
const parsers = .{
    .command = clap.parsers.string,
    .path = parsePath,
};

const help_params = clap.parseParamsComptime(
    \\-h, --help  Show this help and exit.
);
const params = help_params ++ clap.parseParamsComptime(
    \\-V, --version  Show the version and exit.
    \\<command>  Command to execute: run.
);
const run_params = help_params ++ clap.parseParamsComptime(
    \\--api-sock <path>  Unix socket file path, e.g. /tmp/zicovm.sock (server not implemented yet).
    \\--config-file <path>  Configuration file path, e.g. vm.json (loading not implemented yet).
);

pub fn parse(init: std.process.Init) !Command {
    var iterator = try init.minimal.args.iterateAllocator(init.gpa);
    defer iterator.deinit();
    _ = iterator.next();

    var diagnostic: Diagnostic = .{};
    return parseArgs(&iterator, .{
        .scratch = init.gpa,
        .result_arena = init.arena,
    }, &diagnostic) catch |err| {
        switch (err) {
            error.UnknownCommand, error.EmptyPath => {
                var buffer: [256]u8 = undefined;
                var output: std.Io.File.Writer = .init(.stderr(), init.io, &buffer);
                if (err == error.UnknownCommand) {
                    try output.interface.print("Unknown command '{s}'. Expected: run. Use --help for usage.\n", .{diagnostic.unknown_command.?});
                } else {
                    try output.interface.writeAll("Path must not be empty.\n");
                }
                try output.interface.flush();
            },
            error.InvalidArgument, error.MissingValue, error.DoesntTakeValue => try diagnostic.clap_diag.reportToFile(init.io, .stderr(), err),
            else => return err,
        }
        return error.InvalidArguments;
    };
}

fn parseArgs(iterator: anytype, allocators: Allocators, diagnostic: *Diagnostic) !Command {
    var args = try clap.parseEx(clap.Help, &params, parsers, iterator, .{
        .allocator = allocators.scratch,
        .diagnostic = &diagnostic.clap_diag,
        .terminating_positional = 0,
    });
    defer args.deinit();

    const global: GlobalFlags = .{
        .help = args.args.help != 0,
        .version = args.args.version != 0,
    };
    if (args.positionals[0]) |name| {
        const command = std.meta.stringToEnum(CommandName, name) orelse {
            diagnostic.unknown_command = try allocators.result_arena.allocator().dupe(u8, name);
            return error.UnknownCommand;
        };
        return switch (command) {
            .run => parseRun(iterator, allocators, diagnostic, global),
        };
    }

    if (global.help) return .{ .help = .general };
    if (global.version) return .version;
    return .{ .help = .general };
}

fn parseRun(
    iterator: anytype,
    allocators: Allocators,
    diagnostic: *Diagnostic,
    global: GlobalFlags,
) !Command {
    var arguments: std.ArrayList([]const u8) = .empty;
    defer arguments.deinit(allocators.scratch);
    var help_requested = global.help;
    var pending_value: ?[]const u8 = null;
    while (iterator.next()) |argument| {
        const is_help = std.mem.eql(u8, argument, "--help") or std.mem.eql(u8, argument, "-h");
        if (pending_value) |name| {
            if (argument.len > 1 and argument[0] == '-' and !is_help) {
                diagnostic.clap_diag = .{ .name = .{ .long = name } };
                return error.MissingValue;
            }
            pending_value = null;
        } else if (std.mem.startsWith(u8, argument, "--")) {
            for (run_params) |param| {
                if (param.takes_value == .none) continue;
                const name = param.names.long orelse continue;
                if (std.mem.eql(u8, argument[2..], name)) pending_value = name;
            }
        }
        try arguments.append(allocators.scratch, argument);
        help_requested = help_requested or is_help;
    }
    var run_iterator: clap.args.SliceIterator = .{ .args = arguments.items };
    var args = try clap.parseEx(clap.Help, &run_params, parsers, &run_iterator, .{
        .allocator = allocators.scratch,
        .diagnostic = &diagnostic.clap_diag,
    });
    defer args.deinit();

    if (help_requested or args.args.help != 0) return .{ .help = .run };
    if (global.version) return .version;
    return .{
        .run = .{
            .api_sock = try dupeOptional(allocators.result_arena.allocator(), args.args.@"api-sock"),
            .config_file = try dupeOptional(allocators.result_arena.allocator(), args.args.@"config-file"),
        },
    };
}

fn parsePath(value: []const u8) error{EmptyPath}![]const u8 {
    if (value.len == 0) return error.EmptyPath;
    return value;
}

fn dupeOptional(allocator: std.mem.Allocator, value: ?[]const u8) std.mem.Allocator.Error!?[]const u8 {
    return if (value) |bytes| try allocator.dupe(u8, bytes) else null;
}

pub fn printHelp(io: std.Io, topic: HelpTopic) !void {
    const selected_params: []const clap.Param(clap.Help) = switch (topic) {
        .general => &params,
        .run => &run_params,
    };
    const usage = switch (topic) {
        .general => "Usage: zicovm ",
        .run => "Usage: zicovm run ",
    };
    var buffer: [512]u8 = undefined;
    var output: std.Io.File.Writer = .init(.stdout(), io, &buffer);
    try output.interface.writeAll(usage);
    try clap.usage(&output.interface, clap.Help, selected_params);
    try output.interface.writeAll("\n\n");
    try clap.help(&output.interface, clap.Help, selected_params, .{});
    try output.interface.flush();
}

pub fn printVersion(io: std.Io) !void {
    var buffer: [128]u8 = undefined;
    var output: std.Io.File.Writer = .init(.stdout(), io, &buffer);
    try output.interface.print("zicovm {s}\n", .{options.version});
    try output.interface.flush();
}
