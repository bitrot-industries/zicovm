const std = @import("std");
pub const types = @import("types.zig");

pub const Endpoint = struct {
    method: std.http.Method,
    path: []const u8,
    operation: types.Operation,
    status: std.http.Status = .ok,
};

pub const endpoints = [_]Endpoint{
    .{
        .method = .POST,
        .path = "/vms",
        .operation = .create_vm,
        .status = .created,
    },
    .{
        .method = .GET,
        .path = "/vms",
        .operation = .list_vms,
    },
    .{
        .method = .GET,
        .path = "/vms/{id}",
        .operation = .get_vm,
    },
    .{
        .method = .POST,
        .path = "/vms/{id}/pause",
        .operation = .pause_vm,
    },
    .{
        .method = .POST,
        .path = "/vms/{id}/resume",
        .operation = .resume_vm,
    },
    .{
        .method = .DELETE,
        .path = "/vms/{id}",
        .operation = .delete_vm,
        .status = .no_content,
    },
};
