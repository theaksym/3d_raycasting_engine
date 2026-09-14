const std = @import("std");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");
const vector = @import("vector.zig");

test "test_map" {
    var allocator = std.heap.DebugAllocator(.{}).init;
    const gpa = allocator.allocator();

    var map = try environment.Map.init(gpa, .{ 0, 0, 0 }, 16, 0);
    defer map.deinit(gpa);

    map.set(.{ 5, 0, 0 }, .init(.Dirt));
    std.debug.print("{}\n", .{map.blockAt(.{ 5, 0, 0 }).block_type});
}
