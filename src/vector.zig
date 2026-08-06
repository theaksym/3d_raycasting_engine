const std = @import("std");

pub const Vec3f = @Vector(3, f32);
pub const Vec2f = @Vector(2, f32);

pub const Vec3i = @Vector(3, i32);
pub const Vec2i = @Vector(2, i32);

pub const zero = Vec3f{ 0, 0, 0 };
pub const one = Vec3f{ 1, 1, 1 };

pub fn len(vec: Vec3f) f32 {
    const temp = vec * vec;
    return @sqrt(temp[0] + temp[1] + temp[2]);
}
pub fn normalize(vec: Vec3f) Vec3f {
    const length = len(vec);

    if (length == 0) {
        return vec;
    }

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

// tbh still thinking because a simd vec is quite large...
// i could use [3]f32 when i dont need math operations
// but i dont know how to name it
// so ig i'll just stick to simd because i like doing a + b
// then i can do something with the array
