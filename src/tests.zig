const std = @import("std");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");
const vector = @import("vector.zig");

test "test_map" {
    var allocator = std.heap.DebugAllocator(.{}).init;
    const gpa = allocator.allocator();

    var map = try environment.Map.init(gpa, 16);
    defer map.deinit(gpa);

    map.set(.{ 12, 0, 0 }, .init(.Dirt));

    const data = raycasting.RayData.init(.{ 0.1, 0.1, 0.1 }, vector.normalize(.{ 1, 0, 0 }), 100.0);

    if (raycasting.castRayNew(data, &map)) |result| {
        // if (raycasting.castRayOld(data, &map)) |result| {
        std.debug.print("\nfinal: {}\n", .{result.hit});
        std.debug.print("cell: {}\n", .{result.cell});
        std.debug.print("dist: {}\n", .{result.dist});
        std.debug.print("fract: {}\n", .{result.hit_fract});
    }

    // const io = std.testing.io;
    // const clock = std.Io.Clock.awake;
    // var old = clock.now(io).toMilliseconds();

    // for (0..400000) |_|
    //     _ = raycasting.castRayOld(data, &map);

    // var new = clock.now(io).toMilliseconds();
    // std.debug.print("old duration: {}\n", .{new - old});

    // old = clock.now(io).toMilliseconds();

    // for (0..400000) |_|
    //     _ = raycasting.castRayNew(data, &map);

    // new = clock.now(io).toMilliseconds();
    // std.debug.print("new duration: {}\n", .{new - old});
}
