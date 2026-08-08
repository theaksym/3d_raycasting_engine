const std = @import("std");
const vector = @import("vector.zig");
const environment = @import("environment.zig");

const Map = environment.Map;
const Block = environment.Block;
const Side = environment.Side;

pub const RayData = struct {
    origin: vector.Vec3f,
    dir: vector.Vec3f,
    max_dist: f32,

    pub fn init(origin: vector.Vec3f, dir: vector.Vec3f, max_dist: f32) RayData {
        return .{
            .origin = origin,
            .dir = dir,
            .max_dist = max_dist,
        };
    }
};

pub const RayResult = struct {
    hit: vector.Vec3f,
    cell: vector.Vec3i,
    dist: f32,
    side: Side,
    tex_coord: vector.Vec2f,
    block: *Block,

    pub fn init(hit: vector.Vec3f, cell: vector.Vec3i, dist: f32, side: Side, tex_coord: vector.Vec2f, block: *Block) RayResult {
        return .{
            .hit = hit,
            .cell = cell,
            .dist = dist,
            .side = side,
            .tex_coord = tex_coord,
            .block = block,
        };
    }
};

pub fn cast_ray(ray: RayData, map: *Map) ?RayResult {
    const step = blk: {
        const x: f32 = a: {
            if (ray.dir[0] != 0) {
                break :a @abs(1 / ray.dir[0]);
            } else {
                break :a std.math.inf(f32);
            }
        };

        const y: f32 = a: {
            if (ray.dir[1] != 0) {
                break :a @abs(1 / ray.dir[1]);
            } else {
                break :a std.math.inf(f32);
            }
        };

        const z: f32 = a: {
            if (ray.dir[2] != 0) {
                break :a @abs(1 / ray.dir[2]);
            } else {
                break :a std.math.inf(f32);
            }
        };

        break :blk vector.Vec3f{ x, y, z };
    };

    const dir = blk: {
        const x: i32 = a: {
            if (ray.dir[0] > 0) {
                break :a 1;
            } else {
                break :a -1;
            }
        };
        const y: i32 = a: {
            if (ray.dir[1] > 0) {
                break :a 1;
            } else {
                break :a -1;
            }
        };
        const z: i32 = a: {
            if (ray.dir[2] > 0) {
                break :a 1;
            } else {
                break :a -1;
            }
        };

        break :blk vector.Vec3i{ x, y, z };
    };

    var cell: vector.Vec3i = @floor(ray.origin);

    var dist_3d = blk: {
        const x = a: {
            if (dir[0] > 0) {
                break :a (@as(f32, @floatFromInt(cell[0] + 1)) - ray.origin[0]) * step[0];
            } else {
                break :a (ray.origin[0] - @as(f32, @floatFromInt(cell[0]))) * step[0];
            }
        };

        const y = a: {
            if (dir[1] > 0) {
                break :a (@as(f32, @floatFromInt(cell[1] + 1)) - ray.origin[1]) * step[1];
            } else {
                break :a (ray.origin[1] - @as(f32, @floatFromInt(cell[1]))) * step[1];
            }
        };

        const z = a: {
            if (dir[2] > 0) {
                break :a (@as(f32, @floatFromInt(cell[2] + 1)) - ray.origin[2]) * step[2];
            } else {
                break :a (ray.origin[2] - @as(f32, @floatFromInt(cell[2]))) * step[2];
            }
        };

        break :blk vector.Vec3f{ x, y, z };
    };

    var dist: f32 = 0.0;

    var side = Side.Right;

    while (dist < ray.max_dist) {
        if (dist_3d[0] < dist_3d[1]) {
            if (dist_3d[0] < dist_3d[2]) {
                cell[0] += dir[0];
                dist = dist_3d[0];
                dist_3d[0] += step[0];

                if (dir[0] > 0) {
                    side = .Left;
                } else {
                    side = .Right;
                }
            } else {
                cell[2] += dir[2];
                dist = dist_3d[2];
                dist_3d[2] += step[2];

                if (dir[2] > 0) {
                    side = .Back;
                } else {
                    side = .Front;
                }
            }
        } else {
            if (dist_3d[1] < dist_3d[2]) {
                cell[1] += dir[1];
                dist = dist_3d[1];
                dist_3d[1] += step[1];

                if (dir[1] > 0) {
                    side = .Bottom;
                } else {
                    side = .Top;
                }
            } else {
                cell[2] += dir[2];
                dist = dist_3d[2];
                dist_3d[2] += step[2];

                if (dir[2] > 0) {
                    side = .Back;
                } else {
                    side = .Front;
                }
            }
        }

        if (map.getPtr(cell)) |block| {
            const hit = ray.origin + ray.dir * @as(vector.Vec3f, @splat(dist));

            const tex_coord = blk: {
                const x = @as(f32, @floatFromInt(cell[0] + 1)) - hit[0];
                const y = @as(f32, @floatFromInt(cell[1] + 1)) - hit[1];
                const z = @as(f32, @floatFromInt(cell[2] + 1)) - hit[2];

                // switch (side) {
                //     .Left, .Right => break :blk vector.Vec2f{ z, y },
                //     .Back, .Front => break :blk vector.Vec2f{ x, y },
                //     .Bottom, .Top => break :blk vector.Vec2f{ x, z },
                // }

                switch (side) {
                    .Left => break :blk vector.Vec2f{ 1 - z, y },
                    .Right => break :blk vector.Vec2f{ z, y },
                    .Back => break :blk vector.Vec2f{ x, y },
                    .Front => break :blk vector.Vec2f{ 1 - x, y },
                    .Bottom => break :blk vector.Vec2f{ 1 - x, z },
                    .Top => break :blk vector.Vec2f{ x, z },
                }
            };

            const result = RayResult.init(hit, cell, dist, side, tex_coord, block);
            return result;
        }
    }

    return null;
}
