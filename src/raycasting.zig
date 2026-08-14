const std = @import("std");
const vector = @import("vector.zig");
const environment = @import("environment.zig");

const Allocator = std.mem.Allocator;
const Map = environment.Map;
const TestMap = environment.TestMap;
const Block = environment.Block;
const Side = environment.Side;
const Vec3f = vector.Vec3f;
const Vec2f = vector.Vec2f;
const Vec3i = vector.Vec3i;
const Vec2i = vector.Vec2i;

pub const RayData = struct {
    origin: Vec3f,
    dir: Vec3f,
    max_dist: f32,

    pub fn init(origin: Vec3f, dir: Vec3f, max_dist: f32) RayData {
        return .{
            .origin = origin,
            .dir = dir,
            .max_dist = max_dist,
        };
    }
};

pub const RayResult = struct {
    hit: Vec3f,
    hit_fract: Vec3f,
    cell: Vec3i,
    dist: f32,
    world_side: Side,
    tex_coord: Vec2f,
    block: *Block,

    pub fn init(hit: Vec3f, hit_fract: Vec3f, cell: Vec3i, dist: f32, world_side: Side, tex_coord: Vec2f, block: *Block) RayResult {
        return .{
            .hit = hit,
            .hit_fract = hit_fract,
            .cell = cell,
            .dist = dist,
            .world_side = world_side,
            .tex_coord = tex_coord,
            .block = block,
        };
    }
};

pub fn cast_ray(ray: RayData, map: *TestMap) ?RayResult {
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

        break :blk Vec3f{ x, y, z };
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

        break :blk Vec3i{ x, y, z };
    };

    var cell: Vec3i = @floor(ray.origin);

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

        break :blk Vec3f{ x, y, z };
    };

    var dist: f32 = 0.0;

    var world_side = Side.Right;

    while (dist < ray.max_dist) {
        if (dist_3d[0] < dist_3d[1]) {
            if (dist_3d[0] < dist_3d[2]) {
                cell[0] += dir[0];
                dist = dist_3d[0];
                dist_3d[0] += step[0];

                if (dir[0] > 0) {
                    world_side = .Left;
                } else {
                    world_side = .Right;
                }
            } else {
                cell[2] += dir[2];
                dist = dist_3d[2];
                dist_3d[2] += step[2];

                if (dir[2] > 0) {
                    world_side = .Back;
                } else {
                    world_side = .Front;
                }
            }
        } else {
            if (dist_3d[1] < dist_3d[2]) {
                cell[1] += dir[1];
                dist = dist_3d[1];
                dist_3d[1] += step[1];

                if (dir[1] > 0) {
                    world_side = .Bottom;
                } else {
                    world_side = .Top;
                }
            } else {
                cell[2] += dir[2];
                dist = dist_3d[2];
                dist_3d[2] += step[2];

                if (dir[2] > 0) {
                    world_side = .Back;
                } else {
                    world_side = .Front;
                }
            }
        }

        const block = map.blockAtNoAlloc(cell) orelse return null;

        if (block.block_type != .Empty) {
            const hit = ray.origin + ray.dir * @as(vector.Vec3f, @splat(dist));

            const hit_fract = Vec3f{ @as(f32, @floatFromInt(cell[0] + 1)) - hit[0], @as(f32, @floatFromInt(cell[1] + 1)) - hit[1], @as(f32, @floatFromInt(cell[2] + 1)) - hit[2] };

            const tex_coord = switch (world_side) {
                .Left => Vec2f{ 1 - hit_fract[2], hit_fract[1] },
                .Right => Vec2f{ hit_fract[2], hit_fract[1] },
                .Back => Vec2f{ hit_fract[0], hit_fract[1] },
                .Front => Vec2f{ 1 - hit_fract[0], hit_fract[1] },
                .Bottom => Vec2f{ 1 - hit_fract[0], hit_fract[2] },
                .Top => Vec2f{ hit_fract[0], hit_fract[2] },
            };

            // id like to soon implement block rotation
            // so they wouldnt always face up, but could be sideways etc
            // my last attempt was switch'ing to get the side and tex coord right
            // but it failed
            // i think about just rotating the whole raycast result to get the local data

            const result = RayResult.init(hit, hit_fract, cell, dist, world_side, tex_coord, block);
            return result;
        }
    }

    return null;
}
