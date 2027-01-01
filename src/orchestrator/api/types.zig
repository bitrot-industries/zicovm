pub const VmId = []const u8;
pub const VmState = enum { created, running, paused, stopped };

pub const CreateVmRequest = struct {
    vcpu_count: u32,
    memory_mib: u64,
};

pub const VmIdRequest = struct { id: VmId };

pub const VmResponse = struct {
    id: VmId,
    vcpu_count: u32,
    memory_mib: u64,
    state: VmState,
};

pub const ListVmsResponse = struct { vms: []const VmResponse };

pub const Operation = enum {
    create_vm,
    list_vms,
    get_vm,
    pause_vm,
    resume_vm,
    delete_vm,

    pub fn Request(comptime op: Operation) type {
        return switch (op) {
            .create_vm => CreateVmRequest,
            .list_vms => void,
            .get_vm, .pause_vm, .resume_vm, .delete_vm => VmIdRequest,
        };
    }

    pub fn Response(comptime op: Operation) type {
        return switch (op) {
            .create_vm, .get_vm, .pause_vm, .resume_vm => VmResponse,
            .list_vms => ListVmsResponse,
            .delete_vm => void,
        };
    }
};
