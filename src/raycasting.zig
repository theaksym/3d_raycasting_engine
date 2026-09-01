const std = @import("std");
const vector = @import("vector.zig");
const environment = @import("environment.zig");

const Allocator = std.mem.Allocator;
const Map = environment.Map;
const Chunk = environment.Chunk;
const Block = environment.Block;
const Side = environment.Side;
const Vec2f = vector.Vec2f;
const Vec3f = vector.Vec3f;
const Vec2i = vector.Vec2i;
const Vec3i = vector.Vec3i;
const Vec2u = vector.Vec2u;
const Vec3u = vector.Vec3u;

const inf = std.math.inf;
const isInf = std.math.isInf;

pub const RayData = struct {
    const Self = @This();

    origin: Vec3f,
    dir: Vec3f,
    max_dist: f32,

    pub fn init(origin: Vec3f, dir: Vec3f, max_dist: f32) Self {
        return .{
            .origin = origin,
            .dir = dir,
            .max_dist = max_dist,
        };
    }
};

pub const RayResult = struct {
    const Self = @This();

    hit: Vec3f,
    hit_fract: Vec3f,
    cell: Vec3i,
    dist: f32,
    world_side: Side,
    tex_coord: Vec2f,
    block: *Block,

    pub fn init(hit: Vec3f, hit_fract: Vec3f, cell: Vec3i, dist: f32, world_side: Side, tex_coord: Vec2f, block: *Block) Self {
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

pub fn castRayNew(data: RayData, map: *Map) ?RayResult {
    var current_chunk = &map.chunk;
    var inner_size_i: Vec3i = @intCast(current_chunk.getSize() / vector.two_3u);
    var inner_size_f: Vec3f = @floatFromInt(inner_size_i);
    var at_lowest = false;

    const step = blk: {
        const x: f32 = a: {
            if (data.dir[0] != 0)
                break :a @abs(1 / data.dir[0]);

            break :a inf(f32);
        };

        const y: f32 = a: {
            if (data.dir[1] != 0)
                break :a @abs(1 / data.dir[1]);

            break :a inf(f32);
        };

        const z: f32 = a: {
            if (data.dir[2] != 0)
                break :a @abs(1 / data.dir[2]);

            break :a inf(f32);
        };

        break :blk Vec3f{ x, y, z };
    };

    const dir = blk: {
        const x: i32 = a: {
            if (data.dir[0] > 0)
                break :a 1;

            break :a -1;
        };

        const y: i32 = a: {
            if (data.dir[1] > 0)
                break :a 1;

            break :a -1;
        };

        const z: i32 = a: {
            if (data.dir[2] > 0)
                break :a 1;

            break :a -1;
        };

        break :blk Vec3i{ x, y, z };
    };

    var hit_f = data.origin;
    var hit_i: Vec3i = @floor(hit_f);

    var cell_i = inner_size_i * @divTrunc(hit_i, inner_size_i);

    if (!map.inBounds(hit_i) or !map.inBounds(cell_i))
        return null;

    var hit_u: Vec3u = @intCast(hit_i);

    var cell_u: Vec3u = @intCast(cell_i);

    if (!at_lowest) {
        for (0..current_chunk.max_depth) |_| {
            const inner = current_chunk.at(hit_u);

            if (inner.empty or inner.leaf)
                break;

            current_chunk = inner;
            inner_size_i = @intCast(current_chunk.getSize() / vector.two_3u);
            inner_size_f = @floatFromInt(inner_size_i);

            cell_i = inner_size_i * @divTrunc(hit_i, inner_size_i);
            cell_u = @intCast(cell_i);

            if (vector.eq_i(inner_size_i, vector.one_3i))
                at_lowest = true;
        }
    }

    // std.debug.print("hit_f: {}; hit_i: {}; cell: {};\n", .{ hit_f, hit_i, cell_i });

    var dist_3d = blk: {
        const x = a: {
            if (dir[0] > 0)
                break :a (@as(f32, @floatFromInt(inner_size_i[0] * (@divTrunc(hit_i[0], inner_size_i[0]) + 1))) - hit_f[0]) * step[0];

            break :a (hit_f[0] - @as(f32, @floatFromInt(inner_size_i[0] * @divTrunc(hit_i[0], inner_size_i[0])))) * step[0];
        };

        const y = a: {
            if (dir[1] > 0)
                break :a (@as(f32, @floatFromInt(inner_size_i[1] * (@divTrunc(hit_i[1], inner_size_i[1]) + 1))) - hit_f[1]) * step[1];

            break :a (hit_f[1] - @as(f32, @floatFromInt(inner_size_i[1] * @divTrunc(hit_i[1], inner_size_i[1])))) * step[1];
        };

        const z = a: {
            if (dir[2] > 0)
                break :a (@as(f32, @floatFromInt(inner_size_i[2] * (@divTrunc(hit_i[2], inner_size_i[2]) + 1))) - hit_f[2]) * step[2];

            break :a (hit_f[2] - @as(f32, @floatFromInt(inner_size_i[2] * @divTrunc(hit_i[2], inner_size_i[2])))) * step[2];
        };

        break :blk Vec3f{ x, y, z };
    };

    // std.debug.print("dist3d: {};\n", .{dist_3d});

    var dist: f32 = 0.0;

    var world_side = Side.Right;

    while (dist < data.max_dist) {
        if (dist_3d[0] < dist_3d[1]) {
            if (dist_3d[0] < dist_3d[2]) {
                cell_i[0] += inner_size_i[0] * dir[0];
                dist = dist_3d[0];

                if (dir[0] > 0) {
                    world_side = .Left;
                } else {
                    world_side = .Right;
                }
            } else {
                cell_i[2] += inner_size_i[2] * dir[2];
                dist = dist_3d[2];

                if (dir[2] > 0) {
                    world_side = .Back;
                } else {
                    world_side = .Front;
                }
            }
        } else {
            if (dist_3d[1] < dist_3d[2]) {
                cell_i[1] += inner_size_i[1] * dir[1];
                dist = dist_3d[1];

                if (dir[1] > 0) {
                    world_side = .Bottom;
                } else {
                    world_side = .Top;
                }
            } else {
                cell_i[2] += inner_size_i[2] * dir[2];
                dist = dist_3d[2];

                if (dir[2] > 0) {
                    world_side = .Back;
                } else {
                    world_side = .Front;
                }
            }
        }

        hit_f = data.origin + data.dir * @as(Vec3f, @splat(dist + 0.000005));
        hit_i = @floor(hit_f);

        if (!map.inBounds(hit_i) or !map.inBounds(cell_i))
            return null;

        hit_u = @intCast(hit_i);
        cell_u = @intCast(cell_i);

        // std.debug.print("hit_f: {}; hit_i: {}; cell: {};\n", .{ hit_f, hit_i, cell_i });

        if (at_lowest) {
            const block = map.blockAt(cell_u);

            if (block.block_type != .Empty) {
                const hit_fract = Vec3f{
                    @as(f32, @floatFromInt(hit_i[0] + 1)) - hit_f[0],
                    @as(f32, @floatFromInt(hit_i[1] + 1)) - hit_f[1],
                    @as(f32, @floatFromInt(hit_i[2] + 1)) - hit_f[2],
                };

                const tex_coord = switch (world_side) {
                    .Left => Vec2f{ 1 - hit_fract[2], hit_fract[1] },
                    .Right => Vec2f{ hit_fract[2], hit_fract[1] },
                    .Back => Vec2f{ hit_fract[0], hit_fract[1] },
                    .Front => Vec2f{ 1 - hit_fract[0], hit_fract[1] },
                    .Bottom => Vec2f{ 1 - hit_fract[0], hit_fract[2] },
                    .Top => Vec2f{ hit_fract[0], hit_fract[2] },
                };

                const result = RayResult.init(hit_f, hit_fract, hit_i, dist, world_side, tex_coord, block);
                return result;
            }
        } else {
            // if (!at_lowest) {
            for (0..current_chunk.max_depth) |_| {
                const inner = current_chunk.at(hit_u);

                if (inner.empty or inner.leaf)
                    break;

                current_chunk = inner;
                inner_size_i = @intCast(current_chunk.getSize() / vector.two_3u);
                inner_size_f = @floatFromInt(inner_size_i);

                cell_i = inner_size_i * @divTrunc(hit_i, inner_size_i);
                cell_u = @intCast(cell_i);

                if (vector.eq_i(inner_size_i, vector.one_3i))
                    at_lowest = true;
            }
        }

        // i failed.
        // wanted to have this done before september 1st
        // i have no idea how to do this properly
        // it's either recursion hell, floating point precision problems or incorrect cell coords
        // gonna drop this for now as i want to have basic lighting.

        if (dist_3d[0] < dist_3d[1]) {
            if (dist_3d[0] < dist_3d[2]) {
                dist_3d[0] += step[0] * inner_size_f[0];
            } else {
                dist_3d[2] += step[2] * inner_size_f[2];
            }
        } else {
            if (dist_3d[1] < dist_3d[2]) {
                dist_3d[1] += step[1] * inner_size_f[1];
            } else {
                dist_3d[2] += step[2] * inner_size_f[2];
            }
        }
    }

    return null;
}
pub fn castRayOld(data: RayData, map: *Map) ?RayResult {
    const step = blk: {
        const x: f32 = a: {
            if (data.dir[0] != 0) {
                break :a @abs(1 / data.dir[0]);
            } else {
                break :a std.math.inf(f32);
            }
        };

        const y: f32 = a: {
            if (data.dir[1] != 0) {
                break :a @abs(1 / data.dir[1]);
            } else {
                break :a std.math.inf(f32);
            }
        };

        const z: f32 = a: {
            if (data.dir[2] != 0) {
                break :a @abs(1 / data.dir[2]);
            } else {
                break :a std.math.inf(f32);
            }
        };

        break :blk Vec3f{ x, y, z };
    };

    const dir = blk: {
        const x: i32 = a: {
            if (data.dir[0] > 0) {
                break :a 1;
            } else {
                break :a -1;
            }
        };
        const y: i32 = a: {
            if (data.dir[1] > 0) {
                break :a 1;
            } else {
                break :a -1;
            }
        };
        const z: i32 = a: {
            if (data.dir[2] > 0) {
                break :a 1;
            } else {
                break :a -1;
            }
        };

        break :blk Vec3i{ x, y, z };
    };

    var cell: Vec3i = @floor(data.origin);

    var dist_3d = blk: {
        const x = a: {
            if (dir[0] > 0) {
                break :a (@as(f32, @floatFromInt(cell[0] + 1)) - data.origin[0]) * step[0];
            } else {
                break :a (data.origin[0] - @as(f32, @floatFromInt(cell[0]))) * step[0];
            }
        };

        const y = a: {
            if (dir[1] > 0) {
                break :a (@as(f32, @floatFromInt(cell[1] + 1)) - data.origin[1]) * step[1];
            } else {
                break :a (data.origin[1] - @as(f32, @floatFromInt(cell[1]))) * step[1];
            }
        };

        const z = a: {
            if (dir[2] > 0) {
                break :a (@as(f32, @floatFromInt(cell[2] + 1)) - data.origin[2]) * step[2];
            } else {
                break :a (data.origin[2] - @as(f32, @floatFromInt(cell[2]))) * step[2];
            }
        };

        break :blk Vec3f{ x, y, z };
    };

    var dist: f32 = 0.0;

    var world_side = Side.Right;

    while (dist < data.max_dist) {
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

        if (!map.inBounds(cell))
            return null;

        const block = map.blockAt(@intCast(cell));

        if (block.block_type != .Empty) {
            const hit = data.origin + data.dir * @as(vector.Vec3f, @splat(dist));

            const hit_fract = Vec3f{ @as(f32, @floatFromInt(cell[0] + 1)) - hit[0], @as(f32, @floatFromInt(cell[1] + 1)) - hit[1], @as(f32, @floatFromInt(cell[2] + 1)) - hit[2] };

            const tex_coord = switch (world_side) {
                .Left => Vec2f{ 1 - hit_fract[2], hit_fract[1] },
                .Right => Vec2f{ hit_fract[2], hit_fract[1] },
                .Back => Vec2f{ hit_fract[0], hit_fract[1] },
                .Front => Vec2f{ 1 - hit_fract[0], hit_fract[1] },
                .Bottom => Vec2f{ 1 - hit_fract[0], hit_fract[2] },
                .Top => Vec2f{ hit_fract[0], hit_fract[2] },
            };

            const result = RayResult.init(hit, hit_fract, cell, dist, world_side, tex_coord, block);
            return result;
        }
    }

    return null;
}
