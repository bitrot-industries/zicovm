const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const platform = selectPlatform(target.result);
    const optimize = b.standardOptimizeOption(.{});
    const tests = TestSteps.init(b);

    const hypervisor = createHypervisor(b, target, optimize, tests, platform);

    const clap = b.dependency("clap", .{
        .target = target,
        .optimize = optimize,
    });
    const options = b.addOptions();
    options.addOption([]const u8, "version", @import("build.zig.zon").version);

    const imports = [_]std.Build.Module.Import{
        .{ .name = "hypervisor", .module = hypervisor },
        .{ .name = "clap", .module = clap.module("clap") },
        .{ .name = "options", .module = options.createModule() },
    };

    const exe = addApp(b, target, optimize, &imports);

    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();

    b.step("run", "Run zicovm").dependOn(&run.step);
}

const Platform = struct {
    source: []const u8,
    header: []const u8,
};

const TestSteps = struct {
    run: *std.Build.Step,
    install: *std.Build.Step,

    fn init(b: *std.Build) TestSteps {
        return .{
            .run = b.step("test", "Run all tests"),
            .install = b.step("test-build", "Build and install tests"),
        };
    }
};

fn selectPlatform(target: std.Target) Platform {
    const arch = target.cpu.arch;

    switch (target.os.tag) {
        .linux => {
            if (arch != .aarch64 and arch != .x86_64)
                @panic("Linux requires aarch64 or x86_64");

            return .{
                .source = "src/hypervisor/linux/kvm.zig",
                .header = "src/hypervisor/linux/linux.h",
            };
        },
        .macos => {
            if (arch != .aarch64 and arch != .x86_64)
                @panic("macOS requires aarch64 or x86_64");

            return .{
                .source = "src/hypervisor/macos/hvf.zig",
                .header = "src/hypervisor/macos/apple.h",
            };
        },
        else => @panic("Unsupported operating system"),
    }
}

fn createHypervisor(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    tests: TestSteps,
    platform: Platform,
) *std.Build.Module {
    const types = b.createModule(.{
        .root_source_file = b.path("src/hypervisor/types.zig"),
        .target = target,
        .optimize = optimize,
    });

    const bindings = b.addTranslateC(.{
        .root_source_file = b.path(platform.header),
        .target = target,
        .optimize = optimize,
        .link_libc = false,
    }).createModule();

    const imports = [_]std.Build.Module.Import{
        .{ .name = "abi", .module = bindings },
        .{ .name = "types", .module = types },
    };

    const hypervisor = b.createModule(.{
        .root_source_file = b.path(platform.source),
        .target = target,
        .optimize = optimize,
        .imports = &imports,
    });

    addTest(b, tests, "hypervisor", hypervisor);
    addTest(b, tests, "hypervisor-types", types);

    return hypervisor;
}

fn addApp(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    imports: []const std.Build.Module.Import,
) *std.Build.Step.Compile {
    const app = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });

    const exe = b.addExecutable(.{
        .name = "zicovm",
        .root_module = app,
    });

    b.installArtifact(exe);

    return exe;
}

fn addTest(
    b: *std.Build,
    steps: TestSteps,
    name: []const u8,
    module: *std.Build.Module,
) void {
    const tests = b.addTest(.{
        .name = name,
        .root_module = module,
    });

    steps.run.dependOn(&b.addRunArtifact(tests).step);
    steps.install.dependOn(&b.addInstallArtifact(tests, .{}).step);
}
