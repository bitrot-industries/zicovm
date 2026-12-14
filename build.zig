const std = @import("std");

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

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const platform = selectPlatform(target.result);
    const optimize = b.standardOptimizeOption(.{});
    const tests = TestSteps.init(b);

    const hypervisor = createHypervisor(b, target, optimize, tests, platform);

    const imports = [_]std.Build.Module.Import{
        .{ .name = "hypervisor", .module = hypervisor },
    };

    const exe = addApp(b, target, optimize, &imports);

    addRunStep(b, exe);
}

fn selectPlatform(target: std.Target) Platform {
    const arch = target.cpu.arch;

    return switch (target.os.tag) {
        .linux => if (arch == .x86_64)
            .{
                .source = "src/hypervisor/linux/kvm.zig",
                .header = "src/hypervisor/linux/linux.h",
            }
        else
            @panic("Linux requires x86_64"),

        .macos => if (arch == .aarch64 or arch == .x86_64)
            .{
                .source = "src/hypervisor/macos/hvf.zig",
                .header = "src/hypervisor/macos/apple.h",
            }
        else
            @panic("macOS requires aarch64 or x86_64"),

        else => @panic("Unsupported operating system"),
    };
}

fn createHypervisor(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    tests: TestSteps,
    platform: Platform,
) *std.Build.Module {
    const types = createModule(
        b,
        "src/hypervisor/types.zig",
        target,
        optimize,
        &.{},
    );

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

    const hypervisor = createModule(
        b,
        platform.source,
        target,
        optimize,
        &imports,
    );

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
    const app = createModule(
        b,
        "src/main.zig",
        target,
        optimize,
        imports,
    );

    const exe = b.addExecutable(.{
        .name = "zicovm",
        .root_module = app,
    });

    b.installArtifact(exe);

    return exe;
}

fn createModule(
    b: *std.Build,
    source: []const u8,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    imports: []const std.Build.Module.Import,
) *std.Build.Module {
    return b.createModule(.{
        .root_source_file = b.path(source),
        .target = target,
        .optimize = optimize,
        .imports = imports,
    });
}

fn addRunStep(
    b: *std.Build,
    exe: *std.Build.Step.Compile,
) void {
    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();

    b.step("run", "Run zicroVM").dependOn(&run.step);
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
