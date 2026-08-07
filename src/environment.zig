const std = @import("std");
const vector = @import("vector.zig");

const Vec3i = vector.Vec3i;

pub const Map = std.AutoHashMapUnmanaged(
    Vec3i,
    Block,
);

pub const Block = struct {
    texture_id: usize,

    pub fn init(texture_id: usize) Block {
        return .{ .texture_id = texture_id };
    }
};
