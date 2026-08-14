const std = @import("std");
const main = @import("main.zig");

pub const Vec3f = @Vector(3, f32);
pub const Vec2f = @Vector(2, f32);

pub const Vec3i = @Vector(3, i32);
pub const Vec2i = @Vector(2, i32);

pub const zero_3f = Vec3f{ 0, 0, 0 };
pub const one_3f = Vec3f{ 1, 1, 1 };
pub const left_3f = Vec3f{ -1, 0, 0 };
pub const right_3f = Vec3f{ 1, 0, 0 };
pub const backward_3f = Vec3f{ 0, 0, -1 };
pub const forward_3f = Vec3f{ 0, 0, 1 };
pub const down_3f = Vec3f{ 0, -1, 0 };
pub const up_3f = Vec3f{ 0, 1, 0 };

pub const zero_3i = Vec3i{ 0, 0, 0 };
pub const one_3i = Vec3i{ 1, 1, 1 };
pub const left_3i = Vec3i{ -1, 0, 0 };
pub const right_3i = Vec3i{ 1, 0, 0 };
pub const backward_3i = Vec3i{ 0, 0, -1 };
pub const forward_3i = Vec3i{ 0, 0, 1 };
pub const down_3i = Vec3i{ 0, -1, 0 };
pub const up_3i = Vec3i{ 0, 1, 0 };

pub fn len(vec: Vec3f) f32 {
    const temp = vec * vec;
    return @sqrt(temp[0] + temp[1] + temp[2]);
}
pub fn lenSqrt(vec: Vec3f) f32 {
    const temp = vec * vec;
    return temp[0] + temp[1] + temp[2];
}
pub fn dist_vec3i(a: Vec3i, b: Vec3i) usize {
    return @intCast(@abs(a[0] - b[0]) + @abs(a[1] - b[1]) + @abs(a[2] - b[2]));
}
pub fn normalize(vec: Vec3f) Vec3f {
    if (lenSqrt(vec) == 0) {
        return vec;
    }

    const length = len(vec);

    return vec / @as(Vec3f, @splat(length));
}
pub fn rotToDir(rot: Vec2f) Vec3f {
    const x_cos = @cos(rot[0]);
    const x_sin = @sin(rot[0]);
    const y_sin = @sin(rot[1]);

    const perc = 1 - @abs(y_sin);
    return normalize(.{ x_cos * perc, y_sin, x_sin * perc });
}
pub fn dot(a: Vec3f, b: Vec3f) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}
pub fn angle(a: Vec3f, b: Vec3f) f32 {
    const product = dot(a, b);

    const a_len = len(a);
    const b_len = len(b);

    return std.math.acos(product / (a_len * b_len));
}

pub fn cross(a: Vec3f, b: Vec3f) Vec3f {
    return .{
        a[1] * b[2] - a[2] * b[1],
        -(a[0] * b[2] - a[2] * b[0]),
        a[0] * b[1] - a[1] * b[0],
    };
}
pub fn lerp(a: Vec3f, b: Vec3f, t: f32) Vec3f {
    return a - t * (b - a);
}
pub fn lerpVec(a: Vec3f, b: Vec3f, t: Vec3f) Vec3f {
    return a - t * (b - a);
}
pub fn projectToScreen(cam: *main.Camera, pos: Vec3f, screen_width: usize, screen_height: usize) Vec2i {
    const pos_diff = pos - cam.pos;
    const dot_x = dot(cam.right, pos_diff);
    const dot_y = dot(cam.up, pos_diff);
    const dot_z = dot(cam.forward, pos_diff);

    const plane_width = @tan(cam.fov[0] / 2);
    const plane_height = @tan(cam.fov[1] / 2);

    const perc_x = dot_x / dot_z / plane_width;
    const perc_y = dot_y / dot_z / plane_height;

    const offset_x: i32 = @trunc(@as(f32, @floatFromInt(screen_width / 2)) * perc_x);
    const offset_y: i32 = @trunc(@as(f32, @floatFromInt(screen_height / 2)) * perc_y);

    const screen_x: i32 = @as(i32, @intCast(screen_width / 2)) + offset_x;
    const screen_y: i32 = @as(i32, @intCast(screen_height / 2)) + offset_y;

    return .{ screen_x, screen_y };
}

pub fn vecToIdx(vec: Vec3i, width: usize, height: usize) usize {
    const x: usize = @intCast(vec[0]);
    const y: usize = @intCast(vec[1]);
    const z: usize = @intCast(vec[2]);

    return x + width * (y + height * z);
}
pub fn idxToVec(i: usize, width: usize, height: usize) Vec3i {
    const x = i % width;
    const y = i / width % height;
    const z = i / (width * height);

    return .{ @intCast(x), @intCast(y), @intCast(z) };
}
pub fn abs(vec: Vec3i) Vec3i {
    return @as(Vec3i, @intCast(@abs(vec)));
}
pub fn eq(a: Vec3i, b: Vec3i) bool {
    return a[0] == b[0] and a[1] == b[1] and a[2] == b[2];
}

// tbh still thinking because a simd vec is quite large...
// i could use [3]f32 when i dont need math operations
// but i dont know how to name it
// so ig i'll just stick to simd because i like doing a + b
// then i can do something with the array
