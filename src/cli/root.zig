const std = @import("std");

pub fn parse(
    comptime Schema: type,
    process_args: std.process.Args,
) !ParseResult(Schema) {
    comptime std.debug.assert(Schema != void);

    var args = std.process.Args.Iterator.init(process_args);

    if (!args.skip()) {
        printError("argument list is empty", .{});
        return error.NoArguments;
    }

    if (try parse_action(Schema.Action, args)) |action| {
        return .{ .action = action };
    }

    const arguments = try parse_arguments(Schema.Args, &args);
    if (@hasDecl(Schema, "Validators") and Schema.Args != void) {
        inline for (@typeInfo(Schema.Args).@"struct".field_names) |name| {
            if (@hasDecl(Schema.Validators, name)) {
                const validate = @field(Schema.Validators, name);
                validate(@field(arguments, name)) catch |err| {
                    printError("--{s}: {s}", .{ name, @errorName(err) });
                    return err;
                };
            }
        }
    }
    return .{ .arguments = arguments };
}

fn ParseResult(comptime Schema: type) type {
    return union(enum) { action: Schema.Action, arguments: Schema.Args };
}

fn parse_action(
    comptime Action: type,
    iterator: std.process.Args.Iterator,
) !?Action {
    var args = iterator;
    const arg = args.next() orelse return null;

    switch (@typeInfo(Action)) {
        .@"enum" => |info| {
            inline for (info.field_names) |name| {
                const flag = comptime "--" ++ name;

                if (std.mem.eql(u8, arg, flag)) {
                    if (args.next()) |unexpected| {
                        printError("unexpected argument: '{s}'", .{unexpected});
                        return error.UnexpectedArgument;
                    }

                    return @field(Action, name);
                }
            }
        },
        .@"union" => |info| {
            comptime std.debug.assert(info.tag_type != null);

            inline for (info.field_names, info.field_types) |name, T| {
                const flag = comptime "--" ++ name;

                if (std.mem.eql(u8, arg, flag)) {
                    return @unionInit(
                        Action,
                        name,
                        try parse_arguments(T, &args),
                    );
                }
            }
        },
        else => @compileError("Action must be an enum or tagged union"),
    }

    return null;
}

fn parse_arguments(comptime Args: type, args: *std.process.Args.Iterator) !Args {
    if (Args == void) {
        if (args.next()) |arg| {
            printError("unexpected argument: '{s}'", .{arg});
            return error.UnexpectedArgument;
        }

        return {};
    }

    // If it's a `Command` parse it as such (eventually)
    if (@typeInfo(Args) == .@"union") {
        @compileError("Subcommand parsing is not implemented yet");
    }

    // otherwise it can only be a Struct
    std.debug.assert(@typeInfo(Args) == .@"struct");

    const args_info = @typeInfo(Args).@"struct";

    var counts: std.enums.EnumFieldStruct(std.meta.FieldEnum(Args), u32, 0) = .{};
    var result: Args = undefined;

    next_arg: while (args.next()) |arg| {
        inline for (args_info.field_names, args_info.field_types) |name, T| {
            const flag = comptime "--" ++ name;

            if (std.mem.eql(u8, arg, flag)) {
                @field(counts, name) += 1;

                if (T == bool or T == ?bool) {
                    @field(result, name) = true;
                    continue :next_arg;
                }

                const value = args.next() orelse {
                    printError("{s}: missing value", .{flag});
                    return error.MissingValue;
                };

                if (std.mem.startsWith(u8, value, "--")) {
                    printError("{s}: missing value", .{flag});
                    return error.MissingValue;
                }

                @field(result, name) = try parse_value(T, flag, value);

                continue :next_arg;
            }
        }

        printError("unexpected argument: '{s}'", .{arg});
        return error.UnexpectedArgument;
    }

    inline for (
        args_info.field_names,
        args_info.field_types,
        args_info.field_attrs,
    ) |name, T, attr| {
        const flag = comptime "--" ++ name;

        switch (@field(counts, name)) {
            0 => if (attr.defaultValue(T)) |default| {
                @field(result, name) = default;
            } else {
                printError("{s}: argument is required", .{flag});
                return error.MissingArgument;
            },
            1 => {},
            else => {
                printError("{s}: duplicate argument", .{flag});
                return error.DuplicateArgument;
            },
        }
    }

    return result;
}

fn parse_value(comptime T: type, flag: []const u8, value: [:0]const u8) !T {
    std.debug.assert(std.mem.startsWith(u8, flag, "--"));
    if (value.len == 0) {
        printError("{s}: empty value is not allowed", .{flag});
        return error.MissingValue;
    }

    const V = switch (@typeInfo(T)) {
        .optional => |optional| optional.child,
        else => T,
    };

    if (V == []const u8 or V == [:0]const u8) return value;
    if (@typeInfo(V) == .int) return try parse_value_int(V, flag, value);
    if (@typeInfo(V) == .@"enum") return try parse_value_enum(V, flag, value);

    comptime unreachable;
}

