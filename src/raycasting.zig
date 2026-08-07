const std = @import("std");
const vector = @import("vector.zig");
const environment = @import("environment.zig");

const Block = environment.Block;
const Map = environment.Map;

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
    side: usize,
    tex_coord: vector.Vec2f,
    block: *Block,

    pub fn init(hit: vector.Vec3f, cell: vector.Vec3i, dist: f32, side: usize, tex_coord: vector.Vec2f, block: *Block) RayResult {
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

        const y: f32 = b: {
            if (ray.dir[1] != 0) {
                break :b @abs(1 / ray.dir[1]);
            } else {
                break :b std.math.inf(f32);
            }
        };

        const z: f32 = c: {
            if (ray.dir[2] != 0) {
                break :c @abs(1 / ray.dir[2]);
            } else {
                break :c std.math.inf(f32);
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
        const y: i32 = b: {
            if (ray.dir[1] > 0) {
                break :b 1;
            } else {
                break :b -1;
            }
        };
        const z: i32 = c: {
            if (ray.dir[2] > 0) {
                break :c 1;
            } else {
                break :c -1;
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

        const y = b: {
            if (dir[1] > 0) {
                break :b (@as(f32, @floatFromInt(cell[1] + 1)) - ray.origin[1]) * step[1];
            } else {
                break :b (ray.origin[1] - @as(f32, @floatFromInt(cell[1]))) * step[1];
            }
        };

        const z = c: {
            if (dir[2] > 0) {
                break :c (@as(f32, @floatFromInt(cell[2] + 1)) - ray.origin[2]) * step[2];
            } else {
                break :c (ray.origin[2] - @as(f32, @floatFromInt(cell[2]))) * step[2];
            }
        };

        break :blk vector.Vec3f{ x, y, z };
    };

    var dist: f32 = 0.0;

    var side: usize = 0;

    while (dist < ray.max_dist) {
        if (dist_3d[0] < dist_3d[1]) {
            if (dist_3d[0] < dist_3d[2]) {
                cell[0] += dir[0];
                dist = dist_3d[0];
                dist_3d[0] += step[0];

                if (dir[0] < 0) {
                    side = 0;
                } else {
                    side = 1;
                }
            } else {
                cell[2] += dir[2];
                dist = dist_3d[2];
                dist_3d[2] += step[2];

                if (dir[2] < 0) {
                    side = 2;
                } else {
                    side = 3;
                }
            }
        } else {
            if (dist_3d[1] < dist_3d[2]) {
                cell[1] += dir[1];
                dist = dist_3d[1];
                dist_3d[1] += step[1];

                if (dir[1] < 0) {
                    side = 4;
                } else {
                    side = 5;
                }
            } else {
                cell[2] += dir[2];
                dist = dist_3d[2];
                dist_3d[2] += step[2];

                if (dir[2] < 0) {
                    side = 2;
                } else {
                    side = 3;
                }
            }
        }

        if (map.getPtr(cell)) |block| {
            const hit = ray.origin + ray.dir * @as(vector.Vec3f, @splat(dist));
            const tex_coord = blk: {
                const x = @as(f32, @floatFromInt(cell[0] + 1)) - hit[0];
                const y = @as(f32, @floatFromInt(cell[1] + 1)) - hit[1];
                const z = @as(f32, @floatFromInt(cell[2] + 1)) - hit[2];

                switch (side) {
                    0, 1 => break :blk vector.Vec2f{ z, y },
                    2, 3 => break :blk vector.Vec2f{ x, y },
                    4, 5 => break :blk vector.Vec2f{ x, z },
                    else => return null,
                }
            };

            const result = RayResult.init(hit, cell, dist, side, tex_coord, block);
            return result;
        }
    }

    return null;
}
