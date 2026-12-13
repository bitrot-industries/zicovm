const std = @import("std");
const Hypervisor = @import("hypervisor_backend").Hypervisor;

pub fn main() void {
    var hypervisor: Hypervisor = .{};
    std.debug.print("zicovm: selected backend: {s}\n", .{hypervisor.backendName()});
    std.process.exit(1);
}