fn parse_value_int(comptime T: type, flag: []const u8, value: [:0]const u8) !T {
    return std.fmt.parseInt(T, value, 10) catch |err| switch (err) {
        error.Overflow => {
            printError("{s}: integer overflow: '{s}'", .{ flag, value });
            return error.IntegerOverflow;
        },
        error.InvalidCharacter => {
            printError("{s}: invalid integer: '{s}'", .{ flag, value });
            return error.InvalidInteger;
        },
    };
}

fn parse_value_enum(comptime E: type, flag: []const u8, value: [:0]const u8) !E {
    comptime std.debug.assert(@typeInfo(E).@"enum".mode == .exhaustive);

    return std.meta.stringToEnum(E, value) orelse
        {
            printError("{s}: invalid value: '{s}'", .{ flag, value });
            return error.InvalidValue;
        };
}

fn printError(comptime message: []const u8, args: anytype) void {
    std.debug.print("error: " ++ message ++ "\n", args);
}

test "parse named argument" {
    const CLI = struct {
        pub const Action = enum {};

        pub const Args = struct {
            port: u16,
            port_location: []const u8,
            award: bool = false,
        };
    };

    const process_args: std.process.Args = .{ .vector = &.{
        "app",
        "--port",
        "8080",
        "--port_location",
        "backwards",
        "--award",
    } };

    const result = (try parse(CLI, process_args)).arguments;

    try std.testing.expectEqual(@as(u16, 8080), result.port);
    try std.testing.expectEqualStrings("backwards", result.port_location);
    try std.testing.expectEqual(true, result.award);
}

test "parse default and omitted optional arguments" {
    const CLI = struct {
        pub const Action = enum {};

        pub const Args = struct {
            port: u16 = 8080,
            config: ?[]const u8 = null,
            verbose: bool = false,
        };
    };

    const result = (try parse(CLI, .{
        .vector = &.{"app"},
    })).arguments;

    try std.testing.expectEqual(@as(u16, 8080), result.port);
    try std.testing.expectEqual(@as(?[]const u8, null), result.config);
    try std.testing.expectEqual(false, result.verbose);
}

test "parse supplied optional and enum arguments" {
    const Mode = enum {
        development,
        production,
    };

    const CLI = struct {
        pub const Action = enum {};

        pub const Args = struct {
            port: ?u16 = null,
            mode: Mode,
        };
    };

    const result = (try parse(CLI, .{
        .vector = &.{
            "app",
            "--mode",
            "production",
            "--port",
            "8080",
        },
    })).arguments;

    try std.testing.expectEqual(@as(?u16, 8080), result.port);
    try std.testing.expectEqual(Mode.production, result.mode);
}

test "parse enum action without required arguments" {
    const CLI = struct {
        pub const Action = enum {
            help,
            version,
        };

        pub const Args = struct {
            port: u16,
        };
    };

    const result = try parse(CLI, .{
        .vector = &.{ "app", "--help" },
    });

    try std.testing.expectEqual(CLI.Action.help, result.action);
}

test "parse union action with arguments" {
    const CLI = struct {
        pub const Action = union(enum) {
            help: void,
            version: struct {
                verbose: bool = false,
            },
        };

        pub const Args = struct {
            port: u16,
        };
    };

    const result = try parse(CLI, .{
        .vector = &.{ "app", "--version", "--verbose" },
    });

    try std.testing.expectEqual(true, result.action.version.verbose);
}

test "schema validators check supplied values and defaults but skip actions" {
    const CLI = struct {
        pub const Action = enum { help };

        pub const Args = struct {
            limit: usize = 0,
        };

        pub const Validators = struct {
            pub fn limit(value: usize) error{ExpectedPositiveInteger}!void {
                if (value == 0) return error.ExpectedPositiveInteger;
            }
        };
    };

    const valid = try parse(CLI, .{ .vector = &.{ "app", "--limit", "51200" } });
    try std.testing.expectEqual(@as(usize, 51200), valid.arguments.limit);

    try std.testing.expectError(error.ExpectedPositiveInteger, parse(CLI, .{
        .vector = &.{ "app", "--limit", "0" },
    }));
    try std.testing.expectError(error.ExpectedPositiveInteger, parse(CLI, .{
        .vector = &.{"app"},
    }));

    const help = try parse(CLI, .{ .vector = &.{ "app", "--help" } });
    try std.testing.expectEqual(CLI.Action.help, help.action);
}
