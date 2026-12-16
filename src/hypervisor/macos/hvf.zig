pub const Hypervisor = struct {
    pub fn backendName(_: *Hypervisor) []const u8 {
        return "HVF";
    }
};
