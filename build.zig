const std = @import("std");

pub fn build(b: *std.Build) void {
    const ctx = BuildContext.init(b);

    const arch = ctx.target.result.cpu.arch;
    if (arch != .aarch64 and arch != .x86_64) {
        @panic("zico requires aarch64 or x86_64");
    }

    var tests = TestSteps.init(b);

    // create cli module
    const cli = ctx.createModule("src/cli//root.zig", &.{});
    tests.addModuleTests("cli", cli);

    // create zico module and executable
    const options = b.addOptions();
    options.addOption([]const u8, "version", @import("build.zig.zon").versions.zico);
    const zico = ctx.createModule("src/zico/main.zig", &.{
        .{ .name = "cli", .module = cli },
        .{ .name = "options", .module = options.createModule() },
    });

    ctx.addExecutable(.{
        .name = "zico",
        .module = zico,
        .run = .{
            .name = "run",
            .description = "Run zico VMM",
        },
    });

    tests.addModuleTests("zico", zico);

    // create orchestrator module and executable
    const orchestrator = ctx.createModule("src/orchestrator/main.zig", &.{});

    ctx.addExecutable(.{
        .name = "orchestrator",
        .module = orchestrator,
        .run = .{
            .name = "run-orchestrator",
            .description = "Run the Orchestrator for zico VMMs",
        },
    });

    tests.addModuleTests("orchestrator", orchestrator);
}

const BuildContext = struct {
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,

    fn init(b: *std.Build) BuildContext {
        return .{
            .b = b,
            .target = b.standardTargetOptions(.{}),
            .optimize = b.standardOptimizeOption(.{}),
        };
    }

    fn createModule(
        self: *const BuildContext,
        source: []const u8,
        imports: []const std.Build.Module.Import,
    ) *std.Build.Module {
        return self.b.createModule(.{
            .root_source_file = self.b.path(source),
            .target = self.target,
            .optimize = self.optimize,
            .imports = imports,
        });
    }

    fn addExecutable(
        self: *const BuildContext,
        options: ExecutableOptions,
    ) void {
        const b = self.b;

        const exe = b.addExecutable(.{
            .name = options.name,
            .root_module = options.module,
        });

        b.installArtifact(exe);

        const run = b.addRunArtifact(exe);
        run.addPassthruArgs();

        b.step(
            options.run.name,
            options.run.description,
        ).dependOn(&run.step);
    }
};

const TestSteps = struct {
    run: *std.Build.Step,
    install: *std.Build.Step,
    b: *std.Build,

    fn init(b: *std.Build) TestSteps {
        return .{
            .run = b.step("test", "Run all tests"),
            .install = b.step("test-build", "Build and install tests"),
            .b = b,
        };
    }

    fn addModuleTests(
        self: *const TestSteps,
        name: []const u8,
        module: *std.Build.Module,
    ) void {
        const test_name = self.b.fmt("test-{s}", .{name});

        const tests = self.b.addTest(.{
            .name = test_name,
            .root_module = module,
        });

        const run = self.b.addRunArtifact(tests);

        // register under the shared test step
        self.run.dependOn(&run.step);

        // register an individual test step
        self.b.step(
            test_name,
            self.b.fmt("Run {s} tests", .{name}),
        ).dependOn(&run.step);

        self.install.dependOn(&self.b.addInstallArtifact(tests, .{}).step);
    }
};

const ExecutableOptions = struct {
    name: []const u8,
    module: *std.Build.Module,
    run: struct {
        name: []const u8,
        description: []const u8,
    },
};
