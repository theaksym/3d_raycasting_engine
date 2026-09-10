const std = @import("std");
const main = @import("main.zig");

pub const Vec2f = @Vector(2, f32);
pub const Vec3f = @Vector(3, f32);

pub const Vec2i = @Vector(2, i32);
pub const Vec3i = @Vector(3, i32);

pub const Vec2u = @Vector(2, usize);
pub const Vec3u = @Vector(3, usize);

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

pub const zero_3u = Vec3u{ 0, 0, 0 };
pub const one_3u = Vec3u{ 1, 1, 1 };
pub const two_3u = Vec3u{ 2, 2, 2 };
pub const right_3u = Vec3u{ 1, 0, 0 };
pub const forward_3u = Vec3u{ 0, 0, 1 };
pub const up_3u = Vec3u{ 0, 1, 0 };

pub fn len(vec: Vec3f) f32 {
    const temp = vec * vec;
    return @sqrt(temp[0] + temp[1] + temp[2]);
}
pub fn lenSqrt(vec: Vec3f) f32 {
    const temp = vec * vec;
    return temp[0] + temp[1] + temp[2];
}
pub fn dist_3i(a: Vec3i, b: Vec3i) usize {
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
pub fn dot_2f(a: Vec2f, b: Vec2f) f32 {
    return a[0] * b[0] + a[1] * b[1];
}
pub fn dot_3f(a: Vec3f, b: Vec3f) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}
pub fn angle(a: Vec3f, b: Vec3f) f32 {
    const product = dot_3f(a, b);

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
pub fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + t * (b - a);
}
pub fn projectToScreen(cam: *main.Camera, pos: Vec3f, screen_width: usize, screen_height: usize) Vec2i {
    const pos_diff = pos - cam.pos;
    const dot_x = dot_3f(cam.right, pos_diff);
    const dot_y = dot_3f(cam.up, pos_diff);
    const dot_z = dot_3f(cam.forward, pos_diff);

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

pub fn vecToIdx(vec: Vec3u, width: usize, height: usize) usize {
    return vec[0] + vec[1] * width + vec[2] * width * height;
}
pub fn idxToVec(i: usize, width: usize, height: usize) Vec3u {
    const x = i % width;
    const y = (i / width) % height;
    const z = i / (width * height);

    return .{ @intCast(x), @intCast(y), @intCast(z) };
}
pub fn abs(vec: Vec3i) Vec3i {
    return @as(Vec3i, @intCast(@abs(vec)));
}
pub fn eq_i(a: Vec3i, b: Vec3i) bool {
    return a[0] == b[0] and a[1] == b[1] and a[2] == b[2];
}
pub fn eq_u(a: Vec3u, b: Vec3u) bool {
    return a[0] == b[0] and a[1] == b[1] and a[2] == b[2];
}
pub fn total(vec: Vec3u) usize {
    return vec[0] * vec[1] * vec[2];
}
// tbh still thinking because a simd vec is quite large...
// i could use [3]f32 when i dont need math operations
// but i dont know how to name it
// so ig i'll just stick to simd because i like doing a + b
// then i can do something with the array
